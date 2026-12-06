import 'dart:math' as math;

import '../data/models/analytics_category_names.dart';
import '../data/models/category_model.dart';
import '../data/models/expense_entry.dart';
import 'period.dart';

/// Detected unusual spending for a category within a specific month.
///
/// All monetary fields are integer cents.
class SpendingAnomaly {
  /// Creates an immutable [SpendingAnomaly].
  const SpendingAnomaly({
    required this.id,
    required this.categoryId,
    required this.categoryName,
    required this.monthKey,
    required this.actual,
    required this.expected,
    required this.difference,
    required this.isCategoryTotalAnomalous,
    required this.flaggedTransactions,
  });

  /// Deterministic identifier (`'$categoryName:$monthKey'`) used for dismissal.
  final String id;

  final String categoryId;
  final String categoryName;

  /// Canonical Colombo month key (`'YYYY-MM'`).
  final String monthKey;

  /// Actual total spend in this category and month (cents).
  final int actual;

  /// Expected normal spend based on the prior 6-month baseline mean (cents).
  final int expected;

  /// Signed excess over expected (`actual - expected`, cents).
  final int difference;

  /// Whether the category's monthly total exceeded `mean + 2 * stdDev`.
  final bool isCategoryTotalAnomalous;

  /// Individual transactions in this category and month exceeding the
  /// per-transaction threshold (`mean + 2 * stdDev` of prior 6-month
  /// transactions).
  final List<ExpenseEntry> flaggedTransactions;
}

/// Pure-Dart statistical anomaly detector comparing each category-month total
/// and individual transactions against `mean + 2 * standardDeviation` over the
/// previous 6 months.
class AnomalyDetector {
  /// Creates an [AnomalyDetector].
  ///
  /// When standard deviation is `0` (for example, fixed rent or identical
  /// recurring bills), a safe fallback flags a value only if it strictly
  /// exceeds [zeroStdDevMultiplier] times the mean (`1.5x` by default) and is
  /// greater than zero.
  const AnomalyDetector({
    this.lookbackMonths = 6,
    this.minHistoryMonths = 3,
    this.minTransactionSamples = 3,
    this.sigmaMultiplier = 2.0,
    this.zeroStdDevMultiplier = 1.5,
  });

  /// Number of prior calendar months used as the rolling baseline window.
  final int lookbackMonths;

  /// Minimum prior months required before flagging a category-month.
  final int minHistoryMonths;

  /// Minimum prior transactions required in a category before flagging
  /// individual transactions.
  final int minTransactionSamples;

  /// Standard deviation multiplier (`2.0` -> `mean + 2 * stdDev`).
  final double sigmaMultiplier;

  /// Fallback threshold multiplier when baseline standard deviation is `0`.
  ///
  /// Documented rule: if `stdDev == 0` and `mean > 0`, flag only when
  /// `value > mean * 1.5` so normal identical bills never trigger false alerts.
  final double zeroStdDevMultiplier;

