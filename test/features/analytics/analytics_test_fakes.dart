import 'package:finance_app/features/analytics/data/models/account_model.dart';
import 'package:finance_app/features/analytics/data/models/category_model.dart';
import 'package:finance_app/features/analytics/data/models/expense_entry.dart';
import 'package:finance_app/features/analytics/data/models/goal_model.dart';
import 'package:finance_app/features/analytics/data/models/income_entry.dart';
import 'package:finance_app/features/analytics/data/sources/analytics_data_source.dart';

/// Test-only fake implementation of the active [AnalyticsDataSource] contract.
///
/// Lives strictly inside `test/` so production UI code never embeds dummy data.
class FakeAnalyticsDataSource implements AnalyticsDataSource {
  /// Creates a [FakeAnalyticsDataSource].
  const FakeAnalyticsDataSource({
    this.accounts = const <AccountModel>[],
    this.categories = const <CategoryModel>[],
    this.income = const <IncomeEntry>[],
    this.expenses = const <ExpenseEntry>[],
    this.goals = const <GoalModel>[],
  });

  final List<AccountModel> accounts;
  final List<CategoryModel> categories;
  final List<IncomeEntry> income;
  final List<ExpenseEntry> expenses;
  final List<GoalModel> goals;

  @override
  Future<List<AccountModel>> getAccounts() async => accounts;

  @override
  Future<List<CategoryModel>> getCategories() async => categories;

  @override
  Future<List<GoalModel>> getGoals() async => goals;

  @override
  Future<List<IncomeEntry>> getIncome(DateTime fromUtc, DateTime toUtc) async {
    return income
        .where(
          (IncomeEntry entry) =>
              !entry.receivedAt.isBefore(fromUtc) &&
              entry.receivedAt.isBefore(toUtc),
        )
        .toList(growable: false);
  }

  @override
  Future<List<ExpenseEntry>> getExpenses(
    DateTime fromUtc,
    DateTime toUtc,
  ) async {
    return expenses
        .where(
          (ExpenseEntry entry) =>
              !entry.spentAt.isBefore(fromUtc) && entry.spentAt.isBefore(toUtc),
        )
        .toList(growable: false);
  }

  @override
  Future<DateTime?> getLatestTransactionDateUtc() async {
    DateTime? latest;
    for (final IncomeEntry entry in income) {
      if (latest == null || entry.receivedAt.isAfter(latest)) {
        latest = entry.receivedAt;
      }
    }
    for (final ExpenseEntry entry in expenses) {
      if (latest == null || entry.spentAt.isAfter(latest)) {
        latest = entry.spentAt;
      }
    }
    return latest;
  }
}

/// Deterministic test clock pinned to October 15, 2026 (UTC).
DateTime fixedAnalyticsClock() => DateTime.utc(2026, 10, 15, 12);
