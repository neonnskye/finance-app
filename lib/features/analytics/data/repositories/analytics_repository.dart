import '../../domain/anomaly_detector.dart';
import '../../domain/goal_savings_calculator.dart';
import '../../domain/grouping_calculator.dart';
import '../../domain/period.dart';
import '../../domain/prediction_calculator.dart';
import '../../domain/summary_calculator.dart';
import '../../domain/trend_calculator.dart';
import '../models/category_model.dart';
import '../models/expense_entry.dart';
import '../models/goal_model.dart';
import '../models/income_entry.dart';
import '../sources/analytics_data_source.dart';

/// Combined trend metrics comparing the current period against the previous
/// period.
class PeriodTrends {
  /// Creates an immutable [PeriodTrends].
  const PeriodTrends({
    required this.income,
    required this.expenses,
    required this.goalSavings,
    required this.netSavings,
  });

  final TrendResult income;
  final TrendResult expenses;
  final TrendResult goalSavings;
  final TrendResult netSavings;
}

/// Repository coordinating [AnalyticsDataSource] queries with the pure-Dart
/// Analytics domain calculators.
class AnalyticsRepository {
  /// Creates an [AnalyticsRepository].
  const AnalyticsRepository({
    required this._dataSource,
    this.summaryCalculator = const SummaryCalculator(),
    this.groupingCalculator = const GroupingCalculator(),
    this.trendCalculator = const TrendCalculator(),
    this.goalSavingsCalculator = const GoalSavingsCalculator(),
    this.predictionCalculator = const PredictionCalculator(),
    this.shrunkRegressionCalculator = const ShrunkLinearRegressionCalculator(),
    this.simulationPredictionCalculator =
        const SimulationPredictionCalculator(),
    this.anomalyDetector = const AnomalyDetector(),
  });

  final AnalyticsDataSource _dataSource;
  final SummaryCalculator summaryCalculator;
  final GroupingCalculator groupingCalculator;
  final TrendCalculator trendCalculator;
  final GoalSavingsCalculator goalSavingsCalculator;
  final PredictionCalculator predictionCalculator;
  final ShrunkLinearRegressionCalculator shrunkRegressionCalculator;
  final SimulationPredictionCalculator simulationPredictionCalculator;
  final AnomalyDetector anomalyDetector;

  /// Exposes the underlying [AnalyticsDataSource].
  AnalyticsDataSource get dataSource => _dataSource;

  /// Computes the [PeriodSummary] for [periodType] containing [referenceDate].
  Future<PeriodSummary> getSummary(
    PeriodType periodType,
    DateTime referenceDate,
  ) async {
    final PeriodRange range = PeriodHelper.rangeFor(periodType, referenceDate);
    final List<IncomeEntry> income = await _dataSource.getIncome(
      range.startUtc,
      range.endUtcExclusive,
    );
    final List<ExpenseEntry> expenses = await _dataSource.getExpenses(
      range.startUtc,
      range.endUtcExclusive,
    );
    final List<CategoryModel> categories = await _dataSource.getCategories();

    return summaryCalculator.calculate(
      income: income,
      expenses: expenses,
      categories: categories,
    );
  }

  /// Computes period-over-period trends for [periodType] at [referenceDate].
  Future<PeriodTrends> getTrends(
    PeriodType periodType,
    DateTime referenceDate,
  ) async {
    final PeriodRange currentRange = PeriodHelper.rangeFor(
      periodType,
      referenceDate,
    );
    final PeriodRange prevRange = PeriodHelper.previousPeriod(currentRange);

    final PeriodSummary current = await getSummary(periodType, referenceDate);
    final List<IncomeEntry> prevIncome = await _dataSource.getIncome(
      prevRange.startUtc,
      prevRange.endUtcExclusive,
    );
    final List<ExpenseEntry> prevExpenses = await _dataSource.getExpenses(
      prevRange.startUtc,
      prevRange.endUtcExclusive,
    );
    final List<CategoryModel> categories = await _dataSource.getCategories();
    final PeriodSummary previous = summaryCalculator.calculate(
      income: prevIncome,
      expenses: prevExpenses,
      categories: categories,
    );

    return PeriodTrends(
      income: trendCalculator.calculate(
        currentAmount: current.totalIncome,
        previousAmount: previous.totalIncome,
      ),
      expenses: trendCalculator.calculate(
        currentAmount: current.totalExpenses,
        previousAmount: previous.totalExpenses,
      ),
      goalSavings: trendCalculator.calculate(
        currentAmount: current.totalGoalSavings,
        previousAmount: previous.totalGoalSavings,
      ),
      netSavings: trendCalculator.calculate(
        currentAmount: current.netSavings,
        previousAmount: previous.netSavings,
      ),
    );
  }

