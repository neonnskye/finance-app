import '../models/account_model.dart';
import '../models/category_model.dart';
import '../models/expense_entry.dart';
import '../models/goal_model.dart';
import '../models/income_entry.dart';
import 'mock_analytics_data_source.dart';

/// Read-only data-source contract for the FinPulse Analytics backend.
///
/// Date ranges use UTC timestamps where [fromUtc] is **inclusive** and
/// [toUtc] is **exclusive** (`fromUtc <= timestamp < toUtc`).
abstract class AnalyticsDataSource {
  /// Returns income entries with `fromUtc <= receivedAt < toUtc`, sorted by
  /// `receivedAt` ascending.
  Future<List<IncomeEntry>> getIncome(DateTime fromUtc, DateTime toUtc);

  /// Returns expense entries (including `goal_savings` rows) with
  /// `fromUtc <= spentAt < toUtc`, sorted by `spentAt` ascending.
  Future<List<ExpenseEntry>> getExpenses(DateTime fromUtc, DateTime toUtc);

  /// Returns all savings goals.
  Future<List<GoalModel>> getGoals();

  /// Returns all transaction categories.
  Future<List<CategoryModel>> getCategories();

  /// Returns all accounts.
  Future<List<AccountModel>> getAccounts();

  /// Returns the latest transaction timestamp (UTC) across income and expenses,
  /// or `null` when no transactions exist.
  Future<DateTime?> getLatestTransactionDateUtc();
}

/// Single entry point providing the active [AnalyticsDataSource].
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
