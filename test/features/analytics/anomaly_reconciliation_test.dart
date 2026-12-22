import 'package:flutter_test/flutter_test.dart';

import 'package:finance_app/features/analytics/data/models/account_model.dart';
import 'package:finance_app/features/analytics/data/models/category_model.dart';
import 'package:finance_app/features/analytics/data/models/expense_entry.dart';
import 'package:finance_app/features/analytics/data/models/goal_model.dart';
import 'package:finance_app/features/analytics/data/models/income_entry.dart';
import 'package:finance_app/features/analytics/data/repositories/analytics_repository.dart';
import 'package:finance_app/features/analytics/data/sources/analytics_data_source.dart';
import 'package:finance_app/features/analytics/domain/models/analytics_series.dart';
import 'package:finance_app/features/analytics/domain/period.dart';
import 'package:finance_app/features/analytics/ui/providers/analytics_provider.dart';
import 'package:finance_app/features/analytics/ui/providers/analytics_reference_date_provider.dart';

import 'helpers/mock_disk_loader.dart';

class _InMemoryDataSource implements AnalyticsDataSource {
  const _InMemoryDataSource({required this.categories, required this.expenses});

  final List<CategoryModel> categories;
  final List<ExpenseEntry> expenses;

  @override
  Future<List<AccountModel>> getAccounts() async => const <AccountModel>[];

  @override
  Future<List<CategoryModel>> getCategories() async => categories;

  @override
  Future<List<ExpenseEntry>> getExpenses(
    DateTime fromUtc,
    DateTime toUtc,
  ) async => expenses
      .where(
        (ExpenseEntry e) =>
            !e.spentAt.isBefore(fromUtc) && e.spentAt.isBefore(toUtc),
      )
      .toList(growable: false);

  @override
  Future<List<GoalModel>> getGoals() async => const <GoalModel>[];

  @override
  Future<List<IncomeEntry>> getIncome(DateTime fromUtc, DateTime toUtc) async =>
      const <IncomeEntry>[];

  @override
  Future<DateTime?> getLatestTransactionDateUtc() async {
    if (expenses.isEmpty) {
      return null;
    }
    return expenses
        .map((ExpenseEntry e) => e.spentAt)
        .reduce((DateTime a, DateTime b) => a.isAfter(b) ? a : b);
  }
}

/// Asserts every mathematical reconciliation invariant across all categories
/// and all bars in the active 6-period anomaly window:
/// 1. Hero `TOTAL` headline == sum of all 6 hero line-chart points.
/// 2. For every category:
///    - Category bar card headline == sum of bottom anomaly merchant totals
///      across all highlighted periods in that category.
///    - Every bar plots the category's actual total spend for that period
///      (consistent scale across gray and red bars), so a red bar's period
///      total is always `>=` its bottom anomaly merchant sum.
///    - Gray bar has 0 merchant rows.
/// 3. For every period `P` in the 6-period window:
///    - Hero line-chart point `P` == sum of bottom anomaly merchant totals
///      across ALL categories at `P`.
Future<void> _verifyAllAnomalyInvariants(
  AnalyticsProvider provider, {
  required String label,
}) async {
  final List<AnalyticsTimePoint> heroPoints = provider.anomalyHeroTrendPoints;
  expect(
    provider.anomalyHeroTotalAmount,
    heroPoints.fold<int>(
      0,
      (int sum, AnalyticsTimePoint p) => sum + p.amountMinor,
    ),
    reason: '[$label] Hero TOTAL must equal sum of 6 line-chart points',
  );

  final Map<String, int> anomalySumByPeriodAcrossCategories = <String, int>{
    for (final AnalyticsTimePoint p in heroPoints) p.bucketKey: 0,
  };

  for (final String category in provider.anomalyCategories) {
    provider.selectAnomalyCategory(category);
    expect(provider.selectedAnomalyCategory, category);

    final List<AnalyticsTimePoint> bars = provider.anomalyCategoryBars;
    int categoryAnomalySumFromBottom = 0;

    for (final AnalyticsTimePoint bar in bars) {
      await provider.selectAnomalyPeriodKey(bar.bucketKey);
      final int bottomSum = provider.groupedFlaggedMerchantsForSelection
          .fold<int>(
            0,
            (int sum, GroupedAnomalyMerchant m) => sum + m.totalAmount,
          );

      if (bar.isHighlighted) {
        expect(
          bottomSum,
          bar.highlightedAmountMinor,
          reason:
              '[$label][$category][${bar.bucketKey}] Bottom unusual transaction total ($bottomSum) '
              'must equal stacked red cap (${bar.highlightedAmountMinor})',
        );
        expect(
          (bar.baseAmountMinor ?? 0) + bar.highlightedAmountMinor,
          bar.amountMinor,
          reason:
              '[$label][$category][${bar.bucketKey}] Gray normal base (${bar.baseAmountMinor}) '
              '+ red unusual cap (${bar.highlightedAmountMinor}) must equal period total (${bar.amountMinor})',
        );
        categoryAnomalySumFromBottom += bottomSum;
        anomalySumByPeriodAcrossCategories[bar.bucketKey] =
            (anomalySumByPeriodAcrossCategories[bar.bucketKey] ?? 0) +
            bottomSum;
      } else {
        expect(
          bottomSum,
          0,
          reason:
              '[$label][$category][${bar.bucketKey}] Gray normal bar must show 0 anomaly transactions',
        );
      }
    }

    expect(
      provider.anomalyCategoryAnomalyTotal,
      categoryAnomalySumFromBottom,
      reason:
          '[$label][$category] Bar card headline must equal sum of bottom '
          'anomaly totals across the 6-period window',
    );
  }

  for (final AnalyticsTimePoint hero in heroPoints) {
    expect(
      anomalySumByPeriodAcrossCategories[hero.bucketKey],
      hero.amountMinor,
      reason:
          '[$label][${hero.bucketKey}] Sum of all categories anomaly totals '
          '(${anomalySumByPeriodAcrossCategories[hero.bucketKey]}) must equal '
          'hero line-chart point (${hero.amountMinor})',
    );
  }
}

