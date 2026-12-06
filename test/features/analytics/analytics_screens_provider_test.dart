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
import 'package:finance_app/features/analytics/ui/providers/analytics_reference_date_provider.dart';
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
    'Dashboard auto-resolves dataset reference date and matches answer key across Monthly, Income, Expense, and Goal screens',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final Map<String, Object?> expected = await loadExpectedResults();
      final Map<String, Object?> expectedMonthly =
          expected['monthly']! as Map<String, Object?>;
      final Map<String, Object?> novExpected =
          expectedMonthly['2025-11']! as Map<String, Object?>;
      final Map<String, Object?> yearlyExpected =
          (expected['yearly']! as Map<String, Object?>)['2025']!
              as Map<String, Object?>;

      final AnalyticsRepository repository = AnalyticsRepository(
        dataSource: createDiskMockDataSource(),
      );
      final AnalyticsReferenceDateProvider refProvider =
          AnalyticsReferenceDateProvider();
      addTearDown(refProvider.dispose);

      // No hardcoded initialReferenceUtc: automatically resolves from dataset (2025-12-28).
      final AnalyticsProvider provider = AnalyticsProvider(
        repository: repository,
        referenceDateProvider: refProvider,
        initialPeriod: PeriodType.month,
      );
      addTearDown(provider.dispose);
      await provider.load();

      expect(provider.referenceDateUtc, DateTime.utc(2025, 12, 28, 6, 30));
      expect(provider.selectedPeriodKey, '2025-12');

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

      // Tap Nov bar -> switches Dashboard KPIs to exact Nov 2025 answer-key values.
      await tester.tap(find.text('Nov'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          AnalyticsMoneyFormatter.formatAmount(novExpected['income']! as int),
        ),
        findsOneWidget,
      );
      expect(
        find.text(
          AnalyticsMoneyFormatter.formatAmount(novExpected['expenses']! as int),
        ),
        findsOneWidget,
      );
      expect(
        find.text(
          AnalyticsMoneyFormatter.formatAmount(
            novExpected['goal_savings']! as int,
          ),
        ),
        findsOneWidget,
      );

      // 2. Navigate to Income Analytics (6-month Jul–Dec 2025 total + streams)
      final String expectedIncome6Mo = AnalyticsMoneyFormatter.formatWithCode(
        provider.incomeWindowTotal,
        'LKR',
      );
      await tester.tap(find.text('Income'));
      await tester.pumpAndSettle();

      expect(find.text('Income Analytics'), findsOneWidget);
      expect(find.text('Monthly : Nov 2025'), findsOneWidget);
      // Appears 3 times: hero card, middle card, and the sole 'Salary' stream row.
      expect(find.text(expectedIncome6Mo), findsNWidgets(3));
      expect(find.text('Salary'), findsWidgets);

      await tester.tap(find.byIcon(Icons.chevron_left));
      await tester.pumpAndSettle();

      // 3. Navigate to Expense Analytics (6-month total, excludes goal_savings)
      final String expectedExpense6Mo = AnalyticsMoneyFormatter.formatWithCode(
        provider.expenseWindowTotal,
        'LKR',
      );
      await tester.tap(find.text('Expenses'));
      await tester.pumpAndSettle();

      expect(find.text('Expense Analytics'), findsOneWidget);
      expect(find.text(expectedExpense6Mo), findsOneWidget);
      expect(find.text('All Expenses Streams'), findsOneWidget);
      expect(find.text('Custom'), findsNothing);
      expect(find.text('Shopping'), findsWidgets);
      expect(find.text('Grocery'), findsWidgets);
      expect(find.text('Transportation'), findsWidgets);
      expect(find.text('Food'), findsWidgets);
      expect(find.text('Utilities'), findsWidgets);
      expect(find.text('Goal Savings'), findsNothing);

      // Tapping 'All (5)' does nothing (non-clickable indicator pill).
      final String? activeCategoryBefore = provider.selectedExpenseCategory;
      expect(activeCategoryBefore, isNotNull);
      await tester.tap(find.text('All (5)'));
      await tester.pumpAndSettle();
      expect(provider.selectedExpenseCategory, activeCategoryBefore);

      await tester.tap(find.byIcon(Icons.chevron_left));
      await tester.pumpAndSettle();

      // 4. Navigate to Goal Savings Analytics (single 'Savings Goal' from CSV,
      //    zero synthetic contribution transactions)
      final String expectedGoalTotal = AnalyticsMoneyFormatter.formatWithCode(
        yearlyExpected['goal_savings']! as int,
        'LKR',
      );
      await tester.tap(find.text('Goal Savings'));
      await tester.pumpAndSettle();

      expect(find.text('Goal Savings Analytics'), findsOneWidget);
      // Appears twice: hero card total and the sole 'Savings Goal' card.
      expect(find.text(expectedGoalTotal), findsNWidgets(2));
      expect(find.text('All (1)'), findsOneWidget);
      expect(find.text('Savings Goal'), findsWidgets);
      expect(provider.selectedGoalId, isNotNull);
    },
  );

  testWidgets(
    'Weekly mode uses dataset reference date, labels Week 1..Week 6 with month, and shows non-zero Income Analytics',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final AnalyticsRepository repository = AnalyticsRepository(
        dataSource: createDiskMockDataSource(),
      );
      final AnalyticsReferenceDateProvider refProvider =
          AnalyticsReferenceDateProvider();
      addTearDown(refProvider.dispose);

      final AnalyticsProvider provider = AnalyticsProvider(
        repository: repository,
        referenceDateProvider: refProvider,
        initialPeriod: PeriodType.week,
      );
      addTearDown(provider.dispose);
      await provider.load();

      await tester.pumpWidget(
        _wrapApp(AnalyticsDashboardScreen(provider: provider)),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(provider.incomeWindowTotal, greaterThan(0));
      expect(provider.goalSavingsWindowTotal, 0);
      expect(
        find.text(
          AnalyticsMoneyFormatter.formatAmount(provider.incomeWindowTotal),
        ),
        findsOneWidget,
      );
      expect(find.text('Week 1\n(Nov)'), findsOneWidget);
      expect(find.text('Week 6\n(Dec)'), findsOneWidget);

      // Open Income Analytics in Weekly mode: shows 6-week total & Salary stream
      final String expectedWeeklyIncome =
          AnalyticsMoneyFormatter.formatWithCode(
            provider.incomeWindowTotal,
            'LKR',
          );
      await tester.tap(find.text('Income'));
      await tester.pumpAndSettle();
      // Appears 3 times: hero card, middle card, and the sole 'Salary' stream row.
      expect(find.text(expectedWeeklyIncome), findsNWidgets(3));
      expect(find.text('Salary'), findsWidgets);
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
      initialReferenceUtc: DateTime.utc(2025, 10, 15, 6, 30),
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

      final Map<String, Object?> expected = await loadExpectedResults();
      final Map<String, Object?> decExpected =
          (expected['monthly']! as Map<String, Object?>)['2025-12']!
              as Map<String, Object?>;

      final AnalyticsReferenceDateProvider refProvider =
          AnalyticsReferenceDateProvider();
      addTearDown(refProvider.dispose);

      final AnalyticsProvider rootBundleProvider = AnalyticsProvider(
        referenceDateProvider: refProvider,
        initialPeriod: PeriodType.month,
      );
      addTearDown(rootBundleProvider.dispose);
      await tester.runAsync(() => rootBundleProvider.load());

      await tester.pumpWidget(
        _wrapApp(AnalyticsDashboardScreen(provider: rootBundleProvider)),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      await tester.runAsync(
        () => rootBundleProvider.selectPeriodKey('2025-12'),
      );
      await tester.pumpAndSettle();
      expect(
        find.text(
          AnalyticsMoneyFormatter.formatAmount(decExpected['income']! as int),
        ),
        findsOneWidget,
      );
      expect(
        find.text(
          AnalyticsMoneyFormatter.formatAmount(decExpected['expenses']! as int),
        ),
        findsOneWidget,
      );
      expect(
        find.text(
          AnalyticsMoneyFormatter.formatAmount(
            decExpected['goal_savings']! as int,
          ),
        ),
        findsOneWidget,
      );
    },
  );
}
