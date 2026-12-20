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

  /// Resolves a [Currency] from a case-insensitive ISO code, or returns
  /// `null` if unsupported.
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

  /// Resolves a [Currency] from an ISO code or common SMS currency token
  /// (such as `'Rs'`, `'Rs.'`, `'LKR'`, `r'$'`, `'USD'`, `'€'`, or `'£'`).
  static Currency? tryFromToken(String? raw) {
    if (raw == null) {
      return null;
    }
    final String normalized = raw.trim().toUpperCase();
    if (normalized.isEmpty) {
      return null;
    }
    return switch (normalized) {
      'LKR' || 'RS' || 'RS.' => Currency.lkr,
      'USD' || r'$' || r'US$' => Currency.usd,
      'EUR' || '€' => Currency.eur,
      'GBP' || '£' => Currency.gbp,
      _ => tryFromCode(normalized),
    };
  }

  /// Parses a decimal string [raw] directly into integer minor units without
  /// intermediate floating-point multiplication.
  ///
  /// When [roundHalfUp] is `false` (default), returns `null` if [raw] has more
  /// than [decimalDigits] fractional digits, contains malformed grouping commas,
  /// or cannot be parsed safely. When [roundHalfUp] is `true`, additional
  /// fractional digits are rounded half-up away from zero using integer
  /// arithmetic.
  int? tryParseMinorUnits(String raw, {bool roundHalfUp = false}) {
    String cleaned = raw.trim();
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

    if (cleaned.isEmpty || cleaned == '.') {
      return null;
    }

    final List<String> parts = cleaned.split('.');
    if (parts.length > 2) {
      return null;
    }

    final String rawMajor = parts[0];
    final String fractionPart = parts.length == 2 ? parts[1] : '';
    final RegExp digitsOnly = RegExp(r'^\d+$');

    if (fractionPart.isNotEmpty && !digitsOnly.hasMatch(fractionPart)) {
      return null;
    }

    if (rawMajor.isEmpty && fractionPart.isEmpty) {
      return null;
    }

    final String? normalizedMajor = rawMajor.isEmpty
        ? '0'
        : _normalizeGroupedInteger(rawMajor);
    if (normalizedMajor == null) {
      return null;
    }

    final int? major = int.tryParse(normalizedMajor);
    if (major == null) {
      return null;
    }

    if (!roundHalfUp && fractionPart.length > decimalDigits) {
      return null;
    }

    // On Web (JS), int is backed by IEEE 754 double (max safe int 2^53 - 1).
    // On native VMs, int is a signed 64-bit integer (2^63 - 1).
    final int maxSignedInt64 = identical(0, 0.0)
        ? 0x1fffffffffffff
        : ((1 << 62) - 1) * 2 + 1;
    final int factor = minorUnitsFactor;
    if (major > (maxSignedInt64 ~/ factor)) {
      return null;
    }

    int fraction = 0;
    int carry = 0;
    if (decimalDigits == 0) {
      if (fractionPart.isNotEmpty && int.parse(fractionPart[0]) >= 5) {
        carry = 1;
      }
    } else if (fractionPart.length <= decimalDigits) {
      fraction = int.parse(fractionPart.padRight(decimalDigits, '0'));
    } else {
      final String kept = fractionPart.substring(0, decimalDigits);
      fraction = int.parse(kept);
      if (int.parse(fractionPart[decimalDigits]) >= 5) {
        fraction += 1;
        if (fraction >= factor) {
          fraction -= factor;
          carry = 1;
        }
      }
    }

    if (carry > maxSignedInt64 - major) {
      return null;
    }
    final int roundedMajor = major + carry;
    if (roundedMajor > (maxSignedInt64 ~/ factor)) {
      return null;
    }
    final int absMajorScaled = roundedMajor * factor;
    if (fraction > maxSignedInt64 - absMajorScaled) {
      return null;
    }
    return sign * (absMajorScaled + fraction);
  }

  /// Parses [raw] into positive (> 0) integer minor units, returning `null` if
  /// zero, negative, or invalid.
  int? tryParsePositiveMinorUnits(String raw, {bool roundHalfUp = false}) {
    final int? parsed = tryParseMinorUnits(raw, roundHalfUp: roundHalfUp);
    if (parsed == null || parsed <= 0) {
      return null;
    }
    return parsed;
  }

  /// Parses [raw] into integer minor units, throwing a [FormatException] if
  /// invalid.
  int parseMinorUnits(String raw, {bool roundHalfUp = false}) {
    final int? parsed = tryParseMinorUnits(raw, roundHalfUp: roundHalfUp);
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

  static final RegExp _ungroupedIntegerPattern = RegExp(r'^\d+$');
  static final RegExp _internationalGroupedIntegerPattern = RegExp(
    r'^\d{1,3}(?:,\d{3})+$',
  );
  static final RegExp _sriLankanGroupedIntegerPattern = RegExp(
    r'^\d{1,2}(?:,\d{2})+,\d{3}$',
  );

  static String? _normalizeGroupedInteger(String rawMajor) {
    if (!rawMajor.contains(',')) {
      return _ungroupedIntegerPattern.hasMatch(rawMajor) ? rawMajor : null;
    }
    if (_internationalGroupedIntegerPattern.hasMatch(rawMajor) ||
        _sriLankanGroupedIntegerPattern.hasMatch(rawMajor)) {
      return rawMajor.replaceAll(',', '');
    }
    return null;
  }
}

/// Thrown when a transaction's currency does not match its target account's currency.
class CurrencyMismatchException implements Exception {
  const CurrencyMismatchException({
    required this.accountCurrency,
    required this.transactionCurrency,
  });

  final Currency accountCurrency;
  final Currency transactionCurrency;

  String get message =>
      'Currency mismatch: transaction uses ${transactionCurrency.code}, '
      'but the selected account uses ${accountCurrency.code}.';

  @override
  String toString() => 'CurrencyMismatchException: $message';
}
