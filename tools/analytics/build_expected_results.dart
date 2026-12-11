import 'dart:convert';
import 'dart:io';

/// Independent plain-Dart answer-key builder for `assets/mock/expected_results.json`.
///
/// Does NOT import anything from `lib/features/analytics/` so unit tests verify
/// the app's calculators against an independent ground truth.
///
/// Grouping rules:
/// - Asia/Colombo fixed offset (`UTC+05:30`)
/// - Monday week start
/// - Integer cents
/// - `goal_savings` excluded from `expenses`, tracked separately in `goal_savings`
/// - `savings = income - expenses`
void main(List<String> args) {
  final String mockDir = _argValue(args, '--dir') ?? 'assets/mock';

  final List<Map<String, Object?>> categories = _readJsonList(
    '$mockDir/categories.json',
  );
  final List<Map<String, Object?>> income = _readJsonList(
    '$mockDir/income_entries.json',
  );
  final List<Map<String, Object?>> realExpenses = _readJsonList(
    '$mockDir/expense_entries.json',
  );
  final File syntheticFile = File('$mockDir/goal_savings_synthetic.json');
  final List<Map<String, Object?>> syntheticGoals = syntheticFile.existsSync()
      ? _readJsonList(syntheticFile.path)
      : const <Map<String, Object?>>[];

  final Map<String, String> catNameById = <String, String>{
    for (final Map<String, Object?> c in categories)
      c['id']! as String: c['name']! as String,
  };

  // Verify expenses & income are identical with vs without synthetic goal rows.
  final _Aggregated withoutSynthetic = _aggregate(
    income: income,
    expenses: realExpenses,
    catNameById: catNameById,
  );
  final List<Map<String, Object?>> mergedExpenses = <Map<String, Object?>>[
    ...realExpenses,
    ...syntheticGoals,
  ];
  final _Aggregated withSynthetic = _aggregate(
    income: income,
    expenses: mergedExpenses,
    catNameById: catNameById,
  );

  for (final String month in withSynthetic.monthly.keys) {
    final int expWith = withSynthetic.monthly[month]!['expenses']! as int;
    final int expWithout =
        (withoutSynthetic.monthly[month]?['expenses'] as int?) ?? 0;
    final int incWith = withSynthetic.monthly[month]!['income']! as int;
    final int incWithout =
        (withoutSynthetic.monthly[month]?['income'] as int?) ?? 0;
    if (expWith != expWithout || incWith != incWithout) {
      stderr.writeln(
        'Invariant violated in $month: expenses/income changed when merging synthetic goal_savings!',
      );
      exitCode = 1;
      return;
    }
  }

  // Independent spike finder using rolling-window Modified Z-Score (latest 4
  // completed prior months: early 1.5x median for n=1..2, full MAD M > 3.5 for
  // n >= 3 with MeanAD & 1.5x constant fallbacks).
  final List<Map<String, Object?>> detectedSpikes = _findStatisticalSpikes(
    expenses: mergedExpenses,
    catNameById: catNameById,
  );

  final Map<String, Object?> answerKey = <String, Object?>{
    '_readme': 'Answer key. Months/weeks/years are grouped in Asia/Colombo local time (UTC+5:30), weeks start Monday. Money is in cents. expenses EXCLUDE goal_savings. savings = income - expenses.',
    'monthly': withSynthetic.monthly,
    'weekly': withSynthetic.weekly,
    'yearly': withSynthetic.yearly,
    'detected_spikes': detectedSpikes,
    'timezone_boundary_rows': withSynthetic.timezoneBoundaryRows,
  };

  const JsonEncoder encoder = JsonEncoder.withIndent('  ');
  File('$mockDir/expected_results.json')
      .writeAsStringSync('${encoder.convert(answerKey)}\n');

  stdout.writeln('Rebuilt $mockDir/expected_results.json');
  stdout.writeln('  Monthly buckets: ${withSynthetic.monthly.length}');
  stdout.writeln('  Weekly buckets:  ${withSynthetic.weekly.length}');
  stdout.writeln('  Yearly buckets:  ${withSynthetic.yearly.length}');
  stdout.writeln(
    '  Timezone boundary rows: ${withSynthetic.timezoneBoundaryRows.length}',
  );
  stdout.writeln('  Detected statistical spikes: ${detectedSpikes.length}');
  for (final Map<String, Object?> spike in detectedSpikes.take(10)) {
    stdout.writeln('    - $spike');
  }
}

