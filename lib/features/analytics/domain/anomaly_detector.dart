import '../data/models/analytics_category_names.dart';
import '../data/models/category_model.dart';
import '../data/models/expense_entry.dart';
import 'period.dart';

/// Merchant-level attribution entry inside a detected [SpendingAnomaly].
///
/// [unusualAmount] represents that merchant's exact share of the period's
/// unusual overspending (`actual - expected`, integer cents) so that summing
/// [SpendingAnomaly.merchantBreakdowns] reconciles cent-for-cent with
/// [SpendingAnomaly.displayAmount].
class AnomalyMerchantDriver {
  /// Creates an immutable [AnomalyMerchantDriver].
  const AnomalyMerchantDriver({
    required this.merchant,
    required this.unusualAmount,
    required this.transactionCount,
    required this.hasSingleTxSpike,
  });

  /// Display merchant name.
  final String merchant;

  /// Merchant's allocated unusual overspending amount (integer cents).
  final int unusualAmount;

  /// Number of unusual transactions recorded for this merchant in the period.
  final int transactionCount;

  /// Whether at least one transaction for this merchant crossed the
  /// per-transaction spike threshold.
  final bool hasSingleTxSpike;
}

/// Detected unusual spending for a category within a specific week, month, or
/// year.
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
    this.merchantBreakdowns = const <AnomalyMerchantDriver>[],
    this.periodTransactions = const <ExpenseEntry>[],
    this.singleTransactionOutlierIds = const <String>{},
    this.periodType = PeriodType.month,
    this.modifiedZScore,
  });

  /// Deterministic identifier used for dismissal.
  final String id;

  final String categoryId;
  final String categoryName;

  /// Granularity at which this anomaly was detected (`week`, `month`, `year`).
  final PeriodType periodType;

  /// Canonical Asia/Colombo period key (`'YYYY-MM-DD'` for week, `'YYYY-MM'`
  /// for month, `'YYYY'` for year).
  final String monthKey;

  /// Canonical period key alias matching [monthKey].
  String get periodKey => monthKey;

  /// Actual total spend in this category and period (cents).
  final int actual;

  /// Expected normal spend based on the baseline median across all prior
  /// completed periods (cents).
  final int expected;

  /// Signed excess over expected (`actual - expected`, cents).
  final int difference;

  /// Whether the category's period total crossed the anomaly threshold.
  final bool isCategoryTotalAnomalous;

  /// Modified Z-Score (`M`) computed for the category's period total against
  /// all prior completed periods (`n >= 3`), or `null` when the early-history
  /// (`n = 1..2`) or constant-baseline (`1.5x`) rule was used.
  final double? modifiedZScore;

  /// Individual transactions in this category and period exceeding the
  /// per-transaction Modified Z-Score threshold (or attributed above-median
  /// drivers when the period total spiked without a single outlier row).
  final List<ExpenseEntry> flaggedTransactions;

  /// Per-merchant unusual overspending breakdown whose [AnomalyMerchantDriver.unusualAmount]
  /// values sum cent-for-cent to [displayAmount] (`actual - normalAmount`).
  final List<AnomalyMerchantDriver> merchantBreakdowns;

  /// All transactions recorded in this category during [monthKey], sorted
  /// highest amount first. Their amounts sum to [actual].
  final List<ExpenseEntry> periodTransactions;

  /// IDs of transactions that individually crossed the per-transaction
  /// Modified Z-Score threshold (excludes attribution-fallback rows).
  final Set<String> singleTransactionOutlierIds;

  /// Unusual transactions that caused this anomaly, sorted highest amount first.
  List<ExpenseEntry> get displayTransactions => flaggedTransactions;

  /// Normal baseline portion of this period's spend (integer cents), rendered
  /// in gray at the bottom of the stacked anomaly bar (`expected` clamped to
  /// `[0, actual]`).
  int get normalAmount => expected.clamp(0, actual);

  /// Exact unusual / excess overspending amount (`actual - normalAmount`,
  /// integer cents), rendered in red above the gray [normalAmount] base,
  /// summed in the top `TOTAL` trend chart, and matched cent-for-cent by
  /// [merchantBreakdowns].
  int get displayAmount => (actual - normalAmount).clamp(0, actual);
}

