import 'parsed_sms_transaction.dart';
import 'sms_bank_format.dart';
import 'sms_notification_source_types.dart';

export 'sms_notification_source_types.dart';

/// Identifies which Flutter engine is holding `native_sync_lease`.
enum SmsEngineKind {
  main(dbValue: 'main'),
  headless(dbValue: 'headless');

  const SmsEngineKind({required this.dbValue});

  /// Canonical SQLite lease value used on Android.
  final String dbValue;

  /// Resolves an [SmsEngineKind] from its stored string value.
  static SmsEngineKind? tryFromDbValue(Object? raw) {
    if (raw is! String) {
      return null;
    }
    final String normalized = raw.trim();
    for (final SmsEngineKind value in SmsEngineKind.values) {
      if (value.dbValue == normalized) {
        return value;
      }
    }
    return null;
  }
}

/// Broadcast notification actions persisted in `pending_native_actions`.
enum NativeSmsActionType {
  accept(dbValue: 'accept'),
  dismiss(dbValue: 'dismiss');

  const NativeSmsActionType({required this.dbValue});

  /// Canonical SQLite column value.
  final String dbValue;

  /// Resolves a [NativeSmsActionType] from an untyped map field.
  static NativeSmsActionType? tryFromDbValue(Object? raw) {
    if (raw is! String) {
      return null;
    }
    final String normalized = raw.trim().toLowerCase();
    for (final NativeSmsActionType value in NativeSmsActionType.values) {
      if (value.dbValue == normalized) {
        return value;
      }
    }
    return null;
  }
}

/// Claimed native notification action entry from `pending_native_actions`.
class NativePendingAction {
  /// Creates an immutable [NativePendingAction].
  const NativePendingAction({
    required this.pendingTxId,
    required this.actionType,
    required this.notificationId,
    this.attemptCount = 0,
    required this.createdAt,
  });

  /// Pending transaction ID (`pending_tx_id PRIMARY KEY`).
  final String pendingTxId;

  /// Action selected by the user (`accept` or `dismiss`).
  final NativeSmsActionType actionType;

  /// Android notification ID associated with this alert.
  final int notificationId;

  /// Previous recovery/failure attempt count.
  final int attemptCount;

  /// Timestamp when the native action was recorded.
  final DateTime createdAt;

  /// Parses an untyped platform map, returning `null` if required fields are
  /// missing or invalid.
  static NativePendingAction? tryFromMap(Object? raw) {
    if (raw is! Map<Object?, Object?>) {
      return null;
    }

    final Object? rawTxId = raw['pendingTxId'];
    if (rawTxId is! String || rawTxId.trim().isEmpty) {
      return null;
    }
    final NativeSmsActionType? actionType = NativeSmsActionType.tryFromDbValue(
      raw['actionType'],
    );
    final Object? rawNotificationId = raw['notificationId'];
    final Object? rawCreatedAt = raw['createdAtMs'];

    if (actionType == null ||
        rawNotificationId is! int ||
        rawNotificationId <= 0 ||
        rawCreatedAt is! int ||
        rawCreatedAt < 0) {
      return null;
    }

    final Object? rawAttemptCount = raw['attemptCount'];
    if (rawAttemptCount != null &&
        (rawAttemptCount is! int || rawAttemptCount < 0)) {
      return null;
    }
    final int attemptCount = (rawAttemptCount as int?) ?? 0;

    return NativePendingAction(
      pendingTxId: rawTxId.trim(),
      actionType: actionType,
      notificationId: rawNotificationId,
      attemptCount: attemptCount,
      createdAt: DateTime.fromMillisecondsSinceEpoch(rawCreatedAt),
    );
  }

  /// Serializes this action for test fixtures or diagnostics.
  Map<String, Object?> toMap() {
    return <String, Object?>{
      'pendingTxId': pendingTxId,
      'actionType': actionType.dbValue,
      'notificationId': notificationId,
      'attemptCount': attemptCount,
      'createdAtMs': createdAt.millisecondsSinceEpoch,
    };
  }
}

