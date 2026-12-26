import 'package:flutter/services.dart';

/// Reusable [TextInputFormatter] that applies real-time comma thousand
/// separators (grouping integer digits in sets of three from the right) while
/// preserving logical cursor positioning across insertions, middle-of-number
/// edits, deletions around commas, and selection replacements.
class ThousandsSeparatorInputFormatter extends TextInputFormatter {
  /// Creates a [ThousandsSeparatorInputFormatter].
  const ThousandsSeparatorInputFormatter({
    this.maxDecimalDigits = 2,
    this.allowNegative = true,
    this.allowInvalidPassthrough = false,
    this.stripLeadingZeros = false,
  }) : assert(maxDecimalDigits >= 0, 'maxDecimalDigits must be non-negative');

  static const int _thousandGroupSize = 3;
  static const String _separator = ',';

  /// Maximum fractional digits allowed after the decimal point.
  final int maxDecimalDigits;

  /// Whether a leading minus sign (`-`) is permitted.
  final bool allowNegative;

  /// When `true`, invalid or non-numeric edits are passed through unchanged so
  /// field-level or ViewModel validators can display inline error messages.
  /// When `false` (default), invalid keystrokes are rejected by returning the
  /// previous valid [TextEditingValue].
  final bool allowInvalidPassthrough;

  /// Whether redundant leading zeros in the integer part (e.g. `05` -> `5`)
  /// are removed while preserving `0` and `0.xx`.
  final bool stripLeadingZeros;

  /// Removes grouping commas and surrounding whitespace before numeric parsing.
  static String stripFormatting(String value) {
    return value.trim().replaceAll(_separator, '');
  }

  /// Parses a formatted numeric string (with or without commas) into a [double].
  static double? parse(String value) {
    final String normalized = stripFormatting(value);
    if (normalized.isEmpty) {
      return null;
    }
    return double.tryParse(normalized);
  }

  /// Formats [value] with comma thousand separators and fixed [decimalDigits].
  static String formatFixed(double value, {int decimalDigits = 2}) {
    final bool isNegative = value < 0;
    final String fixed = value.abs().toStringAsFixed(decimalDigits);
    final int dotIndex = fixed.indexOf('.');
    final String intPart = dotIndex == -1
        ? fixed
        : fixed.substring(0, dotIndex);
    final String fracPart = dotIndex == -1 ? '' : fixed.substring(dotIndex);
    return '${isNegative ? '-' : ''}${_addCommas(intPart)}$fracPart';
  }

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (newValue.text.isEmpty) {
      return const TextEditingValue();
    }

    String workingText = newValue.text;
    int workingCursor = newValue.selection.isValid
        ? newValue.selection.end.clamp(0, workingText.length)
        : workingText.length;

    // Handle direct deletion of a thousand-separator comma so Backspace right
    // after a comma deletes the preceding digit and Forward Delete right before
    // a comma deletes the following digit instead of stalling on the comma.
    if (_isSingleCommaDeletion(oldValue, newValue)) {
      final int oldCursor = oldValue.selection.end;
      if (workingCursor == oldCursor - 1 && workingCursor > 0) {
        // Backspace pressed immediately after a comma: delete preceding char.
        workingText =
            workingText.substring(0, workingCursor - 1) +
            workingText.substring(workingCursor);
        workingCursor -= 1;
      } else if (workingCursor == oldCursor &&
          workingCursor < workingText.length) {
        // Forward delete pressed immediately before a comma: delete next char.
        workingText =
            workingText.substring(0, workingCursor) +
            workingText.substring(workingCursor + 1);
      }
    }

    final String raw = workingText.replaceAll(_separator, '');
    if (raw.isEmpty) {
      return const TextEditingValue();
    }

    if (!_isValidRawNumeric(raw)) {
      return allowInvalidPassthrough ? newValue : oldValue;
    }

    final bool isNegative = raw.startsWith('-');
    final String unsigned = isNegative ? raw.substring(1) : raw;
    final int dotIndex = unsigned.indexOf('.');
    String intPart = dotIndex == -1
        ? unsigned
        : unsigned.substring(0, dotIndex);
    final String fracPart = dotIndex == -1 ? '' : unsigned.substring(dotIndex);

    int nonCommaBeforeCursor = _countNonCommas(workingText, workingCursor);

    if (stripLeadingZeros && intPart.length > 1) {
      final int leadingZeros = _countRedundantLeadingZeros(intPart);
      if (leadingZeros > 0) {
        intPart = intPart.substring(leadingZeros);
        final int signOffset = isNegative ? 1 : 0;
        final int strippedBeforeCursor = (nonCommaBeforeCursor - signOffset)
            .clamp(0, leadingZeros);
        nonCommaBeforeCursor -= strippedBeforeCursor;
      }
    }

    final String formattedInt = _addCommas(intPart);
    final String formatted = '${isNegative ? '-' : ''}$formattedInt$fracPart';

    final int newCursorOffset = _offsetAfterNonCommas(
      formatted,
      nonCommaBeforeCursor,
    );

    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: newCursorOffset),
    );
  }

  bool _isValidRawNumeric(String raw) {
    final String signPrefix = allowNegative ? '-?' : '';
    final String decimalSuffix = maxDecimalDigits > 0
        ? r'\.?\d{0,'
              '$maxDecimalDigits'
              r'}'
        : '';
    return RegExp('^$signPrefix\\d*$decimalSuffix\$').hasMatch(raw);
  }

  static bool _isSingleCommaDeletion(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (!oldValue.selection.isCollapsed || !newValue.selection.isCollapsed) {
      return false;
    }
    if (newValue.text.length != oldValue.text.length - 1) {
      return false;
    }
    if (oldValue.text.replaceAll(_separator, '') !=
        newValue.text.replaceAll(_separator, '')) {
      return false;
    }
    final int removedIndex = newValue.selection.end;
    return removedIndex >= 0 &&
        removedIndex < oldValue.text.length &&
        oldValue.text[removedIndex] == _separator;
  }

  static int _countRedundantLeadingZeros(String intPart) {
    int count = 0;
    while (count < intPart.length - 1 && intPart[count] == '0') {
      count++;
    }
    return count;
  }

  static String _addCommas(String digits) {
    if (digits.length <= _thousandGroupSize) {
      return digits;
    }
    final StringBuffer buffer = StringBuffer();
    final int remainder = digits.length % _thousandGroupSize;
    if (remainder > 0) {
      buffer.write(digits.substring(0, remainder));
    }
    for (int i = remainder; i < digits.length; i += _thousandGroupSize) {
      if (buffer.isNotEmpty) {
        buffer.write(_separator);
      }
      buffer.write(digits.substring(i, i + _thousandGroupSize));
    }
    return buffer.toString();
  }

  static int _countNonCommas(String text, int cursorOffset) {
    final int clamped = cursorOffset.clamp(0, text.length);
    int count = 0;
    for (int i = 0; i < clamped; i++) {
      if (text[i] != _separator) {
        count++;
      }
    }
    return count;
  }

  static int _offsetAfterNonCommas(String formatted, int targetCount) {
    if (targetCount <= 0) {
      return 0;
    }
    int seen = 0;
    for (int i = 0; i < formatted.length; i++) {
      if (formatted[i] != _separator) {
        seen++;
        if (seen == targetCount) {
          return i + 1;
        }
      }
    }
    return formatted.length;
  }
}