/// Pure-Dart rolling-window spending anomaly detector using the **Modified
/// Z-Score (MAD — Iglewicz & Hoaglin)** over the **latest completed prior
/// periods**:
/// - **Weekly (`PeriodType.week`):** latest **6** completed prior weeks
/// - **Monthly (`PeriodType.month`):** latest **4** completed prior months
/// - **Yearly (`PeriodType.year`):** latest **3** completed prior years
///
/// Using a recent sliding window lets the baseline adapt naturally as prices
/// and lifestyle habits evolve, while ramp-up rules support new users:
/// - **0 completed prior periods** (Week 1 / Month 1 / Year 1): 0 anomalies.
/// - **1–2 completed prior periods** (Week 2–3 / Month 2–3 / Year 2–3):
///   early-history ratio rule (`actual > 1.5 * median` when `median > 0`).
/// - **3+ completed prior periods** (up to the rolling window cap):
///   - Primary (`MAD > 0`): `M = 0.6745 * (x - median) / MAD`
///   - `MeanAD` fallback (`MAD == 0`, `MeanAD > 0`):
///     `M = 0.7979 * (x - median) / MeanAD`
///   - Constant-baseline fallback (`MAD == 0`, `MeanAD == 0`):
///     `x > median * 1.5` when `median > 0`.
///
/// By default, flags **upper-tail overspending spikes only** (`M > 3.5`).
class AnomalyDetector {
  /// Creates an [AnomalyDetector].
  const AnomalyDetector({
    this.weeklyLookbackPeriods = 6,
    this.monthlyLookbackPeriods = 4,
    this.yearlyLookbackPeriods = 3,
    this.minEarlyHistoryPeriods = 1,
    this.minMadHistoryPeriods = 3,
    this.minTransactionSamples = 3,
    this.modifiedZThreshold = 3.5,
    this.zeroScaleMultiplier = 1.5,
    this.upperTailOnly = true,
  });

  /// Maximum latest completed prior weeks used in Weekly baseline (`6`).
  final int weeklyLookbackPeriods;

  /// Maximum latest completed prior months used in Monthly baseline (`4`).
  final int monthlyLookbackPeriods;

  /// Maximum latest completed prior years used in Yearly baseline (`3`).
  final int yearlyLookbackPeriods;

  /// Returns the rolling lookback window length for [periodType].
  int lookbackPeriodsFor(PeriodType periodType) {
    return switch (periodType) {
      PeriodType.week => weeklyLookbackPeriods,
      PeriodType.month => monthlyLookbackPeriods,
      PeriodType.year => yearlyLookbackPeriods,
    };
  }

  /// Minimum completed prior periods required before applying the early-history
  /// ratio check (`1` -> starts from Week 2, Month 2, Year 2).
  final int minEarlyHistoryPeriods;

  /// Minimum completed prior periods required before applying full Modified
  /// Z-Score (MAD) (`3` -> starts from Week 4, Month 4, Year 4).
  final int minMadHistoryPeriods;

  /// Minimum prior transactions required in a category before flagging
  /// individual transactions.
  final int minTransactionSamples;

  /// Iglewicz & Hoaglin Modified Z-Score threshold (`3.5` by default).
  final double modifiedZThreshold;

  /// Multiplier used for early-history (`n = 1..2`) and zero-spread constant
  /// baselines (`1.5x` by default).
  final double zeroScaleMultiplier;

  /// When `true` (default), only unusually *high* spending is flagged.
  final bool upperTailOnly;