/// Summary of an incoming SMS entry that reached `'failed'` status after
/// exhausting retries in `incoming_notification_queue`.
class FailedIncomingQueueItem {
  /// Creates an immutable [FailedIncomingQueueItem].
  const FailedIncomingQueueItem({
    required this.queueId,
    required this.sender,
    required this.attemptCount,
    this.lastError,
    required this.createdAt,
  });

  /// Row ID in `incoming_notification_queue`.
  final int queueId;

  /// Notification sender label (raw SMS body is intentionally redacted).
  final String sender;

  /// Total failed processing attempts.
  final int attemptCount;

  /// Truncated diagnostic error from the final failure.
  final String? lastError;

  /// Timestamp when the notification was originally captured.
  final DateTime createdAt;

  /// Parses an untyped platform map, returning `null` if invalid.
  static FailedIncomingQueueItem? tryFromMap(Object? raw) {
    if (raw is! Map<Object?, Object?>) {
      return null;
    }
    final Object? rawQueueId = raw['queueId'];
    final Object? rawSender = raw['sender'];
    final Object? rawAttempts = raw['attemptCount'];
    final Object? rawCreatedAt = raw['createdAtMs'];
    if (rawQueueId is! int ||
        rawQueueId < 0 ||
        rawSender is! String ||
        rawAttempts is! int ||
        rawAttempts < 0 ||
        rawCreatedAt is! int ||
        rawCreatedAt < 0) {
      return null;
    }
    final Object? rawError = raw['lastError'];
    final String? lastError = rawError is String && rawError.trim().isNotEmpty
        ? rawError.trim()
        : null;

    return FailedIncomingQueueItem(
      queueId: rawQueueId,
      sender: rawSender.trim(),
      attemptCount: rawAttempts,
      lastError: lastError,
      createdAt: DateTime.fromMillisecondsSinceEpoch(rawCreatedAt),
    );
  }
}

/// Summary of a native notification action that reached `'failed'` status
/// after exhausting retries in `pending_native_actions`.
class FailedNativeActionItem {
  /// Creates an immutable [FailedNativeActionItem].
  const FailedNativeActionItem({
    required this.pendingTxId,
    required this.actionType,
    required this.attemptCount,
    this.lastError,
    required this.createdAt,
  });

  /// Pending transaction identifier.
  final String pendingTxId;

  /// Action type (`accept` or `dismiss`).
  final NativeSmsActionType actionType;

  /// Total failed attempts.
  final int attemptCount;

  /// Truncated diagnostic error from the final failure.
  final String? lastError;

  /// Timestamp when the action was queued.
  final DateTime createdAt;

  /// Parses an untyped platform map, returning `null` if invalid.
  static FailedNativeActionItem? tryFromMap(Object? raw) {
    if (raw is! Map<Object?, Object?>) {
      return null;
    }
    final Object? rawTxId = raw['pendingTxId'];
    final NativeSmsActionType? actionType = NativeSmsActionType.tryFromDbValue(
      raw['actionType'],
    );
    final Object? rawAttempts = raw['attemptCount'];
    final Object? rawCreatedAt = raw['createdAtMs'];
    if (rawTxId is! String ||
        rawTxId.trim().isEmpty ||
        actionType == null ||
        rawAttempts is! int ||
        rawAttempts < 0 ||
        rawCreatedAt is! int ||
        rawCreatedAt < 0) {
      return null;
    }
    final Object? rawError = raw['lastError'];
    final String? lastError = rawError is String && rawError.trim().isNotEmpty
        ? rawError.trim()
        : null;

    return FailedNativeActionItem(
      pendingTxId: rawTxId.trim(),
      actionType: actionType,
      attemptCount: rawAttempts,
      lastError: lastError,
      createdAt: DateTime.fromMillisecondsSinceEpoch(rawCreatedAt),
    );
  }
}

