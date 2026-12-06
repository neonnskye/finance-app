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
      final DateTime now = DateTime.utc(2026, 10, 1);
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
    });
  });

  group('AnalyticsRepository with MockAnalyticsDataSource', () {
    late AnalyticsRepository repository;

    setUp(() {
      final MockAnalyticsDataSource source = createDiskMockDataSource();
      repository = AnalyticsRepository(dataSource: source);
    });

    test('getSummary, getCategoryBreakdown, and getIncomeByMethod match Oct 2026 answer key', () async {
      final DateTime oct2026 = DateTime.utc(2026, 10, 15, 6, 0);

      final PeriodSummary summary = await repository.getSummary(
        PeriodType.month,
        oct2026,
      );
      expect(summary.totalIncome, 52900000);
      expect(summary.totalExpenses, 30960253);
      expect(summary.totalGoalSavings, 2000000);
      expect(summary.netSavings, 21939747);

      final List<CategoryTotal> breakdown = await repository
          .getCategoryBreakdown(PeriodType.month, oct2026);
      final Map<String, int> breakdownMap = {
        for (final CategoryTotal item in breakdown)
          item.categoryName: item.totalAmount,
      };
      expect(breakdownMap, <String, int>{
        'custom': 14070589,
        'grocery': 6819518,
        'transportation': 4216486,
        'food': 3514998,
        'utilities': 2338662,
      });

      final List<IncomeMethodTotal> methods = await repository
          .getIncomeByMethod(PeriodType.month, oct2026);
      expect(
        {for (final IncomeMethodTotal m in methods) m.method: m.totalAmount},
        <String, int>{'salary': 45000000, 'freelance': 7900000},
      );
    });

    test('getMonthlySeries, getGoalProgress, getPrediction, and getAnomalies return expected data', () async {
      final DateTime nov2026 = DateTime.utc(2026, 11, 15, 6, 0);

      final List<PeriodGroupedSummary> series = await repository
          .getMonthlySeries(6, referenceDate: nov2026);
      expect(series.length, 6);
      expect(series.first.periodKey, '2026-06');
      expect(series.last.periodKey, '2026-11');

      final List<GoalProgress> goals = await repository.getGoalProgress();
      expect(goals.length, 3);

      final PredictionReport prediction = await repository.getPrediction(
        DateTime.utc(2026, 12, 2),
      );
      expect(prediction.targetMonthKey, '2026-12');
      expect(prediction.overall.method, PredictionMethod.linearRegression);

      final List<SpendingAnomaly> octAnomalies = await repository.getAnomalies(
        targetMonthKey: '2026-10',
      );
      expect(
        octAnomalies.map((SpendingAnomaly a) => a.categoryName),
        containsAll(<String>['food', 'utilities']),
      );
    });
  });
}