  /// Scans [expenses] (excluding `goal_savings`) at [periodType] granularity
  /// using **all completed prior periods** as the growing baseline, returning
  /// all detected anomalies sorted chronologically by period, then category.
  ///
  /// Optionally restrict detection to a single [targetPeriodKey] (or legacy
  /// [targetMonthKey]) and exclude any anomaly whose [SpendingAnomaly.id] is
  /// in [dismissedIds].
  List<SpendingAnomaly> detect({
    required List<ExpenseEntry> expenses,
    required List<CategoryModel> categories,
    PeriodType periodType = PeriodType.month,
    String? targetPeriodKey,
    String? targetMonthKey,
    Set<String> dismissedIds = const <String>{},
  }) {
    if (expenses.isEmpty) {
      return const [];
    }

    final Map<String, CategoryModel> categoryById = {
      for (final CategoryModel category in categories) category.id: category,
    };

    // Group non-goal-savings expenses by categoryId and Colombo period key.
    final Map<String, Map<String, List<ExpenseEntry>>> txByCatAndPeriod = {};
    final Map<String, Map<String, int>> totalByCatAndPeriod = {};
    final Set<String> allPeriods = {};

    for (final ExpenseEntry entry in expenses) {
      final CategoryModel? category = categoryById[entry.categoryId];
      if (AnalyticsCategoryName.isGoalSavingsName(category?.name)) {
        continue;
      }
      final String periodKey = PeriodHelper.keyForUtc(
        entry.spentAt,
        periodType,
      );
      allPeriods.add(periodKey);

      final Map<String, List<ExpenseEntry>> catPeriods = txByCatAndPeriod
          .putIfAbsent(entry.categoryId, () => <String, List<ExpenseEntry>>{});
      catPeriods.putIfAbsent(periodKey, () => <ExpenseEntry>[]).add(entry);

      final Map<String, int> catTotals = totalByCatAndPeriod.putIfAbsent(
        entry.categoryId,
        () => <String, int>{},
      );
      catTotals[periodKey] = (catTotals[periodKey] ?? 0) + entry.amount;
    }

    if (allPeriods.isEmpty) {
      return const [];
    }

    final List<String> sortedPeriods = allPeriods.toList()..sort();
    final String earliestPeriod = sortedPeriods.first;
    final String? resolvedTarget = targetPeriodKey ?? targetMonthKey;
    final List<String> periodsToEvaluate = resolvedTarget != null
        ? <String>[resolvedTarget]
        : sortedPeriods;

    final List<SpendingAnomaly> anomalies = [];

    final int maxLookback = lookbackPeriodsFor(periodType);

    for (final String periodKey in periodsToEvaluate) {
      final List<String> priorPeriodKeys = _recentPriorPeriodKeys(
        targetKey: periodKey,
        earliestKey: earliestPeriod,
        periodType: periodType,
        maxLookback: maxLookback,
      );

      if (priorPeriodKeys.length < minEarlyHistoryPeriods) {
        continue;
      }

      final List<String> sortedCategoryIds = txByCatAndPeriod.keys.toList()
        ..sort((String a, String b) {
          final String nameA = categoryById[a]?.name ?? a;
          final String nameB = categoryById[b]?.name ?? b;
          return nameA.compareTo(nameB);
        });

      for (final String categoryId in sortedCategoryIds) {
        final String categoryName = categoryById[categoryId]?.name ?? 'unknown';
        final String anomalyId = periodType == PeriodType.month
            ? '$categoryName:$periodKey'
            : '${periodType.name}:$categoryName:$periodKey';
        if (dismissedIds.contains(anomalyId)) {
          continue;
        }

        final Map<String, int> catTotals = totalByCatAndPeriod[categoryId]!;
        final List<ExpenseEntry> currentTxs =
            txByCatAndPeriod[categoryId]![periodKey] ?? const <ExpenseEntry>[];
        final int actualTotal = catTotals[periodKey] ?? 0;
        if (actualTotal <= 0 && currentTxs.isEmpty) {
          continue;
        }

        // 1. Period-total check across the latest completed prior periods
        // (independent for Weekly / Monthly / Yearly):
        // - 0 prior periods -> skipped above (strictly 0 anomalies)
        // - 1-2 prior periods -> early-history 1.5x median rule
        // - 3+ prior periods -> full Modified Z-Score (MAD > 3.5, upper-tail)
        //   with MeanAD (0.7979) and 1.5x constant-baseline fallbacks.
        final List<int> priorTotals = [
          for (final String priorKey in priorPeriodKeys)
            catTotals[priorKey] ?? 0,
        ];
        final _MadStats periodStats = _computeMadStats(priorTotals);
        final ({bool isAnomaly, double? score}) periodEval =
            priorTotals.length < minMadHistoryPeriods
            ? _evaluateEarlyHistory(actualTotal, periodStats.median)
            : _evaluateMad(actualTotal, periodStats);
        final bool isPeriodAnomalous = periodEval.isAnomaly;
        if (!isPeriodAnomalous) {
          continue;
        }

        // 2. Merchant-baseline excess attribution inside the anomalous period:
        // isolate ONLY the specific unusual transactions that pushed spending
        // above normal (excluding unchanged recurring items like fixed rent or
        // normal local bus fares).
        final List<int> priorTxAmounts = [];
        final Map<String, List<ExpenseEntry>> catPeriodTxs =
            txByCatAndPeriod[categoryId]!;
        final Map<String, Map<String, int>> priorMerchantPeriodTotals =
            <String, Map<String, int>>{};
        for (final String priorKey in priorPeriodKeys) {
          final List<ExpenseEntry>? list = catPeriodTxs[priorKey];
          if (list == null) {
            continue;
          }
          for (final ExpenseEntry tx in list) {
            priorTxAmounts.add(tx.amount);
            final String normMerchant = tx.merchant.trim().toLowerCase();
            final Map<String, int> byPeriod = priorMerchantPeriodTotals
                .putIfAbsent(normMerchant, () => <String, int>{});
            byPeriod[priorKey] = (byPeriod[priorKey] ?? 0) + tx.amount;
          }
        }

        final Set<String> rawSingleTxOutlierIds = <String>{};
        if (priorTxAmounts.length >= minTransactionSamples) {
          final _MadStats txStats = _computeMadStats(priorTxAmounts);
          for (final ExpenseEntry tx in currentTxs) {
            if (_evaluateMad(tx.amount, txStats).isAnomaly) {
              rawSingleTxOutlierIds.add(tx.id);
            }
          }
        }

        final Map<String, List<ExpenseEntry>> currentByMerchant =
            <String, List<ExpenseEntry>>{};
        for (final ExpenseEntry tx in currentTxs) {
          final String normMerchant = tx.merchant.trim().toLowerCase();
          currentByMerchant
              .putIfAbsent(normMerchant, () => <ExpenseEntry>[])
              .add(tx);
        }

        final List<ExpenseEntry> flaggedTransactions = [];
        final Set<String> singleTxOutlierIds = <String>{};
        final List<({String merchant, int weight, int txCount, bool hasSpike})>
        driverWeights = [];

        for (final MapEntry<String, List<ExpenseEntry>> entry
            in currentByMerchant.entries) {
          final String normMerchant = entry.key;
          final List<ExpenseEntry> merchantTxs = entry.value;
          final int currMerchantTotal = merchantTxs.fold<int>(
            0,
            (int sum, ExpenseEntry tx) => sum + tx.amount,
          );
          final Map<String, int>? priorByPeriod =
              priorMerchantPeriodTotals[normMerchant];
          final List<int> priorSeries = <int>[
            for (final String priorKey in priorPeriodKeys)
              priorByPeriod?[priorKey] ?? 0,
          ];
          final int merchantExpected = _computeMadStats(priorSeries).median
              .round();
          final int merchantExcess = currMerchantTotal - merchantExpected;
          if (merchantExcess <= 0) {
            continue;
          }

          final List<ExpenseEntry> prioritized =
              List<ExpenseEntry>.of(merchantTxs)
                ..sort((ExpenseEntry a, ExpenseEntry b) {
                  final bool aOut = rawSingleTxOutlierIds.contains(a.id);
                  final bool bOut = rawSingleTxOutlierIds.contains(b.id);
                  if (aOut != bOut) {
                    return aOut ? -1 : 1;
                  }
                  final int amountCmp = b.amount.compareTo(a.amount);
                  if (amountCmp != 0) {
                    return amountCmp;
                  }
                  return b.spentAt.compareTo(a.spentAt);
                });

          int covered = 0;
          int pickedCount = 0;
          bool merchantHasSpike = false;
          for (final ExpenseEntry tx in prioritized) {
            flaggedTransactions.add(tx);
            pickedCount += 1;
            if (rawSingleTxOutlierIds.contains(tx.id)) {
              singleTxOutlierIds.add(tx.id);
              merchantHasSpike = true;
            }
            covered += tx.amount;
            if (covered >= merchantExcess) {
              break;
            }
          }
          driverWeights.add((
            merchant: prioritized.first.merchant,
            weight: merchantExcess,
            txCount: pickedCount,
            hasSpike: merchantHasSpike,
          ));
        }

        // Defensive fallback if merchant medians prevented any pick despite a
        // period-total spike: pick largest transactions until covering excess.
        final int expectedTotal = periodStats.median.round();
        final int normalBase = expectedTotal.clamp(0, actualTotal);
        final int totalUnusual = (actualTotal - normalBase).clamp(
          0,
          actualTotal,
        );

        if (flaggedTransactions.isEmpty && currentTxs.isNotEmpty) {
          final int targetExcess = totalUnusual > 0
              ? totalUnusual
              : actualTotal;
          final List<ExpenseEntry> sortedByAmount =
              List<ExpenseEntry>.of(currentTxs)..sort(
                (ExpenseEntry a, ExpenseEntry b) =>
                    b.amount.compareTo(a.amount),
              );
          int covered = 0;
          final Map<
            String,
            ({String merchant, int amount, int count, bool spike})
          >
          fallbackByMerchant = {};
          for (final ExpenseEntry tx in sortedByAmount) {
            flaggedTransactions.add(tx);
            final bool isSpike = rawSingleTxOutlierIds.contains(tx.id);
            if (isSpike) {
              singleTxOutlierIds.add(tx.id);
            }
            final String norm = tx.merchant.trim().toLowerCase();
            final existing = fallbackByMerchant[norm];
            if (existing == null) {
              fallbackByMerchant[norm] = (
                merchant: tx.merchant,
                amount: tx.amount,
                count: 1,
                spike: isSpike,
              );
            } else {
              fallbackByMerchant[norm] = (
                merchant: existing.merchant,
                amount: existing.amount + tx.amount,
                count: existing.count + 1,
                spike: existing.spike || isSpike,
              );
            }
            covered += tx.amount;
            if (covered >= targetExcess) {
              break;
            }
          }
          for (final item in fallbackByMerchant.values) {
            driverWeights.add((
              merchant: item.merchant,
              weight: item.amount,
              txCount: item.count,
              hasSpike: item.spike,
            ));
          }
        }

        // Allocate the exact period unusual amount (actual - expected) across
        // overspending merchants using largest-remainder integer-cent rounding
        // so the breakdown reconciles 100% cent-for-cent with `displayAmount`.
        final List<AnomalyMerchantDriver> merchantBreakdowns =
            _allocateUnusualAcrossDrivers(
              totalUnusual: totalUnusual,
              drivers: driverWeights,
            );

        flaggedTransactions.sort((ExpenseEntry a, ExpenseEntry b) {
          final int amountCmp = b.amount.compareTo(a.amount);
          if (amountCmp != 0) {
            return amountCmp;
          }
          return b.spentAt.compareTo(a.spentAt);
        });

        final List<ExpenseEntry> sortedPeriodTxs =
            List<ExpenseEntry>.of(currentTxs)..sort(
              (ExpenseEntry a, ExpenseEntry b) => b.amount.compareTo(a.amount),
            );
        anomalies.add(
          SpendingAnomaly(
            id: anomalyId,
            categoryId: categoryId,
            categoryName: categoryName,
            periodType: periodType,
            monthKey: periodKey,
            actual: actualTotal,
            expected: expectedTotal,
            difference: actualTotal - expectedTotal,
            isCategoryTotalAnomalous: true,
            modifiedZScore: periodEval.score,
            flaggedTransactions: List.unmodifiable(flaggedTransactions),
            merchantBreakdowns: List.unmodifiable(merchantBreakdowns),
            periodTransactions: List.unmodifiable(sortedPeriodTxs),
            singleTransactionOutlierIds: Set.unmodifiable(singleTxOutlierIds),
          ),
        );
      }
    }

    return List.unmodifiable(anomalies);
  }

