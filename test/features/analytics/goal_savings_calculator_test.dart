import 'package:flutter_test/flutter_test.dart';

import 'package:finance_app/features/analytics/data/models/category_model.dart';
import 'package:finance_app/features/analytics/data/models/expense_entry.dart';
import 'package:finance_app/features/analytics/data/models/goal_model.dart';
import 'package:finance_app/features/analytics/data/sources/mock_analytics_data_source.dart';
import 'package:finance_app/features/analytics/domain/goal_savings_calculator.dart';

import 'helpers/mock_disk_loader.dart';

void main() {
  const GoalSavingsCalculator calculator = GoalSavingsCalculator();

  group('GoalSavingsCalculator — hand-checkable', () {
    const List<CategoryModel> categories = <CategoryModel>[
      CategoryModel(id: 'c-food', name: 'food'),
      CategoryModel(id: 'c-goal', name: 'goal_savings'),
    ];

    final List<GoalModel> goals = <GoalModel>[
      GoalModel(
        id: 'g1',
        name: 'Emergency Fund',
        targetAmount: 1000000,
        deadline: DateTime.utc(2027, 12, 31),
        createdAt: DateTime.utc(2026, 1, 1),
      ),
      GoalModel(
        id: 'g2',
        name: 'Laptop',
        targetAmount: 500000,
        deadline: DateTime.utc(2027, 6, 30),
        createdAt: DateTime.utc(2026, 1, 1),
      ),
    ];

    test('handles empty goals and empty goal savings cleanly', () {
      final List<GoalProgress> result = calculator.calculate(
        goals: const <GoalModel>[],
        expenses: const <ExpenseEntry>[],
        categories: categories,
      );
      expect(result, isEmpty);
    });

    test('handles empty expenses cleanly', () {
      final List<GoalProgress> result = calculator.calculate(
        goals: goals,
        expenses: const <ExpenseEntry>[],
        categories: categories,
      );
      expect(result.length, 2);
      expect(result.first.totalContributed, 0);
      expect(result.first.remainingAmount, 1000000);
      expect(result.first.progressRatio, 0.0);
      expect(result.first.monthlyContributions, isEmpty);
    });

    test(
      'sums only goal_savings rows with goalId and ignores normal expenses',
      () {
        final List<ExpenseEntry> expenses = <ExpenseEntry>[
          ExpenseEntry(
            id: 'e1',
            accountId: 'a1',
            categoryId: 'c-goal',
            goalId: 'g1',
            merchant: 'Goal Transfer',
            amount: 250000,
            spentAt: DateTime.utc(2026, 1, 15, 5, 0),
          ),
          ExpenseEntry(
            id: 'e2',
            accountId: 'a1',
            categoryId: 'c-goal',
            goalId: 'g1',
            merchant: 'Goal Transfer',
            amount: 150000,
            spentAt: DateTime.utc(2026, 2, 15, 5, 0),
          ),
          // Non-goal_savings row must be ignored even if goalId is present.
          ExpenseEntry(
            id: 'e3',
            accountId: 'a1',
            categoryId: 'c-food',
            goalId: 'g1',
            merchant: 'Restaurant',
            amount: 99999,
            spentAt: DateTime.utc(2026, 2, 16, 5, 0),
          ),
          // Over-contributed goal clamps remainingAmount at 0 and ratio at 1.0.
          ExpenseEntry(
            id: 'e4',
            accountId: 'a1',
            categoryId: 'c-goal',
            goalId: 'g2',
            merchant: 'Goal Transfer',
            amount: 600000,
            spentAt: DateTime.utc(2026, 2, 20, 5, 0),
          ),
        ];

        final List<GoalProgress> result = calculator.calculate(
          goals: goals,
          expenses: expenses,
          categories: categories,
        );

        final GoalProgress g1 = result[0];
        expect(g1.totalContributed, 400000);
        expect(g1.remainingAmount, 600000);
        expect(g1.progressRatio, closeTo(0.4, 0.0001));
        expect(g1.monthlyContributions.length, 2);
        expect(g1.monthlyContributions[0].monthKey, '2026-01');
        expect(g1.monthlyContributions[0].amount, 250000);
        expect(g1.monthlyContributions[1].monthKey, '2026-02');
        expect(g1.monthlyContributions[1].amount, 150000);

        final GoalProgress g2 = result[1];
        expect(g2.totalContributed, 600000);
        expect(g2.remainingAmount, 0);
        expect(g2.progressRatio, 1.0);
      },
    );

    test('treats category name savings identically to goal_savings and attributes null goalId to single goal', () {
      const List<CategoryModel> savingsCategories = <CategoryModel>[
        CategoryModel(id: 'c-food', name: 'food'),
        CategoryModel(id: 'c-sav', name: 'savings'),
      ];
      final List<GoalModel> singleGoal = <GoalModel>[
        GoalModel(
          id: 'g-only',
          name: 'Savings Goal',
          targetAmount: 500000,
          deadline: DateTime.utc(2025, 12, 31, 6, 30),
          createdAt: DateTime.utc(2025, 1, 1, 6, 30),
        ),
      ];
      final List<ExpenseEntry> expenses = <ExpenseEntry>[
        ExpenseEntry(
          id: 's1',
          accountId: 'a1',
          categoryId: 'c-sav',
          merchant: 'Goal Allocation',
          amount: 125000,
          spentAt: DateTime.utc(2025, 6, 15, 6, 30),
        ),
        ExpenseEntry(
          id: 'f1',
          accountId: 'a1',
          categoryId: 'c-food',
          merchant: 'Cafe',
          amount: 45000,
          spentAt: DateTime.utc(2025, 6, 16, 6, 30),
        ),
      ];

      final List<GoalProgress> result = calculator.calculate(
        goals: singleGoal,
        expenses: expenses,
        categories: savingsCategories,
      );
      expect(result.length, 1);
      expect(result.single.totalContributed, 125000);
      expect(result.single.remainingAmount, 375000);
      expect(result.single.progressRatio, closeTo(0.25, 0.0001));
    });

    test('treats category name savings identically to goal_savings and attributes null goalId to single goal', () {
      const List<CategoryModel> savingsCategories = <CategoryModel>[
        CategoryModel(id: 'c-food', name: 'food'),
        CategoryModel(id: 'c-sav', name: 'savings'),
      ];
      final List<GoalModel> singleGoal = <GoalModel>[
        GoalModel(
          id: 'g-only',
          name: 'Savings Goal',
          targetAmount: 500000,
          deadline: DateTime.utc(2025, 12, 31, 6, 30),
          createdAt: DateTime.utc(2025, 1, 1, 6, 30),
        ),
      ];
      final List<ExpenseEntry> expenses = <ExpenseEntry>[
        ExpenseEntry(
          id: 's1',
          accountId: 'a1',
          categoryId: 'c-sav',
          merchant: 'Goal Allocation',
          amount: 125000,
          spentAt: DateTime.utc(2025, 6, 15, 6, 30),
        ),
        ExpenseEntry(
          id: 'f1',
          accountId: 'a1',
          categoryId: 'c-food',
          merchant: 'Cafe',
          amount: 45000,
          spentAt: DateTime.utc(2025, 6, 16, 6, 30),
        ),
      ];

      final List<GoalProgress> result = calculator.calculate(
        goals: singleGoal,
        expenses: expenses,
        categories: savingsCategories,
      );
      expect(result.length, 1);
      expect(result.single.totalContributed, 125000);
      expect(result.single.remainingAmount, 375000);
      expect(result.single.progressRatio, closeTo(0.25, 0.0001));
    });

    test(
      'total contributions across mock goals match yearly goal_savings sum',
      () async {
        final MockAnalyticsDataSource source = createDiskMockDataSource();
        final List<GoalModel> mockGoals = await source.getGoals();
        final List<ExpenseEntry> mockExpenses = await source.getExpenses(
          DateTime.utc(2020, 1, 1),
          DateTime.utc(2030, 1, 1),
        );
        final List<CategoryModel> mockCategories = await source.getCategories();

        final List<GoalProgress> progress = calculator.calculate(
          goals: mockGoals,
          expenses: mockExpenses,
          categories: mockCategories,
        );

        final Map<String, Object?> expected = await loadExpectedResults();
        final Map<String, Object?> yearly =
            expected['yearly']! as Map<String, Object?>;
        int expectedYearlyGoalSavings = 0;
        for (final Object? entry in yearly.values) {
          expectedYearlyGoalSavings +=
              (entry! as Map<String, Object?>)['goal_savings']! as int;
        }

        final int totalAcrossGoals = progress.fold<int>(
          0,
          (int sum, GoalProgress p) => sum + p.totalContributed,
        );
        expect(mockGoals.length, 1);
        expect(mockGoals.single.name, 'Savings Goal');
        expect(totalAcrossGoals, expectedYearlyGoalSavings);
      },
    );
  });
}
