import 'package:drift/drift.dart';

import '../../domain/models/sms_sync_settings.dart';
import '../database/app_database.dart';

/// Persistence contract for singleton Dhare SMS synchronization settings.
abstract interface class SmsSyncSettingsRepository {
  /// Returns the persisted settings, creating default settings if absent.
  Future<SmsSyncSettings> getSettings();

  /// Persists [settings].
  Future<void> saveSettings(SmsSyncSettings settings);

  /// Updates `lastProcessedAt` and `updatedAt` timestamps.
  Future<void> updateLastProcessedAt(DateTime timestamp);
}

/// Drift/SQLite implementation of [SmsSyncSettingsRepository].
class DriftSmsSyncSettingsRepository implements SmsSyncSettingsRepository {
  /// Creates a [DriftSmsSyncSettingsRepository].
  DriftSmsSyncSettingsRepository({required this._database});

  final AppDatabase _database;

  @override
  Future<SmsSyncSettings> getSettings() async {
    final SmsSyncSettingEntry? existing =
        await (_database.select(_database.smsSyncSettingEntries)..where(
              (SmsSyncSettingEntries tbl) =>
                  tbl.id.equals(SmsSyncSettings.defaultId),
            ))
            .getSingleOrNull();
    if (existing != null) {
      return _fromEntry(existing);
    }

    final SmsSyncSettings defaults = SmsSyncSettings.defaults();
    await _database
        .into(_database.smsSyncSettingEntries)
        .insert(_toCompanion(defaults), mode: InsertMode.insertOrIgnore);
    final SmsSyncSettingEntry created =
        await (_database.select(_database.smsSyncSettingEntries)..where(
              (SmsSyncSettingEntries tbl) =>
                  tbl.id.equals(SmsSyncSettings.defaultId),
            ))
            .getSingle();
    return _fromEntry(created);
  }

  @override
  Future<void> saveSettings(SmsSyncSettings settings) async {
    await _database
        .into(_database.smsSyncSettingEntries)
        .insertOnConflictUpdate(_toCompanion(settings));
  }

  @override
  Future<void> updateLastProcessedAt(DateTime timestamp) async {
    await getSettings();
    final int millis = timestamp.millisecondsSinceEpoch;
    await (_database.update(_database.smsSyncSettingEntries)..where(
          (SmsSyncSettingEntries tbl) =>
              tbl.id.equals(SmsSyncSettings.defaultId),
        ))
        .write(
          SmsSyncSettingEntriesCompanion(
            lastProcessedAt: Value(millis),
            updatedAt: Value(millis),
          ),
        );
  }

  SmsSyncSettingEntriesCompanion _toCompanion(SmsSyncSettings settings) {
    return SmsSyncSettingEntriesCompanion.insert(
      id: settings.id,
      isEnabled: Value(settings.isEnabled),
      syncMode: Value(settings.syncMode.dbValue),
      minAutoSyncConfidence: Value(settings.minAutoSyncConfidence),
      bocEnabled: Value(settings.bocEnabled),
      showPostRecordAlerts: Value(settings.showPostRecordAlerts),
      rawSmsRetentionDays: const Value(
        SmsSyncSettings.fixedRawSmsRetentionDays,
      ),
      lastProcessedAt: Value(settings.lastProcessedAt?.millisecondsSinceEpoch),
      updatedAt: settings.updatedAt.millisecondsSinceEpoch,
    );
  }

  SmsSyncSettings _fromEntry(SmsSyncSettingEntry entry) {
    return SmsSyncSettings(
      id: entry.id,
      isEnabled: entry.isEnabled,
      syncMode: SmsSyncMode.fromDbValue(entry.syncMode),
      minAutoSyncConfidence: entry.minAutoSyncConfidence,
      bocEnabled: entry.bocEnabled,
      showPostRecordAlerts: entry.showPostRecordAlerts,
      rawSmsRetentionDays: SmsSyncSettings.fixedRawSmsRetentionDays,
      lastProcessedAt: entry.lastProcessedAt == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(entry.lastProcessedAt!),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(entry.updatedAt),
    );
  }
}

/// In-memory [SmsSyncSettingsRepository] for unit tests.
class InMemorySmsSyncSettingsRepository implements SmsSyncSettingsRepository {
  /// Creates an [InMemorySmsSyncSettingsRepository].
  InMemorySmsSyncSettingsRepository({SmsSyncSettings? initialSettings})
    : _settings = (initialSettings ?? SmsSyncSettings.defaults()).copyWith(
        rawSmsRetentionDays: SmsSyncSettings.fixedRawSmsRetentionDays,
      );

  SmsSyncSettings _settings;

  @override
  Future<SmsSyncSettings> getSettings() async => _settings;

  @override
  Future<void> saveSettings(SmsSyncSettings settings) async {
    _settings = settings.copyWith(
      rawSmsRetentionDays: SmsSyncSettings.fixedRawSmsRetentionDays,
    );
  }

  @override
  Future<void> updateLastProcessedAt(DateTime timestamp) async {
    _settings = _settings.copyWith(
      lastProcessedAt: timestamp,
      updatedAt: timestamp,
    );
  }
}
