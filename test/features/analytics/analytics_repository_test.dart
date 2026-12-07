import 'package:flutter_test/flutter_test.dart';

import 'package:finance_app/features/analytics/data/repositories/analytics_repository.dart';
import 'package:finance_app/features/analytics/data/sources/drift_analytics_data_source.dart';
import 'package:finance_app/features/analytics/data/sources/mock_analytics_data_source.dart';
import 'package:finance_app/features/analytics/domain/anomaly_detector.dart';
import 'package:finance_app/features/analytics/domain/goal_savings_calculator.dart';
import 'package:finance_app/features/analytics/domain/grouping_calculator.dart';
import 'package:finance_app/features/analytics/domain/period.dart';
import 'package:finance_app/features/analytics/domain/prediction_calculator.dart';
import 'package:finance_app/features/analytics/domain/summary_calculator.dart';

import 'helpers/mock_disk_loader.dart';

void main() {
  group('DriftAnalyticsDataSource placeholder', () {
    test('throws UnimplementedError for all methods', () {
      const DriftAnalyticsDataSource drift = DriftAnalyticsDataSource();
      final DateTime now = DateTime.utc(2025, 10, 1);
      expect(
        () => drift.getIncome(now, now),
        throwsA(isA<UnimplementedError>()),
      );
      expect(
        () => drift.getExpenses(now, now),
        throwsA(isA<UnimplementedError>()),
      );
      expect(drift.getGoals, throwsA(isA<UnimplementedError>()));
      expect(drift.getCategories, throwsA(isA<UnimplementedError>()));
      expect(drift.getAccounts, throwsA(isA<UnimplementedError>()));
      expect(
        drift.getLatestTransactionDateUtc,
        throwsA(isA<UnimplementedError>()),
      );
    });
  });

  group('AnalyticsRepository with MockAnalyticsDataSource', () {
    late AnalyticsRepository repository;
    late Map<String, Object?> expected;

    setUp(() async {
      final MockAnalyticsDataSource source = createDiskMockDataSource();
      repository = AnalyticsRepository(dataSource: source);
      expected = await loadExpectedResults();
    });

    test('getSummary, getCategoryBreakdown, and getIncomeByMethod match answer key', () async {
      final Map<String, Object?> monthly =
          expected['monthly']! as Map<String, Object?>;
      final Map<String, Object?> novExpected =
          monthly['2025-11']! as Map<String, Object?>;
      final DateTime nov2025 = DateTime.utc(2025, 11, 15, 6, 30);

      final PeriodSummary summary = await repository.getSummary(
        PeriodType.month,
        nov2025,
      );
      expect(summary.totalIncome, novExpected['income']);
      expect(summary.totalExpenses, novExpected['expenses']);
      expect(summary.totalGoalSavings, novExpected['goal_savings']);
      expect(summary.netSavings, novExpected['savings']);

      final List<CategoryTotal> breakdown = await repository
          .getCategoryBreakdown(PeriodType.month, nov2025);
      final Map<String, int> breakdownMap = {
        for (final CategoryTotal item in breakdown)
          item.categoryName: item.totalAmount,
      };
      expect(breakdownMap, novExpected['by_category']);

      final List<IncomeMethodTotal> methods = await repository
          .getIncomeByMethod(PeriodType.month, nov2025);
      expect({
        for (final IncomeMethodTotal m in methods) m.method: m.totalAmount,
      }, novExpected['income_by_method']);
    });

    test('getMonthlySeries, getGoalProgress, getPrediction, and getAnomalies return expected data', () async {
      final DateTime dec2025 = DateTime.utc(2025, 12, 28, 6, 30);

      final List<PeriodGroupedSummary> series = await repository
          .getMonthlySeries(6, referenceDate: dec2025);
      expect(series.length, 6);
      expect(series.first.periodKey, '2025-07');
      expect(series.last.periodKey, '2025-12');

      final List<GoalProgress> goals = await repository.getGoalProgress();
      expect(goals.length, 1);
      expect(goals.single.goal.name, 'Savings Goal');

      final PredictionReport prediction = await repository.getPrediction(
        dec2025,
      );
      expect(prediction.targetMonthKey, '2025-12');
      expect(prediction.overall.method, PredictionMethod.linearRegression);

      final PredictionReport finalized = await repository
          .getFinalizedPrediction(dec2025);
      expect(finalized.targetMonthKey, '2025-12');
      expect(finalized.overall.method, PredictionMethod.shrunkLinearRegression);
      expect(finalized.overall.monthsUsed, 11);
      expect(finalized.overall.hasRange, isTrue);
      expect(
        finalized.overall.predictedAmount,
        inInclusiveRange(
          finalized.overall.rangeMin!,
          finalized.overall.rangeMax!,
        ),
      );

      final List<SpendingAnomaly> julyAnomalies = await repository.getAnomalies(
        targetMonthKey: '2025-07',
      );
      expect(
        julyAnomalies.map((SpendingAnomaly a) => a.categoryName),
        contains('shopping'),
      );
    });
  });
}
