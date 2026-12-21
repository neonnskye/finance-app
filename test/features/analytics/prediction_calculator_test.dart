import 'package:flutter_test/flutter_test.dart';

import 'package:finance_app/features/analytics/data/models/category_model.dart';
import 'package:finance_app/features/analytics/data/models/expense_entry.dart';
import 'package:finance_app/features/analytics/data/sources/mock_analytics_data_source.dart';
import 'package:finance_app/features/analytics/domain/prediction_calculator.dart';
import 'package:finance_app/features/analytics/ui/providers/analytics_reference_date_provider.dart';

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

    test('excludes current partial month (December 2025) and goal_savings from mock data', () async {
      final MockAnalyticsDataSource source = createDiskMockDataSource();
      final DateTime? latestUtc = await source.getLatestTransactionDateUtc();
      expect(latestUtc, isNotNull);
      final DateTime referenceUtc =
          AnalyticsReferenceDateProvider.referenceDateForLatestUtc(latestUtc!);

      final List<ExpenseEntry> mockExpenses = await source.getExpenses(
        DateTime.utc(2020, 1, 1),
        DateTime.utc(2030, 1, 1),
      );
      final List<CategoryModel> mockCategories = await source.getCategories();

      // Data ends 2025-12-28 (not last day of month), so predicting 2025-12
      // uses full months 2025-06..2025-11 and ignores 2025-12 rows.
      final PredictionReport report = calculator.predict(
        expenses: mockExpenses,
        categories: mockCategories,
        referenceUtc: referenceUtc,
        lookbackMonths: 6,
      );

      expect(report.targetMonthKey, '2025-12');
      expect(report.overall.method, PredictionMethod.linearRegression);
      expect(report.overall.monthsUsed, 6);
      expect(report.overall.predictedAmount, greaterThan(0));
      expect(report.byCategory.containsKey('goal_savings'), isFalse);
      expect(report.byCategory.keys.toSet(), <String>{
        'shopping',
        'food',
        'grocery',
        'transportation',
        'utilities',
      });

      // Verify identical result if we strip December 2025 rows completely.
      final List<ExpenseEntry> withoutDec2025 = mockExpenses
          .where(
            (ExpenseEntry e) =>
                e.spentAt.isBefore(DateTime.utc(2025, 11, 30, 18, 30)),
          )
          .toList(growable: false);
      final PredictionReport strippedReport = calculator.predict(
        expenses: withoutDec2025,
        categories: mockCategories,
        referenceUtc: referenceUtc,
        lookbackMonths: 6,
      );
      expect(
        report.overall.predictedAmount,
        strippedReport.overall.predictedAmount,
      );
    });

    test('AnalyticsReferenceDateProvider advances to 1st of next month when data ends on last day of month', () {
      // Dec 28 -> stays Dec 28
      final DateTime midMonth = DateTime.utc(2025, 12, 28, 6, 30);
      expect(
        AnalyticsReferenceDateProvider.referenceDateForLatestUtc(midMonth),
        midMonth,
      );

      // Dec 31 Colombo noon (2025-12-31T06:30:00Z) -> advances to Jan 1 2026 Colombo
      final DateTime endOfDec = DateTime.utc(2025, 12, 31, 6, 30);
      expect(
        AnalyticsReferenceDateProvider.referenceDateForLatestUtc(endOfDec),
        DateTime.utc(2025, 12, 31, 18, 30),
      );
    });
  });

  group('SimulationPredictionCalculator (Monte Carlo)', () {
    const SimulationPredictionCalculator simulator =
        SimulationPredictionCalculator(runs: 1000, seed: 42);

    test('returns 0 with insufficientData on empty input', () {
      final PredictionReport report = simulator.predict(
        expenses: const <ExpenseEntry>[],
        categories: categories,
        referenceUtc: DateTime.utc(2025, 12, 28, 6, 30),
      );
      expect(report.targetMonthKey, '2025-12');
      expect(report.overall.method, PredictionMethod.insufficientData);
      expect(report.overall.predictedAmount, 0);
      expect(report.overall.rangeMin, 0);
      expect(report.overall.rangeMax, 0);
      expect(report.byCategory, isEmpty);
    });

    test('grows history automatically as new completed months arrive (5 months -> 6 months)', () {
      final List<ExpenseEntry> sixMonths = <ExpenseEntry>[
        for (int m = 1; m <= 6; m++)
          ExpenseEntry(
            id: 'm$m',
            accountId: 'a1',
            categoryId: 'c-food',
            merchant: 'Cafe $m',
            amount: 100000 + (m * 10000),
            spentAt: DateTime.utc(2025, m, 15, 6, 30),
          ),
      ];

      // Target June (month 6): uses 5 completed months (Jan..May)
      final PredictionReport forJune = simulator.predict(
        expenses: sixMonths,
        categories: categories,
        referenceUtc: DateTime.utc(2025, 6, 10, 6, 30),
      );
      expect(forJune.targetMonthKey, '2025-06');
      expect(forJune.overall.method, PredictionMethod.simulation);
      expect(forJune.overall.monthsUsed, 5);

      // Target July (month 7): automatically includes newly completed June (6 months)
      final PredictionReport forJuly = simulator.predict(
        expenses: sixMonths,
        categories: categories,
        referenceUtc: DateTime.utc(2025, 7, 10, 6, 30),
      );
      expect(forJuly.targetMonthKey, '2025-07');
      expect(forJuly.overall.monthsUsed, 6);
      expect(
        forJuly.overall.predictedAmount,
        greaterThan(forJune.overall.predictedAmount),
      );
    });

    test('separates fixed recurring monthly bills so range stays realistic and repeatable', () {
      final List<ExpenseEntry> withFixedRent = <ExpenseEntry>[
        for (int m = 1; m <= 6; m++) ...[
          ExpenseEntry(
            id: 'rent-$m',
            accountId: 'a1',
            categoryId: 'c-food',
            merchant: 'Monthly Rent',
            amount: 12000000, // fixed 120,000.00 every month
            spentAt: DateTime.utc(2025, m, 1, 6, 30),
          ),
          ExpenseEntry(
            id: 'var-$m',
            accountId: 'a1',
            categoryId: 'c-food',
            merchant: 'Grocery $m',
            amount: 500000 + (m * 10000),
            spentAt: DateTime.utc(2025, m, 12, 6, 30),
          ),
        ],
      ];

      final PredictionReport run1 = simulator.predict(
        expenses: withFixedRent,
        categories: categories,
        referenceUtc: DateTime.utc(2025, 7, 15, 6, 30),
      );
      final PredictionReport run2 = simulator.predict(
        expenses: withFixedRent,
        categories: categories,
        referenceUtc: DateTime.utc(2025, 7, 15, 6, 30),
      );

      // Repeatable with fixed seed
      expect(run1.overall, run2.overall);
      // Fixed rent must never drop to 0 or double to 240,000
      expect(run1.overall.rangeMin, greaterThanOrEqualTo(12500000));
      expect(run1.overall.rangeMax, lessThanOrEqualTo(12600000));
    });

    test('forecasts Dec 2025 on the real 1,000-row dataset using all 11 completed months and excludes goal_savings & Dec rows', () async {
      final MockAnalyticsDataSource source = createDiskMockDataSource();
      final DateTime? latestUtc = await source.getLatestTransactionDateUtc();
      expect(latestUtc, isNotNull);
      final DateTime referenceUtc =
          AnalyticsReferenceDateProvider.referenceDateForLatestUtc(latestUtc!);
      final List<ExpenseEntry> mockExpenses = await source.getExpenses(
        DateTime.utc(2020, 1, 1),
        DateTime.utc(2030, 1, 1),
      );
      final List<CategoryModel> mockCategories = await source.getCategories();

      final PredictionReport report = simulator.predict(
        expenses: mockExpenses,
        categories: mockCategories,
        referenceUtc: referenceUtc,
      );

      expect(report.targetMonthKey, '2025-12');
      expect(report.overall.method, PredictionMethod.simulation);
      expect(report.overall.monthsUsed, 11);
      expect(report.overall.simulationRuns, 1000);
      expect(report.overall.hasRange, isTrue);
      expect(report.overall.rangeMin!, greaterThan(0));
      expect(
        report.overall.predictedAmount,
        greaterThanOrEqualTo(report.overall.rangeMin!),
      );
      expect(
        report.overall.predictedAmount,
        lessThanOrEqualTo(report.overall.rangeMax!),
      );
      expect(report.byCategory.containsKey('goal_savings'), isFalse);
      expect(report.byCategory.keys.toSet(), <String>{
        'shopping',
        'food',
        'grocery',
        'transportation',
        'utilities',
      });

      for (final ExpensePrediction catPred in report.byCategory.values) {
        expect(catPred.hasRange, isTrue);
        expect(catPred.monthsUsed, 11);
        expect(catPred.rangeMin!, lessThanOrEqualTo(catPred.predictedAmount));
        expect(catPred.predictedAmount, lessThanOrEqualTo(catPred.rangeMax!));
      }

      // Stripping December 2025 rows yields the exact same simulation result.
      final List<ExpenseEntry> withoutDec2025 = mockExpenses
          .where(
            (ExpenseEntry e) =>
                e.spentAt.isBefore(DateTime.utc(2025, 11, 30, 18, 30)),
          )
          .toList(growable: false);
      final PredictionReport stripped = simulator.predict(
        expenses: withoutDec2025,
        categories: mockCategories,
        referenceUtc: referenceUtc,
      );
      expect(report.overall, stripped.overall);
    });
  });

  group('SimulationPredictionCalculator (Monte Carlo)', () {
    const SimulationPredictionCalculator simulator =
        SimulationPredictionCalculator(runs: 1000, seed: 42);

    test('returns 0 with insufficientData on empty input', () {
      final PredictionReport report = simulator.predict(
        expenses: const <ExpenseEntry>[],
        categories: categories,
        referenceUtc: DateTime.utc(2025, 12, 28, 6, 30),
      );
      expect(report.targetMonthKey, '2025-12');
      expect(report.overall.method, PredictionMethod.insufficientData);
      expect(report.overall.predictedAmount, 0);
      expect(report.overall.rangeMin, 0);
      expect(report.overall.rangeMax, 0);
      expect(report.byCategory, isEmpty);
    });

    test('grows history automatically as new completed months arrive (5 months -> 6 months)', () {
      final List<ExpenseEntry> sixMonths = <ExpenseEntry>[
        for (int m = 1; m <= 6; m++)
          ExpenseEntry(
            id: 'm$m',
            accountId: 'a1',
            categoryId: 'c-food',
            merchant: 'Cafe $m',
            amount: 100000 + (m * 10000),
            spentAt: DateTime.utc(2025, m, 15, 6, 30),
          ),
      ];

      // Target June (month 6): uses 5 completed months (Jan..May)
      final PredictionReport forJune = simulator.predict(
        expenses: sixMonths,
        categories: categories,
        referenceUtc: DateTime.utc(2025, 6, 10, 6, 30),
      );
      expect(forJune.targetMonthKey, '2025-06');
      expect(forJune.overall.method, PredictionMethod.simulation);
      expect(forJune.overall.monthsUsed, 5);

      // Target July (month 7): automatically includes newly completed June (6 months)
      final PredictionReport forJuly = simulator.predict(
        expenses: sixMonths,
        categories: categories,
        referenceUtc: DateTime.utc(2025, 7, 10, 6, 30),
      );
      expect(forJuly.targetMonthKey, '2025-07');
      expect(forJuly.overall.monthsUsed, 6);
      expect(
        forJuly.overall.predictedAmount,
        greaterThan(forJune.overall.predictedAmount),
      );
    });

    test('separates fixed recurring monthly bills so range stays realistic and repeatable', () {
      final List<ExpenseEntry> withFixedRent = <ExpenseEntry>[
        for (int m = 1; m <= 6; m++) ...[
          ExpenseEntry(
            id: 'rent-$m',
            accountId: 'a1',
            categoryId: 'c-food',
            merchant: 'Monthly Rent',
            amount: 12000000, // fixed 120,000.00 every month
            spentAt: DateTime.utc(2025, m, 1, 6, 30),
          ),
          ExpenseEntry(
            id: 'var-$m',
            accountId: 'a1',
            categoryId: 'c-food',
            merchant: 'Grocery $m',
            amount: 500000 + (m * 10000),
            spentAt: DateTime.utc(2025, m, 12, 6, 30),
          ),
        ],
      ];

      final PredictionReport run1 = simulator.predict(
        expenses: withFixedRent,
        categories: categories,
        referenceUtc: DateTime.utc(2025, 7, 15, 6, 30),
      );
      final PredictionReport run2 = simulator.predict(
        expenses: withFixedRent,
        categories: categories,
        referenceUtc: DateTime.utc(2025, 7, 15, 6, 30),
      );

      // Repeatable with fixed seed
      expect(run1.overall, run2.overall);
      // Fixed rent must never drop to 0 or double to 240,000
      expect(run1.overall.rangeMin, greaterThanOrEqualTo(12500000));
      expect(run1.overall.rangeMax, lessThanOrEqualTo(12600000));
    });

    test('forecasts Dec 2025 on the real 1,000-row dataset using all 11 completed months and excludes goal_savings & Dec rows', () async {
      final MockAnalyticsDataSource source = createDiskMockDataSource();
      final DateTime? latestUtc = await source.getLatestTransactionDateUtc();
      expect(latestUtc, isNotNull);
      final DateTime referenceUtc =
          AnalyticsReferenceDateProvider.referenceDateForLatestUtc(latestUtc!);
      final List<ExpenseEntry> mockExpenses = await source.getExpenses(
        DateTime.utc(2020, 1, 1),
        DateTime.utc(2030, 1, 1),
      );
      final List<CategoryModel> mockCategories = await source.getCategories();

      final PredictionReport report = simulator.predict(
        expenses: mockExpenses,
        categories: mockCategories,
        referenceUtc: referenceUtc,
      );

      expect(report.targetMonthKey, '2025-12');
      expect(report.overall.method, PredictionMethod.simulation);
      expect(report.overall.monthsUsed, 11);
      expect(report.overall.simulationRuns, 1000);
      expect(report.overall.hasRange, isTrue);
      expect(report.overall.rangeMin!, greaterThan(0));
      expect(
        report.overall.predictedAmount,
        greaterThanOrEqualTo(report.overall.rangeMin!),
      );
      expect(
        report.overall.predictedAmount,
        lessThanOrEqualTo(report.overall.rangeMax!),
      );
      expect(report.byCategory.containsKey('goal_savings'), isFalse);
      expect(report.byCategory.keys.toSet(), <String>{
        'shopping',
        'food',
        'grocery',
        'transportation',
        'utilities',
      });

      for (final ExpensePrediction catPred in report.byCategory.values) {
        expect(catPred.hasRange, isTrue);
        expect(catPred.monthsUsed, 11);
        expect(catPred.rangeMin!, lessThanOrEqualTo(catPred.predictedAmount));
        expect(catPred.predictedAmount, lessThanOrEqualTo(catPred.rangeMax!));
      }

      // Stripping December 2025 rows yields the exact same simulation result.
      final List<ExpenseEntry> withoutDec2025 = mockExpenses
          .where(
            (ExpenseEntry e) =>
                e.spentAt.isBefore(DateTime.utc(2025, 11, 30, 18, 30)),
          )
          .toList(growable: false);
      final PredictionReport stripped = simulator.predict(
        expenses: withoutDec2025,
        categories: mockCategories,
        referenceUtc: referenceUtc,
      );
      expect(report.overall, stripped.overall);
    });
  });

  group('ShrunkLinearRegressionCalculator (Phase 2) & Backtest Proof', () {
    const ShrunkLinearRegressionCalculator shrunk =
        ShrunkLinearRegressionCalculator();

    test('handles empty input, < 3 months fallback, strong linear trend, and noisy flat spending', () {
      final ExpensePrediction empty = shrunk.predictFromSeries(
        targetMonthKey: '2025-12',
        monthlyTotals: const <int>[],
      );
      expect(empty.method, PredictionMethod.insufficientData);
      expect(empty.predictedAmount, 0);

      final ExpensePrediction twoMonths = shrunk.predictFromSeries(
        targetMonthKey: '2025-12',
        monthlyTotals: const <int>[10000, 15000],
      );
      expect(twoMonths.method, PredictionMethod.averageFallback);
      expect(twoMonths.predictedAmount, 12500);

      // Perfect linear trend: y = 10000 + 2000*x -> R² == 1.0 -> exact 22000
      final ExpensePrediction perfectTrend = shrunk.predictFromSeries(
        targetMonthKey: '2025-12',
        monthlyTotals: const <int>[10000, 12000, 14000, 16000, 18000, 20000],
      );
      expect(perfectTrend.method, PredictionMethod.shrunkLinearRegression);
      expect(perfectTrend.rSquared, closeTo(1.0, 0.0001));
      expect(perfectTrend.predictedAmount, 22000);

      // Trending with noise: Actual next = 171,000 LKR -> error < 1%
      final ExpensePrediction noisyTrend = shrunk.predictFromSeries(
        targetMonthKey: '2025-08',
        monthlyTotals: const <int>[
          10000000,
          11200000,
          11900000,
          13100000,
          14200000,
          15000000,
          16300000,
        ],
      );
      expect(noisyTrend.rSquared!, greaterThan(0.95));
      expect(
        (noisyTrend.predictedAmount - 17100000).abs() / 17100000,
        lessThan(0.01),
      );
    });

    test('rolling 7-month backtest on 2025 dataset proves R2-Shrunk beats Plain OLS on both overall and category MAPE/MAE', () async {
      final Map<String, Object?> expected = await loadExpectedResults();
      final Map<String, Object?> monthly =
          expected['monthly']! as Map<String, Object?>;
      final List<String> allMonths = monthly.keys.toList()..sort();
      final List<String> testMonths = allMonths.sublist(5); // 2025-06..2025-12
      const List<String> cats = <String>[
        'food',
        'grocery',
        'shopping',
        'transportation',
        'utilities',
      ];

      double olsOverallMape = 0;
      double shrunkOverallMape = 0;
      double olsOverallMae = 0;
      double shrunkOverallMae = 0;
      double olsCatMape = 0;
      double shrunkCatMape = 0;

      for (final String target in testMonths) {
        final int idx = allMonths.indexOf(target);
        final List<String> prior = allMonths.sublist(0, idx);
        final List<int> priorTotals = [
          for (final String m in prior)
            (monthly[m]! as Map<String, Object?>)['expenses']! as int,
        ];
        final int actual =
            (monthly[target]! as Map<String, Object?>)['expenses']! as int;

        final int olsPred = calculator
            .predictFromSeries(
              targetMonthKey: target,
              monthlyTotals: priorTotals,
            )
            .predictedAmount;
        final int shrunkPred = shrunk
            .predictFromSeries(
              targetMonthKey: target,
              monthlyTotals: priorTotals,
            )
            .predictedAmount;

        olsOverallMae += (olsPred - actual).abs();
        shrunkOverallMae += (shrunkPred - actual).abs();
        olsOverallMape += (olsPred - actual).abs() / actual;
        shrunkOverallMape += (shrunkPred - actual).abs() / actual;

        final Map<String, Object?> actByCat =
            (monthly[target]! as Map<String, Object?>)['by_category']!
                as Map<String, Object?>;
        for (final String cat in cats) {
          final List<int> priorCat = [
            for (final String m in prior)
              (((monthly[m]! as Map<String, Object?>)['by_category']!
                          as Map<String, Object?>)[cat]
                      as int?) ??
                  0,
          ];
          final int actCat = (actByCat[cat] as int?) ?? 0;
          final int olsCatPred = calculator
              .predictFromSeries(
                targetMonthKey: target,
                monthlyTotals: priorCat,
              )
              .predictedAmount;
          final int shrunkCatPred = shrunk
              .predictFromSeries(
                targetMonthKey: target,
                monthlyTotals: priorCat,
              )
              .predictedAmount;
          olsCatMape += (olsCatPred - actCat).abs() / actCat;
          shrunkCatMape += (shrunkCatPred - actCat).abs() / actCat;
        }
      }

      expect(shrunkOverallMape, lessThan(olsOverallMape));
      expect(shrunkOverallMae, lessThan(olsOverallMae));
      expect(shrunkCatMape, lessThan(olsCatMape));
    });
  });

  group('ShrunkLinearRegressionCalculator (Phase 2) & Backtest Proof', () {
    const ShrunkLinearRegressionCalculator shrunk =
        ShrunkLinearRegressionCalculator();

    test('handles empty input, < 3 months fallback, strong linear trend, and noisy flat spending', () {
      final ExpensePrediction empty = shrunk.predictFromSeries(
        targetMonthKey: '2025-12',
        monthlyTotals: const <int>[],
      );
      expect(empty.method, PredictionMethod.insufficientData);
      expect(empty.predictedAmount, 0);

      final ExpensePrediction twoMonths = shrunk.predictFromSeries(
        targetMonthKey: '2025-12',
        monthlyTotals: const <int>[10000, 15000],
      );
      expect(twoMonths.method, PredictionMethod.averageFallback);
      expect(twoMonths.predictedAmount, 12500);

      // Perfect linear trend: y = 10000 + 2000*x -> R² == 1.0 -> exact 22000
      final ExpensePrediction perfectTrend = shrunk.predictFromSeries(
        targetMonthKey: '2025-12',
        monthlyTotals: const <int>[10000, 12000, 14000, 16000, 18000, 20000],
      );
      expect(perfectTrend.method, PredictionMethod.shrunkLinearRegression);
      expect(perfectTrend.rSquared, closeTo(1.0, 0.0001));
      expect(perfectTrend.predictedAmount, 22000);

      // Trending with noise: Actual next = 171,000 LKR -> error < 1%
      final ExpensePrediction noisyTrend = shrunk.predictFromSeries(
        targetMonthKey: '2025-08',
        monthlyTotals: const <int>[
          10000000,
          11200000,
          11900000,
          13100000,
          14200000,
          15000000,
          16300000,
        ],
      );
      expect(noisyTrend.rSquared!, greaterThan(0.95));
      expect(
        (noisyTrend.predictedAmount - 17100000).abs() / 17100000,
        lessThan(0.01),
      );
    });

    test('rolling 7-month backtest on 2025 dataset proves R2-Shrunk beats Plain OLS on both overall and category MAPE/MAE', () async {
      final Map<String, Object?> expected = await loadExpectedResults();
      final Map<String, Object?> monthly =
          expected['monthly']! as Map<String, Object?>;
      final List<String> allMonths = monthly.keys.toList()..sort();
      final List<String> testMonths = allMonths.sublist(5); // 2025-06..2025-12
      const List<String> cats = <String>[
        'food',
        'grocery',
        'shopping',
        'transportation',
        'utilities',
      ];

      double olsOverallMape = 0;
      double shrunkOverallMape = 0;
      double olsOverallMae = 0;
      double shrunkOverallMae = 0;
      double olsCatMape = 0;
      double shrunkCatMape = 0;

      for (final String target in testMonths) {
        final int idx = allMonths.indexOf(target);
        final List<String> prior = allMonths.sublist(0, idx);
        final List<int> priorTotals = [
          for (final String m in prior)
            (monthly[m]! as Map<String, Object?>)['expenses']! as int,
        ];
        final int actual =
            (monthly[target]! as Map<String, Object?>)['expenses']! as int;

        final int olsPred = calculator
            .predictFromSeries(
              targetMonthKey: target,
              monthlyTotals: priorTotals,
            )
            .predictedAmount;
        final int shrunkPred = shrunk
            .predictFromSeries(
              targetMonthKey: target,
              monthlyTotals: priorTotals,
            )
            .predictedAmount;

        olsOverallMae += (olsPred - actual).abs();
        shrunkOverallMae += (shrunkPred - actual).abs();
        olsOverallMape += (olsPred - actual).abs() / actual;
        shrunkOverallMape += (shrunkPred - actual).abs() / actual;

        final Map<String, Object?> actByCat =
            (monthly[target]! as Map<String, Object?>)['by_category']!
                as Map<String, Object?>;
        for (final String cat in cats) {
          final List<int> priorCat = [
            for (final String m in prior)
              (((monthly[m]! as Map<String, Object?>)['by_category']!
                          as Map<String, Object?>)[cat]
                      as int?) ??
                  0,
          ];
          final int actCat = (actByCat[cat] as int?) ?? 0;
          final int olsCatPred = calculator
              .predictFromSeries(
                targetMonthKey: target,
                monthlyTotals: priorCat,
              )
              .predictedAmount;
          final int shrunkCatPred = shrunk
              .predictFromSeries(
                targetMonthKey: target,
                monthlyTotals: priorCat,
              )
              .predictedAmount;
          olsCatMape += (olsCatPred - actCat).abs() / actCat;
          shrunkCatMape += (shrunkCatPred - actCat).abs() / actCat;
        }
      }

      expect(shrunkOverallMape, lessThan(olsOverallMape));
      expect(shrunkOverallMae, lessThan(olsOverallMae));
      expect(shrunkCatMape, lessThan(olsCatMape));
    });
  });
}
