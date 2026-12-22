import 'package:flutter_test/flutter_test.dart';

import 'package:finance_app/features/analytics/data/models/category_model.dart';
import 'package:finance_app/features/analytics/data/models/expense_entry.dart';
import 'package:finance_app/features/analytics/data/sources/mock_analytics_data_source.dart';
import 'package:finance_app/features/analytics/domain/anomaly_detector.dart';
import 'package:finance_app/features/analytics/domain/period.dart';

import 'helpers/mock_disk_loader.dart';

void main() {
  const AnomalyDetector detector = AnomalyDetector();

  const List<CategoryModel> categories = <CategoryModel>[
    CategoryModel(id: 'c-food', name: 'food'),
    CategoryModel(id: 'c-transport', name: 'transportation'),
    CategoryModel(id: 'c-custom', name: 'custom'),
  ];

  group('AnomalyDetector (Growing-History Modified Z-Score / MAD) — unit cases', () {
    test('returns empty on empty expenses or Period 1 (0 prior periods); flags Period 2 via 1.5x early-history rule', () {
      expect(
        detector.detect(
          expenses: const <ExpenseEntry>[],
          categories: categories,
        ),
        isEmpty,
      );

      // Month 1 = 10,000 (0 prior -> never flagged);
      // Month 2 = 20,000 (> 1.5x Month 1 -> flagged via early-history rule).
      final List<ExpenseEntry> twoMonths = <ExpenseEntry>[
        ExpenseEntry(
          id: 'e1',
          accountId: 'a1',
          categoryId: 'c-food',
          merchant: 'Cafe',
          amount: 10000,
          spentAt: DateTime.utc(2026, 1, 10, 5, 0),
        ),
        ExpenseEntry(
          id: 'e2',
          accountId: 'a1',
          categoryId: 'c-food',
          merchant: 'Feast',
          amount: 20000,
          spentAt: DateTime.utc(2026, 2, 10, 5, 0),
        ),
      ];

      expect(
        detector.detect(
          expenses: twoMonths,
          categories: categories,
          targetPeriodKey: '2026-01',
        ),
        isEmpty,
      );

      final List<SpendingAnomaly> month2 = detector.detect(
        expenses: twoMonths,
        categories: categories,
        targetPeriodKey: '2026-02',
      );
      expect(month2.length, 1);
      expect(month2.first.actual, 20000);
      expect(month2.first.expected, 10000);
      expect(month2.first.modifiedZScore, isNull);
    });

    test('applies safe 1.5x fallback when MAD and MeanAD are 0', () {
      final List<ExpenseEntry> rentSeries = <ExpenseEntry>[
        for (int month = 1; month <= 5; month++)
          ExpenseEntry(
            id: 'r$month',
            accountId: 'a1',
            categoryId: 'c-custom',
            merchant: 'Landlord',
            amount: 100000,
            spentAt: DateTime.utc(2026, month, 2, 5, 0),
          ),
        ExpenseEntry(
          id: 'r6',
          accountId: 'a1',
          categoryId: 'c-custom',
          merchant: 'Landlord',
          amount: 160000,
          spentAt: DateTime.utc(2026, 6, 2, 5, 0),
        ),
      ];

      expect(
        detector.detect(
          expenses: rentSeries,
          categories: categories,
          targetMonthKey: '2026-05',
        ),
        isEmpty,
      );

      final List<SpendingAnomaly> month6 = detector.detect(
        expenses: rentSeries,
        categories: categories,
        targetMonthKey: '2026-06',
      );
      expect(month6.length, 1);
      expect(month6.first.categoryName, 'custom');
      expect(month6.first.actual, 160000);
      expect(month6.first.expected, 100000);
      expect(month6.first.difference, 60000);
      expect(month6.first.modifiedZScore, isNull);
      expect(month6.first.flaggedTransactions.map((ExpenseEntry e) => e.id), [
        'r6',
      ]);
    });

    test('detects hand-checked Modified Z-Score (M > 3.5) spike and respects dismissedIds', () {
      const List<int> baseline = <int>[
        10000,
        10000,
        12000,
        12000,
        14000,
        14000,
      ];
      final List<ExpenseEntry> entries = <ExpenseEntry>[
        for (int i = 0; i < baseline.length; i++)
          ExpenseEntry(
            id: 'b$i',
            accountId: 'a1',
            categoryId: 'c-food',
            merchant: 'Cafe',
            amount: baseline[i],
            spentAt: DateTime.utc(2026, i + 1, 10, 5, 0),
          ),
        ExpenseEntry(
          id: 'spike',
          accountId: 'a1',
          categoryId: 'c-food',
          merchant: 'Banquet',
          amount: 25000,
          spentAt: DateTime.utc(2026, 7, 10, 5, 0),
        ),
      ];

      final List<SpendingAnomaly> detected = detector.detect(
        expenses: entries,
        categories: categories,
        targetMonthKey: '2026-07',
      );
      expect(detected.length, 1);
      expect(detected.first.id, 'food:2026-07');
      expect(detected.first.actual, 25000);
      expect(detected.first.expected, 13000);
      expect(detected.first.difference, 12000);
      expect(detected.first.isCategoryTotalAnomalous, isTrue);
      expect(detected.first.modifiedZScore, closeTo(8.094, 0.001));
      expect(detected.first.flaggedTransactions.single.id, 'spike');

      final List<SpendingAnomaly> afterDismiss = detector.detect(
        expenses: entries,
        categories: categories,
        targetMonthKey: '2026-07',
        dismissedIds: const <String>{'food:2026-07'},
      );
      expect(afterDismiss, isEmpty);
    });

    test('uses MeanAD fallback when >50% of baseline values are identical (MAD == 0)', () {
      // Latest 4 months (Mar..Jun): [10000, 10000, 10000, 12000]
      // median = 10000, MAD = 0, MeanAD = 500 -> M = 0.7979 * 4000 / 500 = 6.3832
      const List<int> baseline = <int>[
        10000,
        10000,
        10000,
        10000,
        10000,
        12000,
      ];
      final List<ExpenseEntry> entries = <ExpenseEntry>[
        for (int i = 0; i < baseline.length; i++)
          ExpenseEntry(
            id: 'm$i',
            accountId: 'a1',
            categoryId: 'c-food',
            merchant: 'Cafe',
            amount: baseline[i],
            spentAt: DateTime.utc(2026, i + 1, 10, 5, 0),
          ),
        ExpenseEntry(
          id: 'meanad_spike',
          accountId: 'a1',
          categoryId: 'c-food',
          merchant: 'Catering',
          amount: 14000,
          spentAt: DateTime.utc(2026, 7, 10, 5, 0),
        ),
      ];

      final List<SpendingAnomaly> detected = detector.detect(
        expenses: entries,
        categories: categories,
        targetMonthKey: '2026-07',
      );
      expect(detected.length, 1);
      expect(detected.first.modifiedZScore, closeTo(6.3832, 0.001));
    });

    test('ignores unusually low spending in upper-tail-only mode', () {
      const List<int> baseline = <int>[
        10000,
        10000,
        12000,
        12000,
        14000,
        14000,
      ];
      final List<ExpenseEntry> entries = <ExpenseEntry>[
        for (int i = 0; i < baseline.length; i++)
          ExpenseEntry(
            id: 'l$i',
            accountId: 'a1',
            categoryId: 'c-food',
            merchant: 'Cafe',
            amount: baseline[i],
            spentAt: DateTime.utc(2026, i + 1, 10, 5, 0),
          ),
        ExpenseEntry(
          id: 'low_spend',
          accountId: 'a1',
          categoryId: 'c-food',
          merchant: 'Snack',
          amount: 500,
          spentAt: DateTime.utc(2026, 7, 10, 5, 0),
        ),
      ];

      expect(
        detector.detect(
          expenses: entries,
          categories: categories,
          targetMonthKey: '2026-07',
        ),
        isEmpty,
      );
    });

    test('resists outlier masking when a prior month had an extreme spike', () {
      const List<int> baselineWithOutlier = <int>[
        10000,
        11000,
        12000,
        90000,
        12000,
        13000,
      ];
      final List<ExpenseEntry> entries = <ExpenseEntry>[
        for (int i = 0; i < baselineWithOutlier.length; i++)
          ExpenseEntry(
            id: 'o$i',
            accountId: 'a1',
            categoryId: 'c-food',
            merchant: 'Cafe',
            amount: baselineWithOutlier[i],
            spentAt: DateTime.utc(2026, i + 1, 10, 5, 0),
          ),
        ExpenseEntry(
          id: 'second_spike',
          accountId: 'a1',
          categoryId: 'c-food',
          merchant: 'Banquet',
          amount: 25000,
          spentAt: DateTime.utc(2026, 7, 10, 5, 0),
        ),
      ];

      final List<SpendingAnomaly> detected = detector.detect(
        expenses: entries,
        categories: categories,
        targetMonthKey: '2026-07',
      );
      expect(detected.length, 1);
      expect(detected.first.expected, 12500);
      expect(detected.first.modifiedZScore, greaterThan(3.5));
    });

    test('uses only the latest rolling window (4 months) so old spending habits do not distort recent baseline', () {
      // Old Jan-Feb spend was 5,000, then lifestyle shifted permanently to
      // 20,000 across Mar-Jun (latest 4 months). Jul = 21,000 is NORMAL
      // relative to the latest 4 months [20k, 20k, 20k, 20k], not a spike!
      const List<int> shiftedMonths = <int>[
        5000,
        5000,
        20000,
        20000,
        20000,
        20000,
      ];
      final List<ExpenseEntry> entries = <ExpenseEntry>[
        for (int i = 0; i < shiftedMonths.length; i++)
          ExpenseEntry(
            id: 's$i',
            accountId: 'a1',
            categoryId: 'c-food',
            merchant: 'Cafe',
            amount: shiftedMonths[i],
            spentAt: DateTime.utc(2026, i + 1, 10, 5, 0),
          ),
        ExpenseEntry(
          id: 'jul_normal',
          accountId: 'a1',
          categoryId: 'c-food',
          merchant: 'Cafe',
          amount: 21000,
          spentAt: DateTime.utc(2026, 7, 10, 5, 0),
        ),
      ];

      expect(
        detector.detect(
          expenses: entries,
          categories: categories,
          periodType: PeriodType.month,
          targetPeriodKey: '2026-07',
        ),
        isEmpty,
      );
    });

    test('detects true Weekly MAD spikes across completed prior weeks independently of monthly totals', () {
      // 4 normal weeks of Uber (~800-1000 LKR), then Week 5 spikes to 2500 LKR.
      final List<int> weeklyAmounts = <int>[80000, 90000, 85000, 95000];
      final List<ExpenseEntry> entries = <ExpenseEntry>[
        for (int w = 0; w < weeklyAmounts.length; w++)
          ExpenseEntry(
            id: 'w$w',
            accountId: 'a1',
            categoryId: 'c-transport',
            merchant: 'Uber',
            amount: weeklyAmounts[w],
            spentAt: DateTime.utc(2026, 1, 5 + (w * 7), 6, 30),
          ),
        ExpenseEntry(
          id: 'w_spike',
          accountId: 'a1',
          categoryId: 'c-transport',
          merchant: 'Uber',
          amount: 250000,
          spentAt: DateTime.utc(2026, 2, 2, 6, 30),
        ),
      ];

      final List<SpendingAnomaly> week5 = detector.detect(
        expenses: entries,
        categories: categories,
        periodType: PeriodType.week,
        targetPeriodKey: '2026-02-02',
      );
      expect(week5.length, 1);
      expect(week5.first.periodType, PeriodType.week);
      expect(week5.first.categoryName, 'transportation');
      expect(week5.first.modifiedZScore, greaterThan(3.5));
      expect(week5.first.flaggedTransactions.single.merchant, 'Uber');
    });

    test('detects Yearly anomalies strictly from Year 2 onward (0 in Year 1, 1.5x in Year 2, MAD in Year 4+)', () {
      final List<ExpenseEntry> multiYear = <ExpenseEntry>[
        // Year 1 (2023): 100,000
        ExpenseEntry(
          id: 'y1',
          accountId: 'a1',
          categoryId: 'c-food',
          merchant: 'Cafe',
          amount: 100000,
          spentAt: DateTime.utc(2023, 6, 10, 6, 30),
        ),
        // Year 2 (2024): 180,000 (> 1.5x Year 1 -> flagged via early rule)
        ExpenseEntry(
          id: 'y2',
          accountId: 'a1',
          categoryId: 'c-food',
          merchant: 'Cafe',
          amount: 180000,
          spentAt: DateTime.utc(2024, 6, 10, 6, 30),
        ),
        // Year 3 (2025): 110,000 (within 1.5x median 140k -> not flagged)
        ExpenseEntry(
          id: 'y3',
          accountId: 'a1',
          categoryId: 'c-food',
          merchant: 'Cafe',
          amount: 110000,
          spentAt: DateTime.utc(2025, 6, 10, 6, 30),
        ),
        // Year 4 (2026): 350,000 (n=3 prior years -> full MAD > 3.5!)
        ExpenseEntry(
          id: 'y4',
          accountId: 'a1',
          categoryId: 'c-food',
          merchant: 'Banquet',
          amount: 350000,
          spentAt: DateTime.utc(2026, 6, 10, 6, 30),
        ),
      ];

      expect(
        detector.detect(
          expenses: multiYear,
          categories: categories,
          periodType: PeriodType.year,
          targetPeriodKey: '2023',
        ),
        isEmpty,
      );

      final List<SpendingAnomaly> year2 = detector.detect(
        expenses: multiYear,
        categories: categories,
        periodType: PeriodType.year,
        targetPeriodKey: '2024',
      );
      expect(year2.length, 1);
      expect(year2.first.modifiedZScore, isNull);

      final List<SpendingAnomaly> year4 = detector.detect(
        expenses: multiYear,
        categories: categories,
        periodType: PeriodType.year,
        targetPeriodKey: '2026',
      );
      expect(year4.length, 1);
      expect(year4.first.periodType, PeriodType.year);
      expect(year4.first.modifiedZScore, greaterThan(3.5));
    });

    test('does not falsely flag bimodal daily habits when monthly total is normal or lower', () {
      // Simulates real student Dining habits: >50% skip-breakfast days (500-550)
      // plus regular 3-meal days (750-850) and 2 special days (1000). Monthly
      // totals stay consistent (~18,500) and drop in Nov (~15,600) — must emit
      // 0 monthly anomalies (no bimodal per-transaction false positives).
      final List<ExpenseEntry> entries = <ExpenseEntry>[];
      int idCounter = 0;
      for (int month = 7; month <= 11; month++) {
        final int skipDays = month == 11 ? 12 : 14;
        final int fullDays = month == 11 ? 9 : 11;
        for (int i = 0; i < skipDays; i++) {
          entries.add(
            ExpenseEntry(
              id: 'skip_${idCounter++}',
              accountId: 'a1',
              categoryId: 'c-food',
              merchant: 'Daily Meals (No Breakfast)',
              amount: 50000 + ((i % 6) * 1000),
              spentAt: DateTime.utc(2026, month, 1 + i, 6, 30),
            ),
          );
        }
        for (int i = 0; i < fullDays; i++) {
          entries.add(
            ExpenseEntry(
              id: 'full_${idCounter++}',
              accountId: 'a1',
              categoryId: 'c-food',
              merchant: 'Daily Meals (3 meals)',
              amount: 78000 + ((i % 4) * 2000),
              spentAt: DateTime.utc(2026, month, 15 + i, 6, 30),
            ),
          );
        }
        entries.add(
          ExpenseEntry(
            id: 'spec1_${idCounter++}',
            accountId: 'a1',
            categoryId: 'c-food',
            merchant: 'Special Meals (3 meals)',
            amount: 100000,
            spentAt: DateTime.utc(2026, month, 27, 6, 30),
          ),
        );
        entries.add(
          ExpenseEntry(
            id: 'spec2_${idCounter++}',
            accountId: 'a1',
            categoryId: 'c-food',
            merchant: 'Special Meals (3 meals)',
            amount: 100000,
            spentAt: DateTime.utc(2026, month, 28, 6, 30),
          ),
        );
      }

      expect(
        detector.detect(
          expenses: entries,
          categories: categories,
          periodType: PeriodType.month,
        ),
        isEmpty,
      );
    });

    test('evaluates Weekly, Monthly, and Yearly completely independently by period total', () {
      // 4 normal months (Jan..Apr): 1,000/week -> 4,000/month.
      // May: Week 1 has a 3,200 spike, Weeks 2-4 drop to 300 each ->
      // May monthly total = 4,100 (NORMAL monthly!), while May Week 1 = 3,200 (ANOMALOUS weekly!).
      final List<ExpenseEntry> entries = <ExpenseEntry>[];
      int id = 0;
      for (int month = 1; month <= 4; month++) {
        for (int w = 0; w < 4; w++) {
          entries.add(
            ExpenseEntry(
              id: 'norm_${id++}',
              accountId: 'a1',
              categoryId: 'c-food',
              merchant: 'Cafe',
              amount: 100000,
              spentAt: DateTime.utc(2026, month, 1 + (w * 7), 6, 30),
            ),
          );
        }
      }
      // May Week 1 (May 4, Monday): 3,200 spike; May Weeks 2-4: 300 each.
      entries.add(
        ExpenseEntry(
          id: 'may_w1_spike',
          accountId: 'a1',
          categoryId: 'c-food',
          merchant: 'Banquet',
          amount: 320000,
          spentAt: DateTime.utc(2026, 5, 4, 6, 30),
        ),
      );
      for (int w = 1; w <= 3; w++) {
        entries.add(
          ExpenseEntry(
            id: 'may_low_$w',
            accountId: 'a1',
            categoryId: 'c-food',
            merchant: 'Cafe',
            amount: 30000,
            spentAt: DateTime.utc(2026, 5, 4 + (w * 7), 6, 30),
          ),
        );
      }

      // Monthly check: May total (4,100) vs prior [4,000, 4,000, 4,000, 4,000] -> NOT anomalous!
      expect(
        detector.detect(
          expenses: entries,
          categories: categories,
          periodType: PeriodType.month,
          targetPeriodKey: '2026-05',
        ),
        isEmpty,
      );

      // Weekly check: May 4 week (3,200) vs prior weeks (1,000) -> IS anomalous!
      final List<SpendingAnomaly> weekly = detector.detect(
        expenses: entries,
        categories: categories,
        periodType: PeriodType.week,
        targetPeriodKey: '2026-05-04',
      );
      expect(weekly.length, 1);
      expect(weekly.first.actual, 320000);
      expect(weekly.first.isCategoryTotalAnomalous, isTrue);

      // Yearly check: Year 1 (2026) -> strictly 0 anomalies!
      expect(
        detector.detect(
          expenses: entries,
          categories: categories,
          periodType: PeriodType.year,
        ),
        isEmpty,
      );
    });

    test('isolates ONLY unusual transactions (normal gray base + red unusual cap) for recurring bills and extra trips', () {
      const List<CategoryModel> studentCats = <CategoryModel>[
        CategoryModel(id: 'c-bills', name: 'bills'),
        CategoryModel(id: 'c-transport', name: 'transport'),
      ];
      final List<ExpenseEntry> entries = <ExpenseEntry>[
        // Bills Jul..Oct: identical Rent 11,000 + steady Electricity + Oct Water spike (860 vs 500).
        for (int i = 0; i < 4; i++) ...[
          ExpenseEntry(
            id: 'rent_$i',
            accountId: 'a1',
            categoryId: 'c-bills',
            merchant: 'Boarding Rent',
            amount: 1100000,
            spentAt: DateTime.utc(2026, 7 + i, 2, 6, 30),
          ),
          ExpenseEntry(
            id: 'elec_$i',
            accountId: 'a1',
            categoryId: 'c-bills',
            merchant: 'Electricity Share',
            amount: const <int>[57000, 65000, 64000, 64000][i],
            spentAt: DateTime.utc(2026, 7 + i, 15, 6, 30),
          ),
          ExpenseEntry(
            id: 'water_$i',
            accountId: 'a1',
            categoryId: 'c-bills',
            merchant: 'Water Share',
            amount: const <int>[48000, 52000, 50000, 86000][i],
            spentAt: DateTime.utc(2026, 7 + i, 16, 6, 30),
          ),
        ],
        // Transport Jul..Oct (1 home trip + local bus) + Nov (2 home trips + local bus).
        for (int i = 0; i < 5; i++) ...[
          ExpenseEntry(
            id: 'go1_$i',
            accountId: 'a1',
            categoryId: 'c-transport',
            merchant: 'Home Visit Bus (Going)',
            amount: 75000,
            spentAt: DateTime.utc(2026, 7 + i, 6, 6, 30),
          ),
          ExpenseEntry(
            id: 'ret1_$i',
            accountId: 'a1',
            categoryId: 'c-transport',
            merchant: 'Home Visit Bus (Return)',
            amount: 130000,
            spentAt: DateTime.utc(2026, 7 + i, 8, 6, 30),
          ),
          ExpenseEntry(
            id: 'pm1_$i',
            accountId: 'a1',
            categoryId: 'c-transport',
            merchant: 'PickMe to Boarding',
            amount: 20000,
            spentAt: DateTime.utc(2026, 7 + i, 8, 9, 30),
          ),
          ExpenseEntry(
            id: 'bus_$i',
            accountId: 'a1',
            categoryId: 'c-transport',
            merchant: 'Local Uni Bus Fares',
            amount: const <int>[25000, 28000, 22000, 26000, 24000][i],
            spentAt: DateTime.utc(2026, 7 + i, 28, 6, 30),
          ),
        ],
        // Nov 2nd home trip:
        ExpenseEntry(
          id: 'go2_nov',
          accountId: 'a1',
          categoryId: 'c-transport',
          merchant: 'Home Visit Bus (Going)',
          amount: 75000,
          spentAt: DateTime.utc(2026, 11, 20, 6, 30),
        ),
        ExpenseEntry(
          id: 'ret2_nov',
          accountId: 'a1',
          categoryId: 'c-transport',
          merchant: 'Home Visit Bus (Return)',
          amount: 130000,
          spentAt: DateTime.utc(2026, 11, 23, 6, 30),
        ),
        ExpenseEntry(
          id: 'pm2_nov',
          accountId: 'a1',
          categoryId: 'c-transport',
          merchant: 'PickMe to Boarding',
          amount: 20000,
          spentAt: DateTime.utc(2026, 11, 23, 9, 30),
        ),
      ];

      // Oct Bills: actual = 12,500, expected = 12,140 -> normal gray base = 12,140,
      // unusual red excess = 360 (100% attributed to Water Share)!
      final List<SpendingAnomaly> octBills = detector.detect(
        expenses: entries,
        categories: studentCats,
        periodType: PeriodType.month,
        targetPeriodKey: '2026-10',
      );
      expect(octBills.length, 1);
      expect(octBills.first.categoryName, 'bills');
      expect(octBills.first.actual, 1250000);
      expect(octBills.first.normalAmount, 1214000);
      expect(octBills.first.displayAmount, 36000);
      expect(octBills.first.merchantBreakdowns.length, 1);
      expect(octBills.first.merchantBreakdowns.single.merchant, 'Water Share');
      expect(octBills.first.merchantBreakdowns.single.unusualAmount, 36000);

      // Nov Transport: actual = 4,740, expected = 2,505 -> normal gray base = 2,505,
      // unusual red excess = 2,235 (allocated cent-for-cent across the 3 Trip #2 merchants)!
      final List<SpendingAnomaly> novTransport = detector.detect(
        expenses: entries,
        categories: studentCats,
        periodType: PeriodType.month,
        targetPeriodKey: '2026-11',
      );
      expect(novTransport.length, 1);
      expect(novTransport.first.categoryName, 'transport');
      expect(novTransport.first.actual, 474000);
      expect(novTransport.first.normalAmount, 250500);
      expect(novTransport.first.displayAmount, 223500);
      expect(novTransport.first.merchantBreakdowns.length, 3);
      expect(
        novTransport.first.merchantBreakdowns.fold<int>(
          0,
          (int s, AnomalyMerchantDriver m) => s + m.unusualAmount,
        ),
        223500,
      );

      // User's exact example: normal 1,000, Nov 1,600 -> 1,000 gray + 600 red!
      final List<ExpenseEntry> simpleExample = <ExpenseEntry>[
        for (int m = 7; m <= 10; m++)
          ExpenseEntry(
            id: 't_$m',
            accountId: 'a1',
            categoryId: 'c-transport',
            merchant: 'Bus',
            amount: 100000,
            spentAt: DateTime.utc(2026, m, 10, 6, 30),
          ),
        ExpenseEntry(
          id: 't_nov',
          accountId: 'a1',
          categoryId: 'c-transport',
          merchant: 'Bus',
          amount: 160000,
          spentAt: DateTime.utc(2026, 11, 10, 6, 30),
        ),
      ];
      final List<SpendingAnomaly> simpleNov = detector.detect(
        expenses: simpleExample,
        categories: studentCats,
        periodType: PeriodType.month,
        targetPeriodKey: '2026-11',
      );
      expect(simpleNov.length, 1);
      expect(simpleNov.first.normalAmount, 100000);
      expect(simpleNov.first.displayAmount, 60000);
      expect(simpleNov.first.merchantBreakdowns.single.unusualAmount, 60000);
    });
  });

  group('AnomalyDetector (Growing-History MAD) — mock dataset', () {
    test('detects all monthly spikes recorded in expected_results.json and 0 yearly spikes during Year 1 (2025)', () async {
      final MockAnalyticsDataSource source = createDiskMockDataSource();
      final List<ExpenseEntry> expenses = await source.getExpenses(
        DateTime.utc(2020, 1, 1),
        DateTime.utc(2030, 1, 1),
      );
      final List<CategoryModel> mockCategories = await source.getCategories();
      final Map<String, Object?> expected = await loadExpectedResults();
      final List<Object?> expectedSpikes =
          expected['detected_spikes']! as List<Object?>;

      final List<SpendingAnomaly> monthlyAnomalies = detector.detect(
        expenses: expenses,
        categories: mockCategories,
        periodType: PeriodType.month,
      );

      expect(expectedSpikes, isNotEmpty);
      expect(monthlyAnomalies.length, expectedSpikes.length);

      for (final Object? rawSpike in expectedSpikes) {
        final Map<String, Object?> spike = rawSpike! as Map<String, Object?>;
        final String month = spike['month']! as String;
        final String category = spike['category']! as String;

        final SpendingAnomaly matched = monthlyAnomalies.firstWhere(
          (SpendingAnomaly a) =>
              a.monthKey == month && a.categoryName == category,
        );
        expect(matched.actual, spike['actual']);
        expect(matched.expected, spike['expected']);
        expect(
          matched.isCategoryTotalAnomalous,
          spike['is_category_total_anomalous'],
        );
        expect(matched.flaggedTransactions, isNotEmpty);
        expect(
          matched.merchantBreakdowns.fold<int>(
            0,
            (int sum, AnomalyMerchantDriver m) => sum + m.unusualAmount,
          ),
          matched.displayAmount,
          reason:
              'merchantBreakdowns must reconcile cent-for-cent with displayAmount (actual - expected) in $month ($category)',
        );
        expect(matched.normalAmount + matched.displayAmount, matched.actual);
        if (spike['modified_z_score'] != null) {
          expect(matched.modifiedZScore, greaterThan(3.5));
        }
        expect(
          matched.flaggedTransactions.any(
            (ExpenseEntry e) =>
                e.merchant == spike['top_merchant'] &&
                e.amount == spike['top_amount'],
          ),
          isTrue,
          reason: 'Expected top spike transaction in $month ($category)',
        );
      }

      // Only 1 year exists in 2025 dataset -> 0 yearly anomalies in Year 1.
      final List<SpendingAnomaly> yearlyAnomalies = detector.detect(
        expenses: expenses,
        categories: mockCategories,
        periodType: PeriodType.year,
      );
      expect(yearlyAnomalies, isEmpty);

      // Weekly MAD detects genuine weekly spikes across 2025.
      final List<SpendingAnomaly> weeklyAnomalies = detector.detect(
        expenses: expenses,
        categories: mockCategories,
        periodType: PeriodType.week,
      );
      expect(weeklyAnomalies, isNotEmpty);
      expect(
        weeklyAnomalies.any(
          (SpendingAnomaly a) =>
              a.periodKey == '2025-11-17' && a.categoryName == 'utilities',
        ),
        isTrue,
      );
    });
  });
}
