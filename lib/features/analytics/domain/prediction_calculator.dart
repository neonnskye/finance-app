import 'dart:math' as math;

import '../data/models/analytics_category_names.dart';
import '../data/models/category_model.dart';
import '../data/models/expense_entry.dart';
import 'period.dart';

/// Method used to produce an [ExpensePrediction].
enum PredictionMethod { linearRegression, averageFallback, insufficientData }

/// Next-month expense forecast for either overall spending or one category.
class ExpensePrediction {
  /// Creates an immutable [ExpensePrediction].
  const ExpensePrediction({
    required this.targetMonthKey,
    required this.predictedAmount,
    required this.method,
    required this.monthsUsed,
    this.categoryName,
  });

  /// Canonical month key (`'YYYY-MM'`) being predicted.
  final String targetMonthKey;

  /// Predicted expense amount in integer cents (never negative).
  final int predictedAmount;

  /// Algorithm used (`linearRegression`, `averageFallback`, or
  /// `insufficientData`).
  final PredictionMethod method;

  /// Number of prior full months used to compute the forecast.
  final int monthsUsed;

  /// Category name when predicting a single category, or `null` for overall.
  final String? categoryName;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is ExpensePrediction &&
            other.targetMonthKey == targetMonthKey &&
            other.predictedAmount == predictedAmount &&
            other.method == method &&
            other.monthsUsed == monthsUsed &&
            other.categoryName == categoryName);
  }

  @override
  int get hashCode => Object.hash(
    targetMonthKey,
    predictedAmount,
    method,
    monthsUsed,
    categoryName,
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

  /// Overall predicted expenses (excluding `goal_savings`).
  final ExpensePrediction overall;

  /// Per-category predicted expenses keyed by category name.
  final Map<String, ExpensePrediction> byCategory;
}

/// Pure-Dart expense forecaster using simple OLS linear regression over the
/// last 5–6 full months, falling back to an average when fewer than 3 full
/// months are available.
class PredictionCalculator {
  /// Creates a [PredictionCalculator].
  const PredictionCalculator();

  /// Predicts expenses for the Colombo month of [referenceUtc], strictly
  /// excluding transactions in [referenceUtc]'s partial month and later.
  ///
  /// Uses up to [lookbackMonths] (default `6`) full months immediately
  /// preceding the target month. Excludes `goal_savings` rows.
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