class _Aggregated {
  const _Aggregated({
    required this.monthly,
    required this.weekly,
    required this.yearly,
    required this.timezoneBoundaryRows,
  });

  final Map<String, Map<String, Object?>> monthly;
  final Map<String, Map<String, Object?>> weekly;
  final Map<String, Map<String, Object?>> yearly;
  final List<Map<String, Object?>> timezoneBoundaryRows;
}

_Aggregated _aggregate({
  required List<Map<String, Object?>> income,
  required List<Map<String, Object?>> expenses,
  required Map<String, String> catNameById,
}) {
  const Duration colomboOffset = Duration(hours: 5, minutes: 30);

  final Map<String, _Bucket> monthly = <String, _Bucket>{};
  final Map<String, _Bucket> weekly = <String, _Bucket>{};
  final Map<String, _Bucket> yearly = <String, _Bucket>{};
  final List<Map<String, Object?>> tzBoundary = <Map<String, Object?>>[];

  _Bucket getBucket(Map<String, _Bucket> map, String key) =>
      map.putIfAbsent(key, _Bucket.new);

  for (final Map<String, Object?> row in income) {
    final DateTime utc = DateTime.parse(row['received_at']! as String).toUtc();
    final DateTime local = utc.add(colomboOffset);
    final int amount = row['amount']! as int;
    final String method = row['method']! as String;

    final String utcMonth = _monthKey(utc);
    final String localMonth = _monthKey(local);
    if (utcMonth != localMonth) {
      tzBoundary.add(<String, Object?>{
        'id': row['id'],
        'type': 'income',
        'amount': amount,
        'utc_month': utcMonth,
        'local_month': localMonth,
      });
    }

    final String weekKey = _weekMondayKey(local);
    final String yearKey = local.year.toString().padLeft(4, '0');

    final _Bucket mb = getBucket(monthly, localMonth);
    mb.income += amount;
    mb.incomeByMethod[method] = (mb.incomeByMethod[method] ?? 0) + amount;

    getBucket(weekly, weekKey).income += amount;
    getBucket(yearly, yearKey).income += amount;
  }

  for (final Map<String, Object?> row in expenses) {
    final DateTime utc = DateTime.parse(row['spent_at']! as String).toUtc();
    final DateTime local = utc.add(colomboOffset);
    final int amount = row['amount']! as int;
    final String catId = row['category_id']! as String;
    final String catName = catNameById[catId] ?? 'unknown';

    final String utcMonth = _monthKey(utc);
    final String localMonth = _monthKey(local);
    if (utcMonth != localMonth) {
      tzBoundary.add(<String, Object?>{
        'id': row['id'],
        'type': 'expense',
        'merchant': row['merchant'],
        'amount': amount,
        'utc_month': utcMonth,
        'local_month': localMonth,
      });
    }

    final String weekKey = _weekMondayKey(local);
    final String yearKey = local.year.toString().padLeft(4, '0');

    final _Bucket mb = getBucket(monthly, localMonth);
    final _Bucket wb = getBucket(weekly, weekKey);
    final _Bucket yb = getBucket(yearly, yearKey);

    if (catName == 'goal_savings' || catName == 'savings') {
      mb.goalSavings += amount;
      wb.goalSavings += amount;
      yb.goalSavings += amount;
    } else {
      mb.expenses += amount;
      mb.byCategory[catName] = (mb.byCategory[catName] ?? 0) + amount;
      wb.expenses += amount;
      yb.expenses += amount;
    }
  }

  Map<String, Map<String, Object?>> serializeMonthly() {
    final List<String> keys = monthly.keys.toList()..sort();
    return <String, Map<String, Object?>>{
      for (final String k in keys) k: monthly[k]!.toMonthlyJson(),
    };
  }

  Map<String, Map<String, Object?>> serializeSimple(Map<String, _Bucket> src) {
    final List<String> keys = src.keys.toList()..sort();
    return <String, Map<String, Object?>>{
      for (final String k in keys) k: src[k]!.toSimpleJson(),
    };
  }

  return _Aggregated(
    monthly: serializeMonthly(),
    weekly: serializeSimple(weekly),
    yearly: serializeSimple(yearly),
    timezoneBoundaryRows: tzBoundary,
  );
}

