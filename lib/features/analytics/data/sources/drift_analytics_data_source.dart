import '../models/account_model.dart';
import '../models/category_model.dart';
import '../models/expense_entry.dart';
import '../models/goal_model.dart';
import '../models/income_entry.dart';
import 'analytics_data_source.dart';

/// Placeholder Drift implementation until the real shared Drift transaction
/// tables are added.
class DriftAnalyticsDataSource implements AnalyticsDataSource {
  /// Creates a [DriftAnalyticsDataSource].
  const DriftAnalyticsDataSource();

  static const String _message =
      'Waiting for the real Drift transaction tables';

  @override
  Future<List<IncomeEntry>> getIncome(DateTime fromUtc, DateTime toUtc) {
    throw UnimplementedError(_message);
  }

  @override
  Future<List<ExpenseEntry>> getExpenses(DateTime fromUtc, DateTime toUtc) {
    throw UnimplementedError(_message);
  }

  @override
  Future<List<GoalModel>> getGoals() {
    throw UnimplementedError(_message);
  }

  @override
  Future<List<CategoryModel>> getCategories() {
    throw UnimplementedError(_message);
  }

  @override
  Future<List<AccountModel>> getAccounts() {
    throw UnimplementedError(_message);
  }

  @override
  Future<DateTime?> getLatestTransactionDateUtc() {
    throw UnimplementedError(_message);
  }
}
