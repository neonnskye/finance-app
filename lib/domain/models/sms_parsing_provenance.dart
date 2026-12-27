/// Provenance source describing how an SMS transaction was interpreted.
enum SmsParsingSource {
  deterministic(dbValue: 'deterministic'),
  learnedTemplate(dbValue: 'learned_template'),
  cloudLlm(dbValue: 'cloud_llm'),
  openSenderDemo(dbValue: 'open_sender_demo');

  const SmsParsingSource({required this.dbValue});

  /// Canonical SQLite column value.
  final String dbValue;

  /// Whether this source is permitted in production synchronization pipelines.
  bool get isProductionSupported => this != SmsParsingSource.openSenderDemo;

  /// Whether this parsing source is eligible for native notification quick-accept
  /// actions without full manual review.
  ///
  /// Explicitly permits only [deterministic] and approved [learnedTemplate],
  /// excluding [cloudLlm] and [openSenderDemo].
  bool get isEligibleForQuickAccept =>
      this == SmsParsingSource.deterministic ||
      this == SmsParsingSource.learnedTemplate;

  /// Whether [templateId] carries a cloud LLM model marker (`llm:...`).
  static bool hasCloudLlmTemplateMarker(String? templateId) =>
      templateId != null &&
      templateId.trim().startsWith(cloudLlmTemplateIdPrefix);

  /// Resolves an [SmsParsingSource] from its stored [raw] database value,
  /// returning `null` for historical records without provenance metadata.
  static SmsParsingSource? tryFromDbValue(String? raw) {
    if (raw == null || raw.trim().isEmpty) {
      return null;
    }
    final String normalized = raw.trim();
    for (final SmsParsingSource value in SmsParsingSource.values) {
      if (value.dbValue == normalized || value.name == normalized) {
        return value;
      }
    }
    return null;
  }

  /// Storage-safe `template_id` prefix for preserving cloud LLM model
  /// provenance inside existing schema-v3 columns without DB migration.
  static const String cloudLlmTemplateIdPrefix = 'llm:';

  /// Encodes [modelIdentifier] for storage in `template_id` when provenance
  /// source is [SmsParsingSource.cloudLlm].
  static String encodeCloudLlmModelMarker(String modelIdentifier) =>
      '$cloudLlmTemplateIdPrefix${modelIdentifier.trim()}';

  /// Decodes the originating LLM model identifier from [templateId] when
  /// [parsingSource] is [SmsParsingSource.cloudLlm].
  static String? decodeCloudLlmModelMarker({
    SmsParsingSource? parsingSource,
    String? templateId,
    String? explicitModelIdentifier,
  }) {
    final String? explicit = explicitModelIdentifier?.trim();
    if (explicit != null && explicit.isNotEmpty) {
      return explicit;
    }
    if (parsingSource != SmsParsingSource.cloudLlm || templateId == null) {
      return null;
    }
    if (templateId.startsWith(cloudLlmTemplateIdPrefix)) {
      final String decoded = templateId
          .substring(cloudLlmTemplateIdPrefix.length)
          .trim();
      return decoded.isEmpty ? null : decoded;
    }
    return null;
  }
}
