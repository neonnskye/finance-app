/// Immutable representation of an incoming Android notification that may
/// contain a bank SMS alert, optionally carrying native staging queue metadata.
class IncomingSmsNotification {
  /// Creates an immutable [IncomingSmsNotification].
  ///
  /// [notificationKey], [packageName], and [body] must not be empty.
  const IncomingSmsNotification({
    required this.notificationKey,
    required this.packageName,
    required this.sender,
    required this.body,
    required this.receivedAt,
    this.senderSource,
    this.queueId,
    this.exactFingerprint,
    this.messageTimestamp,
    this.postTime,
    this.attemptCount = 0,
    this.createdAt,
  }) : assert(notificationKey != '', 'notificationKey must not be empty'),
       assert(packageName != '', 'packageName must not be empty'),
       assert(body != '', 'body must not be empty');

  /// System notification key from Android `StatusBarNotification`.
  final String notificationKey;

  /// Package name of the app that posted the notification.
  final String packageName;

  /// Sender title extracted from the notification (may be empty if omitted).
  final String sender;

  /// Optional Android notification field source for [sender] (for example,
  /// `'messaging_person'`, `'messaging_legacy'`, or `'notification_title'`).
  final String? senderSource;

  /// Full notification message text.
  final String body;

  /// Effective timestamp for display/occurrence fallback.
  final DateTime receivedAt;

  /// Row ID in Android's `incoming_notification_queue` table, when claimed from
  /// persistent native storage.
  final int? queueId;

  /// Deterministic native SHA-256 fingerprint, if supplied by Android.
  final String? exactFingerprint;

  /// Per-message timestamp extracted from `MessagingStyle`, when present.
  final DateTime? messageTimestamp;

  /// System status-bar notification post time (`StatusBarNotification.postTime`).
  final DateTime? postTime;

  /// Prior failed/recovered processing attempt count in the native queue.
  final int attemptCount;

  /// Timestamp when Android persisted this row in `incoming_notification_queue`.
  final DateTime? createdAt;

  /// Whether this notification came from Android's persistent staging queue.
  bool get isFromNativeQueue => queueId != null && queueId! > 0;

  /// Effective timestamp preferring [messageTimestamp] over [postTime] and
  /// [receivedAt].
  DateTime get effectiveTimestamp => messageTimestamp ?? postTime ?? receivedAt;

  /// Attempts to parse an [IncomingSmsNotification] from an untyped platform
  /// payload.
  ///
  /// Returns `null` if [raw] is not a map, is missing required fields, contains
  /// blank required strings, or has an invalid timestamp.
  static IncomingSmsNotification? tryFromMap(Object? raw) {
    if (raw is! Map<Object?, Object?>) {
      return null;
    }

    final String? notificationKey = _readNonEmptyString(raw['notificationKey']);
    final String? packageName = _readNonEmptyString(raw['packageName']);
    final String? body = _readNonEmptyString(raw['body']);
    final DateTime? messageTimestamp = _readTimestamp(
      raw['messageTimestampMs'],
    );
    final DateTime? postTime = _readTimestamp(raw['postTimeMs']);
    final DateTime? receivedAt =
        _readTimestamp(raw['receivedAt']) ?? messageTimestamp ?? postTime;

    if (notificationKey == null ||
        packageName == null ||
        body == null ||
        receivedAt == null) {
      return null;
    }

    final Object? rawSender = raw['sender'];
    if (rawSender != null && rawSender is! String) {
      return null;
    }
    final String sender = rawSender is String ? rawSender.trim() : '';

    final String? senderSource = _readNonEmptyString(raw['senderSource']);
    final Object? rawQueueId = raw['queueId'];
    final int? queueId = rawQueueId is int && rawQueueId >= 0
        ? rawQueueId
        : null;
    final String? exactFingerprint = _readNonEmptyString(
      raw['exactFingerprint'],
    );
    final Object? rawAttemptCount = raw['attemptCount'];
    final int attemptCount = rawAttemptCount is int && rawAttemptCount >= 0
        ? rawAttemptCount
        : 0;
    final DateTime? createdAt = _readTimestamp(raw['createdAtMs']);

    return IncomingSmsNotification(
      notificationKey: notificationKey,
      packageName: packageName,
      sender: sender,
      body: body,
      receivedAt: receivedAt,
      senderSource: senderSource,
      queueId: queueId,
      exactFingerprint: exactFingerprint,
      messageTimestamp: messageTimestamp,
      postTime: postTime,
      attemptCount: attemptCount,
      createdAt: createdAt,
    );
  }

  static String? _readNonEmptyString(Object? value) {
    if (value is! String) {
      return null;
    }
    final String trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static DateTime? _readTimestamp(Object? value) {
    if (value is int) {
      if (value < 0) {
        return null;
      }
      return DateTime.fromMillisecondsSinceEpoch(value);
    }
    if (value is String) {
      return DateTime.tryParse(value.trim());
    }
    return null;
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    return other is IncomingSmsNotification &&
        other.notificationKey == notificationKey &&
        other.packageName == packageName &&
        other.sender == sender &&
        other.senderSource == senderSource &&
        other.body == body &&
        other.receivedAt == receivedAt &&
        other.queueId == queueId &&
        other.exactFingerprint == exactFingerprint &&
        other.messageTimestamp == messageTimestamp &&
        other.postTime == postTime &&
        other.attemptCount == attemptCount &&
        other.createdAt == createdAt;
  }

  @override
  int get hashCode => Object.hash(
    notificationKey,
    packageName,
    sender,
    senderSource,
    body,
    receivedAt,
    queueId,
    exactFingerprint,
    messageTimestamp,
    postTime,
    attemptCount,
    createdAt,
  );

  @override
  String toString() {
    return 'IncomingSmsNotification('
        'notificationKey: $notificationKey, '
        'packageName: $packageName, '
        'sender: $sender, '
        'receivedAt: $receivedAt, '
        'queueId: $queueId)';
  }
}
