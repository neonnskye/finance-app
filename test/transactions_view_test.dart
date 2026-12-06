import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:finance_app/data/repositories/account_repository.dart';
import 'package:finance_app/data/repositories/pending_sms_repository.dart';
import 'package:finance_app/data/repositories/transaction_repository.dart';
import 'package:finance_app/domain/models/account.dart';
import 'package:finance_app/domain/models/currency.dart';
import 'package:finance_app/domain/models/dashboard_transaction.dart';
import 'package:finance_app/domain/models/pending_sms_transaction.dart';
import 'package:finance_app/domain/models/transaction_record.dart';
import 'package:finance_app/ui/core/theme/app_theme.dart';
import 'package:finance_app/ui/features/accounts/view_models/accounts_view_model.dart';
import 'package:finance_app/ui/features/dashboard/view_models/dashboard_view_model.dart';
import 'package:finance_app/ui/features/dashboard/views/dashboard_view.dart';
import 'package:finance_app/ui/features/profile/view_models/profile_view_model.dart';
import 'package:finance_app/ui/features/transactions/view_models/transactions_view_model.dart';
import 'package:finance_app/ui/features/transactions/views/transactions_view.dart';

class _ControlledTransactionRepository implements TransactionRepository {
  _ControlledTransactionRepository(this._delegate);

  final InMemoryTransactionRepository _delegate;
  Future<List<TransactionRecord>> Function()? onFetch;

  @override
  Future<List<TransactionRecord>> getTransactions({
    String? accountId,
    int? limit,
  }) {
    if (onFetch != null) {
      return onFetch!();
    }
    return _delegate.getTransactions(accountId: accountId, limit: limit);
  }

  @override
  Future<TransactionRecord?> getById(String id) => _delegate.getById(id);

  @override
  Future<void> recordTransaction(TransactionRecord record) =>
      _delegate.recordTransaction(record);

  @override
  Future<bool> commitPendingSmsTransaction({
    required String pendingSmsId,
    required PendingSmsStatus targetStatus,
    required TransactionRecord record,
  }) => _delegate.commitPendingSmsTransaction(
    pendingSmsId: pendingSmsId,
    targetStatus: targetStatus,
    record: record,
  );

  @override
  Future<void> updateTransaction(TransactionRecord updated) =>
      _delegate.updateTransaction(updated);

  @override
  Future<void> deleteTransaction(String id) => _delegate.deleteTransaction(id);

  @override
  Future<TransactionRecord?> recordBalanceReconciliation({
    required String accountId,
    required int targetBalanceMinor,
    required String description,
    required DateTime occurredAt,
    required String transactionId,
  }) => _delegate.recordBalanceReconciliation(
    accountId: accountId,
    targetBalanceMinor: targetBalanceMinor,
    description: description,
    occurredAt: occurredAt,
    transactionId: transactionId,
  );
}

List<TransactionRecord> _initialRecords() {
  final DateTime t1 = DateTime(2026, 12, 5, 10, 0);
  final DateTime t2 = DateTime(2026, 12, 4, 19, 30);
  return [
    TransactionRecord(
      id: 'tx_boc_sms',
      accountId: 'acc_sampath',
      transactionType: TransactionDirection.debit,
      amountMinor: 200000,
      currency: Currency.lkr.code,
      bankName: 'Bank of Ceylon (BOC)',
      accountReference: 'XXXXXXXXXX906',
      availableBalanceMinor: 577913,
      description: 'Online Transfer',
      category: TransactionCategory.bills,
      occurredAt: t1,
      source: TransactionSource.smsReview,
      pendingSmsId: 'pend_boc_1',
      smsDedupKey: 'fp_boc_1',
      createdAt: t1,
      updatedAt: t1,
    ),
    TransactionRecord(
      id: 'tx_dinner',
      accountId: 'acc_commercial',
      transactionType: TransactionDirection.debit,
      amountMinor: 350000,
      currency: Currency.lkr.code,
      bankName: 'Commercial Bank',
      description: 'Pizza Hut Dinner',
      category: TransactionCategory.dining,
      occurredAt: t2,
      source: TransactionSource.manual,
      createdAt: t2,
      updatedAt: t2,
    ),
  ];
}