/// Machine-readable, non-PII reason why an incoming notification was parked in
/// `'rejected'` retention rather than queued for transaction review/auto-sync.
enum NativeIncomingRejectionReason {
  unverifiedSender(dbValue: 'unverified_sender'),
  unknownSender(dbValue: 'unknown_sender'),
  senderBodyConflict(dbValue: 'sender_body_conflict'),
  unsupportedBankFormat(dbValue: 'unsupported_bank_format'),
  missingAmount(dbValue: 'missing_amount'),
  unknownTransactionType(dbValue: 'unknown_transaction_type'),
  missingDescription(dbValue: 'missing_description');

  const NativeIncomingRejectionReason({required this.dbValue});

  /// Canonical SQLite / MethodChannel string value.
  final String dbValue;

  /// Resolves a [NativeIncomingRejectionReason] from [raw], defaulting safely
  /// to [unsupportedBankFormat].
  static NativeIncomingRejectionReason fromDbValue(Object? raw) {
    if (raw is String) {
      final String normalized = raw.trim();
      for (final NativeIncomingRejectionReason value in values) {
        if (value.dbValue == normalized) {
          return value;
        }
      }
    }
    return NativeIncomingRejectionReason.unsupportedBankFormat;
  }

  /// Safe, non-PII explanation suitable for NewUI operational banners.
  String get userLabel => switch (this) {
    NativeIncomingRejectionReason.unverifiedSender =>
      'Sender requires verification',
    NativeIncomingRejectionReason.unknownSender =>
      'Unrecognized financial sender',
    NativeIncomingRejectionReason.senderBodyConflict =>
      'Sender and bank message mismatch',
    NativeIncomingRejectionReason.unsupportedBankFormat =>
      'Unsupported bank message format',
    NativeIncomingRejectionReason.missingAmount =>
      'Could not read transaction amount',
    NativeIncomingRejectionReason.unknownTransactionType =>
      'Could not determine debit or credit',
    NativeIncomingRejectionReason.missingDescription =>
      'Missing transaction description',
  };

  /// Whether this rejection represents a bank SMS format mismatch from a
  /// recognized bank sender (distinct from security/sender failures).
  bool get isFormatMismatch =>
      this == NativeIncomingRejectionReason.unsupportedBankFormat;
}

/// Summary of an incoming SMS entry parked in `'rejected'` status in
/// `incoming_notification_queue` (strictly non-PII; raw SMS body is never
/// included in diagnostics).
class RejectedIncomingQueueItem {
  /// Creates an immutable [RejectedIncomingQueueItem].
  const RejectedIncomingQueueItem({
    required this.queueId,
    required this.sender,
    required this.rejectionReason,
    required this.rawRejectionReason,
    this.detectedBankFormat,
    this.rawBody,
    required this.createdAt,
    this.rejectedAt,
  });

  /// Row ID in `incoming_notification_queue`.
  final int queueId;

  /// Sanitized notification sender label (phone numbers pre-masked).
  final String sender;

  /// Typed machine-readable rejection reason.
  final NativeIncomingRejectionReason rejectionReason;

  /// Canonical rejection reason code returned by native storage.
  final String rawRejectionReason;

  /// Optional recognized bank format identifier (non-PII), if known.
  final String? detectedBankFormat;

  /// Optional original SMS body, populated ONLY for recognized-bank
  /// `unsupported_bank_format` items so the user can inspect candidate details
  /// before confirming. Always `null` for security/sender rejections.
  final String? rawBody;

  /// Timestamp when the notification was originally captured.
  final DateTime createdAt;

  /// Timestamp when the notification was marked `'rejected'`, if recorded.
  final DateTime? rejectedAt;

