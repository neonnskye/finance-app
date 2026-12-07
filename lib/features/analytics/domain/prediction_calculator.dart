import 'dart:math' as math;

import '../data/models/analytics_category_names.dart';
import '../data/models/category_model.dart';
import '../data/models/expense_entry.dart';
import 'period.dart';

/// Method used to produce an [ExpensePrediction].
enum PredictionMethod {
  linearRegression,
  shrunkLinearRegression,
  simulation,
  averageFallback,
  insufficientData,
}

/// Next-month expense forecast for either overall spending or one category.
class ExpensePrediction {
  /// Creates an immutable [ExpensePrediction].
  const ExpensePrediction({
    required this.targetMonthKey,
    required this.predictedAmount,
    required this.method,
    required this.monthsUsed,
    this.categoryName,
    this.rangeMin,
    this.rangeMax,
    this.simulationRuns,
    this.rSquared,
  });

  /// Canonical month key (`'YYYY-MM'`) being predicted.
  final String targetMonthKey;

  /// Expected predicted expense amount in integer cents (never negative).
  final int predictedAmount;

  /// Algorithm used (`linearRegression`, `simulation`, `averageFallback`, or
  /// `insufficientData`).
  final PredictionMethod method;

  /// Number of prior completed months used to compute the forecast.
  final int monthsUsed;

  /// Category name when predicting a single category, or `null` for overall.
  final String? categoryName;

  /// Lower bound of the predicted range in integer cents (for example, 5th
  /// percentile of Monte Carlo runs), or `null` when unavailable.
  final int? rangeMin;

  /// Upper bound of the predicted range in integer cents (for example, 95th
  /// percentile of Monte Carlo runs), or `null` when unavailable.
  final int? rangeMax;

  /// Number of Monte Carlo simulation runs performed, or `null` for non-
  /// simulation methods.
  final int? simulationRuns;

  /// Coefficient of determination (`RÂ²`, `0.0..1.0`) measuring linear trend
  /// strength for regression forecasts, or `null` when not applicable.
  final double? rSquared;

  /// Whether both [rangeMin] and [rangeMax] are present.
  bool get hasRange => rangeMin != null && rangeMax != null;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is ExpensePrediction &&
            other.targetMonthKey == targetMonthKey &&
            other.predictedAmount == predictedAmount &&
            other.method == method &&
            other.monthsUsed == monthsUsed &&
            other.categoryName == categoryName &&
            other.rangeMin == rangeMin &&
            other.rangeMax == rangeMax &&
            other.simulationRuns == simulationRuns &&
            other.rSquared == rSquared);
  }

  @override
  int get hashCode => Object.hash(
    targetMonthKey,
    predictedAmount,
    method,
    monthsUsed,
    categoryName,
    rangeMin,
    rangeMax,
    simulationRuns,
    rSquared,
  );
}

/// Combined overall and per-category expense predictions for a target month.
class PredictionReport {
  /// Creates an immutable [PredictionReport].
  const PredictionReport({
    required this.targetMonthKey,
    required this.overall,
    required this.byCategory,
  });

  /// Target month key (`'YYYY-MM'`).
  final String targetMonthKey;

  /// Overall predicted expenses (excluding `goal_savings` / `savings`).
  final ExpensePrediction overall;

  /// Per-category predicted expenses keyed by category name.
  final Map<String, ExpensePrediction> byCategory;
}

/// Pure-Dart Monte Carlo (bootstrap) expense forecaster.
///
/// Follows the 5-step category-first simulation process:
/// 1. Collect all completed past months strictly before [referenceUtc]'s month
///    (Asia/Colombo `UTC+05:30`), excluding `goal_savings` / `savings`. As new
///    months finish, all completed months automatically join the history.
/// 2. Learn per-category spending patterns (monthly transaction frequency,
///    historical transaction amounts, and any fixed recurring monthly bills).
/// 3. Build empirical probability rules per category from those real patterns.
/// 4. Simulate [runs] (default `1,000`) possible future months per category and
///    combine them to obtain each simulated month's total expense.
/// 5. Output the 90% prediction range (5thâ€“95th percentile) and mean expected
///    expense in integer cents (never negative).
class SimulationPredictionCalculator {
  /// Creates a [SimulationPredictionCalculator].
  const SimulationPredictionCalculator({
    this.runs = 1000,
    this.seed = 42,
    this.lowerPercentile = 0.05,
    this.upperPercentile = 0.95,
  });

