import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:finance_app/features/analytics/data/models/account_model.dart';
import 'package:finance_app/features/analytics/data/models/category_model.dart';
import 'package:finance_app/features/analytics/data/models/expense_entry.dart';
import 'package:finance_app/features/analytics/data/models/goal_model.dart';
import 'package:finance_app/features/analytics/data/models/income_entry.dart';
import 'package:finance_app/features/analytics/data/repositories/analytics_repository.dart';
import 'package:finance_app/features/analytics/data/sources/analytics_data_source.dart';
import 'package:finance_app/features/analytics/domain/models/analytics_series.dart';
import 'package:finance_app/features/analytics/domain/period.dart';
import 'package:finance_app/features/analytics/ui/formatters/analytics_money_formatter.dart';
import 'package:finance_app/features/analytics/ui/providers/analytics_provider.dart';
import 'package:finance_app/features/analytics/ui/providers/analytics_reference_date_provider.dart';
import 'package:finance_app/features/analytics/ui/views/analytics_dashboard_screen.dart';
import 'package:finance_app/features/analytics/ui/views/anomaly_analysis_screen.dart';
import 'package:finance_app/ui/core/theme/app_theme.dart';

import 'helpers/mock_disk_loader.dart';

class _EmptyDataSource implements AnalyticsDataSource {
  const _EmptyDataSource();

  @override
  Future<List<AccountModel>> getAccounts() async => const <AccountModel>[];

  @override
  Future<List<CategoryModel>> getCategories() async => const <CategoryModel>[];

  @override
  Future<List<ExpenseEntry>> getExpenses(
    DateTime fromUtc,
    DateTime toUtc,
  ) async => const <ExpenseEntry>[];

  @override
  Future<List<GoalModel>> getGoals() async => const <GoalModel>[];

  @override
  Future<List<IncomeEntry>> getIncome(DateTime fromUtc, DateTime toUtc) async =>
      const <IncomeEntry>[];

  @override
  Future<DateTime?> getLatestTransactionDateUtc() async => null;
}

Widget _wrapApp(Widget home) {
  return MaterialApp(
    theme: buildAppTheme(
      colorScheme: fallbackColorScheme(brightness: Brightness.dark),
    ),
    home: home,
  );
}

