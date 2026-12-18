import 'package:intl/intl.dart';

import '../../../domain/models/currency.dart';

class MoneyFormatter {
  const MoneyFormatter._();

  static final NumberFormat _wholeFormatter = NumberFormat('#,##0', 'en_US');
  static final NumberFormat _decimalFormatter = NumberFormat(
    '#,##0.00',
    'en_US',
  );

  /// Converts a major-unit [double] (e.g. `25.20`) into minor-unit cents (`2520`).
  static int toMinorUnits(double amount) => (amount * 100).round();

  /// Parses a user-entered numeric string (with optional commas) into minor-unit
  /// cents, returning `null` if invalid.
  static int? parseMinorUnits(String rawInput) {
    final String cleaned = rawInput.replaceAll(',', '').trim();
    final double? parsed = double.tryParse(cleaned);
    if (parsed == null || parsed.isNaN || parsed.isInfinite) {
      return null;
    }
    return toMinorUnits(parsed);
  }

  static String _formatAbsCents(int absCents) {
    final double major = absCents / 100.0;
    return absCents % 100 == 0
        ? _wholeFormatter.format(major)
        : _decimalFormatter.format(major);
  }

  static String formatCents(int amountCents, Currency currency) {
    return '${currency.symbol}${_formatAbsCents(amountCents.abs())}';
  }

  static String formatCentsWithCode(int amountCents, Currency currency) {
    final String sign = amountCents < 0 ? '-' : '';
    return '$sign${currency.code} ${_formatAbsCents(amountCents.abs())}';
  }

  static String format(double amount, Currency currency) {
    return formatCents(toMinorUnits(amount), currency);
  }

  static String formatWithCode(double amount, Currency currency) {
    return formatCentsWithCode(toMinorUnits(amount), currency);
  }
}
