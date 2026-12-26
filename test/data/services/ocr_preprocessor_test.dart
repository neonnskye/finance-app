import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';

import 'package:finance_app/data/services/ocr_preprocessor.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

TextLine _line({
  required String text,
  required Rect box,
  double? confidence = 0.9,
  double? angle,
  List<math.Point<int>> cornerPoints = const <math.Point<int>>[],
}) {
  return TextLine(
    text: text,
    elements: const <TextElement>[],
    boundingBox: box,
    recognizedLanguages: const <String>['en'],
    cornerPoints: cornerPoints,
    confidence: confidence,
    angle: angle,
  );
}

TextBlock _block(List<TextLine> lines) {
  Rect bounds = Rect.zero;
  if (lines.isNotEmpty) {
    double left = lines.first.boundingBox.left;
    double top = lines.first.boundingBox.top;
    double right = lines.first.boundingBox.right;
    double bottom = lines.first.boundingBox.bottom;
    for (final TextLine line in lines.skip(1)) {
      left = math.min(left, line.boundingBox.left);
      top = math.min(top, line.boundingBox.top);
      right = math.max(right, line.boundingBox.right);
      bottom = math.max(bottom, line.boundingBox.bottom);
    }
    bounds = Rect.fromLTRB(left, top, right, bottom);
  }
  return TextBlock(
    text: lines.map((TextLine l) => l.text).join('\n'),
    lines: lines,
    boundingBox: bounds,
    recognizedLanguages: const <String>['en'],
    cornerPoints: const <math.Point<int>>[],
  );
}

RecognizedText _recognizedTextFromJsonFile(
  String path, {
  double? angleOverride,
}) {
  final String raw = File(path).readAsStringSync();
  final Map<String, Object?> decoded = jsonDecode(raw) as Map<String, Object?>;
  final String text = decoded['text']! as String;
  final List<Object?> rawBlocks = decoded['blocks']! as List<Object?>;

  final List<TextBlock> blocks = rawBlocks.map((Object? rawBlockObj) {
    final Map<String, Object?> rawBlock = rawBlockObj! as Map<String, Object?>;
    final List<Object?> rawLines = rawBlock['lines']! as List<Object?>;
    final List<TextLine> lines = rawLines.map((Object? rawLineObj) {
      final Map<String, Object?> rawLine = rawLineObj! as Map<String, Object?>;
      final List<Object?>? rawCorners =
          rawLine['cornerPoints'] as List<Object?>?;
      final List<math.Point<int>> cornerPoints = rawCorners == null
          ? const <math.Point<int>>[]
          : rawCorners.map((Object? ptObj) {
              final Map<String, Object?> pt = ptObj! as Map<String, Object?>;
              return math.Point<int>(
                (pt['x']! as num).round(),
                (pt['y']! as num).round(),
              );
            }).toList();

      return _line(
        text: rawLine['text']! as String,
        box: _rectFromJson(rawLine['boundingBox']! as Map<String, Object?>),
        confidence: (rawLine['confidence'] as num?)?.toDouble(),
        angle: angleOverride ?? (rawLine['angle'] as num?)?.toDouble(),
        cornerPoints: cornerPoints,
      );
    }).toList();

    return TextBlock(
      text: rawBlock['text']! as String,
      lines: lines,
      boundingBox: _rectFromJson(
        rawBlock['boundingBox']! as Map<String, Object?>,
      ),
      recognizedLanguages: const <String>['en'],
      cornerPoints: const <math.Point<int>>[],
    );
  }).toList();

  return RecognizedText(text: text, blocks: blocks);
}

Rect _rectFromJson(Map<String, Object?> map) {
  return Rect.fromLTRB(
    (map['left']! as num).toDouble(),
    (map['top']! as num).toDouble(),
    (map['right']! as num).toDouble(),
    (map['bottom']! as num).toDouble(),
  );
}

