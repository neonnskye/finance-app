import 'package:intl/intl.dart';

import '../../../domain/models/currency.dart';

/// Formats major and integer minor-unit monetary values consistently.
class MoneyFormatter {
  const MoneyFormatter._();

  static final NumberFormat _majorFormatter = NumberFormat('#,##0', 'en_US');
  static final NumberFormat _decimalFormatter = NumberFormat(
    '#,##0.##',
    'en_US',
  );

  /// Formats a floating-point [amount] with [currency] symbol.
  static String format(double amount, Currency currency) {
    return '${currency.symbol}${_decimalFormatter.format(amount.abs())}';
  }

  /// Formats a floating-point [amount] with comma separators (no currency).
  static String formatNumber(double amount) {
    final String sign = amount < 0 ? '-' : '';
    return '$sign${_decimalFormatter.format(amount.abs())}';
  }

  /// Formats integer [amountMinor] with comma separators (no currency).
  static String formatMinorNumber(
    int amountMinor,
    Currency currency, {
    bool alwaysShowDecimals = false,
  }) {
    final String sign = amountMinor < 0 ? '-' : '';
    final String numberText = _formatMinorNumber(
      amountMinor.abs(),
      currency,
      alwaysShowDecimals: alwaysShowDecimals,
    );
    return '$sign$numberText';
  }

  /// Formats a floating-point [amount] with [currency] ISO code.
  static String formatWithCode(double amount, Currency currency) {
    final String sign = amount < 0 ? '-' : '';
    return '$sign${currency.code} ${_decimalFormatter.format(amount.abs())}';
  }

  /// Formats integer [amountMinor] with [currency] symbol without converting to
  /// floating-point.
  static String formatMinor(
    int amountMinor,
    Currency currency, {
    bool alwaysShowDecimals = false,
  }) {
    final String sign = amountMinor < 0 ? '-' : '';
    final String numberText = _formatMinorNumber(
      amountMinor.abs(),
      currency,
      alwaysShowDecimals: alwaysShowDecimals,
    );
    return '$sign${currency.symbol}$numberText';
  }

  /// Formats integer [amountMinor] with [currency] ISO code without converting
  /// to floating-point.
  static String formatWithCodeMinor(
    int amountMinor,
    Currency currency, {
    bool alwaysShowDecimals = false,
  }) {
    final String sign = amountMinor < 0 ? '-' : '';
    final String numberText = _formatMinorNumber(
      amountMinor.abs(),
      currency,
      alwaysShowDecimals: alwaysShowDecimals,
    );
    return '$sign${currency.code} $numberText';
  }

  /// Parses a user-entered decimal string (with optional commas) into integer
  /// minor units (cents) using [currency] (defaults to [Currency.lkr]).
  static int? parseMinorUnits(String raw, {Currency currency = Currency.lkr}) {
    final String cleaned = raw.trim().replaceAll(',', '');
    if (cleaned.isEmpty) {
      return null;
    }
    return currency.tryParseMinorUnits(cleaned);
  }

  static String _formatMinorNumber(
    int absMinor,
    Currency currency, {
    required bool alwaysShowDecimals,
  }) {
    final int factor = currency.minorUnitsFactor;
    final int major = absMinor ~/ factor;
    final int fraction = absMinor % factor;
    final String majorText = _majorFormatter.format(major);

    if (currency.decimalDigits == 0) {
      return majorText;
    }

    if (fraction == 0 && !alwaysShowDecimals) {
      return majorText;
    }

    final String padded = fraction.toString().padLeft(
      currency.decimalDigits,
      '0',
    );
    final String fractionText = alwaysShowDecimals
        ? padded
        : padded.replaceAll(RegExp(r'0+$'), '');
    return fractionText.isEmpty ? majorText : '$majorText.$fractionText';
  }
}
