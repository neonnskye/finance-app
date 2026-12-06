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
import 'package:finance_app/features/analytics/ui/formatters/analytics_money_formatter.dart';
import 'package:finance_app/features/analytics/ui/providers/analytics_provider.dart';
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
        initialReferenceUtc: DateTime.utc(2026, 10, 15, 6, 0),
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
    'displays Oct 2026 planted anomalies, filters by category, dismisses, and switches to Mar & Apr 2026',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final AnalyticsRepository repository = AnalyticsRepository(
        dataSource: createDiskMockDataSource(),
      );
      final AnalyticsProvider provider = AnalyticsProvider(
        repository: repository,
        initialPeriod: PeriodType.month,
        initialReferenceUtc: DateTime.utc(2026, 10, 15, 6, 0),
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
      expect(find.text('Month - October'), findsOneWidget);
      // Every detected anomaly must attribute at least one causing transaction
      for (final anomaly in provider.activeAnomaliesForSelection) {
        expect(anomaly.flaggedTransactions, isNotEmpty);
      }

      await tester.scrollUntilVisible(
        find.text('CEB Electricity Bill'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      final int expectedOctCount = provider.activeAnomaliesForSelection.length;
      final String expectedSpikeLabel =
          '${AnalyticsMoneyFormatter.formatWithCode(provider.anomalySpikeAmount, 'LKR')} Spike';
      expect(expectedOctCount, greaterThanOrEqualTo(2));
      expect(find.text('$expectedOctCount Anomalies'), findsOneWidget);
      expect(find.text(expectedSpikeLabel), findsOneWidget);
      expect(find.text('Pizza Hut'), findsOneWidget);
      expect(find.text('LKR 17,000'), findsOneWidget);
      expect(find.text('CEB Electricity Bill'), findsOneWidget);
      expect(find.text('LKR 13,000'), findsOneWidget);

      // Filter by Food category -> narrows to 1 Anomaly + Pizza Hut
      await tester.scrollUntilVisible(
        find.text('Food').first,
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Food').first);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Pizza Hut'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('1 Anomaly'), findsOneWidget);
      expect(find.text('Pizza Hut'), findsOneWidget);
      expect(find.text('CEB Electricity Bill'), findsNothing);

      // Dismiss filtered anomaly and restore
      await tester.tap(find.text('Dismiss'));
      await tester.pumpAndSettle();
      expect(find.text('No Anomalies'), findsOneWidget);
      expect(find.text('Restore dismissed'), findsOneWidget);

      await tester.tap(find.text('Restore dismissed'));
      await tester.pumpAndSettle();
      expect(find.text('1 Anomaly'), findsOneWidget);

      // Switch to March 2026 -> Auto Lanka Service (LKR 28,000)
      await provider.selectAnomalyMonth('2026-03');
      await tester.pumpAndSettle();
      expect(find.text('Month - March'), findsOneWidget);
      expect(find.text('Auto Lanka Service'), findsOneWidget);
      expect(find.text('LKR 28,000'), findsOneWidget);

      // Switch to April 2026 -> Keells (LKR 30,000)
      await provider.selectAnomalyMonth('2026-04');
      await tester.pumpAndSettle();
      expect(find.text('Month - April'), findsOneWidget);
      expect(find.text('Keells'), findsOneWidget);
      expect(find.text('LKR 30,000'), findsOneWidget);
    },
  );
}
