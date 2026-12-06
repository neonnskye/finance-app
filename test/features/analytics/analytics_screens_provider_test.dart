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
import 'package:finance_app/features/analytics/ui/views/expense_analytics_screen.dart';
import 'package:finance_app/features/analytics/ui/views/goal_savings_analytics_screen.dart';
import 'package:finance_app/features/analytics/ui/views/income_analytics_screen.dart';
import 'package:finance_app/ui/core/theme/app_theme.dart';

import 'helpers/mock_disk_loader.dart';

class _EmptyBackendDataSource implements AnalyticsDataSource {
  const _EmptyBackendDataSource();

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
    'Dashboard shows exact single-month KPIs and Income/Expense/Goal screens show full 6-period totals and breakdowns',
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

      // 1. Dashboard KPIs default to the 6-month window totals (consistent with
      //    Income Analytics & Expense Analytics), and tapping a bar inspects
      //    that single month's exact expected_results.json values.
      await tester.pumpWidget(
        _wrapApp(AnalyticsDashboardScreen(provider: provider)),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(
        find.text(
          AnalyticsMoneyFormatter.formatAmount(provider.incomeWindowTotal),
        ),
        findsOneWidget,
      );
      expect(
        find.text(
          AnalyticsMoneyFormatter.formatAmount(provider.expenseWindowTotal),
        ),
        findsOneWidget,
      );
      expect(
        find.text(
          AnalyticsMoneyFormatter.formatAmount(provider.goalSavingsWindowTotal),
        ),
        findsOneWidget,
      );

      // Tap Oct bar -> switches Dashboard KPIs to exact Oct 2026 single-month values:
      // income: 52900000 -> 529,000, expenses: 30960253 -> 309,602.53, goal_savings: 2000000 -> 20,000
      await tester.tap(find.text('Oct'));
      await tester.pumpAndSettle();
      expect(find.text('529,000'), findsOneWidget);
      expect(find.text('309,602.53'), findsOneWidget);
      expect(find.text('20,000'), findsOneWidget);

      // 2. Navigate to Income Analytics (6-month May–Oct total + all streams)
      final String expectedIncome6Mo = AnalyticsMoneyFormatter.formatWithCode(
        provider.incomeWindowTotal,
        'LKR',
      );
      await tester.tap(find.text('Income'));
      await tester.pumpAndSettle();

      expect(find.text('Income Analytics'), findsOneWidget);
      expect(find.text('Monthly : Oct 2026'), findsOneWidget);
      expect(find.text(expectedIncome6Mo), findsNWidgets(2));
      expect(find.text('Salary'), findsWidgets);
      expect(find.text('Freelance'), findsWidgets);
      expect(find.text('Interest'), findsWidgets);

      await tester.tap(find.byIcon(Icons.chevron_left));
      await tester.pumpAndSettle();

      // 3. Navigate to Expense Analytics (6-month May–Oct total, excludes goal_savings)
      final String expectedExpense6Mo = AnalyticsMoneyFormatter.formatWithCode(
        provider.expenseWindowTotal,
        'LKR',
      );
      await tester.tap(find.text('Expenses'));
      await tester.pumpAndSettle();

      expect(find.text('Expense Analytics'), findsOneWidget);
      expect(find.text(expectedExpense6Mo), findsNWidgets(2));
      expect(find.text('All Expenses Streams'), findsOneWidget);
      expect(find.text('Custom'), findsWidgets);
      expect(find.text('Grocery'), findsWidgets);
      expect(find.text('Transportation'), findsWidgets);
      expect(find.text('Food'), findsWidgets);
      expect(find.text('Utilities'), findsWidgets);
      expect(find.text('Goal Savings'), findsNothing);

      await tester.tap(find.byIcon(Icons.chevron_left));
      await tester.pumpAndSettle();

      // 4. Navigate to Goal Savings Analytics (270,000 total across 3 goals)
      await tester.tap(find.text('Goal Savings'));
      await tester.pumpAndSettle();

      expect(find.text('Goal Savings Analytics'), findsOneWidget);
      expect(find.text('LKR 270,000'), findsNWidgets(2));
      expect(find.text('All (3)'), findsOneWidget);
      expect(find.text('Emergency Fund'), findsWidgets);
    },
  );

  testWidgets(
    'Weekly mode labels horizontal axis Week 1..Week 6 with month in brackets and shows non-zero Income Analytics on Dec 6',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final AnalyticsRepository repository = AnalyticsRepository(
        dataSource: createDiskMockDataSource(),
      );
      final AnalyticsProvider provider = AnalyticsProvider(
        repository: repository,
        initialPeriod: PeriodType.week,
        initialReferenceUtc: DateTime.utc(2026, 12, 5, 19, 0), // Dec 6 Colombo
      );
      addTearDown(provider.dispose);
      await provider.load();

      await tester.pumpWidget(
        _wrapApp(AnalyticsDashboardScreen(provider: provider)),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      // Weekly Dashboard KPIs default to non-zero 6-week window totals:
      // Income 557,000 and Goal Savings 40,000 (Oct 26 week 20k + Nov 23 week 20k)
      expect(find.text('557,000'), findsOneWidget);
      expect(find.text('40,000'), findsOneWidget);
      expect(find.text('Week 1\n(Oct)'), findsOneWidget);
      expect(find.text('Week 2\n(Nov)'), findsOneWidget);
      expect(find.text('Week 3\n(Nov)'), findsOneWidget);
      expect(find.text('Week 4\n(Nov)'), findsOneWidget);
      expect(find.text('Week 5\n(Nov)'), findsOneWidget);
      expect(find.text('Week 6\n(Dec)'), findsOneWidget);

      // Tap Week 5 (Nov) -> 2026-11-23 week has 450,000 income & 20,000 goal savings
      await tester.tap(find.text('Week 5\n(Nov)'));
      await tester.pumpAndSettle();
      expect(find.text('450,000'), findsOneWidget);
      expect(find.text('20,000'), findsOneWidget);

      // Open Income Analytics in Weekly mode: shows 6-week total (557,000) & streams
      await tester.tap(find.text('Income'));
      await tester.pumpAndSettle();
      expect(find.text('LKR 557,000'), findsNWidgets(2));
      expect(find.text('All (2)'), findsOneWidget);
      expect(find.text('Salary'), findsWidgets);
      expect(find.text('Freelance'), findsWidgets);
      expect(find.text('LKR 450,000'), findsOneWidget);
      expect(find.text('LKR 107,000'), findsOneWidget);
    },
  );

  testWidgets('Income, Expense, and Goal screens render clean empty states', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final AnalyticsRepository emptyRepo = AnalyticsRepository(
      dataSource: const _EmptyBackendDataSource(),
    );
    final AnalyticsProvider emptyProvider = AnalyticsProvider(
      repository: emptyRepo,
      initialReferenceUtc: DateTime.utc(2026, 10, 15, 6, 0),
    );
    addTearDown(emptyProvider.dispose);
    await emptyProvider.load();

    await tester.pumpWidget(
      _wrapApp(IncomeAnalyticsScreen(provider: emptyProvider)),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('No income recorded for this period yet.'),
      findsOneWidget,
    );

    await tester.pumpWidget(
      _wrapApp(ExpenseAnalyticsScreen(provider: emptyProvider)),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('No expenses recorded for this period yet.'),
      findsOneWidget,
    );

    await tester.pumpWidget(
      _wrapApp(GoalSavingsAnalyticsScreen(provider: emptyProvider)),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('No goal savings contributions recorded yet.'),
      findsOneWidget,
    );
  });

  testWidgets(
    'loads assets/mock/*.json via rootBundle through default AnalyticsDashboardScreen',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final AnalyticsProvider rootBundleProvider = AnalyticsProvider(
        initialPeriod: PeriodType.month,
        initialReferenceUtc: DateTime.utc(2026, 11, 15, 6, 0),
      );
      addTearDown(rootBundleProvider.dispose);
      await tester.runAsync(() => rootBundleProvider.load());

      await tester.pumpWidget(
        _wrapApp(AnalyticsDashboardScreen(provider: rootBundleProvider)),
      );
      await tester.pumpAndSettle();

      // Default view shows 6-month window totals; selecting Nov shows exact Nov 2026 single-month totals
      // (income 55700000, expenses 27152286, goal_savings 2000000)
      expect(tester.takeException(), isNull);
      await tester.runAsync(
        () => rootBundleProvider.selectPeriodKey('2026-11'),
      );
      await tester.pumpAndSettle();
      expect(find.text('557,000'), findsOneWidget);
      expect(find.text('271,522.86'), findsOneWidget);
      expect(find.text('20,000'), findsOneWidget);
    },
  );
}