  /// Whether this held message is a bank SMS format mismatch from a recognized
  /// bank that the user may explicitly confirm into Pending SMS Review.
  ///
  /// Strictly excludes security/sender failures (`unverifiedSender`,
  /// `unknownSender`, `senderBodyConflict`) and items without a recognized
  /// [detectedBankFormat].
  bool get canConfirmFormatMismatch {
    if (!rejectionReason.isFormatMismatch) {
      return false;
    }
    final String? formatName = detectedBankFormat?.trim();
    if (formatName == null || formatName.isEmpty) {
      return false;
    }
    return SmsBankFormat.values.any(
      (SmsBankFormat format) => format.isKnown && format.name == formatName,
    );
  }

  /// Parses an untyped platform map, returning `null` if invalid.
  static RejectedIncomingQueueItem? tryFromMap(Object? raw) {
    if (raw is! Map<Object?, Object?>) {
      return null;
    }
    final Object? rawQueueId = raw['queueId'];
    final Object? rawSender = raw['sender'];
    final Object? rawCreatedAt = raw['createdAtMs'];
    if (rawQueueId is! int ||
        rawQueueId < 0 ||
        rawSender is! String ||
        rawCreatedAt is! int ||
        rawCreatedAt < 0) {
      return null;
    }
    final Object? rawReasonObj = raw['rejectionReason'];
    final String rawReason =
        rawReasonObj is String && rawReasonObj.trim().isNotEmpty
        ? rawReasonObj.trim()
        : NativeIncomingRejectionReason.unsupportedBankFormat.dbValue;
    final Object? rawBankFormat = raw['detectedBankFormat'];
    final String? bankFormat =
        rawBankFormat is String && rawBankFormat.trim().isNotEmpty
        ? rawBankFormat.trim()
        : null;
    final Object? rawRejectedAt = raw['rejectedAtMs'];
    final DateTime? rejectedAt = rawRejectedAt is int && rawRejectedAt >= 0
        ? DateTime.fromMillisecondsSinceEpoch(rawRejectedAt)
        : null;
    final NativeIncomingRejectionReason parsedReason =
        NativeIncomingRejectionReason.fromDbValue(rawReason);
    final Object? rawBodyObj = raw['rawBody'];
    final String? rawBody =
        parsedReason.isFormatMismatch &&
            rawBodyObj is String &&
            rawBodyObj.trim().isNotEmpty
        ? rawBodyObj.trim()
        : null;

    return RejectedIncomingQueueItem(
      queueId: rawQueueId,
      sender: rawSender.trim(),
      rejectionReason: parsedReason,
      rawRejectionReason: rawReason,
      detectedBankFormat: bankFormat,
      rawBody: rawBody,
      createdAt: DateTime.fromMillisecondsSinceEpoch(rawCreatedAt),
      rejectedAt: rejectedAt,
    );
  }
}

/// Live counts and failed-item summaries from `NativeIncomingSmsQueueDb`.
class NativeQueueDiagnostics {
  /// Creates an immutable [NativeQueueDiagnostics] snapshot.
  const NativeQueueDiagnostics({
    this.queuedIncomingCount = 0,
    this.processingIncomingCount = 0,
    this.failedIncomingCount = 0,
    this.rejectedIncomingCount = 0,
    this.queuedActionCount = 0,
    this.processingActionCount = 0,
    this.failedActionCount = 0,
    this.failedIncomingItems = const [],
    this.rejectedIncomingItems = const [],
    this.failedActionItems = const [],
  });

  /// Empty fallback diagnostics returned when unavailable or malformed.
  static const NativeQueueDiagnostics empty = NativeQueueDiagnostics();

  /// Incoming notifications awaiting claim or backoff retry.
  final int queuedIncomingCount;

  /// Incoming notifications currently held under a processing lease.
  final int processingIncomingCount;

  /// Incoming notifications that exhausted retries and need manual retry.
  final int failedIncomingCount;

  /// Incoming notifications parked in non-retryable `'rejected'` retention.
  final int rejectedIncomingCount;

  /// Notification actions awaiting execution or backoff retry.
  final int queuedActionCount;

