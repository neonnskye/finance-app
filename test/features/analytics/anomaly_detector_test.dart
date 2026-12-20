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
          matched.displayTransactions.fold<int>(
            0,
            (int sum, ExpenseEntry e) => sum + e.amount,
          ),
          matched.displayAmount,
          reason:
              'displayTransactions must reconcile cent-for-cent with displayAmount in $month ($category)',
        );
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