void main() {
  testWidgets(
    'renders clean empty Anomaly Analysis screen without dummy data or bottom dropdown',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final AnalyticsProvider provider = AnalyticsProvider(
        repository: const AnalyticsRepository(dataSource: _EmptyDataSource()),
        initialReferenceUtc: DateTime.utc(2025, 11, 15, 6, 30),
      );
      addTearDown(provider.dispose);
      await provider.load();

      await tester.pumpWidget(
        _wrapApp(AnomalyAnalysisScreen(provider: provider)),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Anomaly Analysis'), findsOneWidget);
      expect(find.text('TOTAL'), findsOneWidget);
      expect(find.text('No Anomalies'), findsOneWidget);
      expect(find.textContaining('Month -'), findsNothing);
      expect(
        find.text('No spending history available for anomaly analysis.'),
        findsOneWidget,
      );
      await tester.scrollUntilVisible(
        find.text('No unusual transactions detected for this selection.'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        find.text('No unusual transactions detected for this selection.'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'shows category-only anomaly totals, groups merchants, highlights only red anomaly bars, and switches by tapping bars',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final AnalyticsRepository repository = AnalyticsRepository(
        dataSource: createDiskMockDataSource(),
      );
      final AnalyticsReferenceDateProvider refProvider =
          AnalyticsReferenceDateProvider();
      addTearDown(refProvider.dispose);

      // Auto-resolves reference date to 2025-12-28 from the mock dataset.
      final AnalyticsProvider provider = AnalyticsProvider(
        repository: repository,
        referenceDateProvider: refProvider,
        initialPeriod: PeriodType.month,
      );
      addTearDown(provider.dispose);
      await provider.load();

      // Open from Dashboard Anomaly Detection banner
      await tester.pumpWidget(
        _wrapApp(AnalyticsDashboardScreen(provider: provider)),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Anomaly Detection'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Anomaly Detection'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Anomaly Analysis'), findsOneWidget);
      expect(find.text('TOTAL'), findsOneWidget);
      expect(find.text('Normal'), findsOneWidget);
      expect(find.text('Anomaly'), findsOneWidget);
      // Bottom period dropdown, Dismiss button, and median reason banner are removed.
      expect(find.textContaining('Month -'), findsNothing);
      expect(find.text('Dismiss'), findsNothing);
      expect(find.textContaining('vs median'), findsNothing);
      expect(find.textContaining('All Categories'), findsNothing);

      // Top TOTAL line chart sums ONLY unusual amounts across all categories
      // in Jul-Dec 2025: Jul (Shopping), Sep (Utilities), Oct (Transportation),
      // Dec (Food + Shopping). Aug and Nov are 0.
      final List<int> heroAmounts = provider.anomalyHeroTrendPoints
          .map((p) => p.amountMinor)
          .toList();
      expect(heroAmounts[0], greaterThan(0)); // Jul Shopping unusual
      expect(heroAmounts[1], 0); // Aug normal
      expect(heroAmounts[2], greaterThan(0)); // Sep Utilities unusual
      expect(heroAmounts[3], greaterThan(0)); // Oct Transportation unusual
      expect(heroAmounts[4], 0); // Nov normal
      expect(heroAmounts[5], greaterThan(0)); // Dec Food + Shopping unusual
      expect(
        provider.anomalyHeroTotalAmount,
        heroAmounts.fold<int>(0, (int s, int v) => s + v),
      );
      // Unusual-only total must be strictly less than full-period spend sum (4,011,309).
      expect(provider.anomalyHeroTotalAmount, lessThan(4011309));

      // On initial load, bar chart auto-selects Shopping (never duplicates All Categories):
      // BOTH Jul and Dec bars are stacked (gray normal base + red unusual cap),
      // auto-selects latest red bar (Dec) with grouped Shopping merchants
      // summing cent-for-cent to Dec's red unusual cap!
      expect(provider.selectedAnomalyCategory, 'shopping');
      expect(provider.selectedAnomalyPeriodKey, '2025-12');
      final List<AnalyticsTimePoint> redShoppingBars = provider
          .anomalyCategoryBars
          .where((p) => p.isHighlighted)
          .toList();
      expect(redShoppingBars.map((p) => p.bucketKey).toList(), <String>[
        '2025-07',
        '2025-12',
      ]);
      final AnalyticsTimePoint julShopBar = redShoppingBars.first;
      final AnalyticsTimePoint decShopBar = redShoppingBars.last;
      expect(julShopBar.amountMinor, 928126);
      expect(julShopBar.baseAmountMinor, greaterThan(0));
      expect(
        julShopBar.baseAmountMinor! + julShopBar.highlightedAmountMinor,
        julShopBar.amountMinor,
      );
      expect(decShopBar.amountMinor, 1053627);
      expect(decShopBar.baseAmountMinor, greaterThan(0));
      expect(
        decShopBar.baseAmountMinor! + decShopBar.highlightedAmountMinor,
        decShopBar.amountMinor,
      );
      expect(
        provider.anomalyCategoryAnomalyTotal,
        julShopBar.highlightedAmountMinor + decShopBar.highlightedAmountMinor,
      );
      final List<GroupedAnomalyMerchant> decShoppingMerchants =
          provider.groupedFlaggedMerchantsForSelection;
      expect(
        decShoppingMerchants.fold<int>(
          0,
          (int s, GroupedAnomalyMerchant m) => s + m.totalAmount,
        ),
        decShopBar.highlightedAmountMinor,
      );
      final GroupedAnomalyMerchant singerMega = decShoppingMerchants.firstWhere(
        (GroupedAnomalyMerchant m) => m.merchant == 'Singer Mega',
      );
      expect(singerMega.totalAmount, greaterThan(0));
      expect(singerMega.hasSingleTxSpike, isTrue);
      expect(
        find.text('${decShoppingMerchants.length} Anomalies · Dec'),
        findsOneWidget,
      );
      expect(find.text('Normal Spend'), findsOneWidget);

      // Tap Jul red bar in Shopping -> switches to Jul unusual merchants (Apple Store)!
      await tester.tap(find.text('Jul').last);
      await tester.pumpAndSettle();
      expect(provider.selectedAnomalyPeriodKey, '2025-07');
      final List<GroupedAnomalyMerchant> julShoppingMerchants =
          provider.groupedFlaggedMerchantsForSelection;
      expect(
        julShoppingMerchants.fold<int>(
          0,
          (int s, GroupedAnomalyMerchant m) => s + m.totalAmount,
        ),
        julShopBar.highlightedAmountMinor,
      );
      final GroupedAnomalyMerchant appleStore = julShoppingMerchants.firstWhere(
        (GroupedAnomalyMerchant m) => m.merchant == 'Apple Store',
      );
      expect(appleStore.totalAmount, greaterThan(0));
      expect(appleStore.hasSingleTxSpike, isTrue);
      expect(
        find.text('${julShoppingMerchants.length} Anomalies · Jul'),
        findsOneWidget,
      );

      // Tapping 'All (5)' or the active 'Shopping' pill keeps Shopping selected (All is indicator-only).
      await tester.tap(find.text('All (5)'));
      await tester.pumpAndSettle();
      expect(provider.selectedAnomalyCategory, 'shopping');
      await tester.tap(find.text('Shopping').first);
      await tester.pumpAndSettle();
      expect(provider.selectedAnomalyCategory, 'shopping');

      // Tap Food pill -> ONLY Dec bar is highlighted, headline = Dec unusual amount,
      // and Dec Food unusual merchants include Cinnamon Grand Dining!
      await tester.ensureVisible(find.text('Food').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Food').first);
      await tester.pumpAndSettle();
      expect(provider.selectedAnomalyCategory, 'food');
      expect(provider.selectedAnomalyPeriodKey, '2025-12');
      final AnalyticsTimePoint decFoodBar = provider.anomalyCategoryBars
          .singleWhere((p) => p.isHighlighted);
      expect(decFoodBar.amountMinor, 604364);
      expect(
        provider.anomalyCategoryAnomalyTotal,
        decFoodBar.highlightedAmountMinor,
      );
      final List<GroupedAnomalyMerchant> decMerchants =
          provider.groupedFlaggedMerchantsForSelection;
      expect(decMerchants, isNotEmpty);
      expect(
        decMerchants.fold<int>(
          0,
          (int s, GroupedAnomalyMerchant m) => s + m.totalAmount,
        ),
        decFoodBar.highlightedAmountMinor,
      );
      final GroupedAnomalyMerchant decSpike = decMerchants.firstWhere(
        (GroupedAnomalyMerchant m) => m.merchant == 'Cinnamon Grand Dining',
      );
      expect(decSpike.totalAmount, greaterThan(0));
      expect(decSpike.hasSingleTxSpike, isTrue);
      await tester.scrollUntilVisible(
        find.text('Cinnamon Grand Dining'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Cinnamon Grand Dining'), findsOneWidget);
      expect(
        find.text(
          AnalyticsMoneyFormatter.formatWithCode(decSpike.totalAmount, 'LKR'),
        ),
        findsOneWidget,
      );

      // Tap Grocery pill (0 anomalies in Jul-Dec) -> category headline shows LKR 0 & 0 red bars!
      await tester.drag(find.byType(CustomScrollView), const Offset(0, 400));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Grocery').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Grocery').first);
      await tester.pumpAndSettle();
      expect(provider.selectedAnomalyCategory, 'grocery');
      expect(provider.anomalyCategoryAnomalyTotal, 0);
      expect(
        provider.anomalyCategoryBars.where((p) => p.isHighlighted),
        isEmpty,
      );
      expect(find.text('LKR 0'), findsOneWidget);

      // Tap Transportation pill -> ONLY Oct bar is highlighted, headline = Oct unusual cap,
      // and grouped merchants sum cent-for-cent to Oct's red cap!
      await tester.ensureVisible(find.text('Transportation').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Transportation').first);
      await tester.pumpAndSettle();
      expect(provider.selectedAnomalyCategory, 'transportation');
      expect(provider.selectedAnomalyPeriodKey, '2025-10');
      final AnalyticsTimePoint octTransportBar = provider.anomalyCategoryBars
          .singleWhere((p) => p.isHighlighted);
      expect(octTransportBar.amountMinor, 546174);
      expect(
        provider.anomalyCategoryAnomalyTotal,
        octTransportBar.highlightedAmountMinor,
      );
      final List<GroupedAnomalyMerchant> octMerchants =
          provider.groupedFlaggedMerchantsForSelection;
      expect(
        octMerchants.fold<int>(
          0,
          (int s, GroupedAnomalyMerchant m) => s + m.totalAmount,
        ),
        octTransportBar.highlightedAmountMinor,
      );
      expect(
        octMerchants.length,
        lessThanOrEqualTo(provider.flaggedTransactionsForSelection.length),
      );
      final GroupedAnomalyMerchant topMerchant = octMerchants.first;

      // Tap a normal gray bar ('Nov') -> bottom list updates to No Anomalies
      await tester.tap(find.text('Nov').last);
      await tester.pumpAndSettle();
      expect(provider.selectedAnomalyPeriodKey, '2025-11');
      await tester.scrollUntilVisible(
        find.text('No Anomalies'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('No Anomalies'), findsOneWidget);

      // Tap red 'Oct' bar -> loads October's Transportation anomalies again
      await tester.scrollUntilVisible(
        find.text('Oct').last,
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Oct').last);
      await tester.pumpAndSettle();
      expect(provider.selectedAnomalyPeriodKey, '2025-10');
      await tester.scrollUntilVisible(
        find.text(topMerchant.merchant),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text(topMerchant.merchant), findsOneWidget);
      expect(find.text('Dismiss'), findsNothing);

      // Switch granularity to Weekly -> auto-selects a category with a weekly anomaly
      // (never All Categories), and hero trend highlights the 3 anomalous weeks.
      await tester.drag(find.byType(CustomScrollView), const Offset(0, 600));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Monthly : 2025'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Monthly : 2025'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Weekly'));
      await tester.pumpAndSettle();

      expect(find.text('Weekly : 2025'), findsOneWidget);
      expect(provider.selectedAnomalyCategory, isNotNull);
      expect(find.textContaining('All Categories'), findsNothing);
      expect(
        provider.anomalyHeroTrendPoints
            .where((p) => p.isHighlighted)
            .map((p) => p.bucketKey)
            .toList(),
        <String>['2025-11-17', '2025-12-01', '2025-12-15', '2025-12-22'],
      );
      expect(
        provider.anomalyCategoryBars.where((p) => p.isHighlighted),
        isNotEmpty,
      );
      expect(provider.groupedFlaggedMerchantsForSelection, isNotEmpty);

      // Switch granularity to Yearly -> Year 1 (2025) strictly shows 0 anomalies!
      await tester.tap(find.text('Weekly : 2025'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Yearly'));
      await tester.pumpAndSettle();

      expect(find.text('Yearly : 2025'), findsOneWidget);
      expect(provider.selectedAnomalyCategory, isNotNull);
      expect(provider.anomalyHeroTotalAmount, 0);
      expect(provider.groupedFlaggedMerchantsForSelection, isEmpty);
      await tester.scrollUntilVisible(
        find.text('No Anomalies'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('No Anomalies'), findsOneWidget);
    },
  );
}