  /// Notification actions currently held under a processing lease.
  final int processingActionCount;

  /// Notification actions that exhausted retries and need manual retry.
  final int failedActionCount;

  /// Details of failed incoming notifications.
  final List<FailedIncomingQueueItem> failedIncomingItems;

  /// Sanitized metadata for retained `'rejected'` incoming notifications.
  final List<RejectedIncomingQueueItem> rejectedIncomingItems;

  /// Details of failed notification actions.
  final List<FailedNativeActionItem> failedActionItems;

  /// Total items still queued or processing across both tables.
  int get totalPendingCount =>
      queuedIncomingCount +
      processingIncomingCount +
      queuedActionCount +
      processingActionCount;

  /// Total failed items requiring user visibility / retry.
  int get totalFailedCount => failedIncomingCount + failedActionCount;

  /// Whether any queue records failed permanently.
  bool get hasFailures => totalFailedCount > 0;

  /// Whether any incoming notifications are parked in `'rejected'` retention.
  bool get hasRejectedItems => rejectedIncomingCount > 0;

  /// Parses an untyped platform diagnostics map, returning [empty] if
  /// malformed.
  static NativeQueueDiagnostics fromMap(Object? raw) {
    if (raw is! Map<Object?, Object?>) {
      return empty;
    }

    int readNonNegInt(String key) {
      final Object? value = raw[key];
      return value is int && value >= 0 ? value : 0;
    }

    final List<FailedIncomingQueueItem> incomingFailed = [];
    final Object? rawIncoming = raw['failedIncomingItems'];
    if (rawIncoming is List<Object?>) {
      for (final Object? entry in rawIncoming) {
        final FailedIncomingQueueItem? parsed =
            FailedIncomingQueueItem.tryFromMap(entry);
        if (parsed != null) {
          incomingFailed.add(parsed);
        }
      }
    }

    final List<RejectedIncomingQueueItem> incomingRejected = [];
    final Object? rawRejected = raw['rejectedIncomingItems'];
    if (rawRejected is List<Object?>) {
      for (final Object? entry in rawRejected) {
        final RejectedIncomingQueueItem? parsed =
            RejectedIncomingQueueItem.tryFromMap(entry);
        if (parsed != null) {
          incomingRejected.add(parsed);
        }
      }
    }

    final List<FailedNativeActionItem> actionsFailed = [];
    final Object? rawActions = raw['failedActionItems'];
    if (rawActions is List<Object?>) {
      for (final Object? entry in rawActions) {
        final FailedNativeActionItem? parsed =
            FailedNativeActionItem.tryFromMap(entry);
        if (parsed != null) {
          actionsFailed.add(parsed);
        }
      }
    }

    return NativeQueueDiagnostics(
      queuedIncomingCount: readNonNegInt('queuedIncomingCount'),
      processingIncomingCount: readNonNegInt('processingIncomingCount'),
      failedIncomingCount: readNonNegInt('failedIncomingCount'),
      rejectedIncomingCount: readNonNegInt('rejectedIncomingCount'),
      queuedActionCount: readNonNegInt('queuedActionCount'),
      processingActionCount: readNonNegInt('processingActionCount'),
      failedActionCount: readNonNegInt('failedActionCount'),
      failedIncomingItems: List.unmodifiable(incomingFailed),
      rejectedIncomingItems: List.unmodifiable(incomingRejected),
      failedActionItems: List.unmodifiable(actionsFailed),
    );
  }
}

/// Pending UI navigation target captured from a notification tap on launch or
/// resume (`Review Details` or `View Details`).
class NativeNotificationNavigationIntent {
  /// Creates an immutable [NativeNotificationNavigationIntent].
  const NativeNotificationNavigationIntent({
    required this.action,
    required this.transactionId,
    this.notificationId,
    this.transaction,
  });

  /// Navigation action (`review` or `viewDetails`).
  final SmsConfirmationActionType action;