  /// Returns a chronological series of the last [months] months ending at
  /// [referenceDate].
  Future<List<PeriodGroupedSummary>> getMonthlySeries(
    int months, {
    required DateTime referenceDate,
  }) async {
    return getPeriodSeries(
      PeriodType.month,
      months,
      referenceDate: referenceDate,
    );
  }

  /// Returns a chronological series of the last [count] periods of [periodType]
  /// ending at [referenceDate].
  Future<List<PeriodGroupedSummary>> getPeriodSeries(
    PeriodType periodType,
    int count, {
    required DateTime referenceDate,
  }) async {
    final List<PeriodRange> ranges = PeriodHelper.lastNPeriods(
      periodType,
      referenceDate,
      count,
    );
    if (ranges.isEmpty) {
      return const [];
    }

    final DateTime fromUtc = ranges.first.startUtc;
    final DateTime toUtc = ranges.last.endUtcExclusive;
    final List<IncomeEntry> income = await _dataSource.getIncome(
      fromUtc,
      toUtc,
    );
    final List<ExpenseEntry> expenses = await _dataSource.getExpenses(
      fromUtc,
      toUtc,
    );
    final List<CategoryModel> categories = await _dataSource.getCategories();

    return groupingCalculator.groupByPeriod(
      periodType: periodType,
      income: income,
      expenses: expenses,
      categories: categories,
      expectedPeriods: ranges,
    );
  }

  /// Returns expense totals per category (excluding `goal_savings`) for
  /// [periodType] at [referenceDate].
  Future<List<CategoryTotal>> getCategoryBreakdown(
    PeriodType periodType,
    DateTime referenceDate,
  ) async {
    final PeriodRange range = PeriodHelper.rangeFor(periodType, referenceDate);
    final List<ExpenseEntry> expenses = await _dataSource.getExpenses(
      range.startUtc,
      range.endUtcExclusive,
    );
    final List<CategoryModel> categories = await _dataSource.getCategories();

    return groupingCalculator.groupExpensesByCategory(
      expenses: expenses,
      categories: categories,
    );
  }

  /// Returns income totals per method for [periodType] at [referenceDate].
  Future<List<IncomeMethodTotal>> getIncomeByMethod(
    PeriodType periodType,
    DateTime referenceDate,
  ) async {
    final PeriodRange range = PeriodHelper.rangeFor(periodType, referenceDate);
    final List<IncomeEntry> income = await _dataSource.getIncome(
      range.startUtc,
      range.endUtcExclusive,
    );
    return groupingCalculator.groupIncomeByMethod(income: income);
  }

  /// Computes progress across all savings goals using all historical
  /// `goal_savings` contributions (or within `[fromUtc, toUtc)` when provided).
  Future<List<GoalProgress>> getGoalProgress({
    DateTime? fromUtc,
    DateTime? toUtc,
  }) async {
    final DateTime start = fromUtc ?? DateTime.utc(2000, 1, 1);
    final DateTime end = toUtc ?? DateTime.utc(2100, 1, 1);
    final List<GoalModel> goals = await _dataSource.getGoals();
    final List<ExpenseEntry> expenses = await _dataSource.getExpenses(
      start,
      end,
    );
    final List<CategoryModel> categories = await _dataSource.getCategories();

    return goalSavingsCalculator.calculate(
      goals: goals,
      expenses: expenses,
      categories: categories,
    );
  }

  /// Predicts expenses for the Colombo month of [referenceDate] using the
  /// previous [lookbackMonths] full months.
  Future<PredictionReport> getPrediction(
    DateTime referenceDate, {
    int lookbackMonths = 6,
  }) async {
    final List<PeriodRange> lookback = PeriodHelper.lastNMonths(
      referenceDate,
      lookbackMonths,
      includeReferenceMonth: false,
    );
    final DateTime fromUtc = lookback.first.startUtc;
    final DateTime toUtc = PeriodHelper.rangeFor(
      PeriodType.month,
      referenceDate,
    ).startUtc;

    final List<ExpenseEntry> expenses = await _dataSource.getExpenses(
      fromUtc,
      toUtc,
    );
    final List<CategoryModel> categories = await _dataSource.getCategories();

    return predictionCalculator.predict(
      expenses: expenses,
      categories: categories,
      referenceUtc: referenceDate,
      lookbackMonths: lookbackMonths,
    );
  }

