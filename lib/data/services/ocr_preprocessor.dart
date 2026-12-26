import 'dart:math' as math;

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

/// Pre-processes ML Kit [RecognizedText] into compact, row-ordered text
/// suitable for downstream LLM extraction.
///
/// 1. Estimates a global page tilt angle (from `line.angle` in degrees, falling
///    back to `line.cornerPoints` top-edge vectors, then `0.0`) and deskews line
///    centers before grouping lines into horizontal rows.
/// 2. Cleans OCR confusions only in unambiguous money-like tokens.
/// 3. Emits one row per line as `r01 | seg1 | seg2`, appending `?` to segments
///    whose non-null confidence is below [lowConfidenceThreshold].
String preprocessRecognizedText(
  RecognizedText recognizedText, {
  double rowThresholdFactor = 0.5,
  double lowConfidenceThreshold = 0.5,
}) {
  final List<TextLine> lines = <TextLine>[
    for (final TextBlock block in recognizedText.blocks)
      for (final TextLine line in block.lines)
        if (line.text.trim().isNotEmpty) line,
  ];
  if (lines.isEmpty) {
    return '';
  }

  final List<double> heights = lines.map(_lineHeight).toList()..sort();
  final double medianHeight = _median(heights);
  final double tiltAngle = _estimateTiltAngle(lines, medianHeight);
  final double cosA = math.cos(tiltAngle);
  final double sinA = math.sin(tiltAngle);

  final List<_PositionedLine> positioned = <_PositionedLine>[];
  for (int i = 0; i < lines.length; i++) {
    final TextLine line = lines[i];
    final double cx = line.boundingBox.center.dx;
    final double cy = line.boundingBox.center.dy;
    // Rotate by -tiltAngle in image coordinates (+y down, clockwise positive).
    final double deskewX = cx * cosA + cy * sinA;
    final double deskewY = -cx * sinA + cy * cosA;
    positioned.add(
      _PositionedLine(
        line: line,
        deskewX: deskewX,
        deskewY: deskewY,
        originalIndex: i,
      ),
    );
  }

  positioned.sort((_PositionedLine a, _PositionedLine b) {
    final int yCompare = a.deskewY.compareTo(b.deskewY);
    if (yCompare != 0) {
      return yCompare;
    }
    final int xCompare = a.deskewX.compareTo(b.deskewX);
    if (xCompare != 0) {
      return xCompare;
    }
    return a.originalIndex.compareTo(b.originalIndex);
  });

  final double rowThreshold = math.max(0.0, rowThresholdFactor * medianHeight);
  final List<_RowGroup> rows = <_RowGroup>[];

  for (final _PositionedLine item in positioned) {
    // Compare against the fixed anchor of each row to prevent runaway chaining.
    _RowGroup? bestRow;
    double bestDistance = double.infinity;
    for (final _RowGroup row in rows) {
      final double distance = (item.deskewY - row.anchorY).abs();
      if (distance <= rowThreshold && distance < bestDistance) {
        bestDistance = distance;
        bestRow = row;
      }
    }
    if (bestRow != null) {
      bestRow.items.add(item);
    } else {
      rows.add(
        _RowGroup(anchorY: item.deskewY, items: <_PositionedLine>[item]),
      );
    }
  }

  rows.sort((_RowGroup a, _RowGroup b) => a.meanY.compareTo(b.meanY));

  final int idWidth = math.max(2, rows.length.toString().length);
  final StringBuffer output = StringBuffer();

  for (int i = 0; i < rows.length; i++) {
    final List<_PositionedLine> items = rows[i].items
      ..sort((_PositionedLine a, _PositionedLine b) {
        final int xCompare = a.deskewX.compareTo(b.deskewX);
        if (xCompare != 0) {
          return xCompare;
        }
        final int leftCompare = a.line.boundingBox.left.compareTo(
          b.line.boundingBox.left,
        );
        if (leftCompare != 0) {
          return leftCompare;
        }
        return a.originalIndex.compareTo(b.originalIndex);
      });

    final String rowId = 'r${(i + 1).toString().padLeft(idWidth, '0')}';
    final List<String> segments = items.map((_PositionedLine item) {
      final String cleaned = _cleanAmounts(item.line.text.trim());
      final double? confidence = item.line.confidence;
      if (confidence != null && confidence < lowConfidenceThreshold) {
        return '$cleaned?';
      }
      return cleaned;
    }).toList();

    if (i > 0) {
      output.writeln();
    }
    output.write('$rowId | ${segments.join(' | ')}');
  }

  return output.toString();
}

final RegExp _moneyTokenPattern = RegExp(
  r'(?<![\w/.])'
  r'(?<prefix>(?:(?:[Ll][Kk][Rr]|[Rr][Ss]\.?|[Uu][Ss][Dd]|[Ee][Uu][Rr]|[Gg][Bb][Pp]|[Ii][Nn][Rr]|[Ss][Gg][Dd]|[Aa][Uu][Dd])\s*)?-?)'
  r'(?<intPart>[0-9SOo]+(?:\s*[.,]\s*[0-9SOo]{3})*)'
  r'(?:\s*[.,]\s*)'
  r'(?<decPart>[0-9SOo]{2})'
  r'(?![\w/.])',
);

final RegExp _whitespacePattern = RegExp(r'\s+');
final RegExp _digitPattern = RegExp(r'[0-9]');
final RegExp _twoDigitsPattern = RegExp(r'^[0-9]{2}$');

