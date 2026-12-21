import 'dart:convert';

import 'models.dart';

/// Strict backend validator verifying structured JSON output returned by an LLM
/// via NaraRouter before Dhare ever sees it.
class BackendLlmContractValidator {
  /// Creates a [BackendLlmContractValidator].
  const BackendLlmContractValidator({this.maxResponseBytes = 32768});

  /// Maximum permitted raw completion content size in bytes.
  final int maxResponseBytes;

  static const Set<String> allowedKeys = <String>{
    'transaction_type',
    'amount',
    'currency',
    'account_reference',
    'description',
    'available_balance',
    'transaction_date',
    'transaction_time',
    'extraction_confidence',
    'missing_fields',
    'ambiguity_notes',
  };

  static const Set<String> allowedDirections = <String>{
    'debit',
    'credit',
    'unknown',
  };

  static const Set<String> allowedCurrencies = <String>{
    'LKR',
    'USD',
    'EUR',
    'GBP',
  };

  static final RegExp _isoDatePattern = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');
  static final RegExp _timePattern = RegExp(r'^(\d{2}):(\d{2})(?::(\d{2}))?$');
  static final RegExp _codeOrSqlPattern = RegExp(
    r'(?:</?script|javascript:|data:text/html|onerror\s*=|onload\s*=|\beval\s*\(|<\?php|<iframe|;\s*DROP\s+TABLE|\bSELECT\s+\*\s+FROM\b|\bfunction\s*\(|=>\s*\{|\bRegExp\s*\()',
    caseSensitive: false,
  );

  /// Parses and validates raw completion content [rawContent].
  ///
  /// Throws [FormatException] on any contract, type, calendar, amount, or
  /// security violation.
  LlmExtractionPayload validateRawContent(String rawContent) {
    final List<int> utf8Bytes = utf8.encode(rawContent);
    if (utf8Bytes.length > maxResponseBytes) {
      throw FormatException(
        'Model completion exceeds maximum allowed size ($maxResponseBytes bytes).',
      );
    }

    final String cleaned = _stripMarkdownJsonFence(rawContent.trim());
    if (cleaned.isEmpty) {
      throw const FormatException('Model returned empty content.');
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(cleaned);
    } catch (_) {
      throw const FormatException('Model output is not valid JSON.');
    }

    if (decoded is! Map<Object?, Object?>) {
      throw const FormatException('Model output JSON must be an object.');
    }

    for (final Object? rawKey in decoded.keys) {
      if (rawKey is! String || !allowedKeys.contains(rawKey)) {
        final String safeKey = rawKey is String && rawKey.length <= 32
            ? rawKey.replaceAll(RegExp(r'[\x00-\x1F\x7F]'), '')
            : '<invalid>';
        throw FormatException(
          'Model output contains prohibited or unexpected property "$safeKey".',
        );
      }
    }

    for (final String requiredKey in allowedKeys) {
      if (!decoded.containsKey(requiredKey)) {
        throw FormatException('Missing required property "$requiredKey".');
      }
    }

    final String? direction = _requireEnumString(
      decoded['transaction_type'],
      'transaction_type',
      allowedDirections,
    );

    final double? amount = _optionalMonetaryNum(decoded['amount'], 'amount');
    final String? rawCurrency = _optionalString(
      decoded['currency'],
      'currency',
      maxLength: 8,
    );
    String? currency;
    if (rawCurrency != null) {
      final String upper = rawCurrency.toUpperCase();
      if (!allowedCurrencies.contains(upper)) {
        throw FormatException('Unsupported currency "$rawCurrency".');
      }
      currency = upper;
    }

    if (direction == 'debit' || direction == 'credit') {
      if (amount == null || amount <= 0) {
        throw const FormatException(
          'Debit/credit interpretations require a positive numeric amount.',
        );
      }
      if (currency == null) {
        throw const FormatException(
          'Debit/credit interpretations require a supported currency.',
        );
      }
    } else if (amount != null && amount <= 0) {
      throw const FormatException(
        'Non-positive transaction amounts must be null rather than <= 0.',
      );
    }

    final double? availableBalance = _optionalMonetaryNum(
      decoded['available_balance'],
      'available_balance',
      allowZero: true,
    );

    final String? accountRef = _optionalSafeText(
      decoded['account_reference'],
      'account_reference',
      maxLength: 40,
    );
    final String? description = _optionalSafeText(
      decoded['description'],
      'description',
      maxLength: 160,
    );
    final String? transactionDate = _validateDate(decoded['transaction_date']);
    final String? transactionTime = _validateTime(decoded['transaction_time']);
    final double confidence = _requireConfidence(
      decoded['extraction_confidence'],
    );
    final List<String> missingFields = _requireStringList(
      decoded['missing_fields'],
      'missing_fields',
    );
    final String? ambiguityNotes = _optionalSafeText(
      decoded['ambiguity_notes'],
      'ambiguity_notes',
      maxLength: 240,
    );

    return LlmExtractionPayload(
      transactionType: direction!,
      amount: amount,
      currency: currency,
      accountReference: accountRef,
      description: description,
      availableBalance: availableBalance,
      transactionDate: transactionDate,
      transactionTime: transactionTime,
      extractionConfidence: confidence,
      missingFields: missingFields,
      ambiguityNotes: ambiguityNotes,
    );
  }

  static String _stripMarkdownJsonFence(String text) {
    if (!text.startsWith('```')) {
      return text;
    }
    final int firstNewline = text.indexOf('\n');
    final int lastFence = text.lastIndexOf('```');
    if (firstNewline > 0 && lastFence > firstNewline) {
      return text.substring(firstNewline + 1, lastFence).trim();
    }
    return text;
  }

