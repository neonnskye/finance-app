import 'sms_parsing_provenance.dart';

/// Lifecycle states for a locally stored SMS extraction template.
enum LearnedTemplateLifecycleStatus {
  candidate(dbValue: 'candidate'),
  pendingApproval(dbValue: 'pending_approval'),
  active(dbValue: 'active'),
  suspended(dbValue: 'suspended'),
  retired(dbValue: 'retired');

  const LearnedTemplateLifecycleStatus({required this.dbValue});

  /// Canonical SQLite column value.
  final String dbValue;

  /// Resolves a [LearnedTemplateLifecycleStatus] from its persisted [raw]
  /// string, failing safely to [candidate] if unrecognized.
  static LearnedTemplateLifecycleStatus fromDbValue(String raw) {
    final String normalized = raw.trim();
    for (final LearnedTemplateLifecycleStatus value
        in LearnedTemplateLifecycleStatus.values) {
      if (value.dbValue == normalized || value.name == normalized) {
        return value;
      }
    }
    return LearnedTemplateLifecycleStatus.candidate;
  }
}

/// Locally stored structural SMS template record (`learned_sms_templates`).
///
/// Stores only redacted structural extraction patterns and metadata—never raw
/// user SMS bodies or personal account identifiers. Strictly scoped to
/// [ownerUserId] so user-approved templates are never shared across users.
class LearnedSmsTemplate {
  /// Default owner scope used for single-profile local installations when no
  /// multi-user session ID is injected.
  static const String defaultLocalOwnerUserId = 'local_user';

  /// Creates an immutable [LearnedSmsTemplate].
  const LearnedSmsTemplate({
    required this.id,
    this.ownerUserId = defaultLocalOwnerUserId,
    this.associatedAccountId,
    required this.templateFingerprint,
    required this.bankFormat,
    required this.extractionSpecJson,
    required this.structuralPreview,
    this.templateVersion = 1,
    required this.templateGroupId,
    this.supersededTemplateId,
    this.lifecycleStatus = LearnedTemplateLifecycleStatus.candidate,
    this.source = SmsParsingSource.learnedTemplate,
    this.successCount = 0,
    this.failureCount = 0,
    this.consecutiveFailureCount = 0,
    required this.createdAt,
    required this.updatedAt,
    this.approvedAt,
    this.suspendedAt,
    this.retiredAt,
  }) : assert(templateVersion >= 1, 'templateVersion must be >= 1'),
       assert(successCount >= 0, 'successCount must be >= 0'),
       assert(failureCount >= 0, 'failureCount must be >= 0'),
       assert(
         consecutiveFailureCount >= 0,
         'consecutiveFailureCount must be >= 0',
       );

  /// Unique identifier for this template version.
  final String id;

  /// Authenticated owner user ID that exclusively owns this template.
  ///
  /// Enforced at the persistence/repository boundary so other users can never
  /// read, match, or mutate this template.
  final String ownerUserId;

  /// Optional Dhare account ID associated with the user's confirmed format
  /// (e.g., the bank account to which the confirmed transaction was recorded).
  final String? associatedAccountId;

  /// Deterministic SHA-256 fingerprint of the canonical structural pattern and
  /// bank format.
  final String templateFingerprint;

  /// Trusted `SmsBankFormat.name` identifier (must never be `'unknown'`).
  final String bankFormat;

  /// Validated JSON extraction specification (placeholders, field patterns,
  /// direction/currency rules). Must never store raw SMS strings.
  final String extractionSpecJson;

  /// Redacted structural SMS skeleton preview (with PII/amounts masked).
  final String structuralPreview;

  /// Monotonically increasing version within [templateGroupId].
  final int templateVersion;

  /// Stable logical template family identifier across versions.
  final String templateGroupId;

  /// Optional previous template ID replaced by this version.
  final String? supersededTemplateId;

  /// Current governance lifecycle state.
  final LearnedTemplateLifecycleStatus lifecycleStatus;

  /// Provenance source attributed when this template parses an SMS.
  final SmsParsingSource source;

  /// Cumulative count of successful parses with this template.
  final int successCount;

  /// Cumulative count of failed parses/validation mismatches with this template.
  final int failureCount;

  /// Consecutive failure count used for future suspension policies.
  final int consecutiveFailureCount;

  /// Record creation timestamp.
  final DateTime createdAt;

  /// Last update timestamp.
  final DateTime updatedAt;

  /// Timestamp when user/explicit approval activated this template.
  final DateTime? approvedAt;

  /// Timestamp when the template was suspended, if applicable.
  final DateTime? suspendedAt;

  /// Timestamp when the template was retired, if applicable.
  final DateTime? retiredAt;

  /// Whether this template satisfies all Phase B2 prerequisites for live
  /// parsing (must be [LearnedTemplateLifecycleStatus.active], explicitly
  /// approved with [approvedAt], bound to a known trusted bank, and backed by
  /// a non-empty spec).
  bool get isUsableForLiveParsing =>
      ownerUserId.trim().isNotEmpty &&
      lifecycleStatus == LearnedTemplateLifecycleStatus.active &&
      approvedAt != null &&
      bankFormat.trim().isNotEmpty &&
      bankFormat.trim() != 'unknown' &&
      extractionSpecJson.trim().isNotEmpty;

  /// Returns a copy with updated fields.
  LearnedSmsTemplate copyWith({
    String? id,
    String? ownerUserId,
    String? associatedAccountId,
    bool clearAssociatedAccountId = false,
    String? templateFingerprint,
    String? bankFormat,
    String? extractionSpecJson,
    String? structuralPreview,
    int? templateVersion,
    String? templateGroupId,
    String? supersededTemplateId,
    bool clearSupersededTemplateId = false,
    LearnedTemplateLifecycleStatus? lifecycleStatus,
    SmsParsingSource? source,
    int? successCount,
    int? failureCount,
    int? consecutiveFailureCount,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? approvedAt,
    bool clearApprovedAt = false,
    DateTime? suspendedAt,
    bool clearSuspendedAt = false,
    DateTime? retiredAt,
    bool clearRetiredAt = false,
  }) {
    return LearnedSmsTemplate(
      id: id ?? this.id,
      ownerUserId: ownerUserId ?? this.ownerUserId,
      associatedAccountId: clearAssociatedAccountId
          ? null
          : (associatedAccountId ?? this.associatedAccountId),
      templateFingerprint: templateFingerprint ?? this.templateFingerprint,
      bankFormat: bankFormat ?? this.bankFormat,
      extractionSpecJson: extractionSpecJson ?? this.extractionSpecJson,
      structuralPreview: structuralPreview ?? this.structuralPreview,
      templateVersion: templateVersion ?? this.templateVersion,
      templateGroupId: templateGroupId ?? this.templateGroupId,
      supersededTemplateId: clearSupersededTemplateId
          ? null
          : (supersededTemplateId ?? this.supersededTemplateId),
      lifecycleStatus: lifecycleStatus ?? this.lifecycleStatus,
      source: source ?? this.source,
      successCount: successCount ?? this.successCount,
      failureCount: failureCount ?? this.failureCount,
      consecutiveFailureCount:
          consecutiveFailureCount ?? this.consecutiveFailureCount,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      approvedAt: clearApprovedAt ? null : (approvedAt ?? this.approvedAt),
      suspendedAt: clearSuspendedAt ? null : (suspendedAt ?? this.suspendedAt),
      retiredAt: clearRetiredAt ? null : (retiredAt ?? this.retiredAt),
    );
  }
}