  /// Target pending SMS ID (`review`) or confirmed transaction ID
  /// (`viewDetails`).
  final String transactionId;

  /// Android notification ID to dismiss once UI renders the target screen.
  final int? notificationId;

  /// Optional reconstructed transaction payload from notification extras.
  final ParsedSmsTransaction? transaction;

  /// Attempts to reconstruct from an untyped platform map.
  static NativeNotificationNavigationIntent? tryFromMap(Object? raw) {
    if (raw is! Map<Object?, Object?>) {
      return null;
    }
    final SmsConfirmationActionType? action =
        SmsConfirmationActionType.tryFromWireValue(raw['action']);
    if (action != SmsConfirmationActionType.review &&
        action != SmsConfirmationActionType.viewDetails) {
      return null;
    }
    final Object? rawTxId = raw['transactionId'];
    if (rawTxId is! String || rawTxId.trim().isEmpty) {
      return null;
    }
    final Object? rawNotificationId = raw['notificationId'];
    if (rawNotificationId != null &&
        (rawNotificationId is! int || rawNotificationId <= 0)) {
      return null;
    }
    final int? notificationId = rawNotificationId as int?;

    return NativeNotificationNavigationIntent(
      action: action!,
      transactionId: rawTxId.trim(),
      notificationId: notificationId,
      transaction: ParsedSmsTransaction.tryFromMap(raw['transaction']),
    );
  }
}

/// Non-sensitive notification sender header record exposed only in debuggable
/// builds for carrier sender verification (never contains SMS body or raw
/// phone numbers).
class ObservedNotificationSenderHeader {
  /// Creates an immutable [ObservedNotificationSenderHeader].
  const ObservedNotificationSenderHeader({
    required this.rawSender,
    required this.normalizedSender,
    required this.packageName,
    required this.senderSource,
    required this.capturedAt,
    this.batchIndex = 1,
    this.batchCount = 1,
    this.isDuplicateKey = false,
    this.notificationChannelId,
    this.notificationCategory,
    this.deviceModel,
    this.androidVersion,
    this.androidSdkInt,
    this.observationCount = 1,
    this.contentCandidateFormat,
  });

  /// Captured notification sender label (phone numbers pre-redacted nativeside).
  final String rawSender;

  /// Canonical uppercase sender identifier matching `TrustedBankSenderRegistry`.
  final String normalizedSender;

  /// Source SMS app package name (e.g., Samsung Messages or Google Messages).
  final String packageName;

  /// Notification field that supplied [rawSender] (for example
  /// `'messaging_person'`, `'messaging_legacy'`, or `'notification_title'`).
  final String senderSource;

  /// Notification timestamp when captured.
  final DateTime capturedAt;

  /// 1-based payload position within a single `onNotificationPosted` snapshot.
  final int batchIndex;

  /// Total message payloads extracted in a single `onNotificationPosted` snapshot.
  final int batchCount;

  /// Whether `#dupN` disambiguation was applied for identical `(time, body)`
  /// entries within the same notification snapshot.
  final bool isDuplicateKey;

  /// Non-PII Android notification channel ID (API 26+), when available.
  final String? notificationChannelId;

  /// Non-PII Android notification category, when available.
  final String? notificationCategory;

  /// Non-PII device manufacturer/model label recorded only in debug diagnostics.
  final String? deviceModel;

  /// Android OS release version string (for example `'14'`), when available.
  final String? androidVersion;

  /// Android API SDK level (`Build.VERSION.SDK_INT`), when available.
  final int? androidSdkInt;

  /// Total debug session observations recorded for this sender/package/source.
  final int observationCount;

  /// Strictly non-authoritative candidate bank inferred only in debug workflows.
  ///
  /// Never establishes sender trust or enables Auto-Sync.
  final SmsBankFormat? contentCandidateFormat;

