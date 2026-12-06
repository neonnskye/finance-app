import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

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

  // Independent spike finder (mean + 2 * population SD over prior 6 months,
  // min 3 prior months, 1.5x fallback when SD == 0).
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
    final List<String> prior = _priorMonths(
      ym,
      6,
    ).where((String k) => k.compareTo(earliest) >= 0).toList(growable: false);
    if (prior.length < 3) {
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

      final ({double mean, double sd}) mStats = _stats(priorTotals);
      final bool monthAnom = _isAbove(actualTotal, mStats);

      final List<Map<String, Object?>> flagged = <Map<String, Object?>>[];
      if (priorTxAmounts.length >= 3) {
        final ({double mean, double sd}) txStats = _stats(priorTxAmounts);
        for (final Map<String, Object?> r in currentRows) {
          if (_isAbove(r['amount']! as int, txStats)) {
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
          'expected': mStats.mean.round(),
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

List<String> _priorMonths(String ym, int count) {
  final List<String> parts = ym.split('-');
  final int y = int.parse(parts[0]);
  final int m = int.parse(parts[1]);
  final List<String> result = <String>[];
  for (int i = count; i >= 1; i--) {
    final DateTime d = DateTime.utc(y, m - i, 1);
    result.add(_monthKey(d));
  }
  return result;
}

({double mean, double sd}) _stats(List<int> values) {
  if (values.isEmpty) {
    return (mean: 0.0, sd: 0.0);
  }
  double sum = 0.0;
  for (final int v in values) {
    sum += v;
  }
  final double mean = sum / values.length;
  double sq = 0.0;
  for (final int v in values) {
    final double d = v - mean;
    sq += d * d;
  }
  return (mean: mean, sd: math.sqrt(sq / values.length));
}

bool _isAbove(int value, ({double mean, double sd}) stats) {
  if (value <= 0) {
    return false;
  }
  if (stats.sd == 0.0) {
    return stats.mean > 0.0 && value > stats.mean * 1.5;
  }
  return value > stats.mean + (2.0 * stats.sd);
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