  /// Number of simulated future months to generate (default `1,000`).
  final int runs;

  /// Fixed seed used when no custom [math.Random] is injected, ensuring
  /// deterministic, repeatable forecasts and tests.
  final int seed;

  /// Lower percentile bound for the predicted range (default `0.05` -> 5th).
  final double lowerPercentile;

  /// Upper percentile bound for the predicted range (default `0.95` -> 95th).
  final double upperPercentile;

  /// Predicts expenses for the Colombo month of [referenceUtc] using Monte
  /// Carlo bootstrap sampling over all completed prior months (or the last
  /// [maxLookbackMonths] completed months if explicitly capped).
  PredictionReport predict({
    required List<ExpenseEntry> expenses,
    required List<CategoryModel> categories,
    required DateTime referenceUtc,
    int? maxLookbackMonths,
    math.Random? random,
  }) {
    final PeriodRange targetRange = PeriodHelper.rangeFor(
      PeriodType.month,
      referenceUtc,
    );
    final String targetMonthKey = targetRange.key;
    final int safeRuns = runs < 1 ? 1000 : runs;

    final Map<String, CategoryModel> categoryById = {
      for (final CategoryModel category in categories) category.id: category,
    };

    // Step 1: Collect historical completed expense transactions strictly before
    // targetMonthKey, excluding goal_savings / savings.
    final List<({String monthKey, String categoryName, ExpenseEntry entry})>
    priorRecords = [];
    String? earliestMonthKey;

    for (final ExpenseEntry entry in expenses) {
      final CategoryModel? category = categoryById[entry.categoryId];
      if (AnalyticsCategoryName.isGoalSavingsName(category?.name)) {
        continue;
      }
      final String monthKey = PeriodHelper.keyForUtc(
        entry.spentAt,
        PeriodType.month,
      );
      if (monthKey.compareTo(targetMonthKey) >= 0) {
        continue;
      }
      if (earliestMonthKey == null ||
          monthKey.compareTo(earliestMonthKey) < 0) {
        earliestMonthKey = monthKey;
      }
      priorRecords.add((
        monthKey: monthKey,
        categoryName: category?.name ?? 'unknown',
        entry: entry,
      ));
    }

    if (earliestMonthKey == null) {
      return PredictionReport(
        targetMonthKey: targetMonthKey,
        overall: ExpensePrediction(
          targetMonthKey: targetMonthKey,
          predictedAmount: 0,
          method: PredictionMethod.insufficientData,
          monthsUsed: 0,
          rangeMin: 0,
          rangeMax: 0,
          simulationRuns: 0,
        ),
        byCategory: const <String, ExpensePrediction>{},
      );
    }

    // Build dense chronological list of all completed months from the first
    // recorded month up to the month immediately before targetMonthKey (or
    // capped to maxLookbackMonths when requested).
    final List<String> allCompletedMonths = _monthsBetweenInclusive(
      earliestMonthKey,
      PeriodHelper.previousPeriod(targetRange).key,
    );
    final List<String> activeMonths =
        maxLookbackMonths != null &&
            maxLookbackMonths > 0 &&
            allCompletedMonths.length > maxLookbackMonths
        ? allCompletedMonths.sublist(
            allCompletedMonths.length - maxLookbackMonths,
          )
        : allCompletedMonths;
    final Set<String> activeMonthSet = activeMonths.toSet();
    final int monthsCount = activeMonths.length;

    // Group active prior transactions by category -> month -> list of entries.
    final Map<String, Map<String, List<ExpenseEntry>>> txByCatAndMonth = {};
    for (final record in priorRecords) {
      if (!activeMonthSet.contains(record.monthKey)) {
        continue;
      }
      txByCatAndMonth
          .putIfAbsent(
            record.categoryName,
            () => <String, List<ExpenseEntry>>{},
          )
          .putIfAbsent(record.monthKey, () => <ExpenseEntry>[])
          .add(record.entry);
    }

    if (txByCatAndMonth.isEmpty) {
      return PredictionReport(
        targetMonthKey: targetMonthKey,
        overall: ExpensePrediction(
          targetMonthKey: targetMonthKey,
          predictedAmount: 0,
          method: PredictionMethod.insufficientData,
          monthsUsed: 0,
          rangeMin: 0,
          rangeMax: 0,
          simulationRuns: 0,
        ),
        byCategory: const <String, ExpensePrediction>{},
      );
    }

    final List<String> sortedCategories = txByCatAndMonth.keys.toList()..sort();

    // Steps 2 & 3: Build per-category spending patterns & probability rules
    // (separating fixed recurring monthly bills from variable spending so fixed
    // bills like rent never distort the simulated range).
    final Map<String, _CategoryProbabilityRule> rulesByCategory = {};
    for (final String categoryName in sortedCategories) {
      rulesByCategory[categoryName] = _buildCategoryRule(
        activeMonths: activeMonths,
        txByMonth: txByCatAndMonth[categoryName]!,
      );
    }

    // Step 4: Run `safeRuns` simulated future months (category-first, then
    // combine categories for overall monthly total).
    final math.Random rng = random ?? math.Random(seed);
    final List<int> overallSimulated = List<int>.filled(safeRuns, 0);
    final Map<String, List<int>> categorySimulated = {
      for (final String cat in sortedCategories)
        cat: List<int>.filled(safeRuns, 0),
    };

    for (int run = 0; run < safeRuns; run++) {
      int monthTotal = 0;
      for (final String categoryName in sortedCategories) {
        final _CategoryProbabilityRule rule = rulesByCategory[categoryName]!;
        int catTotal = rule.fixedMonthlyAmount;
        if (rule.variableAmountPool.isNotEmpty) {
          final int k =
              rule.variableMonthlyCounts[rng.nextInt(
                rule.variableMonthlyCounts.length,
              )];
          for (int i = 0; i < k; i++) {
            catTotal +=
                rule.variableAmountPool[rng.nextInt(
                  rule.variableAmountPool.length,
                )];
          }
        }
        categorySimulated[categoryName]![run] = catTotal;
        monthTotal += catTotal;
      }
      overallSimulated[run] = monthTotal;
    }

    // Step 5: Summarize the simulated distributions into 90% range + mean.
    final ExpensePrediction overall = _summarizeSimulations(
      targetMonthKey: targetMonthKey,
      simulatedTotals: overallSimulated,
      monthsUsed: monthsCount,
    );

    final Map<String, ExpensePrediction> byCategory = {
      for (final String categoryName in sortedCategories)
        categoryName: _summarizeSimulations(
          targetMonthKey: targetMonthKey,
          simulatedTotals: categorySimulated[categoryName]!,
          monthsUsed: monthsCount,
          categoryName: categoryName,
        ),
    };

    return PredictionReport(
      targetMonthKey: targetMonthKey,
      overall: overall,
      byCategory: Map<String, ExpensePrediction>.unmodifiable(byCategory),
    );
  }

