import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:finance_app/features/analytics/data/models/account_model.dart';
import 'package:finance_app/features/analytics/data/models/category_model.dart';
import 'package:finance_app/features/analytics/data/models/expense_entry.dart';
import 'package:finance_app/features/analytics/data/models/goal_model.dart';
import 'package:finance_app/features/analytics/data/models/income_entry.dart';
import 'package:finance_app/features/analytics/data/repositories/analytics_repository.dart';
import 'package:finance_app/features/analytics/data/sources/analytics_data_source.dart';
import 'package:finance_app/features/analytics/domain/period.dart';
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
    'renders clean empty Anomaly Analysis screen without dummy data',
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
    'displays real 2025 dataset anomalies, filters by category, dismisses, and restores',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final AnalyticsRepository repository = AnalyticsRepository(
        dataSource: createDiskMockDataSource(),
      );
      final AnalyticsProvider provider = AnalyticsProvider(
        repository: repository,
        initialPeriod: PeriodType.month,
        initialReferenceUtc: DateTime.utc(2025, 7, 28, 6, 30),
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
      expect(find.text('Month - July'), findsOneWidget);

      // Every detected anomaly must attribute at least one causing transaction
      for (final anomaly in provider.activeAnomaliesForSelection) {
        expect(anomaly.flaggedTransactions, isNotEmpty);
      }

      final int expectedJulCount =
          provider.flaggedTransactionsForSelection.length;
      final String topMerchant =
          provider.flaggedTransactionsForSelection.first.transaction.merchant;
      expect(expectedJulCount, greaterThanOrEqualTo(1));
      expect(provider.anomalyCountForPeriodKey('2025-07'), expectedJulCount);

      final String heading = expectedJulCount == 1
          ? '1 Anomaly'
          : '$expectedJulCount Anomalies';
      await tester.scrollUntilVisible(
        find.text(topMerchant).first,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text(heading), findsOneWidget);
      expect(find.text('6-Mo Normal'), findsNothing);
      expect(find.text(topMerchant), findsWidgets);

      // Filter by Shopping category (where 2025-07 spike lives)
      await tester.scrollUntilVisible(
        find.text('Shopping').first,
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Shopping').first);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Dismiss'),
        200,
        scrollable: find.byType(Scrollable).first,
      );

      // Dismiss and restore
      await tester.tap(find.text('Dismiss'));
      await tester.pumpAndSettle();
      expect(find.text('No Anomalies'), findsOneWidget);
      expect(find.text('Restore dismissed'), findsOneWidget);

      await tester.tap(find.text('Restore dismissed'));
      await tester.pumpAndSettle();
      expect(find.text(heading), findsOneWidget);

      // Switch to 2025-06 (food spike) and 2025-04 (transportation + utilities spikes)
      await provider.selectAnomalyMonth('2025-06');
      await tester.pumpAndSettle();
      expect(find.text('Month - June'), findsOneWidget);
      expect(provider.flaggedTransactionsForSelection, isNotEmpty);

      await provider.selectAnomalyMonth('2025-04');
      await tester.pumpAndSettle();
      expect(find.text('Month - April'), findsOneWidget);
      expect(
        provider.flaggedTransactionsForSelection.length,
        greaterThanOrEqualTo(2),
      );
    },
  );

  testWidgets(
    'top granularity selector switches bottom dropdown between nearest 6 months, weeks, and years using dataset reference date',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final AnalyticsRepository repository = AnalyticsRepository(
        dataSource: createDiskMockDataSource(),
      );
      final AnalyticsReferenceDateProvider refProvider =
          AnalyticsReferenceDateProvider();
      addTearDown(refProvider.dispose);

      // Auto-resolves reference date to 2025-12-28 from the new mock dataset.
      final AnalyticsProvider provider = AnalyticsProvider(
        repository: repository,
        referenceDateProvider: refProvider,
        initialPeriod: PeriodType.month,
      );
      addTearDown(provider.dispose);
      await provider.load();

      await tester.pumpWidget(
        _wrapApp(AnomalyAnalysisScreen(provider: provider)),
      );
      await tester.pumpAndSettle();

      // Monthly mode: defaults to present dataset month (December 2025) and
      // dropdown shows nearest 6 months (Dec 2025..Jul 2025)
      expect(find.text('Monthly : 2025'), findsOneWidget);
      expect(find.text('Month - December'), findsOneWidget);
      expect(provider.availableAnomalyPeriodOptions.length, 6);
      expect(
        provider.availableAnomalyPeriodOptions.first.dropdownLabel,
        'December 2025',
      );
      expect(
        provider.availableAnomalyPeriodOptions.last.dropdownLabel,
        'July 2025',
      );

      // Open bottom dropdown in Monthly mode and pick July 2025 (shopping spike)
      await tester.scrollUntilVisible(
        find.text('Month - December'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Month - December'));
      await tester.pumpAndSettle();
      expect(find.text('December 2025'), findsOneWidget);
      expect(find.text('October 2025'), findsOneWidget);
      expect(find.text('July 2025'), findsOneWidget);

      await tester.tap(find.text('July 2025'));
      await tester.pumpAndSettle();
      expect(find.text('Month - July'), findsOneWidget);
      final int julTxCount = provider.flaggedTransactionsForSelection.length;
      expect(julTxCount, greaterThanOrEqualTo(1));
      expect(provider.anomalyCountForPeriodKey('2025-07'), julTxCount);
      final String julHeading = julTxCount == 1
          ? '1 Anomaly'
          : '$julTxCount Anomalies';
      await tester.scrollUntilVisible(
        find.text(julHeading),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text(julHeading), findsOneWidget);

      // Scroll back to top and switch granularity to Weekly
      await tester.scrollUntilVisible(
        find.text('Monthly : 2025'),
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Monthly : 2025'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Weekly'));
      await tester.pumpAndSettle();

      // Weekly mode: defaults to present dataset week (Week 6 (Dec))
      expect(find.text('Weekly : 2025'), findsOneWidget);
      expect(find.text('Week - Week 6 (Dec)'), findsOneWidget);
      expect(provider.availableAnomalyPeriodOptions.length, 6);
      expect(
        provider.availableAnomalyPeriodOptions.first.dropdownLabel,
        'Week 6 (Dec)',
      );
      expect(
        provider.availableAnomalyPeriodOptions.last.dropdownLabel,
        'Week 1 (Nov)',
      );

      // Open bottom dropdown in Weekly mode and pick Week 5 (Dec)
      await tester.scrollUntilVisible(
        find.text('Week - Week 6 (Dec)'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Week - Week 6 (Dec)'));
      await tester.pumpAndSettle();
      expect(find.text('Week 6 (Dec)'), findsOneWidget);
      expect(find.text('Week 1 (Nov)'), findsOneWidget);

      await tester.tap(find.text('Week 1 (Nov)'));
      await tester.pumpAndSettle();
      expect(find.text('Week - Week 1 (Nov)'), findsOneWidget);

      // Scroll back to top and switch granularity to Yearly
      await tester.scrollUntilVisible(
        find.text('Weekly : 2025'),
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Weekly : 2025'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Yearly'));
      await tester.pumpAndSettle();

      // Yearly mode: defaults to present dataset year (2025) and heading count
      // matches exact flagged transaction count
      expect(find.text('Yearly : 2025'), findsOneWidget);
      expect(provider.availableAnomalyPeriodOptions.length, 6);
      expect(
        provider.availableAnomalyPeriodOptions.first.dropdownLabel,
        '2025',
      );
      expect(provider.availableAnomalyPeriodOptions.last.dropdownLabel, '2020');
      expect(find.text('Year - 2025'), findsOneWidget);
      final int year2025TxCount =
          provider.flaggedTransactionsForSelection.length;
      expect(provider.anomalyCountForPeriodKey('2025'), year2025TxCount);
      await tester.scrollUntilVisible(
        find.text('$year2025TxCount Anomalies'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('$year2025TxCount Anomalies'), findsOneWidget);

      // Open bottom dropdown in Yearly mode and pick 2024 -> No Anomalies
      await tester.scrollUntilVisible(
        find.text('Year - 2025'),
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Year - 2025'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('2024').last);
      await tester.pumpAndSettle();
      expect(find.text('Year - 2024'), findsOneWidget);
      expect(find.text('No Anomalies'), findsOneWidget);
    },
  );
}
