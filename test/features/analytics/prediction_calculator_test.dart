import 'package:flutter_test/flutter_test.dart';

import 'package:finance_app/features/analytics/data/models/category_model.dart';
import 'package:finance_app/features/analytics/data/models/expense_entry.dart';
import 'package:finance_app/features/analytics/data/sources/mock_analytics_data_source.dart';
import 'package:finance_app/features/analytics/domain/prediction_calculator.dart';

import 'helpers/mock_disk_loader.dart';

void main() {
  const PredictionCalculator calculator = PredictionCalculator();

  const List<CategoryModel> categories = <CategoryModel>[
    CategoryModel(id: 'c-food', name: 'food'),
    CategoryModel(id: 'c-goal', name: 'goal_savings'),
  ];

  group('PredictionCalculator — hand-checkable and edge cases', () {
    test('returns 0 with insufficientData on empty input', () {
      final PredictionReport report = calculator.predict(
        expenses: const <ExpenseEntry>[],
        categories: categories,
        referenceUtc: DateTime.utc(2026, 7, 10),
      );
      expect(report.targetMonthKey, '2026-07');
      expect(report.overall.predictedAmount, 0);
      expect(report.overall.method, PredictionMethod.insufficientData);
      expect(report.byCategory, isEmpty);
    });

    test('uses average fallback when fewer than 3 full months exist', () {
      // Only 1 month (2026-05) before 2026-06.
      final PredictionReport oneMonth = calculator.predict(
        expenses: <ExpenseEntry>[
          ExpenseEntry(
            id: 'e1',
            accountId: 'a1',
            categoryId: 'c-food',
            merchant: 'Cafe',
            amount: 12000,
            spentAt: DateTime.utc(2026, 5, 10, 5, 0),
          ),
        ],
        categories: categories,
        referenceUtc: DateTime.utc(2026, 6, 5),
      );
      expect(oneMonth.overall.method, PredictionMethod.averageFallback);
      expect(oneMonth.overall.monthsUsed, 1);
      expect(oneMonth.overall.predictedAmount, 12000);

      // 2 months: [10000, 15000] -> avg 12500.
      final ExpensePrediction twoMonths = calculator.predictFromSeries(
        targetMonthKey: '2026-07',
        monthlyTotals: const <int>[10000, 15000],
      );
      expect(twoMonths.method, PredictionMethod.averageFallback);
      expect(twoMonths.monthsUsed, 2);
      expect(twoMonths.predictedAmount, 12500);
    });

    test('computes exact OLS linear regression over 6 full months', () {
      // y = 10000 + 2000*x for x = 0..5 -> next at x = 6 is 22000.
      final ExpensePrediction result = calculator.predictFromSeries(
        targetMonthKey: '2026-12',
        monthlyTotals: const <int>[10000, 12000, 14000, 16000, 18000, 20000],
      );
      expect(result.method, PredictionMethod.linearRegression);
      expect(result.monthsUsed, 6);
      expect(result.predictedAmount, 22000);
    });

    test('clamps negative regression forecasts to 0', () {
      // Falling series [30000, 15000, 5000] -> raw estimate -8333.33 -> 0.
      final ExpensePrediction result = calculator.predictFromSeries(
        targetMonthKey: '2026-04',
        monthlyTotals: const <int>[30000, 15000, 5000],
      );
      expect(result.method, PredictionMethod.linearRegression);
      expect(result.predictedAmount, 0);
    });

    test('excludes partial current month (December 2026) and goal_savings from mock data', () async {
      final MockAnalyticsDataSource source = createDiskMockDataSource();
      final List<ExpenseEntry> mockExpenses = await source.getExpenses(
        DateTime.utc(2020, 1, 1),
        DateTime.utc(2030, 1, 1),
      );
      final List<CategoryModel> mockCategories = await source.getCategories();

      // Predicting 2026-12 must use full months 2026-06..2026-11 (6 months) and
      // ignore partial 2026-12 rows.
      final PredictionReport report = calculator.predict(
        expenses: mockExpenses,
        categories: mockCategories,
        referenceUtc: DateTime.utc(2026, 12, 4, 10, 0),
        lookbackMonths: 6,
      );

      expect(report.targetMonthKey, '2026-12');
      expect(report.overall.method, PredictionMethod.linearRegression);
      expect(report.overall.monthsUsed, 6);
      expect(report.overall.predictedAmount, greaterThan(0));
      expect(report.byCategory.containsKey('goal_savings'), isFalse);
      expect(report.byCategory.keys.toSet(), <String>{
        'custom',
        'food',
        'grocery',
        'transportation',
        'utilities',
      });

      // Verify identical result if we strip December 2026 rows completely.
      final List<ExpenseEntry> withoutDec2026 = mockExpenses
          .where(
            (ExpenseEntry e) =>
                e.spentAt.isBefore(DateTime.utc(2026, 11, 30, 18, 30)),
          )
          .toList(growable: false);
      final PredictionReport strippedReport = calculator.predict(
        expenses: withoutDec2026,
        categories: mockCategories,
        referenceUtc: DateTime.utc(2026, 12, 4, 10, 0),
        lookbackMonths: 6,
      );
      expect(
        report.overall.predictedAmount,
        strippedReport.overall.predictedAmount,
      );
    });
  });
}