Future<
  ({
    InMemoryAccountRepository accountRepo,
    InMemoryTransactionRepository txRepo,
    AccountsViewModel accounts,
    DashboardViewModel dashboard,
    TransactionsViewModel transactions,
    ProfileViewModel profile,
  })
>
_createAppState({List<TransactionRecord>? initialTransactions}) async {
  final InMemoryAccountRepository accountRepo = InMemoryAccountRepository();
  final InMemoryTransactionRepository txRepo = InMemoryTransactionRepository(
    accountRepository: accountRepo,
    pendingSmsRepository: InMemoryPendingSmsRepository(),
    initialTransactions: initialTransactions ?? const [],
  );
  final AccountsViewModel accounts = AccountsViewModel(
    accountRepository: accountRepo,
  );
  final DashboardViewModel dashboard = DashboardViewModel(
    transactionRepository: txRepo,
  );
  final TransactionsViewModel transactions = TransactionsViewModel(
    transactionRepository: txRepo,
    onLedgerChanged: () async {
      await Future.wait([
        dashboard.loadTransactions(),
        accounts.loadAccounts(),
      ]);
    },
  );
  final ProfileViewModel profile = ProfileViewModel();

  await accounts.loadAccounts();
  await dashboard.loadTransactions();
  await transactions.loadTransactions();

  return (
    accountRepo: accountRepo,
    txRepo: txRepo,
    accounts: accounts,
    dashboard: dashboard,
    transactions: transactions,
    profile: profile,
  );
}

Widget _wrapTheme(Widget home) {
  return MaterialApp(
    theme: buildAppTheme(
      colorScheme: fallbackColorScheme(brightness: Brightness.dark),
    ),
    home: home,
  );
}

