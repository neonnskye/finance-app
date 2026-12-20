import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'package:finance_app/data/repositories/account_repository.dart';
import 'package:finance_app/data/repositories/pending_sms_repository.dart';
import 'package:finance_app/data/repositories/transaction_repository.dart';
import 'package:finance_app/domain/models/currency.dart';
import 'package:finance_app/domain/models/dashboard_transaction.dart';
import 'package:finance_app/domain/models/pending_sms_transaction.dart';
import 'package:finance_app/domain/models/transaction_record.dart';
import 'package:finance_app/ui/core/theme/app_theme.dart';
import 'package:finance_app/ui/features/accounts/view_models/accounts_view_model.dart';
import 'package:finance_app/ui/features/dashboard/view_models/dashboard_view_model.dart';
import 'package:finance_app/ui/features/dashboard/views/dashboard_view.dart';
import 'package:finance_app/ui/features/dashboard/views/widgets/budget_hero_card.dart';

final DateFormat _expectedDateFormatter = DateFormat('dd MMM yyyy, hh:mm a');

List<TransactionRecord> _sampleRecords() {
  final DateTime firstDate = DateTime(2026, 12, 5, 9, 10);
  final DateTime secondDate = DateTime(2026, 12, 4, 20, 20);
  final DateTime thirdDate = DateTime(2026, 12, 3, 18, 45);
  return [
    TransactionRecord(
      id: 'tx_keells',
      accountId: 'acc_sampath',
      transactionType: TransactionDirection.debit,
      amountMinor: 690050,
      currency: Currency.lkr.code,
      bankName: 'Sampath Bank',
      description: 'Keells Super',
      category: TransactionCategory.groceries,
      occurredAt: firstDate,
      source: TransactionSource.smsReview,
      createdAt: firstDate,
      updatedAt: firstDate,
    ),
    TransactionRecord(
      id: 'tx_salary_refund',
      accountId: 'acc_commercial',
      transactionType: TransactionDirection.credit,
      amountMinor: 315000,
      currency: Currency.lkr.code,
      bankName: 'Commercial Bank',
      description: 'Cashback & Merchant Refund',
      category: TransactionCategory.shopping,
      occurredAt: secondDate,
      source: TransactionSource.manual,
      createdAt: secondDate,
      updatedAt: secondDate,
    ),
    TransactionRecord(
      id: 'tx_dialog',
      accountId: 'acc_sampath',
      transactionType: TransactionDirection.debit,
      amountMinor: 345000,
      currency: Currency.lkr.code,
      bankName: 'Sampath Bank',
      description: 'Dialog Axiata',
      category: TransactionCategory.bills,
      occurredAt: thirdDate,
      source: TransactionSource.smsAuto,
      createdAt: thirdDate,
      updatedAt: thirdDate,
    ),
  ];
}

class _ControllableTransactionRepository implements TransactionRepository {
  _ControllableTransactionRepository({required this._onFetch});

  Future<List<TransactionRecord>> Function(int? limit) _onFetch;
  int fetchCount = 0;
  int? lastRequestedLimit;

  set onFetch(Future<List<TransactionRecord>> Function(int? limit) handler) {
    _onFetch = handler;
  }

  @override
  Future<List<TransactionRecord>> getTransactions({
    String? accountId,
    int? limit,
  }) {
    fetchCount++;
    lastRequestedLimit = limit;
    return _onFetch(limit);
  }

  @override
  Future<TransactionRecord?> getById(String id) async => null;

  @override
  Future<void> recordTransaction(TransactionRecord record) async {}

  @override
  Future<bool> commitPendingSmsTransaction({
    required String pendingSmsId,
    required PendingSmsStatus targetStatus,
    required TransactionRecord record,
  }) async => false;

  @override
  Future<void> updateTransaction(TransactionRecord updated) async {}

  @override
  Future<void> deleteTransaction(String id) async {}

  @override
  Future<TransactionRecord?> recordBalanceReconciliation({
    required String accountId,
    required int targetBalanceMinor,
    required String description,
    required DateTime occurredAt,
    required String transactionId,
  }) async => null;
}

