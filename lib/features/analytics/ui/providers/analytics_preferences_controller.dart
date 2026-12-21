import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../data/notifications/daily_log_reminder_service.dart';
import '../../data/preferences/analytics_preferences_repository.dart';
import '../../data/sources/analytics_data_source.dart';
import '../../data/sources/drift_analytics_data_source.dart';
import '../../domain/models/analytics_preferences.dart';

/// Shared `ChangeNotifier` controller exposing the user's persisted
/// [AnalyticsPreferences] across all Analytics screens and PDF report exports.
class AnalyticsPreferencesController extends ChangeNotifier {
  /// Creates an [AnalyticsPreferencesController].
  AnalyticsPreferencesController({
    this._repository,
    this._reminderScheduler,
    AnalyticsPreferences? initialPreferences,
  }) : _preferences =
           initialPreferences ??
           AnalyticsPreferences.defaults(id: const Uuid().v4());

  AnalyticsPreferencesRepository? _repository;
  final DailyLogReminderScheduler? _reminderScheduler;
  AnalyticsPreferences _preferences;
  bool _isLoaded = false;
  bool _isSaving = false;
  bool _isDisposed = false;
  String? _errorMessage;

  DailyLogReminderScheduler get _resolvedScheduler =>
      _reminderScheduler ?? DailyLogReminderServiceProvider.instance;

  AnalyticsPreferencesRepository get _resolvedRepository {
    if (_repository != null) {
      return _repository!;
    }
    final AnalyticsDataSource source = AnalyticsDataSourceProvider.instance;
    if (source is DriftAnalyticsDataSource) {
      return _repository = DriftAnalyticsPreferencesRepository(
        database: source.database,
      );
    }
    return _repository = InMemoryAnalyticsPreferencesRepository(
      initial: _preferences,
    );
  }

  /// Active persisted customization preferences.
  AnalyticsPreferences get preferences => _preferences;

  /// Whether preferences have been loaded from SQLite at least once.
  bool get isLoaded => _isLoaded;

  /// Whether a save or reset write is currently in progress.
  bool get isSaving => _isSaving;

  /// Last storage error message, or `null` when healthy.
  String? get errorMessage => _errorMessage;

  /// Loads persisted preferences from Drift SQLite (idempotent unless
  /// [force] is `true`). Gracefully retains defaults if storage is unavailable.
  Future<AnalyticsPreferences> load({bool force = false}) async {
    if (_isLoaded && !force) {
      return _preferences;
    }
    try {
      final AnalyticsPreferences loaded = await _resolvedRepository
          .loadPreferences();
      _preferences = loaded;
      _isLoaded = true;
      _errorMessage = null;
      _notifySafe();
      if (loaded.dailyReminderEnabled) {
        unawaited(
          _resolvedScheduler.scheduleDailyReminder(
            hour: loaded.dailyReminderHour,
            minute: loaded.dailyReminderMinute,
          ),
        );
      }
      return loaded;
    } catch (error) {
      _errorMessage = 'Could not load saved analytics preferences: $error';
      _notifySafe();
      return _preferences;
    }
  }

  /// Persists [updated] preferences to Drift SQLite and notifies all listening
  /// Analytics screens and export views immediately.
  Future<AnalyticsPreferences> save(AnalyticsPreferences updated) async {
    _isSaving = true;
    _notifySafe();
    try {
      final AnalyticsPreferences stored = await _resolvedRepository
          .savePreferences(updated);
      _preferences = stored;
      _isLoaded = true;
      return stored;
    } finally {
      _isSaving = false;
      _notifySafe();
    }
  }

  /// Persists and schedules the Daily Log Reminder at [hour]:[minute] in local
  /// time. Reverts `dailyReminderEnabled` to `false` if the user denies OS or
  /// browser notification permission.
  Future<DailyLogReminderScheduleResult> setDailyLogReminder({
    required int hour,
    required int minute,
  }) async {
    final int safeHour = hour.clamp(0, 23);
    final int safeMinute = minute.clamp(0, 59);
    final AnalyticsPreferences updated = _preferences.copyWith(
      dailyReminderEnabled: true,
      dailyReminderHour: safeHour,
      dailyReminderMinute: safeMinute,
    );
    await save(updated);

    final DailyLogReminderScheduleResult result = await _resolvedScheduler
        .scheduleDailyReminder(hour: safeHour, minute: safeMinute);
    if (result.permissionDenied) {
      await save(updated.copyWith(dailyReminderEnabled: false));
    }
    return result;
  }

  /// Disables and cancels the Daily Log Reminder in both SQLite and the OS
  /// notification scheduler.
  Future<void> disableDailyLogReminder() async {
    final AnalyticsPreferences updated = _preferences.copyWith(
      dailyReminderEnabled: false,
    );
    await save(updated);
    await _resolvedScheduler.cancelDailyReminder();
  }

  /// Resets preferences back to FinPulse defaults in Drift SQLite.
  Future<AnalyticsPreferences> reset() async {
    _isSaving = true;
    _notifySafe();
    try {
      final AnalyticsPreferences defaults = await _resolvedRepository
          .resetPreferences();
      _preferences = defaults;
      _isLoaded = true;
      return defaults;
    } finally {
      _isSaving = false;
      _notifySafe();
    }
  }

  /// Replaces the backing repository (useful in tests).
  void overrideRepository(
    AnalyticsPreferencesRepository repository, {
    AnalyticsPreferences? initialPreferences,
  }) {
    _repository = repository;
    _isLoaded = false;
    if (initialPreferences != null) {
      _preferences = initialPreferences;
    }
    _notifySafe();
  }

  void _notifySafe() {
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }
}

/// Shared app-wide Analytics customization controller backed by the central
/// [AppDatabase] (`analytics_preferences` table).
final AnalyticsPreferencesController analyticsPreferencesController =
    AnalyticsPreferencesController();