  static String? _requireEnumString(
    Object? raw,
    String field,
    Set<String> allowed,
  ) {
    if (raw is! String) {
      throw FormatException('$field must be a string.');
    }
    final String normalized = raw.trim().toLowerCase();
    if (!allowed.contains(normalized)) {
      throw FormatException('$field value is unsupported.');
    }
    return normalized;
  }

  static double? _optionalMonetaryNum(
    Object? raw,
    String field, {
    bool allowZero = false,
  }) {
    if (raw == null) {
      return null;
    }
    if (raw is! num || raw.isNaN || raw.isInfinite) {
      throw FormatException('$field must be a finite number or null.');
    }
    final double value = raw.toDouble();
    if (allowZero ? value < 0 : value <= 0) {
      throw FormatException('$field has an invalid numeric value ($value).');
    }
    // Check max 2 decimal digits cleanly without allowing sub-cent fractions.
    final String fixedCheck = value.toStringAsFixed(2);
    final double rounded = double.parse(fixedCheck);
    if ((value - rounded).abs() > 1e-6) {
      throw FormatException('$field exceeds 2-decimal precision ($value).');
    }
    return rounded;
  }

  static String? _optionalString(
    Object? raw,
    String field, {
    required int maxLength,
  }) {
    if (raw == null) {
      return null;
    }
    if (raw is! String) {
      throw FormatException('$field must be a string or null.');
    }
    final String trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return null;
    }
    if (trimmed.length > maxLength) {
      throw FormatException('$field exceeds maximum length ($maxLength).');
    }
    return trimmed;
  }

  static String? _optionalSafeText(
    Object? raw,
    String field, {
    required int maxLength,
  }) {
    final String? text = _optionalString(raw, field, maxLength: maxLength);
    if (text != null) {
      if (_hasDisallowedControlChars(text)) {
        throw FormatException('$field contains invalid control characters.');
      }
      if (_codeOrSqlPattern.hasMatch(text)) {
        throw FormatException(
          '$field contains prohibited executable/query syntax.',
        );
      }
    }
    return text;
  }

  static bool _hasDisallowedControlChars(String value) {
    for (final int code in value.codeUnits) {
      if (code == 127 || (code < 32 && code != 9 && code != 10 && code != 13)) {
        return true;
      }
    }
    return false;
  }

  static String? _validateDate(Object? raw) {
    final String? text = _optionalString(
      raw,
      'transaction_date',
      maxLength: 16,
    );
    if (text == null) {
      return null;
    }
    final Match? m = _isoDatePattern.firstMatch(text);
    if (m == null) {
      throw FormatException(
        'transaction_date must use ISO format YYYY-MM-DD (got "$text").',
      );
    }
    final int year = int.parse(m.group(1)!);
    final int month = int.parse(m.group(2)!);
    final int day = int.parse(m.group(3)!);
    if (year < 2000 || year > 2100 || month < 1 || month > 12 || day < 1) {
      throw FormatException('transaction_date "$text" is out of bounds.');
    }
    final DateTime parsed = DateTime(year, month, day);
    if (parsed.year != year || parsed.month != month || parsed.day != day) {
      throw FormatException(
        'transaction_date "$text" is an impossible calendar date.',
      );
    }
    return text;
  }

  static String? _validateTime(Object? raw) {
    final String? text = _optionalString(
      raw,
      'transaction_time',
      maxLength: 16,
    );
    if (text == null) {
      return null;
    }
    final Match? m = _timePattern.firstMatch(text);
    if (m == null) {
      throw FormatException(
        'transaction_time must use 24h HH:mm or HH:mm:ss (got "$text").',
      );
    }
    final int hour = int.parse(m.group(1)!);
    final int minute = int.parse(m.group(2)!);
    final int second = m.group(3) == null ? 0 : int.parse(m.group(3)!);
    if (hour < 0 ||
        hour > 23 ||
        minute < 0 ||
        minute > 59 ||
        second < 0 ||
        second > 59) {
      throw FormatException('transaction_time "$text" is out of bounds.');
    }
    return text;
  }

  static double _requireConfidence(Object? raw) {
    if (raw is! num || raw.isNaN || raw.isInfinite) {
      throw const FormatException(
        'extraction_confidence must be a finite number between 0.0 and 1.0.',
      );
    }
    final double val = raw.toDouble();
    if (val < 0.0 || val > 1.0) {
      throw FormatException(
        'extraction_confidence must be between 0.0 and 1.0 (got $val).',
      );
    }
    return val;
  }

  static List<String> _requireStringList(Object? raw, String field) {
    if (raw is! List<Object?>) {
      throw FormatException('$field must be a JSON array of strings.');
    }
    if (raw.length > 16) {
      throw FormatException('$field exceeds maximum allowed entries.');
    }
    final List<String> out = <String>[];
    for (final Object? item in raw) {
      if (item is! String) {
        throw FormatException('$field items must all be strings.');
      }
      final String trimmed = item.trim();
      if (trimmed.length > 40) {
        throw FormatException('$field item exceeds maximum length (40).');
      }
      if (_hasDisallowedControlChars(trimmed) ||
          _codeOrSqlPattern.hasMatch(trimmed)) {
        throw FormatException(
          '$field contains prohibited executable/control content.',
        );
      }
      if (trimmed.isNotEmpty) {
        out.add(trimmed);
      }
    }
    return List<String>.unmodifiable(out);
  }
}