  _CategoryProbabilityRule _buildCategoryRule({
    required List<String> activeMonths,
    required Map<String, List<ExpenseEntry>> txByMonth,
  }) {
    final int monthCount = activeMonths.length;

    // Detect fixed recurring bills: a merchant appearing at most once per month
    // in at least 80% of completed months (when >= 3 months exist) with
    // coefficient of variation <= 5% (steady amount like rent/internet).
    final Set<String> fixedMerchants = <String>{};
    int fixedMonthlyAmount = 0;

    if (monthCount >= 3) {
      final Map<String, Map<String, List<int>>> merchantByMonth = {};
      for (final String monthKey in activeMonths) {
        for (final ExpenseEntry entry
            in txByMonth[monthKey] ?? const <ExpenseEntry>[]) {
          final String normMerchant = entry.merchant.trim().toLowerCase();
          if (normMerchant.isEmpty) {
            continue;
          }
          merchantByMonth
              .putIfAbsent(normMerchant, () => <String, List<int>>{})
              .putIfAbsent(monthKey, () => <int>[])
              .add(entry.amount);
        }
      }

      for (final MapEntry<String, Map<String, List<int>>> mEntry
          in merchantByMonth.entries) {
        final Map<String, List<int>> byMonth = mEntry.value;
        final bool appearsOncePerMonth = byMonth.values.every(
          (List<int> list) => list.length == 1,
        );
        final double coverage = byMonth.length / monthCount;
        if (!appearsOncePerMonth || coverage < 0.8) {
          continue;
        }
        final List<int> amounts = [
          for (final List<int> list in byMonth.values) list.single,
        ];
        final double mean =
            amounts.fold<int>(0, (int s, int v) => s + v) / amounts.length;
        if (mean <= 0) {
          continue;
        }
        double sumSq = 0.0;
        for (final int v in amounts) {
          final double d = v - mean;
          sumSq += d * d;
        }
        final double sd = math.sqrt(sumSq / amounts.length);
        if ((sd / mean) <= 0.05) {
          fixedMerchants.add(mEntry.key);
          fixedMonthlyAmount += mean.round();
        }
      }
    }

    final List<int> variableMonthlyCounts = <int>[];
    final List<int> variableAmountPool = <int>[];

    for (final String monthKey in activeMonths) {
      int monthVarCount = 0;
      for (final ExpenseEntry entry
          in txByMonth[monthKey] ?? const <ExpenseEntry>[]) {
        final String normMerchant = entry.merchant.trim().toLowerCase();
        if (fixedMerchants.contains(normMerchant)) {
          continue;
        }
        monthVarCount += 1;
        variableAmountPool.add(entry.amount);
      }
      variableMonthlyCounts.add(monthVarCount);
    }

    return _CategoryProbabilityRule(
      fixedMonthlyAmount: fixedMonthlyAmount,
      variableMonthlyCounts: variableMonthlyCounts,
      variableAmountPool: variableAmountPool,
    );
  }

