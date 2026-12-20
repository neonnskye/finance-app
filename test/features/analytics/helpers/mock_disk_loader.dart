import 'dart:convert';
import 'dart:io';

import 'package:finance_app/features/analytics/data/sources/mock_analytics_data_source.dart';

/// Reads JSON files directly from disk so pure unit tests do not require
/// `TestWidgetsFlutterBinding` or the Flutter asset bundle.
Future<String> loadMockJsonFromDisk(String assetPath) async {
  return File(assetPath).readAsStringSync();
}

/// Creates a [MockAnalyticsDataSource] backed by `assets/mock/*.json` on disk.
MockAnalyticsDataSource createDiskMockDataSource({
  bool useSyntheticGoalSavings = includeSyntheticGoalSavings,
}) {
  return MockAnalyticsDataSource(
    loadString: loadMockJsonFromDisk,
    useSyntheticGoalSavings: useSyntheticGoalSavings,
  );
}

/// Loads and decodes `assets/mock/expected_results.json` from disk.
Future<Map<String, Object?>> loadExpectedResults() async {
  final String raw = await loadMockJsonFromDisk(
    'assets/mock/expected_results.json',
  );
  return jsonDecode(raw) as Map<String, Object?>;
}