  ({bool isAnomaly, double? score}) _evaluateEarlyHistory(
    int value,
    double median,
  ) {
    if (value <= 0 || median <= 0.0) {
      return (isAnomaly: false, score: null);
    }
    final bool flagged = upperTailOnly
        ? value > (median * zeroScaleMultiplier)
        : (value > (median * zeroScaleMultiplier) ||
              value < (median / zeroScaleMultiplier));
    return (isAnomaly: flagged, score: null);
  }

  ({bool isAnomaly, double? score}) _evaluateMad(int value, _MadStats stats) {
    if (value <= 0) {
      return (isAnomaly: false, score: null);
    }

    if (stats.mad > 0.0) {
      final double score = 0.6745 * (value - stats.median) / stats.mad;
      final bool flagged = upperTailOnly
          ? score > modifiedZThreshold
          : score.abs() > modifiedZThreshold;
      return (isAnomaly: flagged, score: score);
    }

    if (stats.meanAbsDev > 0.0) {
      // Standard Iglewicz & Hoaglin fallback when >50% of baseline values are
      // identical (MAD == 0, MeanAD > 0).
      final double score = 0.7979 * (value - stats.median) / stats.meanAbsDev;
      final bool flagged = upperTailOnly
          ? score > modifiedZThreshold
          : score.abs() > modifiedZThreshold;
      return (isAnomaly: flagged, score: score);
    }

    // Constant-baseline fallback when MAD == 0 and MeanAD == 0.
    return _evaluateEarlyHistory(value, stats.median);
  }