  ExpensePrediction _summarizeSimulations({
    required String targetMonthKey,
    required List<int> simulatedTotals,
    required int monthsUsed,
    String? categoryName,
  }) {
    final int n = simulatedTotals.length;
    final List<int> sorted = List<int>.of(simulatedTotals)..sort();
    int sum = 0;
    for (final int v in sorted) {
      sum += v;
    }
    final int mean = math.max(0, (sum / n).round());
    final int lowIdx = (n * lowerPercentile).floor().clamp(0, n - 1);
    final int highIdx = (n * upperPercentile).floor().clamp(0, n - 1);
    final int low = math.max(0, sorted[lowIdx]);
    final int high = math.max(low, sorted[highIdx]);

    return ExpensePrediction(
      targetMonthKey: targetMonthKey,
      predictedAmount: mean,
      method: PredictionMethod.simulation,
      monthsUsed: monthsUsed,
      categoryName: categoryName,
      rangeMin: low,
      rangeMax: high,
      simulationRuns: n,
    );
  }

  static List<String> _monthsBetweenInclusive(
    String startMonthKey,
    String endMonthKey,
  ) {
    if (startMonthKey.compareTo(endMonthKey) > 0) {
      return const <String>[];
    }
    final List<String> startParts = startMonthKey.split('-');
    final List<String> endParts = endMonthKey.split('-');
    int y = int.parse(startParts[0]);
    int m = int.parse(startParts[1]);
    final int endY = int.parse(endParts[0]);
    final int endM = int.parse(endParts[1]);

    final List<String> result = <String>[];
    while (y < endY || (y == endY && m <= endM)) {
      result.add(
        '${y.toString().padLeft(4, '0')}-${m.toString().padLeft(2, '0')}',
      );
      m += 1;
      if (m > 12) {
        m = 1;
        y += 1;
      }
    }
    return result;
  }
}

