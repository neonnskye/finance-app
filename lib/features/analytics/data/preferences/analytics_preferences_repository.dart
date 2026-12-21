import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../../data/database/app_database.dart';
import '../../domain/models/analytics_preferences.dart';
import '../../domain/period.dart';

/// Persistence contract for FinPulse Analytics customization preferences.
abstract interface class AnalyticsPreferencesRepository {
  /// Loads the persisted [AnalyticsPreferences], seeding default preferences
  /// with a UUID v4 key and UTC timestamps on first access.
  Future<AnalyticsPreferences> loadPreferences();

  /// Persists updated [preferences] and returns the stored record with an
  /// updated UTC timestamp.
  Future<AnalyticsPreferences> savePreferences(
    AnalyticsPreferences preferences,
  );

  /// Resets customization back to FinPulse defaults while preserving the
  /// record's UUID primary key.
  Future<AnalyticsPreferences> resetPreferences();

  /// Streams live preference updates whenever saved or reset.
  Stream<AnalyticsPreferences> watchPreferences();
}

/// Local Drift (SQLite) implementation of [AnalyticsPreferencesRepository]
/// backed by the central [AppDatabase] (`analytics_preferences` table).
///
/// Uses UUID v4 primary keys and UTC integer epoch timestamps (`created_at_utc`,
/// `updated_at_utc`), with zero float money columns.
class DriftAnalyticsPreferencesRepository
    implements AnalyticsPreferencesRepository {
  /// Creates a [DriftAnalyticsPreferencesRepository] using the shared
  /// [_database].
  DriftAnalyticsPreferencesRepository({
    required this._database,
    this._uuid = const Uuid(),
    this._clock,
  });

  final AppDatabase _database;
  final Uuid _uuid;
  final DateTime Function()? _clock;

  DateTime _nowUtc() => (_clock?.call() ?? DateTime.now()).toUtc();

  @override
  Future<AnalyticsPreferences> loadPreferences() async {
    final AnalyticsPreferenceEntry? row = await _selectSingleRow();
    if (row != null) {
      return _fromRow(row);
    }

    final AnalyticsPreferences initial = AnalyticsPreferences.defaults(
      id: _uuid.v4(),
      nowUtc: _nowUtc(),
    );
    await _upsert(initial);
    return initial;
  }

  @override
  Future<AnalyticsPreferences> savePreferences(
    AnalyticsPreferences preferences,
  ) async {
    final DateTime nowUtc = _nowUtc();
    final AnalyticsPreferenceEntry? existing = await _selectSingleRow();
    final String resolvedId =
        existing?.id ??
        (preferences.id.trim().isEmpty ? _uuid.v4() : preferences.id);
    final DateTime createdUtc = existing == null
        ? preferences.createdAtUtc.toUtc()
        : DateTime.fromMillisecondsSinceEpoch(
            existing.createdAtUtc,
            isUtc: true,
          );
    final List<DashboardWidgetId> safeWidgets =
        preferences.visibleWidgets.isEmpty
        ? DashboardWidgetId.defaultOrder
        : List<DashboardWidgetId>.unmodifiable(preferences.visibleWidgets);

    final AnalyticsPreferences toStore = preferences.copyWith(
      id: resolvedId,
      visibleWidgets: safeWidgets,
      dailyReminderHour: preferences.dailyReminderHour.clamp(0, 23),
      dailyReminderMinute: preferences.dailyReminderMinute.clamp(0, 59),
      createdAtUtc: createdUtc,
      updatedAtUtc: nowUtc,
    );
    await _upsert(toStore);
    return toStore;
  }

  @override
  Future<AnalyticsPreferences> resetPreferences() async {
    final AnalyticsPreferenceEntry? existing = await _selectSingleRow();
    final DateTime nowUtc = _nowUtc();
    final String id = existing?.id ?? _uuid.v4();
    final DateTime createdUtc = existing == null
        ? nowUtc
        : DateTime.fromMillisecondsSinceEpoch(
            existing.createdAtUtc,
            isUtc: true,
          );
    final AnalyticsPreferences defaults = AnalyticsPreferences.defaults(
      id: id,
      nowUtc: nowUtc,
    ).copyWith(createdAtUtc: createdUtc, updatedAtUtc: nowUtc);
    await _upsert(defaults);
    return defaults;
  }

  @override
  Stream<AnalyticsPreferences> watchPreferences() {
    return (_database.select(_database.analyticsPreferenceEntries)
          ..orderBy([
            (AnalyticsPreferenceEntries tbl) =>
                OrderingTerm.asc(tbl.createdAtUtc),
          ])
          ..limit(1))
        .watchSingleOrNull()
        .map((AnalyticsPreferenceEntry? row) {
          if (row == null) {
            return AnalyticsPreferences.defaults(
              id: _uuid.v4(),
              nowUtc: _nowUtc(),
            );
          }
          return _fromRow(row);
        });
  }

  Future<AnalyticsPreferenceEntry?> _selectSingleRow() {
    return (_database.select(_database.analyticsPreferenceEntries)
          ..orderBy([
            (AnalyticsPreferenceEntries tbl) =>
                OrderingTerm.asc(tbl.createdAtUtc),
          ])
          ..limit(1))
        .getSingleOrNull();
  }

  Future<void> _upsert(AnalyticsPreferences prefs) {
    final String widgetsJson = jsonEncode(
      prefs.visibleWidgets.map((DashboardWidgetId w) => w.id).toList(),
    );
    return _database
        .into(_database.analyticsPreferenceEntries)
        .insertOnConflictUpdate(
          AnalyticsPreferenceEntriesCompanion.insert(
            id: prefs.id,
            mainChartStyle: Value(prefs.mainChartStyle.id),
            defaultPeriod: Value(prefs.defaultPeriod.name),
            subOverallChartStyle: Value(prefs.subOverallChartStyle.id),
            subCategoryChartStyle: Value(prefs.subCategoryChartStyle.id),
            visibleWidgetsJson: widgetsJson,
            dailyReminderEnabled: Value(prefs.dailyReminderEnabled),
            dailyReminderHour: Value(prefs.dailyReminderHour.clamp(0, 23)),
            dailyReminderMinute: Value(prefs.dailyReminderMinute.clamp(0, 59)),
            createdAtUtc: prefs.createdAtUtc.toUtc().millisecondsSinceEpoch,
            updatedAtUtc: prefs.updatedAtUtc.toUtc().millisecondsSinceEpoch,
          ),
        );
  }

  AnalyticsPreferences _fromRow(AnalyticsPreferenceEntry row) {
    final PeriodType period = switch (row.defaultPeriod.trim().toLowerCase()) {
      'week' => PeriodType.week,
      'year' => PeriodType.year,
      _ => PeriodType.month,
    };

    final List<DashboardWidgetId> parsedWidgets = _decodeWidgets(
      row.visibleWidgetsJson,
    );

    return AnalyticsPreferences(
      id: row.id,
      mainChartStyle: AnalyticsChartStyle.fromId(
        row.mainChartStyle,
        fallback: AnalyticsChartStyle.bar,
      ),
      defaultPeriod: period,
      subOverallChartStyle: AnalyticsChartStyle.fromId(
        row.subOverallChartStyle,
        fallback: AnalyticsChartStyle.line,
      ),
      subCategoryChartStyle: AnalyticsChartStyle.fromId(
        row.subCategoryChartStyle,
        fallback: AnalyticsChartStyle.bar,
      ),
      visibleWidgets: parsedWidgets.isEmpty
          ? DashboardWidgetId.defaultOrder
          : List<DashboardWidgetId>.unmodifiable(parsedWidgets),
      dailyReminderEnabled: row.dailyReminderEnabled,
      dailyReminderHour: row.dailyReminderHour.clamp(0, 23),
      dailyReminderMinute: row.dailyReminderMinute.clamp(0, 59),
      createdAtUtc: DateTime.fromMillisecondsSinceEpoch(
        row.createdAtUtc,
        isUtc: true,
      ),
      updatedAtUtc: DateTime.fromMillisecondsSinceEpoch(
        row.updatedAtUtc,
        isUtc: true,
      ),
    );
  }

  static List<DashboardWidgetId> _decodeWidgets(String rawJson) {
    try {
      final Object? decoded = jsonDecode(rawJson);
      if (decoded is! List<Object?>) {
        return DashboardWidgetId.defaultOrder;
      }
      final List<DashboardWidgetId> result = <DashboardWidgetId>[];
      for (final Object? entry in decoded) {
        if (entry is String) {
          final DashboardWidgetId? id = DashboardWidgetId.tryFromId(entry);
          if (id != null && !result.contains(id)) {
            result.add(id);
          }
        }
      }
      return result.isEmpty ? DashboardWidgetId.defaultOrder : result;
    } catch (_) {
      return DashboardWidgetId.defaultOrder;
    }
  }
}