  static List<String> _recentPriorPeriodKeys({
    required String targetKey,
    required String earliestKey,
    required PeriodType periodType,
    required int maxLookback,
  }) {
    if (maxLookback <= 0 || targetKey.compareTo(earliestKey) <= 0) {
      return const <String>[];
    }
    final List<String> reversed = <String>[];
    PeriodRange cursor = PeriodHelper.previousPeriod(
      _parseKey(targetKey, periodType),
    );
    while (reversed.length < maxLookback &&
        cursor.key.compareTo(earliestKey) >= 0) {
      reversed.add(cursor.key);
      cursor = PeriodHelper.previousPeriod(cursor);
    }
    return reversed.reversed.toList(growable: false);
  }

  static PeriodRange _parseKey(String key, PeriodType type) {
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

  static List<AnomalyMerchantDriver> _allocateUnusualAcrossDrivers({
    required int totalUnusual,
    required List<({String merchant, int weight, int txCount, bool hasSpike})>
    drivers,
  }) {
    if (totalUnusual <= 0 || drivers.isEmpty) {
      return const <AnomalyMerchantDriver>[];
    }
    if (drivers.length == 1) {
      final d = drivers.first;
      return <AnomalyMerchantDriver>[
        AnomalyMerchantDriver(
          merchant: d.merchant,
          unusualAmount: totalUnusual,
          transactionCount: d.txCount,
          hasSingleTxSpike: d.hasSpike,
        ),
      ];
    }

    final int weightSum = drivers.fold<int>(
      0,
      (int sum, d) => sum + (d.weight > 0 ? d.weight : 0),
    );
    if (weightSum <= 0) {
      return const <AnomalyMerchantDriver>[];
    }

    final List<int> floors = List<int>.filled(drivers.length, 0);
    final List<({int index, double remainder})> remainders = [];
    int allocated = 0;

    for (int i = 0; i < drivers.length; i++) {
      final int w = drivers[i].weight > 0 ? drivers[i].weight : 0;
      final double exact = (totalUnusual * w) / weightSum;
      final int floorVal = exact.floor();
      floors[i] = floorVal;
      allocated += floorVal;
      remainders.add((index: i, remainder: exact - floorVal));
    }

    final int leftover = totalUnusual - allocated;
    remainders.sort((a, b) => b.remainder.compareTo(a.remainder));
    for (int i = 0; i < leftover && i < remainders.length; i++) {
      floors[remainders[i].index] += 1;
    }

    final List<AnomalyMerchantDriver> result = <AnomalyMerchantDriver>[
      for (int i = 0; i < drivers.length; i++)
        if (floors[i] > 0)
          AnomalyMerchantDriver(
            merchant: drivers[i].merchant,
            unusualAmount: floors[i],
            transactionCount: drivers[i].txCount,
            hasSingleTxSpike: drivers[i].hasSpike,
          ),
    ];
    result.sort((AnomalyMerchantDriver a, AnomalyMerchantDriver b) {
      final int cmp = b.unusualAmount.compareTo(a.unusualAmount);
      return cmp != 0 ? cmp : a.merchant.compareTo(b.merchant);
    });
    return result;
  }

  static _MadStats _computeMadStats(List<int> values) {
    if (values.isEmpty) {
      return const _MadStats(median: 0.0, mad: 0.0, meanAbsDev: 0.0);
    }
    final List<double> sorted =
        values.map((int v) => v.toDouble()).toList(growable: false)..sort();
    final double median = percentileInc(sorted, 0.50);
    final List<double> absDevs =
        sorted.map((double v) => (v - median).abs()).toList(growable: false)
          ..sort();
    final double mad = percentileInc(absDevs, 0.50);
    double sumAbsDev = 0.0;
    for (final double d in absDevs) {
      sumAbsDev += d;
    }
    final double meanAbsDev = sumAbsDev / absDevs.length;
    return _MadStats(median: median, mad: mad, meanAbsDev: meanAbsDev);
  }

  /// Linear-interpolated inclusive percentile matching `PERCENTILE.INC`.
  static double percentileInc(List<double> sortedValues, double p) {
    assert(sortedValues.isNotEmpty);
    assert(p >= 0.0 && p <= 1.0);
    if (sortedValues.length == 1) {
      return sortedValues.first;
    }
    final double index = p * (sortedValues.length - 1);
    final int lower = index.floor();
    final int upper = index.ceil();
    if (lower == upper) {
      return sortedValues[lower];
    }
    final double weight = index - lower;
    return sortedValues[lower] +
        weight * (sortedValues[upper] - sortedValues[lower]);
  }
}

class _MadStats {
  const _MadStats({
    required this.median,
    required this.mad,
    required this.meanAbsDev,
  });

  final double median;
  final double mad;
  final double meanAbsDev;
}