class _CategoryProbabilityRule {
  const _CategoryProbabilityRule({
    required this.fixedMonthlyAmount,
    required this.variableMonthlyCounts,
    required this.variableAmountPool,
  });

  final int fixedMonthlyAmount;
  final List<int> variableMonthlyCounts;
  final List<int> variableAmountPool;
}

/// Pure-Dart expense forecaster using simple OLS linear regression over the
/// last 5â€“6 full months, falling back to an average when fewer than 3 full
/// months are available.
class PredictionCalculator {
  /// Creates a [PredictionCalculator].
  const PredictionCalculator();

  /// Predicts expenses for the Colombo month of [referenceUtc], strictly
  /// excluding transactions in [referenceUtc]'s partial month and later.
  ///
  /// Uses up to [lookbackMonths] (default `6`) full months immediately
  /// preceding the target month. Excludes `goal_savings` / `savings` rows.
  PredictionReport predict({
    required List<ExpenseEntry> expenses,
    required List<CategoryModel> categories,
    required DateTime referenceUtc,
    int lookbackMonths = 6,
  }) {
    final PeriodRange targetRange = PeriodHelper.rangeFor(
      PeriodType.month,
      referenceUtc,
    );
    final String targetMonthKey = targetRange.key;
    final int safeLookback = lookbackMonths < 1 ? 6 : lookbackMonths;

    final Map<String, CategoryModel> categoryById = {
      for (final CategoryModel category in categories) category.id: category,
    };

    // Candidate prior full months strictly before targetRange.
    final List<PeriodRange> lookbackWindow = PeriodHelper.lastNMonths(
      referenceUtc,
      safeLookback,
      includeReferenceMonth: false,
    );
    final Set<String> windowKeys = {
      for (final PeriodRange range in lookbackWindow) range.key,
    };

    // Aggregate overall and per-category monthly totals strictly before target.
    final Map<String, int> overallByMonth = {};
    final Map<String, Map<String, int>> categoryByMonth = {};
    String? earliestMonthKey;

    for (final ExpenseEntry entry in expenses) {
      final CategoryModel? category = categoryById[entry.categoryId];
      if (AnalyticsCategoryName.isGoalSavingsName(category?.name)) {
        continue;
      }
      final String monthKey = PeriodHelper.keyForUtc(
        entry.spentAt,
        PeriodType.month,
      );
      if (monthKey.compareTo(targetMonthKey) >= 0) {
        continue;
      }
      if (earliestMonthKey == null ||
          monthKey.compareTo(earliestMonthKey) < 0) {
        earliestMonthKey = monthKey;
      }
      if (!windowKeys.contains(monthKey)) {
        continue;
      }
      final String categoryName = category?.name ?? 'unknown';
      overallByMonth[monthKey] = (overallByMonth[monthKey] ?? 0) + entry.amount;
      final Map<String, int> catMonths = categoryByMonth.putIfAbsent(
        categoryName,
        () => <String, int>{},
      );
      catMonths[monthKey] = (catMonths[monthKey] ?? 0) + entry.amount;
    }

    // Only include months on or after the dataset's earliest recorded month so
    // short histories (< 3 months) accurately trigger the average fallback.
    final List<String> activeMonthKeys = earliestMonthKey == null
        ? const <String>[]
        : lookbackWindow
              .map((PeriodRange r) => r.key)
              .where((String key) => key.compareTo(earliestMonthKey!) >= 0)
              .toList(growable: false);

    final List<int> overallSeries = [
      for (final String key in activeMonthKeys) overallByMonth[key] ?? 0,
    ];

    final ExpensePrediction overall = _forecastSeries(
      targetMonthKey: targetMonthKey,
      series: overallSeries,
    );

    final Map<String, ExpensePrediction> byCategory = {};
    final List<String> sortedCategories = categoryByMonth.keys.toList()..sort();
    for (final String categoryName in sortedCategories) {
      final Map<String, int> catMap = categoryByMonth[categoryName]!;
      final List<int> catSeries = [
        for (final String key in activeMonthKeys) catMap[key] ?? 0,
      ];
      byCategory[categoryName] = _forecastSeries(
        targetMonthKey: targetMonthKey,
        series: catSeries,
        categoryName: categoryName,
      );
    }

    return PredictionReport(
      targetMonthKey: targetMonthKey,
      overall: overall,
      byCategory: Map<String, ExpensePrediction>.unmodifiable(byCategory),
    );
  }

