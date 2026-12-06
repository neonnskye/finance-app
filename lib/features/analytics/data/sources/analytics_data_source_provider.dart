import 'analytics_data_source.dart';
import 'mock_analytics_data_source.dart';

/// Single entry point providing the active [AnalyticsDataSource].
///
/// Swap [MockAnalyticsDataSource] for `DriftAnalyticsDataSource` here in ONE
/// line once the real Drift transaction tables are ready.
abstract final class AnalyticsDataSourceProvider {
  static AnalyticsDataSource? _instance;

  /// Shared [AnalyticsDataSource] instance used by Analytics providers.
  static AnalyticsDataSource get instance =>
      _instance ??= MockAnalyticsDataSource();

  /// Replaces the shared data source (useful for testing or swapping to Drift).
  static void override(AnalyticsDataSource source) {
    _instance = source;
  }

  /// Resets the shared instance back to the default data source.
  static void reset() {
    _instance = null;
  }
}
