import 'package:flutter_test/flutter_test.dart';

import 'package:finance_app/features/analytics/data/models/category_model.dart';
import 'package:finance_app/features/analytics/data/models/expense_entry.dart';
import 'package:finance_app/features/analytics/data/sources/mock_analytics_data_source.dart';
import 'package:finance_app/features/analytics/domain/anomaly_detector.dart';

import 'helpers/mock_disk_loader.dart';

void main() {
  const AnomalyDetector detector = AnomalyDetector();

  const List<CategoryModel> categories = <CategoryModel>[
    CategoryModel(id: 'c-food', name: 'food'),
    CategoryModel(id: 'c-custom', name: 'custom'),
  ];

  group('AnomalyDetector — hand-checkable and edge cases', () {
    test(
      'returns empty list on empty expenses or fewer than 3 prior months',
      () {
        expect(
          detector.detect(
            expenses: const <ExpenseEntry>[],
            categories: categories,
          ),
          isEmpty,
        );

        // Only 2 months of data -> no month has 3 prior months.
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
            amount: 999999,
            spentAt: DateTime.utc(2026, 2, 10, 5, 0),
          ),
        ];
        expect(
          detector.detect(expenses: twoMonths, categories: categories),
          isEmpty,
        );
      },
    );

    test('applies safe 1.5x fallback when standard deviation is 0', () {
      // 4 identical months of rent (100,000), then month 5 = 100,000 (not flagged),
      // then month 6 = 160,000 (> 1.5x -> flagged).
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

      final List<SpendingAnomaly> month5 = detector.detect(
        expenses: rentSeries,
        categories: categories,
        targetMonthKey: '2026-05',
      );
      expect(month5, isEmpty);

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
      expect(month6.first.flaggedTransactions.map((ExpenseEntry e) => e.id), [
        'r6',
      ]);
    });

    test(
      'detects hand-checked mean + 2 SD spike and respects dismissedIds',
      () {
        // Prior 6 months: [10000, 10000, 12000, 12000, 14000, 14000]
        // mean = 12000, pop SD = 1632.99, threshold = 15265.99
        // Month 7 = 25000 -> flagged!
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
        expect(detected.first.expected, 12000);
        expect(detected.first.difference, 13000);
        expect(detected.first.isCategoryTotalAnomalous, isTrue);
        expect(detected.first.flaggedTransactions.single.id, 'spike');

        // Passing the anomaly id in dismissedIds filters it out.
        final List<SpendingAnomaly> afterDismiss = detector.detect(
          expenses: entries,
          categories: categories,
          targetMonthKey: '2026-07',
          dismissedIds: const <String>{'food:2026-07'},
        );
        expect(afterDismiss, isEmpty);
      },
    );
  });

  group('AnomalyDetector — planted anomalies in mock dataset', () {
    test(
      'detects all 4 planted anomalies with their flagged transactions',
      () async {
        final MockAnalyticsDataSource source = createDiskMockDataSource();
        final List<ExpenseEntry> expenses = await source.getExpenses(
          DateTime.utc(2020, 1, 1),
          DateTime.utc(2030, 1, 1),
        );
        final List<CategoryModel> mockCategories = await source.getCategories();

        final List<SpendingAnomaly> anomalies = detector.detect(
          expenses: expenses,
          categories: mockCategories,
        );

        SpendingAnomaly findAnomaly(String monthKey, String category) {
          return anomalies.firstWhere(
            (SpendingAnomaly a) =>
                a.monthKey == monthKey && a.categoryName == category,
          );
        }

        // 1. 2026-03 transportation: Auto Lanka Service 28,000.00 (2,800,000)
        final SpendingAnomaly marTransport = findAnomaly(
          '2026-03',
          'transportation',
        );
        expect(marTransport.isCategoryTotalAnomalous, isTrue);
        expect(
          marTransport.flaggedTransactions.any(
            (ExpenseEntry e) =>
                e.merchant == 'Auto Lanka Service' && e.amount == 2800000,
          ),
          isTrue,
        );

        // 2. 2026-04 grocery: Keells 30,000.00 (3,000,000)
        final SpendingAnomaly aprGrocery = findAnomaly('2026-04', 'grocery');
        expect(aprGrocery.isCategoryTotalAnomalous, isTrue);
        expect(
          aprGrocery.flaggedTransactions.any(
            (ExpenseEntry e) => e.merchant == 'Keells' && e.amount == 3000000,
          ),
          isTrue,
        );

        // 3. 2026-10 food: Pizza Hut 17,000.00 (1,700,000)
        final SpendingAnomaly octFood = findAnomaly('2026-10', 'food');
        expect(octFood.isCategoryTotalAnomalous, isTrue);
        expect(
          octFood.flaggedTransactions.any(
            (ExpenseEntry e) =>
                e.merchant == 'Pizza Hut' && e.amount == 1700000,
          ),
          isTrue,
        );

        // 4. 2026-10 utilities: CEB Electricity Bill 13,000.00 (1,300,000)
        final SpendingAnomaly octUtilities = findAnomaly(
          '2026-10',
          'utilities',
        );
        expect(octUtilities.isCategoryTotalAnomalous, isTrue);
        expect(
          octUtilities.flaggedTransactions.any(
            (ExpenseEntry e) =>
                e.merchant.contains('CEB') && e.amount == 1300000,
          ),
          isTrue,
        );
      },
    );
  });
}
