/// Supported display and ledger currencies in Dhare.
enum Currency {
  lkr(code: 'LKR', symbol: 'Rs', decimalDigits: 2),
  usd(code: 'USD', symbol: r'$', decimalDigits: 2),
  eur(code: 'EUR', symbol: '€', decimalDigits: 2),
  gbp(code: 'GBP', symbol: '£', decimalDigits: 2);

  const Currency({
    required this.code,
    required this.symbol,
    required this.decimalDigits,
  });

  /// Canonical uppercase ISO currency code.
  final String code;

  /// Short currency symbol for display.
  final String symbol;

  /// Number of fractional decimal places for minor units.
  final int decimalDigits;

  /// Multiplier converting major units to integer minor units (for example,
  /// `100` for 2-decimal currencies).
  int get minorUnitsFactor => switch (decimalDigits) {
    0 => 1,
    1 => 10,
    2 => 100,
    3 => 1000,
    _ => _pow10(decimalDigits),
  };

  static int _pow10(int exponent) {
    int result = 1;
    for (int i = 0; i < exponent; i++) {
      result *= 10;
    }
    return result;
  }

  /// Resolves a [Currency] from a case-insensitive code or enum name, or
  /// returns `null` if unsupported.
  static Currency? tryFromCode(String? raw) {
    if (raw == null) {
      return null;
    }
    final String normalized = raw.trim().toUpperCase();
    for (final Currency value in Currency.values) {
      if (value.code == normalized) {
        return value;
      }
    }
    return null;
  }

  /// Parses a decimal string [raw] directly into integer minor units without
  /// intermediate floating-point multiplication.
  ///
  /// Returns `null` if [raw] is empty, non-numeric, or has more than
  /// [decimalDigits] fractional digits.
  int? tryParseMinorUnits(String raw) {
    String cleaned = raw.trim().replaceAll(',', '');
    if (cleaned.isEmpty) {
      return null;
    }

    int sign = 1;
    if (cleaned.startsWith('-')) {
      sign = -1;
      cleaned = cleaned.substring(1).trim();
    } else if (cleaned.startsWith('+')) {
      cleaned = cleaned.substring(1).trim();
    }

    if (cleaned.isEmpty) {
      return null;
    }

    final List<String> parts = cleaned.split('.');
    if (parts.length > 2) {
      return null;
    }

    final String majorPart = parts[0].isEmpty ? '0' : parts[0];
    final String fractionPart = parts.length == 2 ? parts[1] : '';
    final RegExp digitsOnly = RegExp(r'^\d+$');

    if (!digitsOnly.hasMatch(majorPart)) {
      return null;
    }
    if (fractionPart.isNotEmpty && !digitsOnly.hasMatch(fractionPart)) {
      return null;
    }
    if (fractionPart.length > decimalDigits) {
      return null;
    }

    final int major = int.parse(majorPart);
    final int fraction = decimalDigits == 0
        ? 0
        : int.parse(fractionPart.padRight(decimalDigits, '0'));

    return sign * ((major * minorUnitsFactor) + fraction);
  }

  /// Parses [raw] into integer minor units, throwing a [FormatException] if
  /// invalid.
  int parseMinorUnits(String raw) {
    final int? parsed = tryParseMinorUnits(raw);
    if (parsed == null) {
      throw FormatException('Invalid $code amount: "$raw"');
    }
    return parsed;
  }

  /// Converts a legacy floating-point [amount] into rounded integer minor
  /// units using [minorUnitsFactor].
  int minorUnitsFromLegacyDouble(double amount) {
    if (amount.isNaN || amount.isInfinite) {
      throw ArgumentError.value(amount, 'amount', 'Amount must be finite');
    }
    return (amount * minorUnitsFactor).round();
  }

  /// Converts integer [amountMinor] into major units for display/ratios.
  double toMajorDouble(int amountMinor) => amountMinor / minorUnitsFactor;
}
