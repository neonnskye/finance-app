import 'sms_parsing_provenance.dart';

/// Lifecycle state of a parsed SMS transaction in `pending_sms_transactions`.
enum PendingSmsStatus {
  pending(dbValue: 'pending'),
  accepted(dbValue: 'accepted'),
  confirmed(dbValue: 'confirmed'),
  autoRecorded(dbValue: 'auto_recorded'),
  dismissed(dbValue: 'dismissed');

  const PendingSmsStatus({required this.dbValue});

  /// Canonical SQLite column value.
  final String dbValue;

  /// Resolves a [PendingSmsStatus] from its stored [dbValue].
  static PendingSmsStatus fromDbValue(String raw) {
    for (final PendingSmsStatus value in PendingSmsStatus.values) {
      if (value.dbValue == raw) {
        return value;
      }
    }
    return PendingSmsStatus.pending;
  }
}

/// Confidence tier of how a pending SMS transaction matched a Dhare account.
enum AccountMatchConfidence {
  exactMapping(dbValue: 'exact_mapping'),
  bankDefaultTrusted(dbValue: 'bank_default_trusted'),
  bankDefaultUntrusted(dbValue: 'bank_default_untrusted'),
  heuristic(dbValue: 'heuristic'),
  none(dbValue: 'none');

  const AccountMatchConfidence({required this.dbValue});

  /// Canonical SQLite column value.
  final String dbValue;

  /// Whether this match tier is eligible for Auto-Sync recording.
  bool get isAutoSyncEligible =>
      this == AccountMatchConfidence.exactMapping ||
      this == AccountMatchConfidence.bankDefaultTrusted;

  /// Resolves an [AccountMatchConfidence] from its stored [dbValue].
  static AccountMatchConfidence fromDbValue(String raw) {
    for (final AccountMatchConfidence value in AccountMatchConfidence.values) {
      if (value.dbValue == raw) {
        return value;
      }
    }
    return AccountMatchConfidence.none;
  }
}

/// Persistent pending SMS transaction candidate awaiting or resolved from user
/// review or auto-sync evaluation.
class PendingSmsTransaction {
  /// Creates an immutable [PendingSmsTransaction].
  const PendingSmsTransaction({
    required this.id,
    required this.exactFingerprint,
    required this.notificationKey,
    required this.sender,
    required this.bankFormat,
    required this.bankName,
    required this.transactionType,
    required this.amountMinor,
    required this.currency,
    this.accountReference,
    this.availableBalanceMinor,
    required this.description,
    this.categoryName,
    required this.occurredAt,
    this.rawSms,
    required this.confidence,
    this.validationErrors = const [],
    this.validationWarnings = const [],
    this.matchedAccountId,
    this.matchConfidence = AccountMatchConfidence.none,
    this.isPossibleDuplicate = false,
    this.possibleDuplicateOfId,
    this.status = PendingSmsStatus.pending,
    this.parsingSource,
    this.templateId,
    this.templateVersion,
    this.notificationReceivedAt,
    required this.createdAt,
    this.resolvedAt,
  });

  /// Unique pending record ID.
  final String id;

  /// Unique fingerprint identifying the source notification delivery.
  final String exactFingerprint;

  /// Android notification key.
  final String notificationKey;

  /// Notification sender title/number.
  final String sender;

  /// Detected bank format identifier (for example, `'bankOfCeylon'`).
  final String bankFormat;

  /// Display bank or sender name.
  final String bankName;

  /// Parsed direction (`'debit'`, `'credit'`, or `'unknown'`).
  final String transactionType;

  /// Transaction amount in integer minor units.
  final int amountMinor;

  /// Uppercase ISO currency code (for example, `'LKR'`).
  final String currency;

  /// Optional masked account or card reference.
  final String? accountReference;

  /// Optional informational available balance in integer minor units.
  final int? availableBalanceMinor;

  /// Parsed merchant or transaction description.
  final String description;

  /// Suggested or user-selected expense category name (e.g. `'Groceries'`).
  final String? categoryName;

  /// Transaction timestamp (from SMS body or notification time).
  final DateTime occurredAt;

  /// Raw SMS text (nullable once scrubbed after retention window).
  final String? rawSms;

  /// Parser confidence (`0.0` to `1.0`).
  final double confidence;

  /// Blocking validation errors recorded at parse time.
  final List<String> validationErrors;

  /// Non-blocking validation warnings recorded at parse time.
  final List<String> validationWarnings;

  /// Matched Dhare account ID, if resolved.
  final String? matchedAccountId;

  /// How [matchedAccountId] was matched.
  final AccountMatchConfidence matchConfidence;

  /// Whether a similar recent transaction was detected.
  final bool isPossibleDuplicate;