  /// Scans [expenses] (excluding `goal_savings`) and returns all detected
  /// anomalies sorted chronologically by month, then category name.
  ///
  /// Optionally restrict detection to a single [targetMonthKey] (`'YYYY-MM'`)
  /// and exclude any anomaly whose [SpendingAnomaly.id] is in [dismissedIds].
  List<SpendingAnomaly> detect({
    required List<ExpenseEntry> expenses,
    required List<CategoryModel> categories,
    String? targetMonthKey,
    Set<String> dismissedIds = const <String>{},
  }) {
    if (expenses.isEmpty) {
      return const [];
    }

    final Map<String, CategoryModel> categoryById = {
      for (final CategoryModel category in categories) category.id: category,
    };

    // Group non-goal-savings expenses by categoryId and Colombo month key.
    final Map<String, Map<String, List<ExpenseEntry>>> txByCatAndMonth = {};
    final Map<String, Map<String, int>> totalByCatAndMonth = {};
    final Set<String> allMonths = {};

    for (final ExpenseEntry entry in expenses) {
      final CategoryModel? category = categoryById[entry.categoryId];
      if (AnalyticsCategoryName.isGoalSavingsName(category?.name)) {
        continue;
      }
      final String monthKey = PeriodHelper.keyForUtc(
        entry.spentAt,
        PeriodType.month,
      );
      allMonths.add(monthKey);

      final Map<String, List<ExpenseEntry>> catMonths = txByCatAndMonth
          .putIfAbsent(entry.categoryId, () => <String, List<ExpenseEntry>>{});
      catMonths.putIfAbsent(monthKey, () => <ExpenseEntry>[]).add(entry);

      final Map<String, int> catTotals = totalByCatAndMonth.putIfAbsent(
        entry.categoryId,
        () => <String, int>{},
      );
      catTotals[monthKey] = (catTotals[monthKey] ?? 0) + entry.amount;
    }

    if (allMonths.isEmpty) {
      return const [];
    }

    final List<String> sortedMonths = allMonths.toList()..sort();
    final String earliestMonth = sortedMonths.first;
    final List<String> monthsToEvaluate = targetMonthKey != null
        ? <String>[targetMonthKey]
        : sortedMonths;

    final List<SpendingAnomaly> anomalies = [];

    for (final String monthKey in monthsToEvaluate) {
      final PeriodRange targetRange = PeriodHelper.parseMonthKey(monthKey);
      final List<String> priorMonthKeys =
          PeriodHelper.lastNMonths(
                targetRange.startUtc,
                lookbackMonths,
                includeReferenceMonth: false,
              )
              .map((PeriodRange r) => r.key)
              .where((String key) => key.compareTo(earliestMonth) >= 0)
              .toList(growable: false);

      if (priorMonthKeys.length < minHistoryMonths) {
        continue;
      }

      final List<String> sortedCategoryIds = txByCatAndMonth.keys.toList()
        ..sort((String a, String b) {
          final String nameA = categoryById[a]?.name ?? a;
          final String nameB = categoryById[b]?.name ?? b;
          return nameA.compareTo(nameB);
        });

      for (final String categoryId in sortedCategoryIds) {
        final String categoryName = categoryById[categoryId]?.name ?? 'unknown';
        final String anomalyId = '$categoryName:$monthKey';
        if (dismissedIds.contains(anomalyId)) {
          continue;
        }

        final Map<String, int> catTotals = totalByCatAndMonth[categoryId]!;
        final List<ExpenseEntry> currentTxs =
            txByCatAndMonth[categoryId]![monthKey] ?? const <ExpenseEntry>[];
        final int actualTotal = catTotals[monthKey] ?? 0;
        if (actualTotal <= 0 && currentTxs.isEmpty) {
          continue;
        }

        // 1. Category monthly total check against previous up-to-6 months.
        final List<int> priorTotals = [
          for (final String priorKey in priorMonthKeys)
            catTotals[priorKey] ?? 0,
        ];
        final _Stats monthStats = _computeStats(priorTotals);
        final bool isMonthAnomalous = _exceedsThreshold(
          actualTotal,
          monthStats,
        );

        // 2. Single-transaction check against prior 6 months' transactions.
        final List<int> priorTxAmounts = [];
        final Map<String, List<ExpenseEntry>> catMonthTxs =
            txByCatAndMonth[categoryId]!;
        for (final String priorKey in priorMonthKeys) {
          final List<ExpenseEntry>? list = catMonthTxs[priorKey];
          if (list == null) {
            continue;
          }
          for (final ExpenseEntry tx in list) {
            priorTxAmounts.add(tx.amount);
          }
        }

        final List<ExpenseEntry> flaggedTransactions = [];
        _Stats? txStats;
        if (priorTxAmounts.length >= minTransactionSamples) {
          txStats = _computeStats(priorTxAmounts);
          for (final ExpenseEntry tx in currentTxs) {
            if (_exceedsThreshold(tx.amount, txStats)) {
              flaggedTransactions.add(tx);
            }
          }
        }

        // If the month total is anomalous but no single transaction crossed the
        // per-transaction threshold on its own, attribute the anomaly to the
        // top contributing transaction(s) in that month so the UI always shows
        // the transaction(s) that caused the anomaly.
        if (isMonthAnomalous &&
            flaggedTransactions.isEmpty &&
            currentTxs.isNotEmpty) {
          final List<ExpenseEntry> sortedByAmount =
              List<ExpenseEntry>.of(currentTxs)..sort(
                (ExpenseEntry a, ExpenseEntry b) =>
                    b.amount.compareTo(a.amount),
              );
          final double baselineTxMean = txStats?.mean ?? 0.0;
          final List<ExpenseEntry> aboveMean = sortedByAmount
              .where((ExpenseEntry tx) => tx.amount > baselineTxMean)
              .toList(growable: false);
          if (aboveMean.isNotEmpty) {
            flaggedTransactions.addAll(aboveMean);
          } else {
            flaggedTransactions.add(sortedByAmount.first);
          }
        }

        if (isMonthAnomalous || flaggedTransactions.isNotEmpty) {
          final int expectedTotal = monthStats.mean.round();
          anomalies.add(
            SpendingAnomaly(
              id: anomalyId,
              categoryId: categoryId,
              categoryName: categoryName,
              monthKey: monthKey,
              actual: actualTotal,
              expected: expectedTotal,
              difference: actualTotal - expectedTotal,
              isCategoryTotalAnomalous: isMonthAnomalous,
              flaggedTransactions: List.unmodifiable(flaggedTransactions),
            ),
          );
        }
      }
    }

    return List.unmodifiable(anomalies);
  }

  bool _exceedsThreshold(int value, _Stats stats) {
    if (value <= 0) {
      return false;
    }
    if (stats.stdDev == 0.0) {
      // Safe fallback when stdDev == 0: avoid false flags on constant values;
      // flag only if value exceeds 1.5x the baseline mean (and mean > 0).
      if (stats.mean <= 0.0) {
        return false;
      }
      return value > (stats.mean * zeroStdDevMultiplier);
    }
    final double threshold = stats.mean + (sigmaMultiplier * stats.stdDev);
    return value > threshold;
  }

  static _Stats _computeStats(List<int> values) {
    final int n = values.length;
    if (n == 0) {
      return const _Stats(mean: 0.0, stdDev: 0.0);
    }
    double sum = 0.0;
    for (final int v in values) {
      sum += v;
    }
    final double mean = sum / n;
    double sumSquaredDiffs = 0.0;
    for (final int v in values) {
      final double diff = v - mean;
      sumSquaredDiffs += diff * diff;
    }
    final double stdDev = math.sqrt(sumSquaredDiffs / n);
    return _Stats(mean: mean, stdDev: stdDev);
  }
}

class _Stats {
  const _Stats({required this.mean, required this.stdDev});

  final double mean;
  final double stdDev;
}
