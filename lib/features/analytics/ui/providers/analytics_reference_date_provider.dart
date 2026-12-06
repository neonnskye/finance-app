import 'package:material_ui/material_ui.dart';

import '../../data/sources/analytics_data_source.dart';
import '../../data/sources/analytics_data_source_provider.dart';
import '../../domain/period.dart';

/// Injectable reference-date provider for all Analytics calculations and views
/// (Weekly, Monthly, Yearly, monthly bar chart, trend, prediction, and anomaly
/// detection).
///
/// Demo reference date taken from the mock dataset. Replace with DateTime.now()
/// when real data is connected.
class AnalyticsReferenceDateProvider extends ChangeNotifier {
  /// Creates an [AnalyticsReferenceDateProvider].
  AnalyticsReferenceDateProvider({
    this.useMockDatasetReferenceDate = true,
    DateTime? overrideUtc,
    this.fallbackClock,
  }) : _overrideUtc = overrideUtc?.toUtc();

  /// Demo reference date taken from the mock dataset. Replace with
  /// DateTime.now() when real data is connected.
  ///
  /// Flip this single flag to `false` once the real Drift data source is wired.
  bool useMockDatasetReferenceDate;

  /// Optional fallback clock used when no override or dataset date is available.
  final DateTime Function()? fallbackClock;
  DateTime? _overrideUtc;
  DateTime? _cachedResolvedUtc;

  /// Explicit override date (UTC), or `null` when resolved automatically.
  DateTime? get overrideUtc => _overrideUtc;

  /// Computes the reference UTC timestamp from [latestTransactionUtc] using
  /// Asia/Colombo (`UTC+05:30`) wall-clock rules:
  /// - If [latestTransactionUtc] falls on the exact last day of its Colombo
  ///   month, returns the 1st day of the NEXT Colombo month (`00:00+05:30` in
  ///   UTC) so the final month counts as a complete month for prediction.
  /// - Otherwise returns [latestTransactionUtc] unchanged.
  static DateTime referenceDateForLatestUtc(DateTime latestTransactionUtc) {
    final DateTime utc = latestTransactionUtc.toUtc();
    final DateTime colombo = PeriodHelper.toColomboWall(utc);
    final int lastDayOfMonth = DateTime.utc(
      colombo.year,
      colombo.month + 1,
      0,
    ).day;
    if (colombo.day == lastDayOfMonth) {
      return PeriodHelper.monthRange(colombo.year, colombo.month + 1).startUtc;
    }
    return utc;
  }

  /// Resolves the active analytics reference date (UTC).
  Future<DateTime> resolve({AnalyticsDataSource? dataSource}) async {
    final DateTime? forced = _overrideUtc;
    if (forced != null) {
      return forced;
    }

    if (useMockDatasetReferenceDate) {
      final AnalyticsDataSource source =
          dataSource ?? AnalyticsDataSourceProvider.instance;
      final DateTime? latestUtc = await source.getLatestTransactionDateUtc();
      if (latestUtc != null) {
        final DateTime resolved = referenceDateForLatestUtc(latestUtc);
        _cachedResolvedUtc = resolved;
        return resolved;
      }
    }

    return _fallbackUtc();
  }

  /// Synchronous reference timestamp used by legacy view models so no widget or
  /// view model calls `DateTime.now()` directly.
  DateTime currentSync() {
    return _overrideUtc ?? _cachedResolvedUtc ?? _fallbackUtc();
  }

  /// Injects a deterministic reference date (UTC) and notifies listeners.
  void override(DateTime referenceUtc) {
    _overrideUtc = referenceUtc.toUtc();
    notifyListeners();
  }

  /// Clears any override and cached dataset reference date.
  void reset() {
    _overrideUtc = null;
    _cachedResolvedUtc = null;
    notifyListeners();
  }

  DateTime _fallbackUtc() {
    final DateTime Function()? clock = fallbackClock;
    if (clock != null) {
      return clock().toUtc();
    }
    // Demo reference date taken from the mock dataset. Replace with
    // DateTime.now() when real data is connected.
    return DateTime.now().toUtc();
  }
}

/// Shared singleton reference-date provider for the Analytics module.
///
/// Demo reference date taken from the mock dataset. Replace with DateTime.now()
/// when real data is connected.
final AnalyticsReferenceDateProvider analyticsReferenceDateProvider =
    AnalyticsReferenceDateProvider();
