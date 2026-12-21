import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:finance_app/data/repositories/account_repository.dart';
import 'package:finance_app/data/repositories/pending_sms_repository.dart';
import 'package:finance_app/data/repositories/transaction_repository.dart';
import 'package:finance_app/features/analytics/data/models/account_model.dart';
import 'package:finance_app/features/analytics/data/models/category_model.dart';
import 'package:finance_app/features/analytics/data/models/expense_entry.dart';
import 'package:finance_app/features/analytics/data/models/income_entry.dart';
import 'package:finance_app/features/analytics/data/repositories/analytics_repository.dart';
import 'package:finance_app/features/analytics/data/sources/analytics_data_source_provider.dart';
import 'package:finance_app/features/analytics/ui/views/analytics_dashboard_screen.dart';
import 'package:finance_app/ui/core/theme/app_theme.dart';
import 'package:finance_app/ui/features/accounts/view_models/accounts_view_model.dart';
import 'package:finance_app/ui/features/dashboard/view_models/dashboard_view_model.dart';
import 'package:finance_app/ui/features/dashboard/views/dashboard_view.dart';
import 'package:finance_app/ui/features/profile/view_models/profile_view_model.dart';

import 'analytics_test_fakes.dart';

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
    'renders empty dashboard with zeroed KPIs and no hardcoded dummy data',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      AnalyticsDataSourceProvider.override(const FakeAnalyticsDataSource());
      addTearDown(() {
        AnalyticsDataSourceProvider.reset();
        return tester.binding.setSurfaceSize(null);
      });

      await tester.pumpWidget(
        _wrapApp(
          AnalyticsDashboardScreen(
            repository: AnalyticsRepository(
              dataSource: const FakeAnalyticsDataSource(),
            ),
            clock: fixedAnalyticsClock,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Financial Analytics'), findsOneWidget);
      expect(find.text('Weekly'), findsOneWidget);
      expect(find.text('Monthly'), findsOneWidget);
      expect(find.text('Yearly'), findsOneWidget);
      expect(find.text('Income'), findsOneWidget);
      expect(find.text('Expenses'), findsOneWidget);
      expect(find.text('Goal Savings'), findsOneWidget);
      expect(find.text('0'), findsAtLeastNWidgets(3));
      expect(
        find.text('No income or expense activity in this period yet.'),
        findsOneWidget,
      );
      await tester.scrollUntilVisible(
        find.text('Export Reports'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Expenses prediction'), findsOneWidget);
      expect(find.text('Anomaly Detection'), findsOneWidget);
      expect(find.text('Export Reports'), findsOneWidget);
    },
  );

  testWidgets(
    'renders dynamic KPI totals, uses primary account currency, switches periods, and navigates to breakdown screens',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final FakeAnalyticsDataSource source = FakeAnalyticsDataSource(
        accounts: const <AccountModel>[
          AccountModel(
            id: 'acc-1',
            name: 'Primary USD',
            type: 'bank',
            currencyCode: 'USD',
            isPrimary: true,
          ),
        ],
        categories: const <CategoryModel>[
          CategoryModel(
            id: 'groceries',
            name: 'groceries',
            colorHex: '#95EE22',
          ),
          CategoryModel(
            id: 'goal_savings',
            name: 'goal_savings',
            colorHex: '#32C5FF',
          ),
        ],
        income: <IncomeEntry>[
          IncomeEntry(
            id: 'tx-1',
            accountId: 'acc-1',
            method: 'salary',
            amount: 12000000,
            receivedAt: DateTime.utc(2026, 10, 5, 12),
          ),
        ],
        expenses: <ExpenseEntry>[
          ExpenseEntry(
            id: 'tx-2',
            accountId: 'acc-1',
            categoryId: 'groceries',
            merchant: 'Groceries',
            amount: 4500000,
            spentAt: DateTime.utc(2026, 10, 8, 12),
          ),
          ExpenseEntry(
            id: 'gc-1',
            accountId: 'acc-1',
            categoryId: 'goal_savings',
            merchant: 'Emergency Fund',
            amount: 1500000,
            spentAt: DateTime.utc(2026, 10, 9, 12),
          ),
        ],
      );

      await tester.pumpWidget(
        _wrapApp(
          AnalyticsDashboardScreen(
            repository: AnalyticsRepository(dataSource: source),
            clock: fixedAnalyticsClock,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('USD'), findsAtLeastNWidgets(1));
      expect(find.text('120,000'), findsAtLeastNWidgets(1));
      expect(find.text('45,000'), findsOneWidget);
      expect(find.text('15,000'), findsOneWidget);
      expect(find.text('Income vs Expenses (May – Oct)'), findsOneWidget);

      await tester.tap(find.text('Yearly'));
      await tester.pumpAndSettle();
      expect(find.text('Income vs Expenses (2021 – 2026)'), findsOneWidget);

      await tester.tap(find.text('Income'));
      await tester.pumpAndSettle();
      expect(find.text('Income Analytics'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.chevron_left));
      await tester.pumpAndSettle();
      expect(find.text('Financial Analytics'), findsOneWidget);

      await tester.tap(find.text('Expenses'));
      await tester.pumpAndSettle();
      expect(find.text('Expense Analytics'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.chevron_left));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Goal Savings'));
      await tester.pumpAndSettle();
      expect(find.text('Goal Savings Analytics'), findsOneWidget);
    },
  );

  testWidgets(
    'navigates to Analytics from Dashboard, Budget, and Profile bottom nav bar',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      AnalyticsDataSourceProvider.override(const FakeAnalyticsDataSource());
      addTearDown(() {
        AnalyticsDataSourceProvider.reset();
        return tester.binding.setSurfaceSize(null);
      });

      final InMemoryAccountRepository accountRepo = InMemoryAccountRepository();
      final InMemoryPendingSmsRepository pendingSmsRepo =
          InMemoryPendingSmsRepository();
      final InMemoryTransactionRepository txRepo =
          InMemoryTransactionRepository(
            accountRepository: accountRepo,
            pendingSmsRepository: pendingSmsRepo,
          );
      final AccountsViewModel accounts = AccountsViewModel(
        accountRepository: accountRepo,
      );
      await accounts.loadAccounts();
      final DashboardViewModel dashboard = DashboardViewModel(
        transactionRepository: txRepo,
      );
      await dashboard.loadTransactions();
      final ProfileViewModel profile = ProfileViewModel();
      addTearDown(() {
        accounts.dispose();
        dashboard.dispose();
        profile.dispose();
      });

      await tester.pumpWidget(
        _wrapApp(
          DashboardView(
            dashboardViewModel: dashboard,
            accountsViewModel: accounts,
            profileViewModel: profile,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Overview -> Analytics
      await tester.tap(find.text('Analytics'));
      await tester.pumpAndSettle();
      expect(find.text('Financial Analytics'), findsOneWidget);

      // Analytics -> Budget (AccountsView) -> Analytics
      await tester.tap(find.text('Budget'));
      await tester.pumpAndSettle();
      expect(find.text('Balances'), findsOneWidget);

      await tester.tap(find.text('Analytics'));
      await tester.pumpAndSettle();
      expect(find.text('Financial Analytics'), findsOneWidget);

      // Analytics -> Profile -> Analytics -> Overview
      await tester.tap(find.text('Profile'));
      await tester.pumpAndSettle();
      expect(find.text('Profile'), findsNWidgets(2));

      await tester.tap(find.text('Analytics'));
      await tester.pumpAndSettle();
      expect(find.text('Financial Analytics'), findsOneWidget);

      await tester.tap(find.text('Overview'));
      await tester.pumpAndSettle();
      expect(find.text('Your Dashboard'), findsOneWidget);
    },
  );
}