List<math.Point<int>> _rotatedCorners({
  required double centerX,
  required double centerY,
  required double width,
  required double height,
  required double angleDegrees,
}) {
  final double rad = angleDegrees * math.pi / 180.0;
  final double cosA = math.cos(rad);
  final double sinA = math.sin(rad);
  final double hw = width / 2.0;
  final double hh = height / 2.0;

  math.Point<int> rotate(double lx, double ly) {
    final double x = centerX + lx * cosA - ly * sinA;
    final double y = centerY + lx * sinA + ly * cosA;
    return math.Point<int>(x.round(), y.round());
  }

  return <math.Point<int>>[
    rotate(-hw, -hh),
    rotate(hw, -hh),
    rotate(hw, hh),
    rotate(-hw, hh),
  ];
}

Rect _boundsOf(List<math.Point<int>> points) {
  int minX = points.first.x;
  int maxX = points.first.x;
  int minY = points.first.y;
  int maxY = points.first.y;
  for (final math.Point<int> p in points.skip(1)) {
    minX = math.min(minX, p.x);
    maxX = math.max(maxX, p.x);
    minY = math.min(minY, p.y);
    maxY = math.max(maxY, p.y);
  }
  return Rect.fromLTRB(
    minX.toDouble(),
    minY.toDouble(),
    maxX.toDouble(),
    maxY.toDouble(),
  );
}

String _findRowContaining(String output, String needle) {
  final String lowerNeedle = needle.toLowerCase();
  for (final String row in output.split('\n')) {
    if (row.toLowerCase().contains(lowerNeedle)) {
      return row;
    }
  }
  fail('Could not find row containing "$needle" in:\n$output');
}

File _findScanFile(String timeSuffix) {
  final List<File> matches = Directory('test/fixtures/ocr_scans')
      .listSync()
      .whereType<File>()
      .where((File f) => f.path.contains(timeSuffix))
      .toList();
  expect(matches, hasLength(1), reason: 'Expected 1 scan for $timeSuffix');
  return matches.first;
}