Future<({DashboardViewModel dashboard, AccountsViewModel accounts})>
_createViewModels({List<TransactionRecord>? initialTransactions}) async {
  final InMemoryAccountRepository accountRepository =
      InMemoryAccountRepository();
  final InMemoryTransactionRepository transactionRepository =
      InMemoryTransactionRepository(
        accountRepository: accountRepository,
        pendingSmsRepository: InMemoryPendingSmsRepository(),
        initialTransactions: initialTransactions ?? _sampleRecords(),
      );
  final AccountsViewModel accounts = AccountsViewModel(
    accountRepository: accountRepository,
  );
  await accounts.loadAccounts();
  final DashboardViewModel dashboard = DashboardViewModel(
    transactionRepository: transactionRepository,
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
  test('DashboardViewModel injects repository, filters by category, and handles disposal', () async {
    final Completer<List<TransactionRecord>> completer =
        Completer<List<TransactionRecord>>();
    final _ControllableTransactionRepository repository =
        _ControllableTransactionRepository(onFetch: (_) => completer.future);
    final DashboardViewModel viewModel = DashboardViewModel(
      transactionRepository: repository,
      recentLimit: 15,
    );

    expect(viewModel.isLoading, isTrue);
    final Future<void> pendingLoad = viewModel.loadTransactions();
    expect(repository.fetchCount, 1);
    expect(repository.lastRequestedLimit, 15);

    final List<TransactionRecord> records = _sampleRecords();
    completer.complete(records);
    await pendingLoad;

    expect(viewModel.isLoading, isFalse);
    expect(viewModel.hasError, isFalse);
    expect(viewModel.transactions, hasLength(3));

    viewModel.selectCategory(TransactionCategory.shopping);
    expect(viewModel.isFilteringByCategory, isTrue);
    expect(viewModel.transactions.single.id, 'tx_salary_refund');

    viewModel.selectCategory(TransactionCategory.shopping);
    expect(viewModel.isFilteringByCategory, isFalse);
    expect(viewModel.transactions, hasLength(3));

    viewModel.dispose();
  });

  testWidgets('renders dashboard hero, quick cards, and persisted transactions', (
    WidgetTester tester,
  ) async {
    final List<TransactionRecord> records = _sampleRecords();
    final (:DashboardViewModel dashboard, :AccountsViewModel accounts) =
        await _createViewModels(initialTransactions: records);
    addTearDown(() {
      dashboard.dispose();
      accounts.dispose();
    });

    await tester.pumpWidget(_app(dashboard, accounts));

    expect(find.text('Your Dashboard'), findsOneWidget);
    expect(find.byType(BudgetHeroCard), findsOneWidget);
    expect(find.text('TOTAL AVAILABLE BUDGET'), findsOneWidget);
    expect(find.text('13,210'), findsOneWidget);
    expect(find.text('Quick Add Transaction'), findsOneWidget);
    expect(find.text('Top Budget Goal'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Dialog Axiata'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('RECENT TRANSACTIONS'), findsOneWidget);
    expect(find.text('Groceries'), findsWidgets);
    expect(find.text('Keells Super'), findsOneWidget);
    expect(find.text('-LKR 6,900.5'), findsOneWidget);
    expect(
      find.text(
        '${_expectedDateFormatter.format(records[0].occurredAt)} · Sampath Bank',
      ),
      findsOneWidget,
    );
    expect(find.text('Cashback & Merchant Refund'), findsOneWidget);
    expect(find.text('+LKR 3,150'), findsOneWidget);
    expect(find.text('Dialog Axiata'), findsOneWidget);
    expect(find.text('-LKR 3,450'), findsOneWidget);
  });

  testWidgets('renders loading state while transactions are retrieved', (
    WidgetTester tester,
  ) async {
    final Completer<List<TransactionRecord>> completer =
        Completer<List<TransactionRecord>>();
    final _ControllableTransactionRepository repository =
        _ControllableTransactionRepository(onFetch: (_) => completer.future);
    final AccountsViewModel accounts = AccountsViewModel(
      accountRepository: InMemoryAccountRepository(),
    );
    await accounts.loadAccounts();
    final DashboardViewModel dashboard = DashboardViewModel(
      transactionRepository: repository,
    );
    addTearDown(() {
      dashboard.dispose();
      accounts.dispose();
    });

    unawaited(dashboard.loadTransactions());
    await tester.pumpWidget(_app(dashboard, accounts));

    await tester.scrollUntilVisible(
      find.text('Loading recent transactions...'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Loading recent transactions...'), findsOneWidget);

    completer.complete(_sampleRecords());
    await tester.pumpAndSettle();

    expect(find.text('Loading recent transactions...'), findsNothing);
    expect(find.text('Keells Super'), findsOneWidget);
  });

  testWidgets(
    'renders empty state when no transactions exist and when category filter has no matches',
    (WidgetTester tester) async {
      final (:DashboardViewModel dashboard, :AccountsViewModel accounts) =
          await _createViewModels(initialTransactions: const []);
      addTearDown(() {
        dashboard.dispose();
        accounts.dispose();
      });

      await tester.pumpWidget(_app(dashboard, accounts));

      await tester.scrollUntilVisible(
        find.text('No recent transactions yet'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('No recent transactions yet'), findsOneWidget);
      expect(
        find.text('Confirmed manual and SMS transactions will appear here.'),
        findsOneWidget,
      );

      // Now test category-filtered empty state with recovery via "Show all".
      final List<TransactionRecord> records = _sampleRecords();
      final (
        dashboard: DashboardViewModel populated,
        accounts: AccountsViewModel accts2,
      ) = await _createViewModels(
        initialTransactions: records,
      );
      addTearDown(() {
        populated.dispose();
        accts2.dispose();
      });

      await tester.pumpWidget(_app(populated, accts2));
      await tester.scrollUntilVisible(
        find.text('Keells Super'),
        200,
        scrollable: find.byType(Scrollable).first,
      );

      await tester.tap(find.byIcon(TransactionCategory.dining.icon).first);
      await tester.pumpAndSettle();

      expect(find.text('No Dining transactions yet'), findsOneWidget);
      expect(find.text('Keells Super'), findsNothing);

      await tester.scrollUntilVisible(
        find.text('Show all'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Show all'));
      await tester.pumpAndSettle();

      expect(find.text('Keells Super'), findsOneWidget);
    },
  );

  testWidgets('renders error state and retries loading transactions', (
    WidgetTester tester,
  ) async {
    bool shouldFail = true;
    final _ControllableTransactionRepository repository =
        _ControllableTransactionRepository(
          onFetch: (_) async {
            if (shouldFail) {
              throw StateError('Database unavailable');
            }
            return _sampleRecords();
          },
        );
    final AccountsViewModel accounts = AccountsViewModel(
      accountRepository: InMemoryAccountRepository(),
    );
    await accounts.loadAccounts();
    final DashboardViewModel dashboard = DashboardViewModel(
      transactionRepository: repository,
    );
    addTearDown(() {
      dashboard.dispose();
      accounts.dispose();
    });

    await dashboard.loadTransactions();
    await tester.pumpWidget(_app(dashboard, accounts));

    await tester.scrollUntilVisible(
      find.text('Retry'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Failed to load recent transactions.'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);

    shouldFail = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(find.text('Failed to load recent transactions.'), findsNothing);
    expect(find.text('Keells Super'), findsOneWidget);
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

    expect(find.text('13,210'), findsOneWidget);

    await tester.tap(find.byTooltip('Hide balance'));
    await tester.pump();

    expect(find.text('••••••'), findsOneWidget);

    await tester.tap(find.byTooltip('Show balance'));
    await tester.pump();

    expect(find.text('13,210'), findsOneWidget);
  });

  testWidgets(
    'tapping an account box filters transactions and Quick Add opens modal',
    (WidgetTester tester) async {
      final (:DashboardViewModel dashboard, :AccountsViewModel accounts) =
          await _createViewModels(initialTransactions: _sampleRecords());
      addTearDown(() {
        dashboard.dispose();
        accounts.dispose();
      });

      await tester.pumpWidget(_app(dashboard, accounts));

      expect(find.text('Commercial Bank'), findsOneWidget);
      expect(find.text('Sampath Bank'), findsOneWidget);

      await tester.tap(find.text('Commercial Bank'));
      await tester.pumpAndSettle();
      expect(find.text('Your Dashboard'), findsOneWidget);
      expect(find.text('Balances'), findsNothing);
      expect(dashboard.selectedAccountId, 'acc_commercial');

      // Tap again to clear account filter.
      await tester.tap(find.text('Commercial Bank'));
      await tester.pumpAndSettle();
      expect(dashboard.selectedAccountId, isNull);

      await tester.tap(find.text('Quick Add Transaction'));
      await tester.pumpAndSettle();
      expect(find.text('Add Transaction'), findsOneWidget);
      expect(find.text('Expense'), findsWidgets);
      expect(find.text('Income'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();
      expect(find.text('Your Dashboard'), findsOneWidget);
    },
  );

  testWidgets('tapping Account box opens accounts page and Add Account sheet', (
    WidgetTester tester,
  ) async {
    final (:DashboardViewModel dashboard, :AccountsViewModel accounts) =
        await _createViewModels();
    addTearDown(() {
      dashboard.dispose();
      accounts.dispose();
    });

    await tester.pumpWidget(_app(dashboard, accounts));

    await tester.scrollUntilVisible(
      find.text('Account'),
      200,
      scrollable: find.byType(Scrollable).at(1),
    );
    await tester.tap(find.text('Account'));
    await tester.pumpAndSettle();

    expect(find.text('Balances'), findsOneWidget);
    expect(find.text('Add Account'), findsOneWidget);
  });

  testWidgets(
    'fits a phone-sized viewport without overflow with long persisted transactions',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final DateTime timestamp = DateTime(2026, 12, 6, 14, 15);
      final (
        :DashboardViewModel dashboard,
        :AccountsViewModel accounts,
      ) = await _createViewModels(
        initialTransactions: [
          TransactionRecord(
            id: 'tx_long',
            accountId: 'acc_sampath',
            transactionType: TransactionDirection.debit,
            amountMinor: 123456789,
            currency: Currency.lkr.code,
            bankName: 'Ceylon Horizon Bank',
            description:
                'Very Long Merchant Description At Colombo Supermarket Branch',
            category: TransactionCategory.groceries,
            occurredAt: timestamp,
            source: TransactionSource.smsReview,
            createdAt: timestamp,
            updatedAt: timestamp,
          ),
        ],
      );
      addTearDown(() {
        dashboard.dispose();
        accounts.dispose();
      });

      await tester.pumpWidget(_app(dashboard, accounts));
      await tester.scrollUntilVisible(
        find.text(
          'Very Long Merchant Description At Colombo Supermarket Branch',
        ),
        200,
        scrollable: find.byType(Scrollable).first,
      );

      expect(tester.takeException(), isNull);
      expect(find.text('Your Dashboard'), findsOneWidget);
      expect(find.text('-LKR 1,234,567.89'), findsOneWidget);
    },
  );
}
