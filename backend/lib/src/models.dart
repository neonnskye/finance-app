/// Validated request payload accepted by `POST /v1/sms/interpret`.
class InterpretSmsRequest {
  /// Creates an [InterpretSmsRequest].
  const InterpretSmsRequest({
    required this.idempotencyKey,
    required this.redactedBody,
    required this.sanitizedSender,
    required this.trustedBankFormat,
    required this.notificationTimestampIso,
    this.expectedCurrencyHint,
    this.requestedModel,
  });

  final String idempotencyKey;
  final String redactedBody;
  final String sanitizedSender;
  final String trustedBankFormat;
  final String notificationTimestampIso;
  final String? expectedCurrencyHint;
  final String? requestedModel;

  /// Supported non-unknown bank formats matching Dhare's `SmsBankFormat.name`.
  static const Set<String> knownBankFormats = <String>{
    'bankOfCeylon',
    'commercialBankOfCeylon',
    'hattonNationalBank',
    'peoplesBank',
    'sampathBank',
    'panAsiaBank',
    'seylanBank',
  };

  static final RegExp _idempotencyKeyPattern = RegExp(
    r'^[A-Za-z0-9_.:-]{6,128}$',
  );
  static final RegExp _currencyHintPattern = RegExp(r'^[A-Z]{3}$');
  static final RegExp _modelIdPattern = RegExp(r'^[A-Za-z0-9_.:/-]{1,128}$');

  /// Validates untyped JSON map [json] under [maxInputChars].
  ///
  /// Throws [FormatException] on any missing or unsafe field.
  static InterpretSmsRequest fromValidatedJson(
    Object? json, {
    required int maxInputChars,
  }) {
    if (json is! Map<Object?, Object?>) {
      throw const FormatException('Request payload must be a JSON object.');
    }

    const Set<String> allowedKeys = <String>{
      'idempotency_key',
      'redacted_body',
      'sanitized_sender',
      'trusted_bank_format',
      'notification_timestamp_iso',
      'expected_currency_hint',
      'requested_model',
    };
    for (final Object? key in json.keys) {
      if (key is! String || !allowedKeys.contains(key)) {
        throw const FormatException('Unsupported request property.');
      }
    }

    final String idempotencyKey = _requireNonEmptyString(
      json['idempotency_key'],
      'idempotency_key',
      maxLength: 128,
    );
    if (!_idempotencyKeyPattern.hasMatch(idempotencyKey)) {
      throw const FormatException(
        'idempotency_key must be 6..128 safe characters ([A-Za-z0-9_.:-]).',
      );
    }
    final String redactedBody = _requireNonEmptyString(
      json['redacted_body'],
      'redacted_body',
      maxLength: maxInputChars,
      allowNewlines: true,
    );
    final String sanitizedSender = _requireNonEmptyString(
      json['sanitized_sender'],
      'sanitized_sender',
      maxLength: 64,
    );
    final String trustedBankFormat = _requireNonEmptyString(
      json['trusted_bank_format'],
      'trusted_bank_format',
      maxLength: 64,
    );
    if (!knownBankFormats.contains(trustedBankFormat)) {
      throw const FormatException('trusted_bank_format is not recognized.');
    }

    final String notificationTimestampIso = _requireNonEmptyString(
      json['notification_timestamp_iso'],
      'notification_timestamp_iso',
      maxLength: 64,
    );
    if (DateTime.tryParse(notificationTimestampIso) == null) {
      throw const FormatException(
        'notification_timestamp_iso must be a valid ISO-8601 timestamp.',
      );
    }

    final Object? rawCurrencyHint = json['expected_currency_hint'];
    String? expectedCurrencyHint;
    if (rawCurrencyHint != null) {
      if (rawCurrencyHint is! String ||
          rawCurrencyHint.trim().isEmpty ||
          _hasControlChars(rawCurrencyHint)) {
        throw const FormatException(
          'expected_currency_hint must be a valid 3-letter currency code.',
        );
      }
      final String normalizedHint = rawCurrencyHint.trim().toUpperCase();
      if (!_currencyHintPattern.hasMatch(normalizedHint)) {
        throw const FormatException(
          'expected_currency_hint must be a valid 3-letter currency code.',
        );
      }
      expectedCurrencyHint = normalizedHint;
    }

    final Object? rawModel = json['requested_model'];
    String? requestedModel;
    if (rawModel != null) {
      if (rawModel is! String ||
          rawModel.trim().isEmpty ||
          _hasControlChars(rawModel)) {
        throw const FormatException(
          'requested_model must be a safe model identifier.',
        );
      }
      final String trimmedModel = rawModel.trim();
      if (!_modelIdPattern.hasMatch(trimmedModel)) {
        throw const FormatException(
          'requested_model contains unsupported characters or exceeds length.',
        );
      }
      requestedModel = trimmedModel;
    }

    return InterpretSmsRequest(
      idempotencyKey: idempotencyKey,
      redactedBody: redactedBody,
      sanitizedSender: sanitizedSender,
      trustedBankFormat: trustedBankFormat,
      notificationTimestampIso: notificationTimestampIso,
      expectedCurrencyHint: expectedCurrencyHint,
      requestedModel: requestedModel,
    );
  }

