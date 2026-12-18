import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:finance_app/data/database/app_database.dart';
import 'package:finance_app/data/repositories/account_repository.dart';
import 'package:finance_app/data/repositories/category_repository.dart';
import 'package:finance_app/data/repositories/transaction_repository.dart';
import 'package:finance_app/domain/models/currency.dart';
import 'package:finance_app/domain/models/dashboard_transaction.dart';
import 'package:finance_app/domain/models/expense_input.dart';
import 'package:finance_app/ui/core/theme/app_theme.dart';
import 'package:finance_app/ui/features/accounts/view_models/accounts_view_model.dart';
import 'package:finance_app/ui/features/dashboard/view_models/dashboard_view_model.dart';
import 'package:finance_app/ui/features/dashboard/views/dashboard_view.dart';
import 'package:finance_app/ui/features/dashboard/views/widgets/budget_hero_card.dart';

Future<({DashboardViewModel dashboard, AccountsViewModel accounts})>
_createViewModels() async {
  final InMemoryAccountRepository accountRepo = InMemoryAccountRepository();
  final AccountsViewModel accounts = AccountsViewModel(
    accountRepository: accountRepo,
  );
  await accounts.loadAccounts();
  final DashboardViewModel dashboard = DashboardViewModel(
    transactionRepository: InMemoryTransactionRepository(
      accountRepository: accountRepo,
    ),
    categoryRepository: InMemoryCategoryRepository(),
    accountRepository: accountRepo,
  );
  await dashboard.loadCategories();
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

  test('DashboardViewModel filters strictly by selected category', () async {
    final DashboardViewModel dashboard = DashboardViewModel(
      transactionRepository: InMemoryTransactionRepository(),
      categoryRepository: InMemoryCategoryRepository(),
    );
    addTearDown(dashboard.dispose);
    await dashboard.loadCategories();
    await dashboard.loadTransactions();

    final TransactionCategory dining = dashboard.categories.firstWhere(
      (TransactionCategory c) => c.id == 'dining',
    );
    final TransactionCategory freelance = dashboard.categories.firstWhere(
      (TransactionCategory c) => c.id == 'freelance',
    );

    expect(dashboard.isFilteringByCategory, isFalse);
    expect(dashboard.transactions, hasLength(3));

    dashboard.selectCategory(dining);
    expect(dashboard.isFilteringByCategory, isTrue);
    expect(dashboard.selectedCategory, dining);
    expect(dashboard.transactions, hasLength(1));
    expect(dashboard.transactions.single.merchant, 'Pizza Hut Sri Lanka');

    dashboard.selectCategory(freelance);
    expect(dashboard.isFilteringByCategory, isTrue);
    expect(dashboard.selectedCategory, freelance);
    expect(dashboard.transactions, isEmpty);

    dashboard.selectCategory(freelance);
    expect(dashboard.isFilteringByCategory, isFalse);
    expect(dashboard.transactions, hasLength(3));
  });

  testWidgets(
    'filters recent transactions by selected category and shows empty state',
    (WidgetTester tester) async {
      final (:DashboardViewModel dashboard, :AccountsViewModel accounts) =
          await _createViewModels();
      addTearDown(() {
        dashboard.dispose();
        accounts.dispose();
      });

      final TransactionCategory dining = dashboard.categories.firstWhere(
        (TransactionCategory c) => c.id == 'dining',
      );
      final TransactionCategory freelance = dashboard.categories.firstWhere(
        (TransactionCategory c) => c.id == 'freelance',
      );

      await tester.pumpWidget(_app(dashboard, accounts));

      await tester.scrollUntilVisible(
        find.text('Dialog Axiata'),
        200,
        scrollable: find.byType(Scrollable).first,
      );

      final Finder chipStrip = find.byType(SingleChildScrollView);
      final Finder diningChip = find.descendant(
        of: chipStrip,
        matching: find.byIcon(dining.icon),
      );

      await tester.tap(diningChip);
      await tester.pump();

      expect(find.text('Dining'), findsOneWidget);
      expect(find.text('Pizza Hut Sri Lanka'), findsOneWidget);
      expect(find.text('Keells Super'), findsNothing);
      expect(find.text('Dialog Axiata'), findsNothing);

      final Finder freelanceChip = find.descendant(
        of: chipStrip,
        matching: find.byIcon(freelance.icon),
      );
      await tester.ensureVisible(freelanceChip);
      await tester.tap(freelanceChip);
      await tester.pump();

      expect(find.text('Freelance'), findsOneWidget);
      expect(find.text('No transactions in this category yet'), findsOneWidget);
      expect(find.text('Keells Super'), findsNothing);
      expect(find.text('Pizza Hut Sri Lanka'), findsNothing);
      expect(find.text('Dialog Axiata'), findsNothing);

      await tester.tap(find.text('Freelance'));
      await tester.pump();

      expect(find.text('No transactions in this category yet'), findsNothing);
      expect(find.text('Keells Super'), findsOneWidget);
      expect(find.text('Pizza Hut Sri Lanka'), findsOneWidget);
      expect(find.text('Dialog Axiata'), findsOneWidget);
    },
  );

  test('DriftCategoryRepository seeds default categories excluding transfers and resolves transactions', () async {
    final AppDatabase db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    final DriftCategoryRepository categoryRepo = DriftCategoryRepository(
      database: db,
    );
    final DriftTransactionRepository txRepo = DriftTransactionRepository(
      database: db,
    );

    final List<TransactionCategory> categories = await categoryRepo
        .getCategories();
    expect(categories, hasLength(11));
    expect(
      categories.any((TransactionCategory c) => c.id == 'transfers'),
      isFalse,
    );

    final TransactionCategory groceries = categories.firstWhere(
      (TransactionCategory c) => c.id == 'groceries',
    );
    await txRepo.addExpense(
      NewExpenseData(
        amount: 1250,
        merchant: 'Cargills Food City',
        category: groceries,
        accountId: 'acc_commercial',
        currency: Currency.lkr,
        createdAt: DateTime.now(),
      ),
    );

    final List<DashboardTransaction> txs = await txRepo.getTransactions();
    expect(txs, hasLength(1));
    expect(txs.single.category, groceries);
    expect(txs.single.merchant, 'Cargills Food City');
  });

  testWidgets(
    'add transaction sheet displays DB-backed expense and income categories without Transfers',
    (WidgetTester tester) async {
      final (:DashboardViewModel dashboard, :AccountsViewModel accounts) =
          await _createViewModels();
      addTearDown(() {
        dashboard.dispose();
        accounts.dispose();
      });

      await tester.pumpWidget(_app(dashboard, accounts));

      await tester.tap(find.text('Quick Add Transaction'));
      await tester.pumpAndSettle();

      expect(find.text('Dining'), findsOneWidget);
      expect(find.text('Groceries'), findsOneWidget);

      await tester.tap(find.text('Income'));
      await tester.pumpAndSettle();

      expect(find.text('Salary'), findsOneWidget);
      expect(find.text('Freelance'), findsOneWidget);
      expect(find.text('Transfers'), findsNothing);
    },
  );

  test('DriftTransactionRepository enforces matching account currency and rejects mismatches', () async {
    final AppDatabase db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    final DriftCategoryRepository categoryRepo = DriftCategoryRepository(
      database: db,
    );
    final DriftAccountRepository accountRepo = DriftAccountRepository(
      database: db,
    );
    final DriftTransactionRepository txRepo = DriftTransactionRepository(
      database: db,
    );

    final List<TransactionCategory> categories = await categoryRepo
        .getCategories();
    final TransactionCategory dining = categories.firstWhere(
      (TransactionCategory c) => c.id == 'dining',
    );

    // Mismatched currency: LKR transaction into USD PayPal account must fail.
    await expectLater(
      txRepo.addExpense(
        NewExpenseData(
          amount: 50,
          merchant: 'Mismatched Cafe',
          category: dining,
          accountId: 'acc_paypal',
          currency: Currency.lkr,
          createdAt: DateTime.now(),
        ),
      ),
      throwsA(isA<CurrencyMismatchException>()),
    );

    expect(await txRepo.getTransactions(), isEmpty);
    final paypalBefore = (await accountRepo.getAccounts()).firstWhere(
      (acc) => acc.id == 'acc_paypal',
    );
    expect(paypalBefore.balance, 1250.5);

    // Matching currency: USD transaction into USD PayPal account succeeds.
    await txRepo.addExpense(
      NewExpenseData(
        amount: 50.5,
        merchant: 'Figma Pro',
        category: dining,
        accountId: 'acc_paypal',
        currency: Currency.usd,
        createdAt: DateTime.now(),
      ),
    );

    final List<DashboardTransaction> txs = await txRepo.getTransactions();
    expect(txs, hasLength(1));
    expect(txs.single.currency, Currency.usd);
    final paypalAfter = (await accountRepo.getAccounts()).firstWhere(
      (acc) => acc.id == 'acc_paypal',
    );
    expect(paypalAfter.balance, 1200.0);
  });

  test(
    'DashboardViewModel rejects transactions with mismatched account currency',
    () async {
      final InMemoryAccountRepository accountRepo = InMemoryAccountRepository();
      final DashboardViewModel dashboard = DashboardViewModel(
        transactionRepository: InMemoryTransactionRepository(
          accountRepository: accountRepo,
        ),
        categoryRepository: InMemoryCategoryRepository(),
        accountRepository: accountRepo,
      );
      addTearDown(dashboard.dispose);
      await dashboard.loadCategories();
      await dashboard.loadTransactions();

      final TransactionCategory dining = dashboard.categories.firstWhere(
        (TransactionCategory c) => c.id == 'dining',
      );

      await expectLater(
        dashboard.addExpense(
          NewExpenseData(
            amount: 100,
            merchant: 'Invalid Currency Merchant',
            category: dining,
            accountId: 'acc_paypal',
            currency: Currency.lkr,
            createdAt: DateTime.now(),
          ),
        ),
        throwsA(isA<CurrencyMismatchException>()),
      );

      expect(dashboard.transactions, hasLength(3));
    },
  );

  testWidgets(
    'add transaction sheet syncs currency badge and saved transaction to selected account',
    (WidgetTester tester) async {
      final (:DashboardViewModel dashboard, :AccountsViewModel accounts) =
          await _createViewModels();
      addTearDown(() {
        dashboard.dispose();
        accounts.dispose();
      });

      await tester.pumpWidget(_app(dashboard, accounts));

      await tester.tap(find.text('Quick Add Transaction'));
      await tester.pumpAndSettle();

      // Primary account is Sampath Bank (LKR).
      expect(find.text('LKR (Rs)'), findsOneWidget);
      expect(find.text('LKR '), findsOneWidget);
      expect(find.text('USD (\$)'), findsNothing);

      // Switch account to PayPal (USD).
      final Finder accountDropdown = find.byType(DropdownButton<String>);
      await tester.ensureVisible(accountDropdown);
      await tester.pumpAndSettle();
      await tester.tap(accountDropdown);
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Pay from PayPal').last);
      await tester.pumpAndSettle();

      expect(find.text('USD (\$)'), findsOneWidget);
      expect(find.text('USD '), findsOneWidget);
      expect(find.text('LKR (Rs)'), findsNothing);

      // Enter amount and merchant, then confirm.
      await tester.ensureVisible(find.byType(TextField).first);
      await tester.enterText(find.byType(TextField).first, '25.50');
      await tester.ensureVisible(find.byType(TextField).last);
      await tester.enterText(find.byType(TextField).last, 'Figma Pro');
      final Finder confirmButton = find.text('Confirm & Add Transaction');
      await tester.ensureVisible(confirmButton);
      await tester.tap(confirmButton);
      await tester.pumpAndSettle();

      expect(find.text('Add Transaction'), findsNothing);
      expect(dashboard.transactions.first.merchant, 'Figma Pro');
      expect(dashboard.transactions.first.currency, Currency.usd);
      expect(dashboard.transactions.first.amount, 25.5);
    },
  );
}
