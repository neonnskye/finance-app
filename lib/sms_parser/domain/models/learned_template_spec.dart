import 'dart:convert';

/// Summary of the validation suite run against a [LearnedSmsTemplate].
class TemplateValidationSummary {
  /// Creates a [TemplateValidationSummary].
  const TemplateValidationSummary({
    required this.isValid,
    required this.passedCount,
    required this.failedCount,
    required this.positivePassedCount,
    required this.totalExamples,
    required this.validatedAt,
    this.warnings = const [],
    this.errors = const [],
  });

  /// Whether validation satisfied all positive + adversarial safety checks.
  final bool isValid;

  /// Number of validation checks (positive + adversarial) that passed.
  final int passedCount;

  /// Number of validation checks that failed.
  final int failedCount;

  /// Number of positive transaction examples verified cleanly.
  final int positivePassedCount;

  /// Total validation cases evaluated.
  final int totalExamples;

  /// Timestamp of the latest validation run.
  final DateTime validatedAt;

  /// Non-blocking validation warnings (for example incomplete dataset).
  final List<String> warnings;

  /// Blocking validation failure messages.
  final List<String> errors;

  /// Converts this summary to a JSON-serializable map.
  Map<String, Object?> toJson() => <String, Object?>{
    'isValid': isValid,
    'passedCount': passedCount,
    'failedCount': failedCount,
    'positivePassedCount': positivePassedCount,
    'totalExamples': totalExamples,
    'validatedAtMs': validatedAt.millisecondsSinceEpoch,
    'warnings': warnings,
    'errors': errors,
  };

  /// Parses a [TemplateValidationSummary] from an untyped JSON map.
  static TemplateValidationSummary? tryFromJson(Object? raw) {
    if (raw is! Map<Object?, Object?>) {
      return null;
    }
    final Object? isValid = raw['isValid'];
    final Object? passedCount = raw['passedCount'];
    final Object? failedCount = raw['failedCount'];
    final Object? positivePassedCount = raw['positivePassedCount'];
    final Object? totalExamples = raw['totalExamples'];
    final Object? validatedAtMs = raw['validatedAtMs'];
    if (isValid is! bool ||
        passedCount is! int ||
        failedCount is! int ||
        positivePassedCount is! int ||
        totalExamples is! int ||
        validatedAtMs is! int) {
      return null;
    }

    final List<String> warnings = _readStringList(raw['warnings']);
    final List<String> errors = _readStringList(raw['errors']);

    return TemplateValidationSummary(
      isValid: isValid,
      passedCount: passedCount,
      failedCount: failedCount,
      positivePassedCount: positivePassedCount,
      totalExamples: totalExamples,
      validatedAt: DateTime.fromMillisecondsSinceEpoch(validatedAtMs),
      warnings: warnings,
      errors: errors,
    );
  }

  static List<String> _readStringList(Object? raw) {
    if (raw is! List<Object?>) {
      return const [];
    }
    return List<String>.unmodifiable(raw.whereType<String>());
  }
}

/// Structured, JSON-serializable extraction specification stored inside
/// `LearnedSmsTemplates.extractionSpecJson`.
class LearnedTemplateSpec {
  /// Creates a [LearnedTemplateSpec].
  const LearnedTemplateSpec({
    this.schemaVersion = 1,
    required this.bodyPattern,
    required this.structuralPreview,
    required this.direction,
    this.directionGroup,
    this.defaultCurrency,
    this.currencyGroup,
    required this.amountGroup,
    this.accountGroup,
    this.balanceCurrencyGroup,
    this.balanceGroup,
    this.dateGroup,
    this.dateFormat,
    this.timeGroup,
    this.timeFormat,
    this.descriptionGroup,
    this.staticDescription,
    this.senderTrustStatusAtCreation = 'legacy_unverified',
    this.extractedFieldSummary = const {},
    this.validationSummary,
    this.verifiedPositiveExampleFingerprints = const [],
    this.verifiedSourceSmsFingerprints = const [],
    this.suspensionReason,
    this.rollbackSourceTemplateId,
  });

  /// Schema version of the serialized JSON specification.
  final int schemaVersion;

  /// Anchored regex pattern evaluated against `SmsPreprocessor.normalizeBody`.
  final String bodyPattern;

  /// Redacted structural SMS skeleton with variable placeholders.
  final String structuralPreview;

  /// Fixed direction (`'debit'`, `'credit'`) or `'dynamic'` via
  /// [directionGroup].
  final String direction;

  /// Optional 1-based regex capture group extracting debit/credit wording.
  final int? directionGroup;

  /// Optional fallback ISO currency code when currency is implicit.
  final String? defaultCurrency;

  /// Optional 1-based capture group extracting currency token.
  final int? currencyGroup;

  /// Required 1-based capture group extracting the monetary amount substring.
  final int amountGroup;

  /// Optional 1-based capture group extracting masked/labeled account ref.
  final int? accountGroup;

  /// Optional 1-based capture group for available balance currency.
  final int? balanceCurrencyGroup;