List<Map<String, Object?>> _findStatisticalSpikes({
  required List<Map<String, Object?>> expenses,
  required Map<String, String> catNameById,
}) {
  const Duration colomboOffset = Duration(hours: 5, minutes: 30);
  final Map<String, Map<String, List<Map<String, Object?>>>> txByCatMonth = {};
  final Set<String> allMonths = <String>{};

  for (final Map<String, Object?> row in expenses) {
    final String catName = catNameById[row['category_id']! as String] ?? '';
    if (catName == 'goal_savings' || catName == 'savings') {
      continue;
    }
    final DateTime local = DateTime.parse(row['spent_at']! as String)
        .toUtc()
        .add(colomboOffset);
    final String ym = _monthKey(local);
    allMonths.add(ym);
    txByCatMonth
        .putIfAbsent(catName, () => <String, List<Map<String, Object?>>>{})
        .putIfAbsent(ym, () => <Map<String, Object?>>[])
        .add(row);
  }

  final List<String> sortedMonths = allMonths.toList()..sort();
  if (sortedMonths.isEmpty) {
    return const <Map<String, Object?>>[];
  }
  final String earliest = sortedMonths.first;
  final List<String> sortedCats = txByCatMonth.keys.toList()..sort();
  final List<Map<String, Object?>> spikes = <Map<String, Object?>>[];

  for (final String ym in sortedMonths) {
    final List<String> prior = _recentPriorMonths(ym, earliest, 4);
    if (prior.isEmpty) {
      continue;
    }

    for (final String cat in sortedCats) {
      final Map<String, List<Map<String, Object?>>> byMonth =
          txByCatMonth[cat]!;
      final List<Map<String, Object?>> currentRows =
          byMonth[ym] ?? const <Map<String, Object?>>[];
      if (currentRows.isEmpty) {
        continue;
      }

      int actualTotal = 0;
      for (final Map<String, Object?> r in currentRows) {
        actualTotal += r['amount']! as int;
      }

      final List<int> priorTotals = <int>[];
      final List<int> priorTxAmounts = <int>[];
      for (final String p in prior) {
        int s = 0;
        for (final Map<String, Object?> r
            in byMonth[p] ?? const <Map<String, Object?>>[]) {
          final int a = r['amount']! as int;
          s += a;
          priorTxAmounts.add(a);
        }
        priorTotals.add(s);
      }

      final ({double median, double mad, double meanAd}) mStats = _madStats(
        priorTotals,
      );
      final ({bool isAnomaly, double? score}) mEval = priorTotals.length < 3
          ? (
              isAnomaly:
                  mStats.median > 0.0 && actualTotal > mStats.median * 1.5,
              score: null,
            )
          : _evalModifiedZ(actualTotal, mStats);
      final bool monthAnom = mEval.isAnomaly;

      final List<Map<String, Object?>> flagged = <Map<String, Object?>>[];
      if (priorTxAmounts.length >= 3) {
        final ({double median, double mad, double meanAd}) txStats = _madStats(
          priorTxAmounts,
        );
        for (final Map<String, Object?> r in currentRows) {
          if (_evalModifiedZ(r['amount']! as int, txStats).isAnomaly) {
            flagged.add(r);
          }
        }
      }

      if (monthAnom || flagged.isNotEmpty) {
        final List<Map<String, Object?>> sortedCurr =
            List<Map<String, Object?>>.of(currentRows)..sort(
              (a, b) => (b['amount']! as int).compareTo(a['amount']! as int),
            );
        final Map<String, Object?> topTx = flagged.isNotEmpty
            ? (List<Map<String, Object?>>.of(flagged)..sort(
                    (a, b) =>
                        (b['amount']! as int).compareTo(a['amount']! as int),
                  ))
                  .first
            : sortedCurr.first;
        spikes.add(<String, Object?>{
          'month': ym,
          'category': cat,
          'actual': actualTotal,
          'expected': mStats.median.round(),
          'modified_z_score': mEval.score == null
              ? null
              : double.parse(mEval.score!.toStringAsFixed(2)),
          'is_category_total_anomalous': monthAnom,
          'top_merchant': topTx['merchant'],
          'top_amount': topTx['amount'],
          'flagged_tx_count': flagged.length,
        });
      }
    }
  }

  return spikes;
}

