import '../../../../domain/models/currency.dart';
import '../../../../ui/core/formatters/money_formatter.dart';

/// Formats integer minor-unit amounts (cents) for Analytics UI and charts by
/// delegating standard formatting to the shared pure-integer [MoneyFormatter]
/// and providing compact chart labels (`70K`, `2.5M`).
abstract final class AnalyticsMoneyFormatter {
  static Currency _resolveCurrency(String? currencyCode) {
    return Currency.tryFromCode(currencyCode) ?? Currency.lkr;
  }

  /// Formats [amountMinor] without currency prefix using pure integer math
  /// (for example, `53500000` -> `'535,000'`, `125050` -> `'1,250.50'`).
  static String formatAmount(int amountMinor, {String? currencyCode}) {
    final Currency currency = _resolveCurrency(currencyCode);
    final bool hasFraction =
        currency.decimalDigits > 0 &&
        (amountMinor.abs() % currency.minorUnitsFactor) != 0;
    return MoneyFormatter.formatMinorNumber(
      amountMinor,
      currency,
      alwaysShowDecimals: hasFraction,
    );
  }

  /// Formats [amountMinor] prefixed with uppercase [currencyCode]
  /// (for example, `'LKR 535,000'`, `'USD 1,250.50'`).
  static String formatWithCode(int amountMinor, String currencyCode) {
    final String code = currencyCode.trim().toUpperCase();
    final String sign = amountMinor < 0 ? '-' : '';
    final String formatted = formatAmount(
      amountMinor.abs(),
      currencyCode: code,
    );
    return '$sign$code $formatted';
  }

  /// Formats [amountMinor] in compact notation (for example, `70000000` ->
  /// `'700K'`, `250000000` -> `'2.5M'`).
  static String formatCompact(int amountMinor, {String? currencyCode}) {
    final Currency currency = _resolveCurrency(currencyCode);
    final bool isNegative = amountMinor < 0;
    final double major = currency.toMajorDouble(amountMinor.abs());
    final String sign = isNegative ? '-' : '';

    if (major >= 1000000) {
      return '$sign${_trimTrailingZero(major / 1000000)}M';
    }
    if (major >= 1000) {
      return '$sign${_trimTrailingZero(major / 1000)}K';
    }
    return '$sign${formatAmount(amountMinor.abs(), currencyCode: currency.code)}';
  }

  /// Formats [amountMinor] in compact notation prefixed with [currencyCode]
  /// (for example, `'LKR 70K'`, `'USD 2.5M'`).
  static String formatCompactWithCode(int amountMinor, String currencyCode) {
    final String code = currencyCode.trim().toUpperCase();
    return '$code ${formatCompact(amountMinor, currencyCode: code)}';
  }

  static String _trimTrailingZero(double value) {
    final String fixed = value.toStringAsFixed(1);
    return fixed.endsWith('.0') ? fixed.substring(0, fixed.length - 2) : fixed;
  }
}
