import 'package:flutter_test/flutter_test.dart';

import 'package:finance_app/features/analytics/data/models/category_model.dart';
import 'package:finance_app/features/analytics/data/models/expense_entry.dart';
import 'package:finance_app/features/analytics/data/models/income_entry.dart';
import 'package:finance_app/features/analytics/data/sources/mock_analytics_data_source.dart';
import 'package:finance_app/features/analytics/domain/grouping_calculator.dart';
import 'package:finance_app/features/analytics/domain/period.dart';

import 'helpers/mock_disk_loader.dart';

void main() {
  const GroupingCalculator calculator = GroupingCalculator();

  group('GroupingCalculator — hand-checkable and edge cases', () {
    const List<CategoryModel> categories = <CategoryModel>[
      CategoryModel(id: 'c-food', name: 'food'),
      CategoryModel(id: 'c-goal', name: 'goal_savings'),
    ];

    test('returns empty lists for empty inputs', () {
      expect(
        calculator.groupByPeriod(
          periodType: PeriodType.month,
          income: const <IncomeEntry>[],
          expenses: const <ExpenseEntry>[],
          categories: categories,
        ),
        isEmpty,
      );
      expect(
        calculator.groupExpensesByCategory(
          expenses: const <ExpenseEntry>[],
          categories: categories,
        ),
        isEmpty,
      );
      expect(
        calculator.groupIncomeByMethod(income: const <IncomeEntry>[]),
        isEmpty,
      );
    });

    test('groups single month and excludes goal_savings from categories', () {
      final List<IncomeEntry> income = <IncomeEntry>[
        IncomeEntry(
          id: 'i1',
          accountId: 'a1',
          method: 'salary',
          amount: 100000,
          receivedAt: DateTime.utc(2026, 3, 10, 5, 0),
        ),
        IncomeEntry(
          id: 'i2',
          accountId: 'a1',
          method: 'gift',
          amount: 25000,
          receivedAt: DateTime.utc(2026, 3, 12, 5, 0),
        ),
      ];
      final List<ExpenseEntry> expenses = <ExpenseEntry>[
        ExpenseEntry(
          id: 'e1',
          accountId: 'a1',
          categoryId: 'c-food',
          merchant: 'Bakery',
          amount: 15000,
          spentAt: DateTime.utc(2026, 3, 11, 5, 0),
        ),
        ExpenseEntry(
          id: 'e2',
          accountId: 'a1',
          categoryId: 'c-goal',
          goalId: 'g1',
          merchant: 'Savings',
          amount: 20000,
          spentAt: DateTime.utc(2026, 3, 15, 5, 0),
        ),
      ];

      final List<PeriodGroupedSummary> grouped = calculator.groupByPeriod(
        periodType: PeriodType.month,
        income: income,
        expenses: expenses,
        categories: categories,
      );
      expect(grouped.length, 1);
      expect(grouped.first.periodKey, '2026-03');
      expect(grouped.first.summary.totalIncome, 125000);
      expect(grouped.first.summary.totalExpenses, 15000);
      expect(grouped.first.summary.totalGoalSavings, 20000);
      expect(grouped.first.expensesByCategory, <String, int>{'food': 15000});
      expect(grouped.first.incomeByMethod, <String, int>{
        'salary': 100000,
        'gift': 25000,
      });
    });
  });

  group(
    'GroupingCalculator — answer key (assets/mock/expected_results.json)',
    () {
      late List<IncomeEntry> allIncome;
      late List<ExpenseEntry> allExpenses;
      late List<CategoryModel> categories;
      late Map<String, Object?> expected;

      setUpAll(() async {
        final MockAnalyticsDataSource source = createDiskMockDataSource();
        final DateTime minUtc = DateTime.utc(2020, 1, 1);
        final DateTime maxUtc = DateTime.utc(2030, 1, 1);
        allIncome = await source.getIncome(minUtc, maxUtc);
        allExpenses = await source.getExpenses(minUtc, maxUtc);
        categories = await source.getCategories();
        expected = await loadExpectedResults();
      });

      test('matches EVERY month in expected_results.json exactly', () {
        final Map<String, Object?> expectedMonthly =
            expected['monthly']! as Map<String, Object?>;
        final List<PeriodGroupedSummary> actualList = calculator.groupByPeriod(
          periodType: PeriodType.month,
          income: allIncome,
          expenses: allExpenses,
          categories: categories,
        );
        final Map<String, PeriodGroupedSummary> actualByKey = {
          for (final PeriodGroupedSummary item in actualList)
            item.periodKey: item,
        };

        expect(actualByKey.keys.toSet(), expectedMonthly.keys.toSet());

        for (final MapEntry<String, Object?> entry in expectedMonthly.entries) {
          final String monthKey = entry.key;
          final Map<String, Object?> exp = entry.value! as Map<String, Object?>;
          final PeriodGroupedSummary act = actualByKey[monthKey]!;

          expect(
            act.summary.totalIncome,
            exp['income'],
            reason: '$monthKey inc',
          );
          expect(
            act.summary.totalExpenses,
            exp['expenses'],
            reason: '$monthKey exp',
          );
          expect(
            act.summary.totalGoalSavings,
            exp['goal_savings'],
            reason: '$monthKey goal',
          );
          expect(
            act.summary.netSavings,
            exp['savings'],
            reason: '$monthKey sav',
          );
          expect(
            act.expensesByCategory,
            exp['by_category'],
            reason: '$monthKey by_category',
          );
          expect(
            act.incomeByMethod,
            exp['income_by_method'],
            reason: '$monthKey income_by_method',
          );
        }
      });

      test('matches EVERY week in expected_results.json exactly', () {
        final Map<String, Object?> expectedWeekly =
            expected['weekly']! as Map<String, Object?>;
        final List<PeriodGroupedSummary> actualList = calculator.groupByPeriod(
          periodType: PeriodType.week,
          income: allIncome,
          expenses: allExpenses,
          categories: categories,
        );
        final Map<String, PeriodGroupedSummary> actualByKey = {
          for (final PeriodGroupedSummary item in actualList)
            item.periodKey: item,
        };

        expect(actualByKey.keys.toSet(), expectedWeekly.keys.toSet());

        for (final MapEntry<String, Object?> entry in expectedWeekly.entries) {
          final String weekKey = entry.key;
          final Map<String, Object?> exp = entry.value! as Map<String, Object?>;
          final PeriodGroupedSummary act = actualByKey[weekKey]!;

          expect(
            act.summary.totalIncome,
            exp['income'],
            reason: '$weekKey inc',
          );
          expect(
            act.summary.totalExpenses,
            exp['expenses'],
            reason: '$weekKey exp',
          );
          expect(
            act.summary.totalGoalSavings,
            exp['goal_savings'],
            reason: '$weekKey goal',
          );
          expect(
            act.summary.netSavings,
            exp['savings'],
            reason: '$weekKey sav',
          );
        }
      });

      test('matches EVERY year in expected_results.json exactly', () {
        final Map<String, Object?> expectedYearly =
            expected['yearly']! as Map<String, Object?>;
        final List<PeriodGroupedSummary> actualList = calculator.groupByPeriod(
          periodType: PeriodType.year,
          income: allIncome,
          expenses: allExpenses,
          categories: categories,
        );
        final Map<String, PeriodGroupedSummary> actualByKey = {
          for (final PeriodGroupedSummary item in actualList)
            item.periodKey: item,
        };

        expect(actualByKey.keys.toSet(), expectedYearly.keys.toSet());

        for (final MapEntry<String, Object?> entry in expectedYearly.entries) {
          final String yearKey = entry.key;
          final Map<String, Object?> exp = entry.value! as Map<String, Object?>;
          final PeriodGroupedSummary act = actualByKey[yearKey]!;

          expect(
            act.summary.totalIncome,
            exp['income'],
            reason: '$yearKey inc',
          );
          expect(
            act.summary.totalExpenses,
            exp['expenses'],
            reason: '$yearKey exp',
          );
          expect(
            act.summary.totalGoalSavings,
            exp['goal_savings'],
            reason: '$yearKey goal',
          );
          expect(
            act.summary.netSavings,
            exp['savings'],
            reason: '$yearKey sav',
          );
        }
      });

      test('verifies hand-made UTC+05:30 timezone boundary rows bucket to next Colombo month', () {
        final List<ExpenseEntry> boundaryExpenses = <ExpenseEntry>[
          ExpenseEntry(
            id: 'tz-1',
            accountId: 'a1',
            categoryId: categories.first.id,
            merchant: 'Boundary Dec 31',
            amount: 150000,
            spentAt: DateTime.utc(
              2025,
              12,
              31,
              18,
              50,
            ), // Jan 1 2026 00:20+05:30
          ),
          ExpenseEntry(
            id: 'tz-2',
            accountId: 'a1',
            categoryId: categories.first.id,
            merchant: 'Boundary Jun 30',
            amount: 120000,
            spentAt: DateTime.utc(2026, 6, 30, 19, 0), // Jul 1 2026 00:30+05:30
          ),
        ];

        final List<PeriodGroupedSummary> grouped = calculator.groupByPeriod(
          periodType: PeriodType.month,
          income: const <IncomeEntry>[],
          expenses: boundaryExpenses,
          categories: categories,
        );
        final Map<String, PeriodGroupedSummary> byKey = {
          for (final PeriodGroupedSummary item in grouped) item.periodKey: item,
        };

        expect(byKey.keys.toSet(), <String>{'2026-01', '2026-07'});
        expect(byKey['2026-01']!.summary.totalExpenses, 150000);
        expect(byKey['2026-07']!.summary.totalExpenses, 120000);
      });

      test('treats savings category identically to goal_savings and excludes it from expenses', () {
        const List<CategoryModel> savingsCategories = <CategoryModel>[
          CategoryModel(id: 'c-food', name: 'food'),
          CategoryModel(id: 'c-sav', name: 'savings'),
        ];
        final List<ExpenseEntry> mixed = <ExpenseEntry>[
          ExpenseEntry(
            id: 'e-food',
            accountId: 'a1',
            categoryId: 'c-food',
            merchant: 'Cafe',
            amount: 10000,
            spentAt: DateTime.utc(2025, 5, 10, 6, 30),
          ),
          ExpenseEntry(
            id: 'e-sav',
            accountId: 'a1',
            categoryId: 'c-sav',
            merchant: 'Goal Allocation',
            amount: 25000,
            spentAt: DateTime.utc(2025, 5, 12, 6, 30),
          ),
        ];

        final List<PeriodGroupedSummary> grouped = calculator.groupByPeriod(
          periodType: PeriodType.month,
          income: const <IncomeEntry>[],
          expenses: mixed,
          categories: savingsCategories,
        );
        expect(grouped.length, 1);
        expect(grouped.single.summary.totalExpenses, 10000);
        expect(grouped.single.summary.totalGoalSavings, 25000);
        expect(grouped.single.expensesByCategory, <String, int>{'food': 10000});
      });
    },
  );
}