  static String _requireNonEmptyString(
    Object? value,
    String fieldName, {
    required int maxLength,
    bool allowNewlines = false,
  }) {
    if (value is! String) {
      throw FormatException('$fieldName must be a string.');
    }
    if (_hasControlChars(value, allowNewlines: allowNewlines)) {
      throw FormatException('$fieldName contains invalid control characters.');
    }
    final String trimmed = value.trim();
    if (trimmed.isEmpty) {
      throw FormatException('$fieldName must not be empty.');
    }
    if (trimmed.length > maxLength) {
      throw FormatException(
        '$fieldName exceeds maximum allowed length of $maxLength characters.',
      );
    }
    return trimmed;
  }

  static bool _hasControlChars(String value, {bool allowNewlines = false}) {
    for (final int code in value.codeUnits) {
      if (code == 127) {
        return true;
      }
      if (code < 32) {
        if (allowNewlines && (code == 9 || code == 10 || code == 13)) {
          continue;
        }
        return true;
      }
    }
    return false;
  }
}

/// Strictly validated structured extraction payload returned by the backend.
class LlmExtractionPayload {
  /// Creates an [LlmExtractionPayload].
  const LlmExtractionPayload({
    required this.transactionType,
    this.amount,
    this.currency,
    this.accountReference,
    this.description,
    this.availableBalance,
    this.transactionDate,
    this.transactionTime,
    required this.extractionConfidence,
    this.missingFields = const <String>[],
    this.ambiguityNotes,
  });

  final String transactionType;
  final double? amount;
  final String? currency;
  final String? accountReference;
  final String? description;
  final double? availableBalance;
  final String? transactionDate;
  final String? transactionTime;
  final double extractionConfidence;
  final List<String> missingFields;
  final String? ambiguityNotes;

  Map<String, Object?> toJson() => <String, Object?>{
    'transaction_type': transactionType,
    'amount': amount,
    'currency': currency,
    'account_reference': accountReference,
    'description': description,
    'available_balance': availableBalance,
    'transaction_date': transactionDate,
    'transaction_time': transactionTime,
    'extraction_confidence': extractionConfidence,
    'missing_fields': missingFields,
    'ambiguity_notes': ambiguityNotes,
  };
}

/// Token accounting reported by upstream NaraRouter responses when available.
class TokenUsageStats {
  /// Creates a [TokenUsageStats].
  const TokenUsageStats({
    this.promptTokens = 0,
    this.completionTokens = 0,
    this.totalTokens = 0,
  });

  final int promptTokens;
  final int completionTokens;
  final int totalTokens;

  Map<String, Object?> toJson() => <String, Object?>{
    'prompt_tokens': promptTokens,
    'completion_tokens': completionTokens,
    'total_tokens': totalTokens,
  };

  static TokenUsageStats? tryFromJson(Object? raw) {
    if (raw is! Map<Object?, Object?>) {
      return null;
    }
    final int? prompt = _asInt(raw['prompt_tokens']);
    final int? completion = _asInt(raw['completion_tokens']);
    final int? total = _asInt(raw['total_tokens']);
    if (prompt == null && completion == null && total == null) {
      return null;
    }
    final int p = (prompt ?? 0).clamp(0, 1000000);
    final int c = (completion ?? 0).clamp(0, 1000000);
    return TokenUsageStats(
      promptTokens: p,
      completionTokens: c,
      totalTokens: (total ?? (p + c)).clamp(0, 2000000),
    );
  }

  static int? _asInt(Object? raw) =>
      raw is int ? raw : (raw is num ? raw.toInt() : null);
}

/// Response returned by `POST /v1/sms/interpret`.
class InterpretSmsResponse {
  /// Creates an [InterpretSmsResponse].
  const InterpretSmsResponse({
    required this.modelIdentifier,
    required this.extraction,
    required this.durationMs,
    this.usage,
    this.cached = false,
  });

  final String modelIdentifier;
  final LlmExtractionPayload extraction;
  final int durationMs;
  final TokenUsageStats? usage;
  final bool cached;

  Map<String, Object?> toJson() => <String, Object?>{
    'model_id': modelIdentifier,
    'duration_ms': durationMs,
    'cached': cached,
    if (usage != null) 'usage': usage!.toJson(),
    'extraction': extraction.toJson(),
  };
}
