import 'package:flutter_test/flutter_test.dart';

import 'package:finance_app/features/analytics/data/models/category_model.dart';
import 'package:finance_app/features/analytics/data/models/expense_entry.dart';
import 'package:finance_app/features/analytics/data/models/income_entry.dart';
import 'package:finance_app/features/analytics/domain/summary_calculator.dart';

void main() {
  const SummaryCalculator calculator = SummaryCalculator();

  const List<CategoryModel> categories = <CategoryModel>[
    CategoryModel(id: 'c-food', name: 'food'),
    CategoryModel(id: 'c-util', name: 'utilities'),
    CategoryModel(id: 'c-goal', name: 'goal_savings'),
  ];

  group('SummaryCalculator', () {
    test('returns zeros for empty input lists', () {
      final PeriodSummary summary = calculator.calculate(
        income: const <IncomeEntry>[],
        expenses: const <ExpenseEntry>[],
        categories: categories,
      );
      expect(summary, PeriodSummary.empty);
    });

    test(
      'excludes goal_savings from totalExpenses and computes netSavings',
      () {
        final List<IncomeEntry> income = <IncomeEntry>[
          IncomeEntry(
            id: 'i1',
            accountId: 'a1',
            method: 'salary',
            amount: 500000, // 5,000.00
            receivedAt: DateTime.utc(2026, 5, 1, 10, 0),
          ),
          IncomeEntry(
            id: 'i2',
            accountId: 'a1',
            method: 'freelance',
            amount: 150050, // 1,500.50
            receivedAt: DateTime.utc(2026, 5, 10, 10, 0),
          ),
        ];

        final List<ExpenseEntry> expenses = <ExpenseEntry>[
          ExpenseEntry(
            id: 'e1',
            accountId: 'a1',
            categoryId: 'c-food',
            merchant: 'Cafe',
            amount: 120025, // 1,200.25
            spentAt: DateTime.utc(2026, 5, 2, 10, 0),
          ),
          ExpenseEntry(
            id: 'e2',
            accountId: 'a1',
            categoryId: 'c-util',
            merchant: 'CEB',
            amount: 80000, // 800.00
            spentAt: DateTime.utc(2026, 5, 3, 10, 0),
          ),
          ExpenseEntry(
            id: 'e3',
            accountId: 'a1',
            categoryId: 'c-goal',
            goalId: 'g1',
            merchant: 'Goal Transfer',
            amount: 100000, // 1,000.00 -> goal_savings, NOT expense
            spentAt: DateTime.utc(2026, 5, 5, 10, 0),
          ),
        ];

        final PeriodSummary summary = calculator.calculate(
          income: income,
          expenses: expenses,
          categories: categories,
        );

        expect(summary.totalIncome, 650050);
        expect(summary.totalExpenses, 200025);
        expect(summary.totalGoalSavings, 100000);
        expect(summary.netSavings, 450025);
      },
    );
  });
}
