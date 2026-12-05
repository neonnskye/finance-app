import '../../domain/models/analytics_goal.dart';
import '../../domain/models/analytics_transaction.dart';

/// Read-only data contract consumed by all FinPulse Analytics screens.
///
/// Screens and ViewModels never hardcode dummy values; they depend strictly on
/// this interface so real Drift repositories can be swapped in without UI
/// changes.
abstract interface class AnalyticsDataSource {
  /// Returns the user's primary currency code (for example, `'LKR'`).
  Future<String> getPrimaryCurrencyCode();

  /// Returns active transactions in `[startUtc, endUtc]` matching [currencyCode].
  Future<List<AnalyticsTransaction>> getTransactions({
    required DateTime startUtc,
    required DateTime endUtc,
    required String currencyCode,
  });

  /// Returns all available income and expense categories.
  Future<List<AnalyticsCategory>> getCategories();

  /// Returns optional category budget limits keyed by `categoryId` in integer
  /// minor units for [currencyCode].
  Future<Map<String, int>> getCategoryBudgetsMinor({
    required String currencyCode,
  });

  /// Returns all active savings goals in [currencyCode].
  Future<List<AnalyticsGoal>> getGoals({required String currencyCode});

  /// Returns goal contributions in `[startUtc, endUtc]` matching [currencyCode].
  Future<List<AnalyticsGoalContribution>> getGoalContributions({
    required DateTime startUtc,
    required DateTime endUtc,
    required String currencyCode,
  });
}

/// Default empty implementation that supplies no dummy data.
///
/// Used when an analytics screen is rendered standalone before live
/// repositories are connected.
class EmptyAnalyticsDataSource implements AnalyticsDataSource {
  /// Creates an [EmptyAnalyticsDataSource].
  const EmptyAnalyticsDataSource({this.currencyCode = 'LKR'});

  /// Currency code label displayed for empty zero states.
  final String currencyCode;

  @override
  Future<String> getPrimaryCurrencyCode() async => currencyCode;

  @override
  Future<List<AnalyticsTransaction>> getTransactions({
    required DateTime startUtc,
    required DateTime endUtc,
    required String currencyCode,
  }) async => const [];

  @override
  Future<List<AnalyticsCategory>> getCategories() async => const [];

  @override
  Future<Map<String, int>> getCategoryBudgetsMinor({
    required String currencyCode,
  }) async => const {};

  @override
  Future<List<AnalyticsGoal>> getGoals({required String currencyCode}) async =>
      const [];

  @override
  Future<List<AnalyticsGoalContribution>> getGoalContributions({
    required DateTime startUtc,
    required DateTime endUtc,
    required String currencyCode,
  }) async => const [];
}