  /// ID of the similar existing record when [isPossibleDuplicate] is `true`.
  final String? possibleDuplicateOfId;

  /// Current pending lifecycle status.
  final PendingSmsStatus status;

  /// Parsing provenance source (`null` for legacy pre-v3 records).
  final SmsParsingSource? parsingSource;

  /// Optional learned template ID when parsed via `learnedTemplate`.
  final String? templateId;

  /// Cloud LLM model identifier when [parsingSource] is [SmsParsingSource.cloudLlm].
  String? get modelIdentifier => SmsParsingSource.decodeCloudLlmModelMarker(
    parsingSource: parsingSource,
    templateId: templateId,
  );

  /// Optional learned template version when parsed via `learnedTemplate`.
  final int? templateVersion;

  /// Timestamp when the SMS notification was received on the device (kept
  /// separate from [occurredAt]).
  final DateTime? notificationReceivedAt;

  /// Record creation timestamp.
  final DateTime createdAt;

  /// Timestamp when resolved (`accepted`, `confirmed`, `auto_recorded`,
  /// or `dismissed`), if resolved.
  final DateTime? resolvedAt;

  /// Returns a copy with updated fields.
  PendingSmsTransaction copyWith({
    String? id,
    String? exactFingerprint,
    String? notificationKey,
    String? sender,
    String? bankFormat,
    String? bankName,
    String? transactionType,
    int? amountMinor,
    String? currency,
    String? accountReference,
    bool clearAccountReference = false,
    int? availableBalanceMinor,
    bool clearAvailableBalanceMinor = false,
    String? description,
    String? categoryName,
    bool clearCategoryName = false,
    DateTime? occurredAt,
    String? rawSms,
    bool clearRawSms = false,
    double? confidence,
    List<String>? validationErrors,
    List<String>? validationWarnings,
    String? matchedAccountId,
    bool clearMatchedAccountId = false,
    AccountMatchConfidence? matchConfidence,
    bool? isPossibleDuplicate,
    String? possibleDuplicateOfId,
    bool clearPossibleDuplicateOfId = false,
    PendingSmsStatus? status,
    SmsParsingSource? parsingSource,
    bool clearParsingSource = false,
    String? templateId,
    bool clearTemplateId = false,
    int? templateVersion,
    bool clearTemplateVersion = false,
    DateTime? notificationReceivedAt,
    bool clearNotificationReceivedAt = false,
    DateTime? createdAt,
    DateTime? resolvedAt,
    bool clearResolvedAt = false,
  }) {
    return PendingSmsTransaction(
      id: id ?? this.id,
      exactFingerprint: exactFingerprint ?? this.exactFingerprint,
      notificationKey: notificationKey ?? this.notificationKey,
      sender: sender ?? this.sender,
      bankFormat: bankFormat ?? this.bankFormat,
      bankName: bankName ?? this.bankName,
      transactionType: transactionType ?? this.transactionType,
      amountMinor: amountMinor ?? this.amountMinor,
      currency: currency ?? this.currency,
      accountReference: clearAccountReference
          ? null
          : (accountReference ?? this.accountReference),
      availableBalanceMinor: clearAvailableBalanceMinor
          ? null
          : (availableBalanceMinor ?? this.availableBalanceMinor),
      description: description ?? this.description,
      categoryName: clearCategoryName
          ? null
          : (categoryName ?? this.categoryName),
      occurredAt: occurredAt ?? this.occurredAt,
      rawSms: clearRawSms ? null : (rawSms ?? this.rawSms),
      confidence: confidence ?? this.confidence,
      validationErrors: validationErrors ?? this.validationErrors,
      validationWarnings: validationWarnings ?? this.validationWarnings,
      matchedAccountId: clearMatchedAccountId
          ? null
          : (matchedAccountId ?? this.matchedAccountId),
      matchConfidence: matchConfidence ?? this.matchConfidence,
      isPossibleDuplicate: isPossibleDuplicate ?? this.isPossibleDuplicate,
      possibleDuplicateOfId: clearPossibleDuplicateOfId
          ? null
          : (possibleDuplicateOfId ?? this.possibleDuplicateOfId),
      status: status ?? this.status,
      parsingSource: clearParsingSource
          ? null
          : (parsingSource ?? this.parsingSource),
      templateId: clearTemplateId ? null : (templateId ?? this.templateId),
      templateVersion: clearTemplateVersion
          ? null
          : (templateVersion ?? this.templateVersion),
      notificationReceivedAt: clearNotificationReceivedAt
          ? null
          : (notificationReceivedAt ?? this.notificationReceivedAt),
      createdAt: createdAt ?? this.createdAt,
      resolvedAt: clearResolvedAt ? null : (resolvedAt ?? this.resolvedAt),
    );
  }
}