  /// Directly predicts the next value from an ordered list of monthly totals
  /// in integer cents (useful for pure unit testing).
  ExpensePrediction predictFromSeries({
    required String targetMonthKey,
    required List<int> monthlyTotals,
    String? categoryName,
  }) {
    return _forecastSeries(
      targetMonthKey: targetMonthKey,
      series: monthlyTotals,
      categoryName: categoryName,
    );
  }

  ExpensePrediction _forecastSeries({
    required String targetMonthKey,
    required List<int> series,
    String? categoryName,
  }) {
    final int n = series.length;
    if (n == 0) {
      return ExpensePrediction(
        targetMonthKey: targetMonthKey,
        predictedAmount: 0,
        method: PredictionMethod.insufficientData,
        monthsUsed: 0,
        categoryName: categoryName,
      );
    }

    if (n < 3) {
      int sum = 0;
      for (final int value in series) {
        sum += value;
      }
      final int average = math.max(0, (sum / n).round());
      return ExpensePrediction(
        targetMonthKey: targetMonthKey,
        predictedAmount: average,
        method: PredictionMethod.averageFallback,
        monthsUsed: n,
        categoryName: categoryName,
      );
    }

    // Simple OLS linear regression: x = 0, 1, ..., n - 1; predict at x = n.
    final double xMean = (n - 1) / 2.0;
    double ySum = 0.0;
    for (final int y in series) {
      ySum += y;
    }
    final double yMean = ySum / n;

    double sxx = 0.0;
    double sxy = 0.0;
    for (int i = 0; i < n; i++) {
      final double dx = i - xMean;
      final double dy = series[i] - yMean;
      sxx += dx * dx;
      sxy += dx * dy;
    }

    final double slope = sxx == 0.0 ? 0.0 : sxy / sxx;
    final double intercept = yMean - (slope * xMean);
    final double nextEstimate = (slope * n) + intercept;
    final int clamped = math.max(0, nextEstimate.round());

    return ExpensePrediction(
      targetMonthKey: targetMonthKey,
      predictedAmount: clamped,
      method: PredictionMethod.linearRegression,
      monthsUsed: n,
      categoryName: categoryName,
    );
  }
}

/// Pure-Dart Phase 2 finalized expense forecaster using **RÂ²-Shrunk Linear
/// Regression** across ALL completed prior months (growing history).
///
/// Formula:
/// - Fit standard OLS linear regression over completed monthly totals
///   $y_0, \dots, y_{n-1}$ to obtain slope $m_{\text{OLS}}$ and $R^2 \in [0, 1]$.
/// - Shrink the slope by $R^2$: $m_{\text{final}} = R^2 \cdot m_{\text{OLS}}$.
/// - Predict next month at $x = n$:
///   $\hat{y} = \max(0, \operatorname{round}(\bar{y} + m_{\text{final}} \cdot (n - \bar{x})))$.
///
/// Why this beats Plain OLS:
/// - On noisy/flat spending ($R^2 \approx 0$), it avoids chasing random spikes
///   and stays stable near the historical mean.
/// - On genuine upward/downward trends ($R^2 \to 1$), it follows the trend
///   automatically without manual regularization tuning ($\lambda$).
class ShrunkLinearRegressionCalculator {
  /// Creates a [ShrunkLinearRegressionCalculator].
  const ShrunkLinearRegressionCalculator();

