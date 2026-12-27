/// Synchronization mode for incoming bank SMS notifications.
enum SmsSyncMode {
  review(dbValue: 'review'),
  autoSync(dbValue: 'auto_sync');

  const SmsSyncMode({required this.dbValue});

  /// Canonical SQLite column value.
  final String dbValue;

  /// Resolves an [SmsSyncMode] from its stored [dbValue].
  static SmsSyncMode fromDbValue(String raw) {
    for (final SmsSyncMode value in SmsSyncMode.values) {
      if (value.dbValue == raw) {
        return value;
      }
    }
    return SmsSyncMode.review;
  }
}

/// Persistent settings controlling Dhare SMS synchronization.
class SmsSyncSettings {
  /// Enforced fixed retention window in days for raw SMS payloads and expired
  /// incoming queue records.
  static const int fixedRawSmsRetentionDays = 7;

  /// Enforced fixed retention duration matching [fixedRawSmsRetentionDays].
  static const Duration fixedRawSmsRetention = Duration(
    days: fixedRawSmsRetentionDays,
  );

  /// Creates an immutable [SmsSyncSettings] record.
  const SmsSyncSettings({
    this.id = defaultId,
    this.isEnabled = false,
    this.syncMode = SmsSyncMode.review,
    this.minAutoSyncConfidence = 0.85,
    this.bocEnabled = true,
    this.showPostRecordAlerts = true,
    this.rawSmsRetentionDays = fixedRawSmsRetentionDays,
    this.lastProcessedAt,
    required this.updatedAt,
  });

  /// Creates default settings stamped at [now].
  factory SmsSyncSettings.defaults({DateTime? now}) {
    return SmsSyncSettings(updatedAt: now ?? DateTime.now());
  }

  /// Singleton primary key used in `sms_sync_settings`.
  static const String defaultId = 'default';

  /// Row identifier (`'default'`).
  final String id;

  /// Master synchronization toggle.
  final bool isEnabled;

  /// Active processing mode (`review` or `auto_sync`).
  final SmsSyncMode syncMode;

  /// Minimum parser confidence required for Auto-Sync recording.
  final double minAutoSyncConfidence;

  /// Whether Bank of Ceylon (BOC) alerts are enabled.
  final bool bocEnabled;

  /// Whether `"Transaction Added"` alerts are shown in Auto-Sync mode.
  final bool showPostRecordAlerts;

  /// Retention window in days before resolved raw SMS text is scrubbed.
  final int rawSmsRetentionDays;

  /// Timestamp of the last processed incoming SMS, if any.
  final DateTime? lastProcessedAt;

  /// Timestamp when these settings were last modified.
  final DateTime updatedAt;

  /// Returns a copy with updated fields.
  SmsSyncSettings copyWith({
    String? id,
    bool? isEnabled,
    SmsSyncMode? syncMode,
    double? minAutoSyncConfidence,
    bool? bocEnabled,
    bool? showPostRecordAlerts,
    int? rawSmsRetentionDays,
    DateTime? lastProcessedAt,
    bool clearLastProcessedAt = false,
    DateTime? updatedAt,
  }) {
    return SmsSyncSettings(
      id: id ?? this.id,
      isEnabled: isEnabled ?? this.isEnabled,
      syncMode: syncMode ?? this.syncMode,
      minAutoSyncConfidence:
          minAutoSyncConfidence ?? this.minAutoSyncConfidence,
      bocEnabled: bocEnabled ?? this.bocEnabled,
      showPostRecordAlerts: showPostRecordAlerts ?? this.showPostRecordAlerts,
      rawSmsRetentionDays: rawSmsRetentionDays ?? this.rawSmsRetentionDays,
      lastProcessedAt: clearLastProcessedAt
          ? null
          : (lastProcessedAt ?? this.lastProcessedAt),
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