Future<void> _scrollToAndSettle(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'TransactionsView shows loading, error with retry, and empty states',
    (WidgetTester tester) async {
      final InMemoryAccountRepository accountRepo = InMemoryAccountRepository();
      final InMemoryTransactionRepository baseTxRepo =
          InMemoryTransactionRepository(
            accountRepository: accountRepo,
            pendingSmsRepository: InMemoryPendingSmsRepository(),
          );
      final _ControlledTransactionRepository controlledRepo =
          _ControlledTransactionRepository(baseTxRepo);

      final AccountsViewModel accounts = AccountsViewModel(
        accountRepository: accountRepo,
      );
      await accounts.loadAccounts();
      final TransactionsViewModel txVm = TransactionsViewModel(
        transactionRepository: controlledRepo,
      );
      addTearDown(() {
        txVm.dispose();
        accounts.dispose();
      });

      final Completer<List<TransactionRecord>> completer =
          Completer<List<TransactionRecord>>();
      controlledRepo.onFetch = () => completer.future;
      unawaited(txVm.loadTransactions());

      await tester.pumpWidget(
        _wrapTheme(
          TransactionsView(
            transactionsViewModel: txVm,
            accountsViewModel: accounts,
          ),
        ),
      );

      expect(find.text('Loading transactions...'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      // Transition to error state and recover via Retry.
      completer.completeError(StateError('SQLite unavailable'));
      await tester.pumpAndSettle();

      expect(find.text('Failed to load transactions.'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);

      controlledRepo.onFetch = null;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(find.text('No transactions yet'), findsOneWidget);
      expect(find.text('Add Transaction'), findsOneWidget);
    },
  );

  testWidgets(
    'TransactionsView filters by account and category and clears filters',
    (WidgetTester tester) async {
      final state = await _createAppState(
        initialTransactions: _initialRecords(),
      );
      addTearDown(() {
        state.transactions.dispose();
        state.dashboard.dispose();
        state.accounts.dispose();
        state.profile.dispose();
      });

      await tester.pumpWidget(
        _wrapTheme(
          TransactionsView(
            transactionsViewModel: state.transactions,
            accountsViewModel: state.accounts,
          ),
        ),
      );

      expect(find.text('Online Transfer'), findsOneWidget);
      expect(find.text('Pizza Hut Dinner'), findsOneWidget);

      // Filter by Sampath Bank -> only Online Transfer remains.
      await tester.tap(find.text('Sampath Bank'));
      await tester.pumpAndSettle();
      expect(find.text('Online Transfer'), findsOneWidget);
      expect(find.text('Pizza Hut Dinner'), findsNothing);

      // Combine with Dining category -> empty match state with Clear filters.
      await _scrollToAndSettle(tester, find.text('Dining').first);
      await tester.tap(find.text('Dining').first);
      await tester.pumpAndSettle();

      expect(find.text('No matching transactions'), findsOneWidget);
      expect(find.text('Clear filters'), findsOneWidget);

      await tester.tap(find.text('Clear filters'));
      await tester.pumpAndSettle();

      expect(find.text('Online Transfer'), findsOneWidget);
      expect(find.text('Pizza Hut Dinner'), findsOneWidget);
    },
  );

  testWidgets(
    'navigates from Dashboard to TransactionsView, adds/edits/deletes, and syncs Dashboard and Accounts',
    (WidgetTester tester) async {
      final state = await _createAppState(
        initialTransactions: _initialRecords(),
      );
      addTearDown(() {
        state.transactions.dispose();
        state.dashboard.dispose();
        state.accounts.dispose();
        state.profile.dispose();
      });

      await tester.pumpWidget(
        _wrapTheme(
          DashboardView(
            dashboardViewModel: state.dashboard,
            accountsViewModel: state.accounts,
            transactionsViewModel: state.transactions,
            profileViewModel: state.profile,
          ),
        ),
      );

      // Quick Add Budget remains unchanged.
      await tester.tap(find.text('Quick Add Budget'));
      await tester.pumpAndSettle();
      expect(find.text('Your Dashboard'), findsOneWidget);
      expect(find.text('LKR 13,210'), findsOneWidget);

      // Navigate via View All on Dashboard Recent Transactions section.
      await tester.scrollUntilVisible(
        find.text('View All'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await _scrollToAndSettle(tester, find.text('View All'));
      await tester.tap(find.text('View All'));
      await tester.pumpAndSettle();

      expect(find.text('Transaction History'), findsOneWidget);
      expect(find.text('Online Transfer'), findsOneWidget);

      // 1. Add a manual transaction via TransactionFormSheet.
      await tester.tap(find.byTooltip('Add transaction'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Amount'),
        '450.25',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Description'),
        'Morning Coffee',
      );
      await _scrollToAndSettle(tester, find.text('Dining').last);
      await tester.tap(find.text('Dining').last);
      await tester.pumpAndSettle();
      await _scrollToAndSettle(tester, find.text('Save Transaction'));
      await tester.tap(find.text('Save Transaction'));
      await tester.pumpAndSettle();

      expect(find.text('Morning Coffee'), findsOneWidget);
      expect(find.text('-LKR 450.25'), findsOneWidget);

      // 2. Edit existing SMS-originated transaction by tapping it.
      await tester.tap(find.text('Online Transfer'));
      await tester.pumpAndSettle();

      expect(find.text('Edit Transaction'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Amount'),
        '2500.00',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Description'),
        'Updated BOC Transfer',
      );
      await _scrollToAndSettle(tester, find.text('Update Transaction'));
      await tester.tap(find.text('Update Transaction'));
      await tester.pumpAndSettle();

      expect(find.text('Updated BOC Transfer'), findsOneWidget);
      final TransactionRecord editedRecord = state.transactions.allTransactions
          .firstWhere((TransactionRecord t) => t.id == 'tx_boc_sms');
      expect(editedRecord.source, TransactionSource.smsReview);
      expect(editedRecord.pendingSmsId, 'pend_boc_1');
      expect(editedRecord.smsDedupKey, 'fp_boc_1');
      expect(editedRecord.amountMinor, 250000);

      // 3. Delete with confirmation dialog: Cancel keeps row, Delete removes it.
      await tester.tap(find.byTooltip('Delete Pizza Hut Dinner'));
      await tester.pumpAndSettle();
      expect(find.text('Delete transaction?'), findsOneWidget);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Pizza Hut Dinner'), findsOneWidget);

      await tester.tap(find.byTooltip('Delete Pizza Hut Dinner'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();
      expect(find.text('Pizza Hut Dinner'), findsNothing);

      // Navigate back to Dashboard -> recent transactions & balances reflect changes.
      await tester.tap(find.byIcon(Icons.chevron_left));
      await tester.pumpAndSettle();

      expect(find.text('Morning Coffee'), findsOneWidget);
      expect(find.text('Updated BOC Transfer'), findsOneWidget);
      expect(find.text('Pizza Hut Dinner'), findsNothing);

      await _scrollToAndSettle(
        tester,
        find.text('Your Dashboard', skipOffstage: false),
      );
      expect(find.text('Your Dashboard'), findsOneWidget);
      // Initial primary total 13,210.00 - 450.25 (added) - 500.00 (BOC edit +50k minor) + 3,500.00 (deleted Pizza Hut)
      // = 13,210.00 - 450.25 - 500.00 + 3,500.00 = 15,759.75
      expect(find.text('LKR 15,759.75'), findsOneWidget);
      expect(
        state.accounts.accounts
            .firstWhere((Account a) => a.id == 'acc_sampath')
            .balanceMinor,
        240000 - 45025 - 50000,
      );
      expect(
        state.accounts.accounts
            .firstWhere((Account a) => a.id == 'acc_commercial')
            .balanceMinor,
        895000 + 350000,
      );
    },
  );

  testWidgets(
    'navigates from Profile Transaction History option to TransactionsView',
    (WidgetTester tester) async {
      final state = await _createAppState(
        initialTransactions: _initialRecords(),
      );
      addTearDown(() {
        state.transactions.dispose();
        state.dashboard.dispose();
        state.accounts.dispose();
        state.profile.dispose();
      });

      await tester.pumpWidget(
        _wrapTheme(
          DashboardView(
            dashboardViewModel: state.dashboard,
            accountsViewModel: state.accounts,
            transactionsViewModel: state.transactions,
            profileViewModel: state.profile,
          ),
        ),
      );

      await tester.tap(find.text('Profile'));
      await tester.pumpAndSettle();

      expect(find.text('Kavinda Perera'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Transaction History'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await _scrollToAndSettle(tester, find.text('Transaction History'));
      await tester.tap(find.text('Transaction History'));
      await tester.pumpAndSettle();

      expect(find.text('Transaction History'), findsOneWidget);
      expect(find.text('Online Transfer'), findsOneWidget);
      expect(find.text('Pizza Hut Dinner'), findsOneWidget);
    },
  );

  testWidgets('TransactionsView fits 390x844 phone viewport without overflow', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final DateTime timestamp = DateTime(2026, 12, 6, 11, 20);
    final state = await _createAppState(
      initialTransactions: [
        TransactionRecord(
          id: 'tx_overflow_check',
          accountId: 'acc_sampath',
          transactionType: TransactionDirection.debit,
          amountMinor: 98765432,
          currency: Currency.lkr.code,
          bankName: 'Sampath Bank Vishwa Everyday',
          description: 'Very Long Description That Should Ellipsize Cleanly On Narrow Phones',
          category: TransactionCategory.shopping,
          occurredAt: timestamp,
          source: TransactionSource.manual,
          createdAt: timestamp,
          updatedAt: timestamp,
        ),
      ],
    );
    addTearDown(() {
      state.transactions.dispose();
      state.dashboard.dispose();
      state.accounts.dispose();
      state.profile.dispose();
    });

    await tester.pumpWidget(
      _wrapTheme(
        TransactionsView(
          transactionsViewModel: state.transactions,
          accountsViewModel: state.accounts,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Transaction History'), findsOneWidget);
    expect(find.text('-LKR 987,654.32'), findsOneWidget);
  });
}