void main() {
  group('preprocessRecognizedText - empty & whitespace', () {
    test('returns empty string for empty RecognizedText', () {
      final RecognizedText empty = RecognizedText(
        text: '',
        blocks: const <TextBlock>[],
      );
      expect(preprocessRecognizedText(empty), '');
    });

    test('returns empty string when all lines are whitespace', () {
      final RecognizedText whitespaceOnly = RecognizedText(
        text: '   ',
        blocks: <TextBlock>[
          _block(<TextLine>[
            _line(text: '   ', box: const Rect.fromLTWH(0, 0, 50, 20)),
          ]),
        ],
      );
      expect(preprocessRecognizedText(whitespaceOnly), '');
    });
  });

  group('preprocessRecognizedText - row rebuilding & tilt correction', () {
    test(
      'ignores block structure and sorts rows top-to-bottom, left-to-right',
      () {
        final RecognizedText doc = RecognizedText(
          text: 'ignored raw text',
          blocks: <TextBlock>[
            _block(<TextLine>[
              _line(text: 'Item B', box: const Rect.fromLTWH(0, 40, 120, 20)),
              _line(text: 'Item A', box: const Rect.fromLTWH(0, 10, 120, 20)),
            ]),
            _block(<TextLine>[
              _line(text: '200.00', box: const Rect.fromLTWH(300, 42, 80, 20)),
              _line(text: '100.00', box: const Rect.fromLTWH(300, 13, 80, 20)),
              _line(text: '1', box: const Rect.fromLTWH(200, 11, 20, 20)),
            ]),
          ],
        );

        expect(
          preprocessRecognizedText(doc),
          'r01 | Item A | 1 | 100.00\nr02 | Item B | 200.00',
        );
      },
    );

    test('deskews tilted page using line.angle in degrees', () {
      // Simulate a +5 degree clockwise tilt across a wide receipt (dx = 400).
      // Vertical drop across 400px is ~35px, exceeding 0.5 * 20px = 10px without deskew.
      const double tiltDeg = 5.0;
      final double rad = tiltDeg * math.pi / 180.0;
      final double dy = 400.0 * math.tan(rad);

      final RecognizedText doc = RecognizedText(
        text: '',
        blocks: <TextBlock>[
          _block(<TextLine>[
            _line(
              text: 'Sub Total',
              box: const Rect.fromLTWH(0, 100, 140, 20),
              angle: tiltDeg,
            ),
            _line(
              text: 'Grand Total',
              box: const Rect.fromLTWH(0, 140, 140, 20),
              angle: tiltDeg,
            ),
          ]),
          _block(<TextLine>[
            _line(
              text: '100.00',
              box: Rect.fromLTWH(400, 100 + dy, 80, 20),
              angle: tiltDeg,
            ),
            _line(
              text: '200.00',
              box: Rect.fromLTWH(400, 140 + dy, 80, 20),
              angle: tiltDeg,
            ),
          ]),
        ],
      );

      expect(
        preprocessRecognizedText(doc),
        'r01 | Sub Total | 100.00\nr02 | Grand Total | 200.00',
      );
    });

    test('deskews tilted page using cornerPoints when angle is null', () {
      const double tiltDeg = -6.0;
      final double rad = tiltDeg * math.pi / 180.0;
      final double dy = 420.0 * math.tan(rad);

      final List<math.Point<int>> labelCorners = _rotatedCorners(
        centerX: 80,
        centerY: 200,
        width: 140,
        height: 20,
        angleDegrees: tiltDeg,
      );
      final List<math.Point<int>> amountCorners = _rotatedCorners(
        centerX: 500,
        centerY: 200 + dy,
        width: 90,
        height: 20,
        angleDegrees: tiltDeg,
      );
      final List<math.Point<int>> label2Corners = _rotatedCorners(
        centerX: 80,
        centerY: 235,
        width: 140,
        height: 20,
        angleDegrees: tiltDeg,
      );
      final List<math.Point<int>> amount2Corners = _rotatedCorners(
        centerX: 500,
        centerY: 235 + dy,
        width: 90,
        height: 20,
        angleDegrees: tiltDeg,
      );

      final RecognizedText doc = RecognizedText(
        text: '',
        blocks: <TextBlock>[
          _block(<TextLine>[
            _line(
              text: 'Subtotal',
              box: _boundsOf(labelCorners),
              cornerPoints: labelCorners,
              angle: null,
            ),
            _line(
              text: 'TOTAL',
              box: _boundsOf(label2Corners),
              cornerPoints: label2Corners,
              angle: null,
            ),
          ]),
          _block(<TextLine>[
            _line(
              text: '150.00',
              box: _boundsOf(amountCorners),
              cornerPoints: amountCorners,
              angle: null,
            ),
            _line(
              text: '194.70',
              box: _boundsOf(amount2Corners),
              cornerPoints: amount2Corners,
              angle: null,
            ),
          ]),
        ],
      );

      expect(
        preprocessRecognizedText(doc),
        'r01 | Subtotal | 150.00\nr02 | TOTAL | 194.70',
      );
    });

    test(
      'falls back to 0.0 tilt when both angle and cornerPoints are absent',
      () {
        final RecognizedText doc = RecognizedText(
          text: '',
          blocks: <TextBlock>[
            _block(<TextLine>[
              _line(text: 'TOTAL', box: const Rect.fromLTWH(0, 100, 100, 20)),
              _line(text: '500.00', box: const Rect.fromLTWH(300, 104, 80, 20)),
              _line(text: 'Paid', box: const Rect.fromLTWH(0, 130, 100, 20)),
            ]),
          ],
        );

        expect(
          preprocessRecognizedText(doc),
          'r01 | TOTAL | 500.00\nr02 | Paid',
        );
      },
    );

    test('prevents runaway row chaining across evenly spaced lines', () {
      // Median height = 20, threshold = 10. Lines spaced by 7px would chain
      // into one row without a fixed row anchor.
      final RecognizedText doc = RecognizedText(
        text: '',
        blocks: <TextBlock>[
          _block(<TextLine>[
            _line(text: 'L1', box: const Rect.fromLTWH(0, 0, 50, 20)),
            _line(text: 'L2', box: const Rect.fromLTWH(0, 7, 50, 20)),
            _line(text: 'L3', box: const Rect.fromLTWH(0, 14, 50, 20)),
            _line(text: 'L4', box: const Rect.fromLTWH(0, 21, 50, 20)),
          ]),
        ],
      );

      expect(preprocessRecognizedText(doc), 'r01 | L1 | L2\nr02 | L3 | L4');
    });
  });

  group('preprocessRecognizedText - amount cleaning', () {
    String cleanSingle(String input) {
      final RecognizedText doc = RecognizedText(
        text: input,
        blocks: <TextBlock>[
          _block(<TextLine>[
            _line(text: input, box: const Rect.fromLTWH(0, 0, 200, 20)),
          ]),
        ],
      );
      return preprocessRecognizedText(doc).replaceFirst('r01 | ', '');
    }

    test('cleans all specified money OCR error patterns', () {
      expect(cleanSingle('4S0.00'), '450.00');
      expect(cleanSingle('LKRO.00'), 'LKR0.00');
      expect(cleanSingle('2300,00'), '2300.00');
      expect(cleanSingle('1148. 40'), '1148.40');
      expect(cleanSingle('2,893, 00'), '2,893.00');
      expect(cleanSingle('9,574. 40'), '9,574.40');
      expect(cleanSingle('9.800.00'), '9,800.00');
      expect(cleanSingle('16,741 .01'), '16,741.01');
      expect(cleanSingle('150 .00'), '150.00');
      expect(cleanSingle('GRAND TOTAL: 16,741 .01'), 'GRAND TOTAL: 16,741.01');
      expect(cleanSingle('(LKR)2, 893, 00'), '(LKR)2,893.00');
      expect(cleanSingle('1.00 4S0.00'), '1.00 450.00');
      expect(cleanSingle('1.00 400.o8'), '1.00 400.08');
      expect(cleanSingle('S.280.00'), '5,280.00');
      expect(cleanSingle('S,000.00'), '5,000.00');
      expect(cleanSingle('8S00.00'), '8500.00');
    });

    test(
      'leaves non-money, integer, ambiguous, and garbled tokens unchanged',
      () {
        const List<String> unchanged = <String>[
          '35000',
          '1.300 09',
          '(UIR/Z36, 612.0',
          '82,000 00',
          '1000 UO',
          '25/07/2026-23:25',
          '21-Dec-2023',
          '27 Sep, 2025 2:04 PM',
          '24.12.26',
          '12:30.00',
          'Phone No:0114733000',
          '077-7289136',
          '077 156 6568',
          'VAT REG : 114463434-7000',
          'VAT NO - 102454529',
          '603-50837894',
          '100454538',
          'SO.OO',
          'OO.00',
          '8,000.00h',
          '10s.00',
          'KOT 1/1479. BAR-KITCHEN 1/1480',
          'CARGILLS FOOD CITY',
          'Balance Amount:16,741',
        ];

        for (final String sample in unchanged) {
          expect(
            cleanSingle(sample),
            sample,
            reason: 'Should not alter "$sample"',
          );
        }
      },
    );
  });

  group('preprocessRecognizedText - compact formatting & confidence', () {
    test('appends ? only for non-null confidence below threshold', () {
      final RecognizedText doc = RecognizedText(
        text: '',
        blocks: <TextBlock>[
          _block(<TextLine>[
            _line(
              text: 'Item',
              box: const Rect.fromLTWH(0, 0, 80, 20),
              confidence: 0.49,
            ),
            _line(
              text: 'Qty',
              box: const Rect.fromLTWH(100, 0, 40, 20),
              confidence: 0.50,
            ),
            _line(
              text: '150.00',
              box: const Rect.fromLTWH(200, 0, 80, 20),
              confidence: null,
            ),
          ]),
        ],
      );

      expect(preprocessRecognizedText(doc), 'r01 | Item? | Qty | 150.00');
      expect(
        preprocessRecognizedText(doc, lowConfidenceThreshold: 0.6),
        'r01 | Item? | Qty? | 150.00',
      );
    });

    test(
      'zero-pads row IDs to at least 2 digits and scales for >= 100 rows',
      () {
        final List<TextLine> lines = <TextLine>[
          for (int i = 0; i < 100; i++)
            _line(
              text: 'Row ${i + 1}',
              box: Rect.fromLTWH(0, i * 30.0, 100, 20),
            ),
        ];
        final RecognizedText doc = RecognizedText(
          text: '',
          blocks: <TextBlock>[_block(lines)],
        );

        final List<String> rows = preprocessRecognizedText(doc).split('\n');
        expect(rows, hasLength(100));
        expect(rows.first, 'r001 | Row 1');
        expect(rows[9], 'r010 | Row 10');
        expect(rows.last, 'r100 | Row 100');
      },
    );
  });

  group('preprocessRecognizedText - acceptance check scans', () {
    test('15-46-19 keeps Grand Total and 2915.00 on one row', () {
      final String output = preprocessRecognizedText(
        _recognizedTextFromJsonFile(_findScanFile('15-46-19').path),
      );
      final String row = _findRowContaining(output, 'Grand Total');
      expect(row, contains('2915.00'));
    });

    test('15-47-07 keeps Total Hospital Bill and 673,911.00 on one row', () {
      final String output = preprocessRecognizedText(
        _recognizedTextFromJsonFile(_findScanFile('15-47-07').path),
      );
      final String row = _findRowContaining(output, 'Total Hospital Bil');
      expect(row, contains('673,911.00'));
      expect(output, contains('9,800.00'));
    });

    test('15-48-26 keeps Bill Total Value and 5885.00 on one row', () {
      final String output = preprocessRecognizedText(
        _recognizedTextFromJsonFile(_findScanFile('15-48-26').path),
      );
      final String row = _findRowContaining(output, 'Bill Total Value');
      expect(row, contains('5885.00'));
    });

    test('15-51-53 splits Net Amount and 9,574.40 without angle/cornerPoints (legacy JSON fallback)', () {
      final String output = preprocessRecognizedText(
        _recognizedTextFromJsonFile(_findScanFile('15-51-53').path),
      );
      final String amountRow = _findRowContaining(output, '9,574.40');
      final String labelRow = _findRowContaining(output, 'Net Amount');
      expect(amountRow, isNot(equals(labelRow)));
    });

    test('15-51-53 keeps Net Amount and 9,574.40 on one row when -3.0 deg angle is supplied', () {
      final String output = preprocessRecognizedText(
        _recognizedTextFromJsonFile(
          _findScanFile('15-51-53').path,
          angleOverride: -3.0,
        ),
      );
      final String row = _findRowContaining(output, 'Net Amount');
      expect(row, contains('9,574.40'));
    });

    test('15-52-16 keeps GRAND TOTAL and 16,741.01 on one row', () {
      final String output = preprocessRecognizedText(
        _recognizedTextFromJsonFile(_findScanFile('15-52-16').path),
      );
      final String row = _findRowContaining(output, 'GRAND TOTAL');
      expect(row, contains('16,741.01'));
    });

    test('15-53-03 keeps Grand Total and 3,000.00 on one row', () {
      final String output = preprocessRecognizedText(
        _recognizedTextFromJsonFile(_findScanFile('15-53-03').path),
      );
      final String row = _findRowContaining(output, 'Grand Totai');
      expect(row, contains('3,000.00'));
      expect(output, contains('1.300 09'));
      expect(output, contains('35000'));
    });
  });
}
