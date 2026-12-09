import 'package:flutter/services.dart';

/// Formats numeric input with comma thousand separators while preserving
/// optional leading minus sign, decimal point, and cursor position.
class ThousandsSeparatorInputFormatter extends TextInputFormatter {
  const ThousandsSeparatorInputFormatter({this.maxDecimalDigits = 2});

  final int maxDecimalDigits;

  /// Parses a formatted numeric string (with or without commas) into a [double].
  static double? parse(String value) {
    final String normalized = value.trim().replaceAll(',', '');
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
    final String raw = newValue.text.replaceAll(',', '');
    if (raw.isEmpty) {
      return const TextEditingValue();
    }
    final RegExp validPattern = RegExp(
      r'^-?\d*\.?\d{0,'
      '$maxDecimalDigits'
      r'}$',
    );
    if (!validPattern.hasMatch(raw)) {
      return oldValue;
    }

    final bool isNegative = raw.startsWith('-');
    final String unsigned = isNegative ? raw.substring(1) : raw;
    final int dotIndex = unsigned.indexOf('.');
    final String intPart = dotIndex == -1
        ? unsigned
        : unsigned.substring(0, dotIndex);
    final String fracPart = dotIndex == -1 ? '' : unsigned.substring(dotIndex);

    final String formattedInt = _addCommas(intPart);
    final String formatted = '${isNegative ? '-' : ''}$formattedInt$fracPart';

    final int nonCommaBeforeCursor = _countNonCommas(
      newValue.text,
      newValue.selection.end,
    );
    final int newCursorOffset = _offsetAfterNonCommas(
      formatted,
      nonCommaBeforeCursor,
    );

    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: newCursorOffset),
    );
  }

  static String _addCommas(String digits) {
    if (digits.length <= 3) {
      return digits;
    }
    final StringBuffer buffer = StringBuffer();
    final int remainder = digits.length % 3;
    if (remainder > 0) {
      buffer.write(digits.substring(0, remainder));
    }
    for (int i = remainder; i < digits.length; i += 3) {
      if (buffer.isNotEmpty) {
        buffer.write(',');
      }
      buffer.write(digits.substring(i, i + 3));
    }
    return buffer.toString();
  }

  static int _countNonCommas(String text, int cursorOffset) {
    final int clamped = cursorOffset.clamp(0, text.length);
    int count = 0;
    for (int i = 0; i < clamped; i++) {
      if (text[i] != ',') {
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
      if (formatted[i] != ',') {
        seen++;
        if (seen == targetCount) {
          return i + 1;
        }
      }
    }
    return formatted.length;
  }
}
