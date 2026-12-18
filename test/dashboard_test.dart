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
import 'package:finance_app/ui/core/formatters/money_formatter.dart';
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

  testWidgets(
    'navigates to Bank & Cash Balances when tapping the manage Account box',
    (WidgetTester tester) async {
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

      await tester.drag(find.byType(ListView), const Offset(-200, 0));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Account'));
      await tester.pumpAndSettle();

      expect(find.text('Bank & Cash Balances'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.chevron_left));
      await tester.pumpAndSettle();

      expect(find.text('Your Dashboard'), findsOneWidget);
    },
  );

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
        amountCents: 125000,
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
          amountCents: 5000,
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
    expect(paypalBefore.balanceCents, 125050);
    expect(paypalBefore.balance, 1250.5);

    // Matching currency: USD transaction into USD PayPal account succeeds.
    await txRepo.addExpense(
      NewExpenseData(
        amountCents: 5050,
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
    expect(txs.single.amountCents, 5050);
    final paypalAfter = (await accountRepo.getAccounts()).firstWhere(
      (acc) => acc.id == 'acc_paypal',
    );
    expect(paypalAfter.balanceCents, 120000);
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
            amountCents: 10000,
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
      expect(dashboard.transactions.first.amountCents, 2550);
      expect(dashboard.transactions.first.amount, 25.5);
    },
  );

  testWidgets(
    'AddExpenseSheet round-trips 25.20 to 2520 minor units and displays LKR 25.20',
    (WidgetTester tester) async {
      final AppDatabase db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      final DriftAccountRepository accountRepo = DriftAccountRepository(
        database: db,
      );
      final DriftCategoryRepository categoryRepo = DriftCategoryRepository(
        database: db,
      );
      final DriftTransactionRepository txRepo = DriftTransactionRepository(
        database: db,
      );

      final AccountsViewModel accounts = AccountsViewModel(
        accountRepository: accountRepo,
      );
      await accounts.loadAccounts();
      final DashboardViewModel dashboard = DashboardViewModel(
        transactionRepository: txRepo,
        categoryRepository: categoryRepo,
        accountRepository: accountRepo,
      );
      await dashboard.loadCategories();
      await dashboard.loadTransactions();
      addTearDown(() {
        dashboard.dispose();
        accounts.dispose();
      });

      await tester.pumpWidget(_app(dashboard, accounts));

      await tester.tap(find.text('Quick Add Transaction'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byType(TextField).first);
      await tester.enterText(find.byType(TextField).first, '25.20');
      await tester.ensureVisible(find.byType(TextField).last);
      await tester.enterText(find.byType(TextField).last, 'Kade Bakery');
      final Finder confirmButton = find.text('Confirm & Add Transaction');
      await tester.ensureVisible(confirmButton);
      await tester.tap(confirmButton);
      await tester.pumpAndSettle();

      final List<TransactionEntry> rawRows = await db
          .select(db.transactionEntries)
          .get();
      expect(rawRows, hasLength(1));
      expect(rawRows.single.amount, 2520);

      await tester.scrollUntilVisible(
        find.text('Kade Bakery'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('-LKR 25.20'), findsOneWidget);
    },
  );

  test('AppDatabase v3 to v4 migration converts REAL amounts to integer minor units', () async {
    final AppDatabase db = AppDatabase(
      NativeDatabase.memory(
        setup: (rawDb) {
          rawDb.execute('''
              CREATE TABLE account_entries (
                id TEXT NOT NULL PRIMARY KEY,
                name TEXT NOT NULL,
                subtitle TEXT,
                color INTEGER NOT NULL,
                balance REAL NOT NULL,
                currency TEXT NOT NULL,
                type TEXT NOT NULL,
                transaction_count INTEGER NOT NULL DEFAULT 0,
                is_primary INTEGER NOT NULL DEFAULT 0,
                created_at INTEGER NOT NULL
              );
            ''');
          rawDb.execute('''
              CREATE TABLE transaction_entries (
                id TEXT NOT NULL PRIMARY KEY,
                merchant TEXT NOT NULL,
                amount REAL NOT NULL,
                currency TEXT NOT NULL,
                category TEXT NOT NULL,
                account_id TEXT NOT NULL REFERENCES account_entries(id) ON DELETE CASCADE,
                type TEXT NOT NULL DEFAULT 'expense',
                created_at INTEGER NOT NULL
              );
            ''');
          rawDb.execute('''
              CREATE TABLE category_entries (
                id TEXT NOT NULL PRIMARY KEY,
                name TEXT NOT NULL,
                subtitle TEXT NOT NULL DEFAULT '',
                icon_name TEXT NOT NULL,
                color_hex TEXT NOT NULL,
                badge_background_hex TEXT,
                icon_color_hex TEXT,
                type TEXT NOT NULL,
                sort_order INTEGER NOT NULL DEFAULT 0
              );
            ''');
          rawDb.execute(
            "INSERT INTO account_entries (id, name, color, balance, currency, type, created_at) "
            "VALUES ('acc_legacy', 'Legacy Bank', 0, 1250.5, 'lkr', 'bank', 1000);",
          );
          rawDb.execute(
            "INSERT INTO transaction_entries (id, merchant, amount, currency, category, account_id, type, created_at) "
            "VALUES ('tx_legacy', 'Legacy Tea', 25.20, 'lkr', 'dining', 'acc_legacy', 'expense', 2000);",
          );
          rawDb.execute('PRAGMA user_version = 3;');
        },
      ),
      false,
    );
    addTearDown(db.close);

    final DriftAccountRepository accountRepo = DriftAccountRepository(
      database: db,
    );
    final DriftTransactionRepository txRepo = DriftTransactionRepository(
      database: db,
    );

    final accounts = await accountRepo.getAccounts();
    expect(accounts, hasLength(1));
    expect(accounts.single.balanceCents, 125050);
    expect(accounts.single.balance, 1250.5);

    final txs = await txRepo.getTransactions();
    expect(txs, hasLength(1));
    expect(txs.single.amountCents, 2520);
    expect(
      MoneyFormatter.formatCentsWithCode(
        txs.single.amountCents,
        txs.single.currency,
      ),
      'LKR 25.20',
    );
  });

  test('DashboardViewModel toggles account selection and combines account + category filters', () async {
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

    final TransactionCategory groceries = dashboard.categories.firstWhere(
      (TransactionCategory c) => c.id == 'groceries',
    );
    final TransactionCategory dining = dashboard.categories.firstWhere(
      (TransactionCategory c) => c.id == 'dining',
    );

    expect(dashboard.selectedAccountId, isNull);
    expect(dashboard.transactions, hasLength(3));

    // Select Commercial Bank -> filters to Keells Super.
    dashboard.selectAccount('acc_commercial');
    expect(dashboard.selectedAccountId, 'acc_commercial');
    expect(dashboard.transactions, hasLength(1));
    expect(dashboard.transactions.single.merchant, 'Keells Super');

    // Combine with Groceries -> still Keells Super.
    dashboard.selectCategory(groceries);
    expect(dashboard.transactions, hasLength(1));
    expect(dashboard.transactions.single.merchant, 'Keells Super');

    // Combine with Dining -> 0 matches for Commercial Bank + Dining.
    dashboard.selectCategory(dining);
    expect(dashboard.transactions, isEmpty);

    // Clear category filter -> back to Commercial Bank's Keells Super.
    dashboard.selectCategory(dining);
    expect(dashboard.transactions, hasLength(1));
    expect(dashboard.transactions.single.merchant, 'Keells Super');

    // Tap Commercial Bank again -> clears account selection, shows all 3.
    dashboard.selectAccount('acc_commercial');
    expect(dashboard.selectedAccountId, isNull);
    expect(dashboard.transactions, hasLength(3));
  });

  testWidgets(
    'selecting an account card filters transactions and pre-selects it in AddExpenseSheet',
    (WidgetTester tester) async {
      final (:DashboardViewModel dashboard, :AccountsViewModel accounts) =
          await _createViewModels();
      addTearDown(() {
        dashboard.dispose();
        accounts.dispose();
      });

      await tester.pumpWidget(_app(dashboard, accounts));

      // Tap Commercial Bank card to filter transactions.
      await tester.tap(find.text('Commercial Bank'));
      await tester.pump();
      expect(dashboard.selectedAccountId, 'acc_commercial');

      await tester.scrollUntilVisible(
        find.text('Keells Super'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Keells Super'), findsOneWidget);
      expect(find.text('Pizza Hut Sri Lanka'), findsNothing);
      expect(find.text('Dialog Axiata'), findsNothing);

      // Scroll back to top and tap PayPal card (USD, 0 transactions).
      await tester.scrollUntilVisible(
        find.text('Commercial Bank'),
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('PayPal'));
      await tester.pump();
      expect(dashboard.selectedAccountId, 'acc_paypal');

      // Opening AddExpenseSheet pre-selects PayPal and its USD currency.
      await tester.tap(find.text('Quick Add Transaction'));
      await tester.pumpAndSettle();

      expect(find.text('USD (\$)'), findsOneWidget);
      expect(find.text('USD '), findsOneWidget);
      expect(find.textContaining('Pay from PayPal'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();

      // Tapping PayPal again clears selection and restores all transactions.
      await tester.tap(find.text('PayPal'));
      await tester.pump();
      expect(dashboard.selectedAccountId, isNull);

      await tester.scrollUntilVisible(
        find.text('Dialog Axiata'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Keells Super'), findsOneWidget);
      expect(find.text('Pizza Hut Sri Lanka'), findsOneWidget);
      expect(find.text('Dialog Axiata'), findsOneWidget);
    },
  );
}