  /// Predicts expenses for the Colombo month of [referenceUtc] across ALL
  /// completed prior months (or up to [maxLookbackMonths] when explicitly set),
  /// excluding `goal_savings` / `savings` and excluding the current partial
  /// month.
  PredictionReport predict({
    required List<ExpenseEntry> expenses,
    required List<CategoryModel> categories,
    required DateTime referenceUtc,
    int? maxLookbackMonths,
  }) {
    final PeriodRange targetRange = PeriodHelper.rangeFor(
      PeriodType.month,
      referenceUtc,
    );
    final String targetMonthKey = targetRange.key;

    final Map<String, CategoryModel> categoryById = {
      for (final CategoryModel category in categories) category.id: category,
    };

    final Map<String, int> overallByMonth = {};
    final Map<String, Map<String, int>> categoryByMonth = {};
    String? earliestMonthKey;

    for (final ExpenseEntry entry in expenses) {
      final CategoryModel? category = categoryById[entry.categoryId];
      if (AnalyticsCategoryName.isGoalSavingsName(category?.name)) {
        continue;
      }
      final String monthKey = PeriodHelper.keyForUtc(
        entry.spentAt,
        PeriodType.month,
      );
      if (monthKey.compareTo(targetMonthKey) >= 0) {
        continue;
      }
      if (earliestMonthKey == null ||
          monthKey.compareTo(earliestMonthKey) < 0) {
        earliestMonthKey = monthKey;
      }
      final String categoryName = category?.name ?? 'unknown';
      overallByMonth[monthKey] = (overallByMonth[monthKey] ?? 0) + entry.amount;
      final Map<String, int> catMonths = categoryByMonth.putIfAbsent(
        categoryName,
        () => <String, int>{},
      );
      catMonths[monthKey] = (catMonths[monthKey] ?? 0) + entry.amount;
    }

    if (earliestMonthKey == null) {
      return PredictionReport(
        targetMonthKey: targetMonthKey,
        overall: ExpensePrediction(
          targetMonthKey: targetMonthKey,
          predictedAmount: 0,
          method: PredictionMethod.insufficientData,
          monthsUsed: 0,
        ),
        byCategory: const <String, ExpensePrediction>{},
      );
    }

    final List<String> allCompletedMonths =
        SimulationPredictionCalculator._monthsBetweenInclusive(
          earliestMonthKey,
          PeriodHelper.previousPeriod(targetRange).key,
        );
    final List<String> activeMonths =
        maxLookbackMonths != null &&
            maxLookbackMonths > 0 &&
            allCompletedMonths.length > maxLookbackMonths
        ? allCompletedMonths.sublist(
            allCompletedMonths.length - maxLookbackMonths,
          )
        : allCompletedMonths;

    final List<int> overallSeries = [
      for (final String key in activeMonths) overallByMonth[key] ?? 0,
    ];
    final ExpensePrediction overall = predictFromSeries(
      targetMonthKey: targetMonthKey,
      monthlyTotals: overallSeries,
    );

    final Map<String, ExpensePrediction> byCategory = {};
    final List<String> sortedCategories = categoryByMonth.keys.toList()..sort();
    for (final String categoryName in sortedCategories) {
      final Map<String, int> catMap = categoryByMonth[categoryName]!;
      final List<int> catSeries = [
        for (final String key in activeMonths) catMap[key] ?? 0,
      ];
      byCategory[categoryName] = predictFromSeries(
        targetMonthKey: targetMonthKey,
        monthlyTotals: catSeries,
        categoryName: categoryName,
      );
    }

    return PredictionReport(
      targetMonthKey: targetMonthKey,
      overall: overall,
      byCategory: Map<String, ExpensePrediction>.unmodifiable(byCategory),
    );
  }