/// Lightweight in-memory [AnalyticsPreferencesRepository] for deterministic
/// widget tests without touching SQLite disk storage.
class InMemoryAnalyticsPreferencesRepository
    implements AnalyticsPreferencesRepository {
  /// Creates an [InMemoryAnalyticsPreferencesRepository].
  InMemoryAnalyticsPreferencesRepository({
    AnalyticsPreferences? initial,
    Uuid uuid = const Uuid(),
    DateTime Function()? clock,
  }) : _uuid = uuid,
       _clock = clock,
       _current =
           initial ??
           AnalyticsPreferences.defaults(
             id: uuid.v4(),
             nowUtc: (clock?.call() ?? DateTime.now()).toUtc(),
           );

  final Uuid _uuid;
  final DateTime Function()? _clock;
  AnalyticsPreferences _current;

  @override
  Future<AnalyticsPreferences> loadPreferences() async => _current;

  @override
  Future<AnalyticsPreferences> savePreferences(
    AnalyticsPreferences preferences,
  ) async {
    final DateTime nowUtc = (_clock?.call() ?? DateTime.now()).toUtc();
    _current = preferences.copyWith(
      id: _current.id,
      createdAtUtc: _current.createdAtUtc,
      updatedAtUtc: nowUtc,
    );
    return _current;
  }

  @override
  Future<AnalyticsPreferences> resetPreferences() async {
    final DateTime nowUtc = (_clock?.call() ?? DateTime.now()).toUtc();
    _current = AnalyticsPreferences.defaults(
      id: _current.id.isEmpty ? _uuid.v4() : _current.id,
      nowUtc: nowUtc,
    ).copyWith(createdAtUtc: _current.createdAtUtc, updatedAtUtc: nowUtc);
    return _current;
  }

  @override
  Stream<AnalyticsPreferences> watchPreferences() =>
      Stream<AnalyticsPreferences>.value(_current);
}
