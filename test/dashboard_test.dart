import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:finance_app/data/repositories/account_repository.dart';
import 'package:finance_app/data/repositories/transaction_repository.dart';
import 'package:finance_app/ui/core/theme/app_theme.dart';
import 'package:finance_app/ui/features/accounts/view_models/accounts_view_model.dart';
import 'package:finance_app/ui/features/dashboard/view_models/dashboard_view_model.dart';
import 'package:finance_app/ui/features/dashboard/views/dashboard_view.dart';
import 'package:finance_app/ui/features/dashboard/views/widgets/budget_hero_card.dart';

Future<({DashboardViewModel dashboard, AccountsViewModel accounts})>
_createViewModels() async {
  final AccountsViewModel accounts = AccountsViewModel(
    accountRepository: InMemoryAccountRepository(),
  );
  await accounts.loadAccounts();
  final DashboardViewModel dashboard = DashboardViewModel(
    transactionRepository: InMemoryTransactionRepository(),
  );
  await dashboard.loadTransactions();
  return (dashboard: dashboard, accounts: accounts);
}

Widget _app(DashboardViewModel dashboard, AccountsViewModel accounts) {
  return MaterialApp(
    theme: buildAppTheme(
      colorScheme: fallbackColorScheme(brightness: Brightness.dark),
    ),
    home: DashboardView(
      dashboardViewModel: dashboard,
      accountsViewModel: accounts,
    ),
  );
}

void main() {
  testWidgets('renders dashboard hero, quick cards, and recent transactions', (
      WidgetTester tester,
      ) async {
    final (:DashboardViewModel dashboard, :AccountsViewModel accounts) =
    await _createViewModels();
    addTearDown(() {
      dashboard.dispose();
      accounts.dispose();
    });

    await tester.pumpWidget(_app(dashboard, accounts));

    expect(find.text('Your Dashboard'), findsOneWidget);
    expect(find.byType(BudgetHeroCard), findsOneWidget);
    expect(find.text('Active Budget Plan'), findsOneWidget);
    expect(find.text('Total Available Budget:'), findsOneWidget);
    expect(find.text('LKR 13,210'), findsOneWidget);
    expect(find.text('Quick Add Transaction'), findsOneWidget);
    expect(find.text('Top Budget Goal'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Dialog Axiata'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Recent Categorized Transactions'), findsOneWidget);
    expect(find.text('Groceries'), findsOneWidget);
    expect(find.text('Keells Super'), findsOneWidget);
    expect(find.text('Pizza Hut Sri Lanka'), findsOneWidget);
    expect(find.text('Dialog Axiata'), findsOneWidget);
  });

  testWidgets('toggles balance visibility from the hero card eye button', (
      WidgetTester tester,
      ) async {
    final (:DashboardViewModel dashboard, :AccountsViewModel accounts) =
    await _createViewModels();
    addTearDown(() {
      dashboard.dispose();
      accounts.dispose();
    });

    await tester.pumpWidget(_app(dashboard, accounts));

    expect(find.text('LKR 13,210'), findsOneWidget);

    await tester.tap(find.byTooltip('Hide balance'));
    await tester.pump();

    expect(find.text('LKR ••••••'), findsOneWidget);

    await tester.tap(find.byTooltip('Show balance'));
    await tester.pump();

    expect(find.text('LKR 13,210'), findsOneWidget);
  });

  testWidgets('navigates to Bank & Cash Balances when tapping an account box', (
      WidgetTester tester,
      ) async {
    final (:DashboardViewModel dashboard, :AccountsViewModel accounts) =
    await _createViewModels();
    addTearDown(() {
      dashboard.dispose();
      accounts.dispose();
    });

    await tester.pumpWidget(_app(dashboard, accounts));

    expect(find.text('Commercial Bank'), findsOneWidget);
    expect(find.text('Sampath Bank'), findsOneWidget);

    await tester.tap(find.text('Quick Add Transaction'));
    await tester.pumpAndSettle();
    expect(find.text('Add Transaction'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Your Dashboard'), findsOneWidget);

    await tester.tap(find.text('Commercial Bank'));
    await tester.pumpAndSettle();

    expect(find.text('Bank & Cash Balances'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.chevron_left));
    await tester.pumpAndSettle();

    expect(find.text('Your Dashboard'), findsOneWidget);
  });

  testWidgets('fits a phone-sized viewport without overflow', (
      WidgetTester tester,
      ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final (:DashboardViewModel dashboard, :AccountsViewModel accounts) =
    await _createViewModels();
    addTearDown(() {
      dashboard.dispose();
      accounts.dispose();
    });

    await tester.pumpWidget(_app(dashboard, accounts));

    expect(tester.takeException(), isNull);
    expect(find.text('Your Dashboard'), findsOneWidget);
  });
}