void main() {
  test('reconciles every chart and transaction total across Weekly and Monthly on mock dataset (including single-tx-only windows)', () async {
    final AnalyticsRepository repository = AnalyticsRepository(
      dataSource: createDiskMockDataSource(),
    );
    final AnalyticsReferenceDateProvider refProvider =
        AnalyticsReferenceDateProvider();
    addTearDown(refProvider.dispose);

    // 1. Default latest 6-month Monthly window + latest 6-week Weekly window.
    final AnalyticsProvider provider = AnalyticsProvider(
      repository: repository,
      referenceDateProvider: refProvider,
      initialPeriod: PeriodType.month,
    );
    addTearDown(provider.dispose);
    await provider.load();

    await _verifyAllAnomalyInvariants(provider, label: 'Monthly Jul-Dec');

    await provider.selectAnomalyPeriod(PeriodType.week);
    await _verifyAllAnomalyInvariants(provider, label: 'Weekly Nov17-Dec28');

    // 2. Historical Weekly window containing single-tx-only anomaly (2025-06-30 utilities).
    final AnalyticsProvider midYearWeekly = AnalyticsProvider(
      repository: repository,
      initialPeriod: PeriodType.week,
      initialReferenceUtc: DateTime.utc(2025, 7, 5, 6, 30),
    );
    addTearDown(midYearWeekly.dispose);
    await midYearWeekly.load();
    await _verifyAllAnomalyInvariants(
      midYearWeekly,
      label: 'Weekly incl 2025-06-30 single-tx-only',
    );

    // 3. Historical Monthly window containing single-tx-only anomaly (2025-02 grocery).
    final AnalyticsProvider earlyMonthly = AnalyticsProvider(
      repository: repository,
      initialPeriod: PeriodType.month,
      initialReferenceUtc: DateTime.utc(2025, 6, 28, 6, 30),
    );
    addTearDown(earlyMonthly.dispose);
    await earlyMonthly.load();
    await _verifyAllAnomalyInvariants(
      earlyMonthly,
      label: 'Monthly incl 2025-02 single-tx-only',
    );
  });

  test('reconciles every chart and transaction total across Yearly multi-year multi-category and single-tx-only spikes', () async {
    const List<CategoryModel> categories = <CategoryModel>[
      CategoryModel(id: 'c-food', name: 'food'),
      CategoryModel(id: 'c-shop', name: 'shopping'),
    ];
    final List<ExpenseEntry> expenses = <ExpenseEntry>[
      // Year 1 (2022) - baseline: Food 4 x 25,000 = 100,000; Shopping 4 x 30,000 = 120,000
      for (int i = 0; i < 4; i++)
        ExpenseEntry(
          id: 'f22_$i',
          accountId: 'a1',
          categoryId: 'c-food',
          merchant: 'Cafe',
          amount: 25000,
          spentAt: DateTime.utc(2022, i + 2, 10, 6, 30),
        ),
      for (int i = 0; i < 4; i++)
        ExpenseEntry(
          id: 's22_$i',
          accountId: 'a1',
          categoryId: 'c-shop',
          merchant: 'Mall',
          amount: 30000,
          spentAt: DateTime.utc(2022, i + 2, 12, 6, 30),
        ),

      // Year 2 (2023) - Food normal (105,000); Shopping early 1.5x spike (200,000)
      for (int i = 0; i < 4; i++)
        ExpenseEntry(
          id: 'f23_$i',
          accountId: 'a1',
          categoryId: 'c-food',
          merchant: 'Cafe',
          amount: 26250,
          spentAt: DateTime.utc(2023, i + 2, 10, 6, 30),
        ),
      for (int i = 0; i < 4; i++)
        ExpenseEntry(
          id: 's23_$i',
          accountId: 'a1',
          categoryId: 'c-shop',
          merchant: 'Mall',
          amount: 50000,
          spentAt: DateTime.utc(2023, i + 2, 12, 6, 30),
        ),

      // Year 3 (2024) - Food normal total (110,000) BUT 1 single-tx outlier (60,000 vs ~25k)!
      // Shopping normal (130,000).
      ExpenseEntry(
        id: 'f24_spike',
        accountId: 'a1',
        categoryId: 'c-food',
        merchant: 'Fine Dining',
        amount: 60000,
        spentAt: DateTime.utc(2024, 3, 10, 6, 30),
      ),
      ExpenseEntry(
        id: 'f24_a',
        accountId: 'a1',
        categoryId: 'c-food',
        merchant: 'Cafe',
        amount: 25000,
        spentAt: DateTime.utc(2024, 5, 10, 6, 30),
      ),
      ExpenseEntry(
        id: 'f24_b',
        accountId: 'a1',
        categoryId: 'c-food',
        merchant: 'Cafe',
        amount: 25000,
        spentAt: DateTime.utc(2024, 7, 10, 6, 30),
      ),
      for (int i = 0; i < 4; i++)
        ExpenseEntry(
          id: 's24_$i',
          accountId: 'a1',
          categoryId: 'c-shop',
          merchant: 'Mall',
          amount: 32500,
          spentAt: DateTime.utc(2024, i + 2, 12, 6, 30),
        ),

      // Year 4 (2025) - BOTH Food (240,000) AND Shopping (360,000) spike via 3-year MAD!
      ExpenseEntry(
        id: 'f25_big',
        accountId: 'a1',
        categoryId: 'c-food',
        merchant: 'Banquet',
        amount: 140000,
        spentAt: DateTime.utc(2025, 4, 10, 6, 30),
      ),
      ExpenseEntry(
        id: 'f25_norm',
        accountId: 'a1',
        categoryId: 'c-food',
        merchant: 'Cafe',
        amount: 100000,
        spentAt: DateTime.utc(2025, 8, 10, 6, 30),
      ),
      ExpenseEntry(
        id: 's25_big',
        accountId: 'a1',
        categoryId: 'c-shop',
        merchant: 'Apple Store',
        amount: 260000,
        spentAt: DateTime.utc(2025, 6, 12, 6, 30),
      ),
      ExpenseEntry(
        id: 's25_norm',
        accountId: 'a1',
        categoryId: 'c-shop',
        merchant: 'Mall',
        amount: 100000,
        spentAt: DateTime.utc(2025, 9, 12, 6, 30),
      ),
    ];

    final AnalyticsProvider provider = AnalyticsProvider(
      repository: AnalyticsRepository(
        dataSource: _InMemoryDataSource(
          categories: categories,
          expenses: expenses,
        ),
      ),
      initialPeriod: PeriodType.year,
      initialReferenceUtc: DateTime.utc(2025, 12, 28, 6, 30),
    );
    addTearDown(provider.dispose);
    await provider.load();

    // Year 1 (2022) must have 0 anomalies;
    // Year 3 (2024) has normal yearly Food total (110,000) -> 0 yearly anomalies;
    // Year 4 (2025):
    //   Food: actual 240,000, baseline median 105,000 -> gray 105,000 + red 135,000
    //   Shopping: actual 360,000, baseline median 130,000 -> gray 130,000 + red 230,000
    //   Hero 2025 unusual total = 135,000 + 230,000 = 365,000!
    final AnalyticsTimePoint year2022 = provider.anomalyHeroTrendPoints
        .firstWhere((AnalyticsTimePoint p) => p.bucketKey == '2022');
    final AnalyticsTimePoint year2024 = provider.anomalyHeroTrendPoints
        .firstWhere((AnalyticsTimePoint p) => p.bucketKey == '2024');
    final AnalyticsTimePoint year2025 = provider.anomalyHeroTrendPoints
        .firstWhere((AnalyticsTimePoint p) => p.bucketKey == '2025');
    expect(year2022.amountMinor, 0);
    expect(year2024.amountMinor, 0);
    expect(year2025.amountMinor, 135000 + 230000);

    provider.selectAnomalyCategory('food');
    final AnalyticsTimePoint food2024Bar = provider.anomalyCategoryBars
        .firstWhere((AnalyticsTimePoint p) => p.bucketKey == '2024');
    expect(food2024Bar.isHighlighted, isFalse);
    expect(food2024Bar.amountMinor, 110000);
    final AnalyticsTimePoint food2025Bar = provider.anomalyCategoryBars
        .firstWhere((AnalyticsTimePoint p) => p.bucketKey == '2025');
    expect(food2025Bar.isHighlighted, isTrue);
    expect(food2025Bar.amountMinor, 240000);
    expect(food2025Bar.baseAmountMinor, 105000);
    expect(food2025Bar.highlightedAmountMinor, 135000);
    await provider.selectAnomalyPeriodKey('2024');
    expect(provider.groupedFlaggedMerchantsForSelection, isEmpty);

    await _verifyAllAnomalyInvariants(
      provider,
      label: 'Yearly 4-year multi-category + single-tx-only',
    );
  });
}