  /// Returns a copy with updated diagnostic metadata (such as attaching a
  /// non-authoritative [contentCandidateFormat] in debug workflows).
  ObservedNotificationSenderHeader copyWith({
    SmsBankFormat? contentCandidateFormat,
    int? observationCount,
  }) {
    return ObservedNotificationSenderHeader(
      rawSender: rawSender,
      normalizedSender: normalizedSender,
      packageName: packageName,
      senderSource: senderSource,
      capturedAt: capturedAt,
      batchIndex: batchIndex,
      batchCount: batchCount,
      isDuplicateKey: isDuplicateKey,
      notificationChannelId: notificationChannelId,
      notificationCategory: notificationCategory,
      deviceModel: deviceModel,
      androidVersion: androidVersion,
      androidSdkInt: androidSdkInt,
      observationCount: observationCount ?? this.observationCount,
      contentCandidateFormat:
          contentCandidateFormat ?? this.contentCandidateFormat,
    );
  }

  /// Reconstructs from a platform channel map, returning `null` if malformed.
  static ObservedNotificationSenderHeader? tryFromMap(Object? raw) {
    if (raw is! Map<Object?, Object?>) {
      return null;
    }
    final Object? rawSender = raw['rawSender'];
    final Object? normalizedSender = raw['normalizedSender'];
    final Object? packageName = raw['packageName'];
    final Object? senderSource = raw['senderSource'];
    final Object? capturedAtMs = raw['capturedAtMs'];
    if (rawSender is! String ||
        normalizedSender is! String ||
        packageName is! String ||
        senderSource is! String ||
        capturedAtMs is! int ||
        capturedAtMs < 0) {
      return null;
    }
    final Object? rawBatchCount = raw['batchCount'];
    final int batchCount = rawBatchCount is int && rawBatchCount >= 1
        ? rawBatchCount
        : 1;
    final Object? rawBatchIndex = raw['batchIndex'];
    final int batchIndex =
        rawBatchIndex is int &&
            rawBatchIndex >= 1 &&
            rawBatchIndex <= batchCount
        ? rawBatchIndex
        : 1;
    final Object? rawIsDup = raw['isDuplicateKey'];
    final bool isDuplicateKey = rawIsDup is bool ? rawIsDup : false;
    final Object? rawObsCount = raw['observationCount'];
    final int observationCount = rawObsCount is int && rawObsCount >= 1
        ? rawObsCount
        : 1;
    final Object? rawSdk = raw['androidSdkInt'];
    final int? androidSdkInt = rawSdk is int && rawSdk > 0 ? rawSdk : null;

    String? optionalTrimmedString(Object? value) {
      if (value is! String) {
        return null;
      }
      final String trimmed = value.trim();
      return trimmed.isEmpty ? null : trimmed;
    }

    SmsBankFormat? parseCandidate(Object? value) {
      if (value is! String) {
        return null;
      }
      final String trimmed = value.trim();
      for (final SmsBankFormat candidate in SmsBankFormat.values) {
        if (candidate.name == trimmed && candidate.isKnown) {
          return candidate;
        }
      }
      return null;
    }

    return ObservedNotificationSenderHeader(
      rawSender: rawSender.trim(),
      normalizedSender: normalizedSender.trim(),
      packageName: packageName.trim(),
      senderSource: senderSource.trim(),
      capturedAt: DateTime.fromMillisecondsSinceEpoch(capturedAtMs),
      batchIndex: batchIndex,
      batchCount: batchCount,
      isDuplicateKey: isDuplicateKey,
      notificationChannelId: optionalTrimmedString(
        raw['notificationChannelId'],
      ),
      notificationCategory: optionalTrimmedString(raw['notificationCategory']),
      deviceModel: optionalTrimmedString(raw['deviceModel']),
      androidVersion: optionalTrimmedString(raw['androidVersion']),
      androidSdkInt: androidSdkInt,
      observationCount: observationCount,
      contentCandidateFormat: parseCandidate(raw['contentCandidateFormat']),
    );
  }
}