  /// Optional 1-based capture group extracting available balance amount.
  final int? balanceGroup;

  /// Optional 1-based capture group extracting date string.
  final int? dateGroup;

  /// Expected date layout when [dateGroup] is present (for example
  /// `'dd/MM/yyyy'`, `'dd.MM.yy'`, `'yyyy-MM-dd'`, `'dd-MM-yyyy'`, `'dd-MM'`).
  final String? dateFormat;

  /// Optional 1-based capture group extracting time string.
  final int? timeGroup;

  /// Expected time layout when [timeGroup] is present (for example
  /// `'HH:mm:ss'`, `'HH:mm'`, `'hh:mm:ss a'`, `'hh:mm a'`).
  final String? timeFormat;

  /// Optional 1-based capture group extracting merchant/payee description.
  final int? descriptionGroup;

  /// Optional static description used when fixed template wording identifies
  /// the transaction type (for example `'Online Transfer'`).
  final String? staticDescription;

  /// Verification status of the bank sender when this candidate was created.
  final String senderTrustStatusAtCreation;

  /// Redacted field capability map displayed in the review UI (never contains
  /// raw PII or account numbers).
  final Map<String, String> extractedFieldSummary;

  /// Latest [SmsTemplateValidator] summary persisted with this template.
  final TemplateValidationSummary? validationSummary;

  /// Deduplicated non-reversible SHA-256 fingerprints of independently
  /// confirmed positive SMS examples that passed validation for this candidate.
  ///
  /// Never stores raw SMS text, account numbers, amounts, or other PII.
  final List<String> verifiedPositiveExampleFingerprints;

  /// Deduplicated non-reversible SHA-256 fingerprints derived from source
  /// pending SMS fingerprints so the same SMS record cannot be counted twice.
  final List<String> verifiedSourceSmsFingerprints;

  /// Recorded reason if this template was manually or automatically suspended.
  final String? suspensionReason;

  /// Source template ID if this template was rolled back / reactivated from
  /// an earlier version.
  final String? rollbackSourceTemplateId;

  /// Whether basic structural safety checks pass (`amountGroup >= 1`, non-empty
  /// regex, valid direction, valid description source, and compilable pattern).
  bool get hasSafeExtractionRules {
    if (bodyPattern.trim().isEmpty || amountGroup < 1) {
      return false;
    }
    if (direction != 'debit' &&
        direction != 'credit' &&
        !(direction == 'dynamic' && (directionGroup ?? 0) >= 1)) {
      return false;
    }
    final bool hasDescription =
        (descriptionGroup ?? 0) >= 1 ||
        (staticDescription?.trim().isNotEmpty ?? false);
    if (!hasDescription) {
      return false;
    }
    final bool hasCurrency =
        (currencyGroup ?? 0) >= 1 ||
        (defaultCurrency?.trim().isNotEmpty ?? false);
    if (!hasCurrency) {
      return false;
    }
    try {
      RegExp(bodyPattern, caseSensitive: false, dotAll: true);
    } on FormatException {
      return false;
    }
    return true;
  }

  /// Serializes this spec to a canonical JSON string.
  String toJsonString() {
    return jsonEncode(<String, Object?>{
      'schemaVersion': schemaVersion,
      'bodyPattern': bodyPattern,
      'structuralPreview': structuralPreview,
      'direction': direction,
      'directionGroup': directionGroup,
      'defaultCurrency': defaultCurrency,
      'currencyGroup': currencyGroup,
      'amountGroup': amountGroup,
      'accountGroup': accountGroup,
      'balanceCurrencyGroup': balanceCurrencyGroup,
      'balanceGroup': balanceGroup,
      'dateGroup': dateGroup,
      'dateFormat': dateFormat,
      'timeGroup': timeGroup,
      'timeFormat': timeFormat,
      'descriptionGroup': descriptionGroup,
      'staticDescription': staticDescription,
      'senderTrustStatusAtCreation': senderTrustStatusAtCreation,
      'extractedFieldSummary': extractedFieldSummary,
      'validationSummary': validationSummary?.toJson(),
      'verifiedPositiveExampleFingerprints':
          verifiedPositiveExampleFingerprints,
      'verifiedSourceSmsFingerprints': verifiedSourceSmsFingerprints,
      'suspensionReason': suspensionReason,
      'rollbackSourceTemplateId': rollbackSourceTemplateId,
    });
  }