  /// Directly predicts the next value from an ordered list of monthly totals
  /// in integer cents using RÂ²-shrunk linear regression (`< 3` months falls
  /// back to the arithmetic mean).
  ExpensePrediction predictFromSeries({
    required String targetMonthKey,
    required List<int> monthlyTotals,
    String? categoryName,
  }) {
    final int n = monthlyTotals.length;
    if (n == 0) {
      return ExpensePrediction(
        targetMonthKey: targetMonthKey,
        predictedAmount: 0,
        method: PredictionMethod.insufficientData,
        monthsUsed: 0,
        categoryName: categoryName,
      );
    }

    int sum = 0;
    for (final int value in monthlyTotals) {
      sum += value;
    }
    final double yMean = sum / n;

    if (n < 3) {
      return ExpensePrediction(
        targetMonthKey: targetMonthKey,
        predictedAmount: math.max(0, yMean.round()),
        method: PredictionMethod.averageFallback,
        monthsUsed: n,
        categoryName: categoryName,
        rSquared: 0.0,
      );
    }

    final double xMean = (n - 1) / 2.0;
    double sxx = 0.0;
    double sxy = 0.0;
    double sst = 0.0;
    for (int i = 0; i < n; i++) {
      final double dx = i - xMean;
      final double dy = monthlyTotals[i] - yMean;
      sxx += dx * dx;
      sxy += dx * dy;
      sst += dy * dy;
    }

    final double olsSlope = sxx == 0.0 ? 0.0 : sxy / sxx;
    final double olsIntercept = yMean - (olsSlope * xMean);

    double sse = 0.0;
    for (int i = 0; i < n; i++) {
      final double err = monthlyTotals[i] - ((olsSlope * i) + olsIntercept);
      sse += err * err;
    }
    final double rSquared = sst == 0.0
        ? 0.0
        : (1.0 - (sse / sst)).clamp(0.0, 1.0);

    final double shrunkSlope = rSquared * olsSlope;
    final double nextEstimate = yMean + (shrunkSlope * (n - xMean));
    final int clamped = math.max(0, nextEstimate.round());

    return ExpensePrediction(
      targetMonthKey: targetMonthKey,
      predictedAmount: clamped,
      method: PredictionMethod.shrunkLinearRegression,
      monthsUsed: n,
      categoryName: categoryName,
      rSquared: rSquared,
    );
  }

  /// Combines a Phase 2 [regressionReport] finalized single amount with a
  /// Phase 1 [simulationReport] 90% Monte Carlo range (`[rangeMin, rangeMax]`),
  /// clamping the finalized amount inside the simulated 90% range when present
  /// so the exact forecast and range stay consistent.
  static PredictionReport combineWithSimulationRange({
    required PredictionReport regressionReport,
    required PredictionReport simulationReport,
  }) {
    ExpensePrediction mergeOne(ExpensePrediction reg, ExpensePrediction? sim) {
      if (reg.method == PredictionMethod.insufficientData) {
        return reg;
      }
      final int? low = sim?.rangeMin;
      final int? high = sim?.rangeMax;
      final int finalized = (low != null && high != null)
          ? reg.predictedAmount.clamp(low, high)
          : reg.predictedAmount;
      return ExpensePrediction(
        targetMonthKey: reg.targetMonthKey,
        predictedAmount: finalized,
        method: reg.method,
        monthsUsed: reg.monthsUsed,
        categoryName: reg.categoryName,
        rangeMin: low,
        rangeMax: high,
        simulationRuns: sim?.simulationRuns,
        rSquared: reg.rSquared,
      );
    }

    final Map<String, ExpensePrediction> mergedCats = {
      for (final MapEntry<String, ExpensePrediction> entry
          in regressionReport.byCategory.entries)
        entry.key: mergeOne(
          entry.value,
          simulationReport.byCategory[entry.key],
        ),
    };

    return PredictionReport(
      targetMonthKey: regressionReport.targetMonthKey,
      overall: mergeOne(regressionReport.overall, simulationReport.overall),
      byCategory: Map<String, ExpensePrediction>.unmodifiable(mergedCats),
    );
  }
}