String _cleanAmounts(String input) {
  return input.replaceAllMapped(_moneyTokenPattern, (Match match) {
    final RegExpMatch regexMatch = match as RegExpMatch;
    final String raw = regexMatch.group(0)!;
    final String prefix = regexMatch.namedGroup('prefix') ?? '';
    final String intPart = regexMatch.namedGroup('intPart')!;
    final String decPart = regexMatch.namedGroup('decPart')!;

    // Avoid altering fractional-second time strings such as 12:30.00.
    if (prefix.isEmpty &&
        match.start >= 2 &&
        input[match.start - 1] == ':' &&
        _digitPattern.hasMatch(input[match.start - 2]) &&
        _twoDigitsPattern.hasMatch(intPart)) {
      return raw;
    }

    final int intDigits = _countDigits(intPart);
    final int decDigits = _countDigits(decPart);
    final int totalDigits = intDigits + decDigits;
    final int totalLetters =
        _countOcrLetters(intPart) + _countOcrLetters(decPart);

    // Require the numeric body to be mostly digits and not solely letters.
    if (totalDigits <= totalLetters) {
      return raw;
    }
    if (prefix.isEmpty && intDigits == 0) {
      return raw;
    }

    final String cleanedInt = _normalizeOcrDigits(
      intPart.replaceAll(_whitespacePattern, '').replaceAll('.', ','),
    );
    final String cleanedDec = _normalizeOcrDigits(decPart);
    return '$prefix$cleanedInt.$cleanedDec';
  });
}

String _normalizeOcrDigits(String value) {
  return value.replaceAll('S', '5').replaceAll('O', '0').replaceAll('o', '0');
}

int _countDigits(String value) {
  int count = 0;
  for (int i = 0; i < value.length; i++) {
    final int code = value.codeUnitAt(i);
    if (code >= 0x30 && code <= 0x39) {
      count++;
    }
  }
  return count;
}

int _countOcrLetters(String value) {
  int count = 0;
  for (int i = 0; i < value.length; i++) {
    final int code = value.codeUnitAt(i);
    if (code == 0x53 || code == 0x4F || code == 0x6F) {
      count++;
    }
  }
  return count;
}

/// Estimates the global page tilt angle in radians (clockwise positive in image
/// coordinates where +y points downward).
///
/// Priority:
/// 1. Median `line.angle` converted from degrees to radians (Android ML Kit
///    passes `Text.Line.getAngle()` in degrees directly through the plugin).
/// 2. Median top-edge vector angle from `line.cornerPoints` (`p[1] - p[0]`).
/// 3. `0.0` radians fallback.
double _estimateTiltAngle(List<TextLine> lines, double medianHeight) {
  final double minPreferredWidth = medianHeight > 0 ? medianHeight * 2.0 : 0.0;

  final List<double> wideAngles = <double>[];
  final List<double> allAngles = <double>[];
  for (final TextLine line in lines) {
    final double? angleDegrees = line.angle;
    if (angleDegrees == null || !angleDegrees.isFinite) {
      continue;
    }
    final double angleRadians = angleDegrees * (math.pi / 180.0);
    allAngles.add(angleRadians);
    if (line.boundingBox.width >= minPreferredWidth) {
      wideAngles.add(angleRadians);
    }
  }
  if (allAngles.isNotEmpty) {
    final List<double> chosen = (wideAngles.isNotEmpty ? wideAngles : allAngles)
      ..sort();
    return _median(chosen);
  }

  final List<double> wideCornerAngles = <double>[];
  final List<double> allCornerAngles = <double>[];
  for (final TextLine line in lines) {
    if (line.cornerPoints.length < 2) {
      continue;
    }
    final math.Point<int> p0 = line.cornerPoints[0];
    final math.Point<int> p1 = line.cornerPoints[1];
    final double dx = (p1.x - p0.x).toDouble();
    final double dy = (p1.y - p0.y).toDouble();
    final double edgeLength = math.sqrt(dx * dx + dy * dy);
    if (edgeLength <= 0.0) {
      continue;
    }
    final double angleRadians = math.atan2(dy, dx);
    allCornerAngles.add(angleRadians);
    if (edgeLength >= minPreferredWidth) {
      wideCornerAngles.add(angleRadians);
    }
  }
  if (allCornerAngles.isNotEmpty) {
    final List<double> chosen =
        (wideCornerAngles.isNotEmpty ? wideCornerAngles : allCornerAngles)
          ..sort();
    return _median(chosen);
  }

  return 0.0;
}

double _lineHeight(TextLine line) {
  if (line.cornerPoints.length >= 4) {
    final math.Point<int> p0 = line.cornerPoints[0];
    final math.Point<int> p3 = line.cornerPoints[3];
    final double dx = (p3.x - p0.x).toDouble();
    final double dy = (p3.y - p0.y).toDouble();
    final double edgeHeight = math.sqrt(dx * dx + dy * dy);
    if (edgeHeight > 0.0) {
      return edgeHeight;
    }
  }
  return line.boundingBox.height;
}

double _median(List<double> sortedValues) {
  if (sortedValues.isEmpty) {
    return 0.0;
  }
  final int mid = sortedValues.length ~/ 2;
  if (sortedValues.length.isOdd) {
    return sortedValues[mid];
  }
  return (sortedValues[mid - 1] + sortedValues[mid]) / 2.0;
}

final class _PositionedLine {
  const _PositionedLine({
    required this.line,
    required this.deskewX,
    required this.deskewY,
    required this.originalIndex,
  });

  final TextLine line;
  final double deskewX;
  final double deskewY;
  final int originalIndex;
}

final class _RowGroup {
  _RowGroup({required this.anchorY, required this.items});

  final double anchorY;
  final List<_PositionedLine> items;

  double get meanY {
    double sum = 0.0;
    for (final _PositionedLine item in items) {
      sum += item.deskewY;
    }
    return sum / items.length;
  }
}