List<String> _recentPriorMonths(String ym, String earliest, int maxLookback) {
  if (maxLookback <= 0 || ym.compareTo(earliest) <= 0) {
    return const <String>[];
  }
  final List<String> parts = ym.split('-');
  int y = int.parse(parts[0]);
  int m = int.parse(parts[1]);
  final List<String> reversed = <String>[];
  while (reversed.length < maxLookback) {
    m -= 1;
    if (m < 1) {
      m = 12;
      y -= 1;
    }
    final String key = _monthKey(DateTime.utc(y, m, 1));
    if (key.compareTo(earliest) < 0) {
      break;
    }
    reversed.add(key);
  }
  return reversed.reversed.toList(growable: false);
}

({double median, double mad, double meanAd}) _madStats(List<int> values) {
  if (values.isEmpty) {
    return (median: 0.0, mad: 0.0, meanAd: 0.0);
  }
  final List<double> sorted =
      values.map((int v) => v.toDouble()).toList(growable: false)..sort();
  final double median = _percentileInc(sorted, 0.50);
  final List<double> absDevs =
      sorted.map((double v) => (v - median).abs()).toList(growable: false)
        ..sort();
  final double mad = _percentileInc(absDevs, 0.50);
  double sumAbs = 0.0;
  for (final double d in absDevs) {
    sumAbs += d;
  }
  return (median: median, mad: mad, meanAd: sumAbs / absDevs.length);
}

double _percentileInc(List<double> sorted, double p) {
  if (sorted.length == 1) {
    return sorted.first;
  }
  final double idx = p * (sorted.length - 1);
  final int lo = idx.floor();
  final int hi = idx.ceil();
  if (lo == hi) {
    return sorted[lo];
  }
  return sorted[lo] + (idx - lo) * (sorted[hi] - sorted[lo]);
}

({bool isAnomaly, double? score}) _evalModifiedZ(
  int value,
  ({double median, double mad, double meanAd}) stats,
) {
  if (value <= 0) {
    return (isAnomaly: false, score: null);
  }
  if (stats.mad > 0.0) {
    final double score = 0.6745 * (value - stats.median) / stats.mad;
    return (isAnomaly: score > 3.5, score: score);
  }
  if (stats.meanAd > 0.0) {
    final double score = 0.7979 * (value - stats.median) / stats.meanAd;
    return (isAnomaly: score > 3.5, score: score);
  }
  return (
    isAnomaly: stats.median > 0.0 && value > stats.median * 1.5,
    score: null,
  );
}

class _Bucket {
  int income = 0;
  int expenses = 0;
  int goalSavings = 0;
  final Map<String, int> byCategory = <String, int>{};
  final Map<String, int> incomeByMethod = <String, int>{};

  Map<String, Object?> toMonthlyJson() {
    final List<String> catKeys = byCategory.keys.toList()..sort();
    final List<String> incKeys = incomeByMethod.keys.toList()..sort();
    return <String, Object?>{
      'income': income,
      'expenses': expenses,
      'goal_savings': goalSavings,
      'by_category': <String, int>{
        for (final String k in catKeys) k: byCategory[k]!,
      },
      'income_by_method': <String, int>{
        for (final String k in incKeys) k: incomeByMethod[k]!,
      },
      'savings': income - expenses,
    };
  }

  Map<String, Object?> toSimpleJson() {
    return <String, Object?>{
      'income': income,
      'expenses': expenses,
      'goal_savings': goalSavings,
      'savings': income - expenses,
    };
  }
}

String _monthKey(DateTime dt) =>
    '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}';

String _weekMondayKey(DateTime local) {
  final int daysSinceMonday = local.weekday - DateTime.monday;
  final DateTime mon = DateTime.utc(
    local.year,
    local.month,
    local.day - daysSinceMonday,
  );
  return '${mon.year.toString().padLeft(4, '0')}-'
      '${mon.month.toString().padLeft(2, '0')}-'
      '${mon.day.toString().padLeft(2, '0')}';
}

List<Map<String, Object?>> _readJsonList(String path) {
  final List<Object?> decoded =
      jsonDecode(File(path).readAsStringSync()) as List<Object?>;
  return decoded
      .map((Object? e) => (e! as Map<Object?, Object?>).cast<String, Object?>())
      .toList(growable: false);
}

String? _argValue(List<String> args, String flag) {
  for (int i = 0; i < args.length - 1; i++) {
    if (args[i] == flag) {
      return args[i + 1];
    }
  }
  return null;
}