  /// Predicts expenses for the Colombo month of [referenceDate] using Monte
  /// Carlo simulation across ALL completed months prior to [referenceDate]
  /// (or up to [maxLookbackMonths] when specified).
  Future<PredictionReport> getSimulationPrediction(
    DateTime referenceDate, {
    int? maxLookbackMonths,
  }) async {
    final DateTime toUtc = PeriodHelper.rangeFor(
      PeriodType.month,
      referenceDate,
    ).startUtc;
    final DateTime fromUtc = maxLookbackMonths != null && maxLookbackMonths > 0
        ? PeriodHelper.lastNMonths(
            referenceDate,
            maxLookbackMonths,
            includeReferenceMonth: false,
          ).first.startUtc
        : DateTime.utc(2000, 1, 1);

    final List<ExpenseEntry> expenses = await _dataSource.getExpenses(
      fromUtc,
      toUtc,
    );
    final List<CategoryModel> categories = await _dataSource.getCategories();

    return simulationPredictionCalculator.predict(
      expenses: expenses,
      categories: categories,
      referenceUtc: referenceDate,
      maxLookbackMonths: maxLookbackMonths,
    );
  }

  /// Phase 2 finalized expense forecast combining:
  /// - Phase 1 [SimulationPredictionCalculator] (1,000-run Monte Carlo 90%
  ///   predicted range `[rangeMin, rangeMax]`), and
  /// - Phase 2 [ShrunkLinearRegressionCalculator] (`R²`-Shrunk Linear
  ///   Regression finalized single amount, clamped within the 90% range).
  Future<PredictionReport> getFinalizedPrediction(
    DateTime referenceDate, {
    int? maxLookbackMonths,
  }) async {
    final DateTime toUtc = PeriodHelper.rangeFor(
      PeriodType.month,
      referenceDate,
    ).startUtc;
    final DateTime fromUtc = maxLookbackMonths != null && maxLookbackMonths > 0
        ? PeriodHelper.lastNMonths(
            referenceDate,
            maxLookbackMonths,
            includeReferenceMonth: false,
          ).first.startUtc
        : DateTime.utc(2000, 1, 1);

    final List<ExpenseEntry> expenses = await _dataSource.getExpenses(
      fromUtc,
      toUtc,
    );
    final List<CategoryModel> categories = await _dataSource.getCategories();

    final PredictionReport simReport = simulationPredictionCalculator.predict(
      expenses: expenses,
      categories: categories,
      referenceUtc: referenceDate,
      maxLookbackMonths: maxLookbackMonths,
    );
    final PredictionReport regReport = shrunkRegressionCalculator.predict(
      expenses: expenses,
      categories: categories,
      referenceUtc: referenceDate,
      maxLookbackMonths: maxLookbackMonths,
    );

    return ShrunkLinearRegressionCalculator.combineWithSimulationRange(
      regressionReport: regReport,
      simulationReport: simReport,
    );
  }

  /// Detects anomalies across all loaded history at [periodType] granularity
  /// (or for a specific [targetPeriodKey] / [targetMonthKey]), using the latest
  /// rolling lookback window (`6 weeks`, `4 months`, or `3 years`) and
  /// excluding any IDs in [dismissedIds].
  Future<List<SpendingAnomaly>> getAnomalies({
    PeriodType periodType = PeriodType.month,
    String? targetPeriodKey,
    String? targetMonthKey,
    Set<String> dismissedIds = const <String>{},
  }) async {
    final String? resolvedTarget = targetPeriodKey ?? targetMonthKey;
    final DateTime fromUtc;
    final DateTime toUtc;
    if (resolvedTarget != null) {
      final PeriodRange targetRange = _rangeForAnomalyKey(
        resolvedTarget,
        periodType,
      );
      final int lookback = anomalyDetector.lookbackPeriodsFor(periodType);
      PeriodRange windowStart = targetRange;
      for (int i = 0; i < lookback; i++) {
        windowStart = PeriodHelper.previousPeriod(windowStart);
      }
      fromUtc = windowStart.startUtc;
      toUtc = targetRange.endUtcExclusive;
    } else {
      fromUtc = DateTime.utc(2000, 1, 1);
      toUtc = DateTime.utc(2100, 1, 1);
    }

    final List<ExpenseEntry> expenses = await _dataSource.getExpenses(
      fromUtc,
      toUtc,
    );
    final List<CategoryModel> categories = await _dataSource.getCategories();

    return anomalyDetector.detect(
      expenses: expenses,
      categories: categories,
      periodType: periodType,
      targetPeriodKey: resolvedTarget,
      dismissedIds: dismissedIds,
    );
  }

  static PeriodRange _rangeForAnomalyKey(String key, PeriodType type) {
    switch (type) {
      case PeriodType.month:
        return PeriodHelper.parseMonthKey(key);
      case PeriodType.year:
        return PeriodHelper.yearRange(int.parse(key));
      case PeriodType.week:
        final List<String> parts = key.split('-');
        return PeriodHelper.weekRangeFromMonday(
          int.parse(parts[0]),
          int.parse(parts[1]),
          int.parse(parts[2]),
        );
    }
  }
}
