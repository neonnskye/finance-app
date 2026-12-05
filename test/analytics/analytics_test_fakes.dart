import 'package:finance_app/features/analytics/data/datasources/analytics_data_source.dart';
import 'package:finance_app/features/analytics/domain/models/analytics_goal.dart';
import 'package:finance_app/features/analytics/domain/models/analytics_transaction.dart';

/// Test-only fake implementation of [AnalyticsDataSource].
///
/// Lives strictly inside `test/` so production UI code never embeds dummy data.
class FakeAnalyticsDataSource implements AnalyticsDataSource {
  /// Creates a [FakeAnalyticsDataSource].
  const FakeAnalyticsDataSource({
    this.currencyCode = 'LKR',
    this.transactions = const [],
    this.categories = const [],
    this.categoryBudgetsMinor = const {},
    this.goals = const [],
    this.goalContributions = const [],
  });

  final String currencyCode;
  final List<AnalyticsTransaction> transactions;
  final List<AnalyticsCategory> categories;
  final Map<String, int> categoryBudgetsMinor;
  final List<AnalyticsGoal> goals;
  final List<AnalyticsGoalContribution> goalContributions;

  @override
  Future<String> getPrimaryCurrencyCode() async => currencyCode;

  @override
  Future<List<AnalyticsTransaction>> getTransactions({
    required DateTime startUtc,
    required DateTime endUtc,
    required String currencyCode,
  }) async {
    final int startMs = startUtc.millisecondsSinceEpoch;
    final int endMs = endUtc.millisecondsSinceEpoch;
    return transactions
        .where(
          (AnalyticsTransaction tx) =>
              tx.currencyCode.toUpperCase() == currencyCode.toUpperCase() &&
              tx.occurredAtUtcMs >= startMs &&
              tx.occurredAtUtcMs <= endMs,
        )
        .toList(growable: false);
  }

  @override
  Future<List<AnalyticsCategory>> getCategories() async => categories;

  @override
  Future<Map<String, int>> getCategoryBudgetsMinor({
    required String currencyCode,
  }) async => categoryBudgetsMinor;

  @override
  Future<List<AnalyticsGoal>> getGoals({required String currencyCode}) async {
    return goals
        .where(
          (AnalyticsGoal goal) =>
              goal.currencyCode.toUpperCase() == currencyCode.toUpperCase(),
        )
        .toList(growable: false);
  }

  @override
  Future<List<AnalyticsGoalContribution>> getGoalContributions({
    required DateTime startUtc,
    required DateTime endUtc,
    required String currencyCode,
  }) async {
    final int startMs = startUtc.millisecondsSinceEpoch;
    final int endMs = endUtc.millisecondsSinceEpoch;
    return goalContributions
        .where(
          (AnalyticsGoalContribution c) =>
              c.currencyCode.toUpperCase() == currencyCode.toUpperCase() &&
              c.contributedAtUtcMs >= startMs &&
              c.contributedAtUtcMs <= endMs,
        )
        .toList(growable: false);
  }
}

/// Deterministic test clock pinned to October 15, 2026.
DateTime fixedAnalyticsClock() => DateTime(2026, 10, 15, 12);

/// Converts a local calendar date into UTC epoch milliseconds for test records.
int utcMsForLocalDate(int year, int month, int day) {
  return DateTime(year, month, day, 12).toUtc().millisecondsSinceEpoch;
}
