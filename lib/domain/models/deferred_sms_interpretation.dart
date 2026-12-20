/// Processing status for a durably deferred SMS interpretation record.
enum DeferredSmsProcessingStatus {
  queued(dbValue: 'queued'),
  deferred(dbValue: 'deferred'),
  processing(dbValue: 'processing'),
  failed(dbValue: 'failed'),
  resolved(dbValue: 'resolved'),
  discarded(dbValue: 'discarded');

  const DeferredSmsProcessingStatus({required this.dbValue});

  /// Canonical SQLite column value.
  final String dbValue;

  /// Whether a row in this status is eligible for future automated pickup once
  /// its retry window opens.
  bool get isRunnable =>
      this == DeferredSmsProcessingStatus.queued ||
      this == DeferredSmsProcessingStatus.deferred;

  /// Whether a row has reached a terminal state.
  bool get isTerminal =>
      this == DeferredSmsProcessingStatus.resolved ||
      this == DeferredSmsProcessingStatus.discarded;

  /// Resolves a [DeferredSmsProcessingStatus] from its stored [raw] value.
  static DeferredSmsProcessingStatus fromDbValue(String raw) {
    final String normalized = raw.trim();
    for (final DeferredSmsProcessingStatus value
        in DeferredSmsProcessingStatus.values) {
      if (value.dbValue == normalized || value.name == normalized) {
        return value;
      }
    }
    return DeferredSmsProcessingStatus.deferred;
  }
}

/// Durably deferred incoming SMS quarantined outside `pending_sms_transactions`
/// when deterministic and active local template parsing cannot interpret it yet.
class DeferredSmsInterpretation {
  /// Creates an immutable [DeferredSmsInterpretation].
  const DeferredSmsInterpretation({
    required this.id,
    required this.idempotencyFingerprint,
    required this.originalSender,
    required this.normalizedSender,
    this.originalBody,
    required this.normalizedBody,
    required this.notificationReceivedAt,
    this.bankFormat,
    required this.senderTrustStatus,
    this.processingStatus = DeferredSmsProcessingStatus.deferred,
    required this.deferralReason,
    this.retryCount = 0,
    this.lastAttemptedAt,
    this.nextRetryAt,
    this.processingToken,
    this.processingStartedAt,
    this.lastError,
    required this.createdAt,
    required this.updatedAt,
    this.resolvedAt,
    required this.expiresAt,
  }) : assert(retryCount >= 0, 'retryCount must be >= 0');

  /// Unique deferred record identifier.
  final String id;

  /// Stable SHA-256 fingerprint across normalized sender and normalized body so
  /// repeated deliveries with different notification timestamps do not create
  /// duplicate deferred records.
  final String idempotencyFingerprint;

  /// Raw sender string captured from the notification.
  final String originalSender;

  /// Uppercase normalized sender string from `SmsPreprocessor`.
  final String normalizedSender;

  /// Original unedited SMS body retained only while deferred and scrubbed once
  /// resolved, discarded, or expired.
  final String? originalBody;

  /// Safely normalized SMS body prepared for later offline/cloud interpretation.
  final String normalizedBody;

  /// Timestamp when the SMS notification was received on the device.
  final DateTime notificationReceivedAt;

  /// Trusted `SmsBankFormat.name` ONLY when verified/preserved sender registry
  /// matched without conflict; `null` when sender is unknown or unconfigured.
  final String? bankFormat;

  /// Verification/trust classification of [originalSender] at deferral time
  /// (e.g., `'unconfigured'`, `'unknown'`, `'legacy_unverified'`, `'verified'`,
  /// `'conflicting'`, `'ambiguous'`).
  final String senderTrustStatus;

  /// Current deferral lifecycle status.
  final DeferredSmsProcessingStatus processingStatus;

  /// Machine-readable reason explaining why the message was deferred.
  final String deferralReason;

  /// Number of processing attempts already executed.
  final int retryCount;

  /// Timestamp of the most recent processing attempt, if any.
  final DateTime? lastAttemptedAt;

  /// Earliest timestamp at which the record may be attempted again.
  final DateTime? nextRetryAt;

  /// Exclusive lock token held while [processingStatus] is `'processing'`.
  final String? processingToken;

  /// Lock acquisition timestamp used for stale processing lease recovery.
  final DateTime? processingStartedAt;

  /// Optional error summary from the latest failed attempt.
  final String? lastError;

  /// Record creation timestamp.
  final DateTime createdAt;

  /// Last update timestamp.
  final DateTime updatedAt;

  /// Resolution/discard timestamp when terminal.
  final DateTime? resolvedAt;

  /// Retention expiry timestamp after which un-resolved records are cleaned up.
  final DateTime expiresAt;

  /// Deferral reason recorded when the backend reports HTTP 409
  /// `idempotency_uncertain` and automatic retries must stop.
  static const String uncertainIdempotencyReason = 'llm_idempotency_uncertain';

  /// Deferral reasons indicating an untrusted, unconfigured, conflicting, or
  /// policy-blocked sender that must NEVER be manually retried through Cloud
  /// LLM.
  static const Set<String> untrustedOrBlockedDeferralReasons = <String>{
    'llm_ineligible_or_untrusted',
    'sender_body_conflict',
    'legacy_unverified_sender_blocked',
    'unconfigured_or_unknown_sender',
  };

  /// Deferral reasons that are never eligible for manual recovery retry.
  static const Set<String> nonRecoverableFailureReasons = <String>{
    uncertainIdempotencyReason,
    ...untrustedOrBlockedDeferralReasons,
    'llm_validation_rejected',
    'expired',
    'dismissed_by_user',
    'bank_disabled_by_settings',
    'non_transaction_filtered',
    'invalid_amount',
  };

