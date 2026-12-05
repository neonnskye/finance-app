import 'package:intl/intl.dart';

/// Formats integer minor-unit amounts (cents) for Analytics UI without float
/// accumulation.
abstract final class AnalyticsMoneyFormatter {
  static final NumberFormat _wholeFormat = NumberFormat('#,##0', 'en_US');
  static final NumberFormat _decimalFormat = NumberFormat('#,##0.00', 'en_US');

  /// Formats [amountMinor] without currency prefix (for example, `53500000` ->
  /// `'535,000'`, `125050` -> `'1,250.50'`).
  static String formatAmount(int amountMinor) {
    final bool isNegative = amountMinor < 0;
    final int absMinor = amountMinor.abs();
    final int whole = absMinor ~/ 100;
    final int cents = absMinor % 100;
    final String sign = isNegative ? '-' : '';
    if (cents == 0) {
      return '$sign${_wholeFormat.format(whole)}';
    }
    return '$sign${_decimalFormat.format(absMinor / 100.0)}';
  }

  /// Formats [amountMinor] prefixed with uppercase [currencyCode]
  /// (for example, `'LKR 535,000'`).
  static String formatWithCode(int amountMinor, String currencyCode) {
    final String code = currencyCode.trim().toUpperCase();
    final String sign = amountMinor < 0 ? '-' : '';
    final String formatted = formatAmount(amountMinor.abs());
    return '$sign$code $formatted';
  }

  /// Formats [amountMinor] in compact notation (for example, `70000000` ->
  /// `'700K'`, `250000000` -> `'2.5M'`).
  static String formatCompact(int amountMinor) {
    final bool isNegative = amountMinor < 0;
    final double major = amountMinor.abs() / 100.0;
    final String sign = isNegative ? '-' : '';

    if (major >= 1000000) {
      return '$sign${_trimTrailingZero(major / 1000000)}M';
    }
    if (major >= 1000) {
      return '$sign${_trimTrailingZero(major / 1000)}K';
    }
    return '$sign${formatAmount(amountMinor.abs())}';
  }

  /// Formats [amountMinor] in compact notation prefixed with [currencyCode]
  /// (for example, `'LKR 70K'`).
  static String formatCompactWithCode(int amountMinor, String currencyCode) {
    final String code = currencyCode.trim().toUpperCase();
    return '$code ${formatCompact(amountMinor)}';
  }

  static String _trimTrailingZero(double value) {
    final String fixed = value.toStringAsFixed(1);
    return fixed.endsWith('.0') ? fixed.substring(0, fixed.length - 2) : fixed;
  }
}