  /// Parses [rawJson] into a [LearnedTemplateSpec], returning `null` if invalid.
  static LearnedTemplateSpec? tryFromJsonString(String rawJson) {
    if (rawJson.trim().isEmpty) {
      return null;
    }
    try {
      final Object? decoded = jsonDecode(rawJson);
      if (decoded is! Map<Object?, Object?>) {
        return null;
      }
      final Object? bodyPattern = decoded['bodyPattern'];
      final Object? structuralPreview = decoded['structuralPreview'];
      final Object? direction = decoded['direction'];
      final Object? amountGroup = decoded['amountGroup'];
      if (bodyPattern is! String ||
          structuralPreview is! String ||
          direction is! String ||
          amountGroup is! int) {
        return null;
      }

      final Map<String, String> fieldSummary = <String, String>{};
      final Object? rawSummary = decoded['extractedFieldSummary'];
      if (rawSummary is Map<Object?, Object?>) {
        for (final MapEntry<Object?, Object?> entry in rawSummary.entries) {
          if (entry.key is String && entry.value is String) {
            fieldSummary[entry.key! as String] = entry.value! as String;
          }
        }
      }

      return LearnedTemplateSpec(
        schemaVersion: decoded['schemaVersion'] is int
            ? decoded['schemaVersion']! as int
            : 1,
        bodyPattern: bodyPattern,
        structuralPreview: structuralPreview,
        direction: direction,
        directionGroup: _readInt(decoded['directionGroup']),
        defaultCurrency: _readString(decoded['defaultCurrency']),
        currencyGroup: _readInt(decoded['currencyGroup']),
        amountGroup: amountGroup,
        accountGroup: _readInt(decoded['accountGroup']),
        balanceCurrencyGroup: _readInt(decoded['balanceCurrencyGroup']),
        balanceGroup: _readInt(decoded['balanceGroup']),
        dateGroup: _readInt(decoded['dateGroup']),
        dateFormat: _readString(decoded['dateFormat']),
        timeGroup: _readInt(decoded['timeGroup']),
        timeFormat: _readString(decoded['timeFormat']),
        descriptionGroup: _readInt(decoded['descriptionGroup']),
        staticDescription: _readString(decoded['staticDescription']),
        senderTrustStatusAtCreation:
            _readString(decoded['senderTrustStatusAtCreation']) ??
            'legacy_unverified',
        extractedFieldSummary: Map<String, String>.unmodifiable(fieldSummary),
        validationSummary: TemplateValidationSummary.tryFromJson(
          decoded['validationSummary'],
        ),
        verifiedPositiveExampleFingerprints: _readStringList(
          decoded['verifiedPositiveExampleFingerprints'],
        ),
        verifiedSourceSmsFingerprints: _readStringList(
          decoded['verifiedSourceSmsFingerprints'],
        ),
        suspensionReason: _readString(decoded['suspensionReason']),
        rollbackSourceTemplateId: _readString(
          decoded['rollbackSourceTemplateId'],
        ),
      );
    } on FormatException {
      return null;
    }
  }

  /// Returns a copy with updated metadata fields.
  LearnedTemplateSpec copyWith({
    String? bodyPattern,
    String? structuralPreview,
    TemplateValidationSummary? validationSummary,
    bool clearValidationSummary = false,
    List<String>? verifiedPositiveExampleFingerprints,
    List<String>? verifiedSourceSmsFingerprints,
    String? suspensionReason,
    bool clearSuspensionReason = false,
    String? rollbackSourceTemplateId,
  }) {
    return LearnedTemplateSpec(
      schemaVersion: schemaVersion,
      bodyPattern: bodyPattern ?? this.bodyPattern,
      structuralPreview: structuralPreview ?? this.structuralPreview,
      direction: direction,
      directionGroup: directionGroup,
      defaultCurrency: defaultCurrency,
      currencyGroup: currencyGroup,
      amountGroup: amountGroup,
      accountGroup: accountGroup,
      balanceCurrencyGroup: balanceCurrencyGroup,
      balanceGroup: balanceGroup,
      dateGroup: dateGroup,
      dateFormat: dateFormat,
      timeGroup: timeGroup,
      timeFormat: timeFormat,
      descriptionGroup: descriptionGroup,
      staticDescription: staticDescription,
      senderTrustStatusAtCreation: senderTrustStatusAtCreation,
      extractedFieldSummary: extractedFieldSummary,
      validationSummary: clearValidationSummary
          ? null
          : (validationSummary ?? this.validationSummary),
      verifiedPositiveExampleFingerprints:
          verifiedPositiveExampleFingerprints != null
          ? List<String>.unmodifiable(verifiedPositiveExampleFingerprints)
          : this.verifiedPositiveExampleFingerprints,
      verifiedSourceSmsFingerprints: verifiedSourceSmsFingerprints != null
          ? List<String>.unmodifiable(verifiedSourceSmsFingerprints)
          : this.verifiedSourceSmsFingerprints,
      suspensionReason: clearSuspensionReason
          ? null
          : (suspensionReason ?? this.suspensionReason),
      rollbackSourceTemplateId:
          rollbackSourceTemplateId ?? this.rollbackSourceTemplateId,
    );
  }

  static int? _readInt(Object? raw) => raw is int ? raw : null;
  static String? _readString(Object? raw) =>
      raw is String && raw.trim().isNotEmpty ? raw : null;
  static List<String> _readStringList(Object? raw) {
    if (raw is! List<Object?>) {
      return const [];
    }
    return List<String>.unmodifiable(
      raw.whereType<String>().where((String s) => s.trim().isNotEmpty),
    );
  }
}