  /// Whether this record has no trusted bank classification (`bankFormat == null`
  /// or `'unknown'`).
  bool get isUnclassified =>
      bankFormat == null ||
      bankFormat!.trim().isEmpty ||
      bankFormat!.trim() == 'unknown';

  /// Whether this record stopped in an uncertain idempotency state and must
  /// not be automatically replayed.
  bool get isUncertain => deferralReason == uncertainIdempotencyReason;

  /// Whether both [originalBody] and [normalizedBody] have been scrubbed.
  bool get hasScrubbedContent => originalBody == null && normalizedBody.isEmpty;

  /// Whether this record originates from a verified trusted bank sender without
  /// sender/body conflicts or untrusted-sender blocks.
  bool get hasVerifiedTrustedSender =>
      !isUnclassified &&
      senderTrustStatus == 'verified' &&
      !untrustedOrBlockedDeferralReasons.contains(deferralReason);

  /// Whether this record currently holds an active non-stale processing lease.
  bool hasActiveProcessingLease({
    required DateTime now,
    Duration staleLeaseDuration = const Duration(minutes: 2),
  }) {
    if (processingStatus != DeferredSmsProcessingStatus.processing) {
      return false;
    }
    final DateTime? startedAt = processingStartedAt;
    if (startedAt == null) {
      return false;
    }
    return startedAt.isAfter(now.subtract(staleLeaseDuration));
  }

  /// Whether a user may explicitly request a manual retry for this record.
  ///
  /// Enforces fail-closed invariants:
  /// - Never allows uncertain idempotency records (`llm_idempotency_uncertain`).
  /// - Never allows untrusted, legacy-unverified, unconfigured, or conflicting
  ///   senders.
  /// - Never allows validation-rejected, scrubbed, or expired records.
  /// - Never allows actively processing, resolved, or discarded records.
  bool isEligibleForManualRetry({required DateTime now}) {
    final bool statusAllowsRetry =
        processingStatus == DeferredSmsProcessingStatus.failed ||
        processingStatus == DeferredSmsProcessingStatus.deferred;
    if (!statusAllowsRetry) {
      return false;
    }
    if (isUncertain ||
        hasScrubbedContent ||
        !expiresAt.isAfter(now) ||
        nonRecoverableFailureReasons.contains(deferralReason)) {
      return false;
    }
    return hasVerifiedTrustedSender;
  }

  /// Whether a user may manually dismiss/discard this record without racing an
  /// active processing worker.
  bool canDismissManually({
    required DateTime now,
    Duration staleLeaseDuration = const Duration(minutes: 2),
  }) {
    if (processingStatus.isTerminal) {
      return false;
    }
    return !hasActiveProcessingLease(
      now: now,
      staleLeaseDuration: staleLeaseDuration,
    );
  }

  /// Returns a copy with updated fields.
  DeferredSmsInterpretation copyWith({
    String? id,
    String? idempotencyFingerprint,
    String? originalSender,
    String? normalizedSender,
    String? originalBody,
    bool clearOriginalBody = false,
    String? normalizedBody,
    bool clearNormalizedBody = false,
    DateTime? notificationReceivedAt,
    String? bankFormat,
    bool clearBankFormat = false,
    String? senderTrustStatus,
    DeferredSmsProcessingStatus? processingStatus,
    String? deferralReason,
    int? retryCount,
    DateTime? lastAttemptedAt,
    bool clearLastAttemptedAt = false,
    DateTime? nextRetryAt,
    bool clearNextRetryAt = false,
    String? processingToken,
    bool clearProcessingToken = false,
    DateTime? processingStartedAt,
    bool clearProcessingStartedAt = false,
    String? lastError,
    bool clearLastError = false,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? resolvedAt,
    bool clearResolvedAt = false,
    DateTime? expiresAt,
  }) {
    return DeferredSmsInterpretation(
      id: id ?? this.id,
      idempotencyFingerprint:
          idempotencyFingerprint ?? this.idempotencyFingerprint,
      originalSender: originalSender ?? this.originalSender,
      normalizedSender: normalizedSender ?? this.normalizedSender,
      originalBody: clearOriginalBody
          ? null
          : (originalBody ?? this.originalBody),
      normalizedBody: clearNormalizedBody
          ? ''
          : (normalizedBody ?? this.normalizedBody),
      notificationReceivedAt:
          notificationReceivedAt ?? this.notificationReceivedAt,
      bankFormat: clearBankFormat ? null : (bankFormat ?? this.bankFormat),
      senderTrustStatus: senderTrustStatus ?? this.senderTrustStatus,
      processingStatus: processingStatus ?? this.processingStatus,
      deferralReason: deferralReason ?? this.deferralReason,
      retryCount: retryCount ?? this.retryCount,
      lastAttemptedAt: clearLastAttemptedAt
          ? null
          : (lastAttemptedAt ?? this.lastAttemptedAt),
      nextRetryAt: clearNextRetryAt ? null : (nextRetryAt ?? this.nextRetryAt),
      processingToken: clearProcessingToken
          ? null
          : (processingToken ?? this.processingToken),
      processingStartedAt: clearProcessingStartedAt
          ? null
          : (processingStartedAt ?? this.processingStartedAt),
      lastError: clearLastError ? null : (lastError ?? this.lastError),
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      resolvedAt: clearResolvedAt ? null : (resolvedAt ?? this.resolvedAt),
      expiresAt: expiresAt ?? this.expiresAt,
    );
  }
}
