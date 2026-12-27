import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:finance_app/data/repositories/account_repository.dart';
import 'package:finance_app/data/repositories/pending_sms_repository.dart';
import 'package:finance_app/data/repositories/transaction_repository.dart';
import 'package:finance_app/domain/models/account.dart';
import 'package:finance_app/domain/models/currency.dart';
import 'package:finance_app/domain/models/dashboard_transaction.dart';
import 'package:finance_app/domain/models/pending_sms_transaction.dart';
import 'package:finance_app/domain/models/transaction_record.dart';
import 'package:finance_app/ui/features/accounts/view_models/accounts_view_model.dart';
import 'package:finance_app/ui/features/dashboard/view_models/dashboard_view_model.dart';
import 'package:finance_app/ui/features/transactions/view_models/transactions_view_model.dart';

class _ControlledTransactionRepository implements TransactionRepository {
  _ControlledTransactionRepository(this._delegate);

  final InMemoryTransactionRepository _delegate;
  Future<List<TransactionRecord>> Function()? customFetch;
  bool failMutations = false;

  @override
  Future<List<TransactionRecord>> getTransactions({
    String? accountId,
    int? limit,
  }) {
    if (customFetch != null) {
      return customFetch!();
    }
    return _delegate.getTransactions(accountId: accountId, limit: limit);
  }

  @override
  Future<TransactionRecord?> getById(String id) => _delegate.getById(id);

  @override
  Future<void> recordTransaction(TransactionRecord record) async {
    if (failMutations) {
      throw StateError('Write failed');
    }
    await _delegate.recordTransaction(record);
  }

  @override
  Future<bool> commitPendingSmsTransaction({
    required String pendingSmsId,
    required PendingSmsStatus targetStatus,
    required TransactionRecord record,
  }) {
    return _delegate.commitPendingSmsTransaction(
      pendingSmsId: pendingSmsId,
      targetStatus: targetStatus,
      record: record,
    );
  }

  @override
  Future<void> updateTransaction(TransactionRecord updated) async {
    if (failMutations) {
      throw StateError('Update failed');
    }
    await _delegate.updateTransaction(updated);
  }

  @override
  Future<void> deleteTransaction(String id) async {
    if (failMutations) {
      throw StateError('Delete failed');
    }
    await _delegate.deleteTransaction(id);
  }

  @override
  Future<TransactionRecord?> recordBalanceReconciliation({
    required String accountId,
    required int targetBalanceMinor,
    required String description,
    required DateTime occurredAt,
    required String transactionId,
  }) {
    return _delegate.recordBalanceReconciliation(
      accountId: accountId,
      targetBalanceMinor: targetBalanceMinor,
      description: description,
      occurredAt: occurredAt,
      transactionId: transactionId,
    );
  }
}

void main() {
  final DateTime fixedNow = DateTime(2026, 12, 6, 15, 0);

  late InMemoryAccountRepository accountRepository;
  late InMemoryTransactionRepository transactionRepository;
  late AccountsViewModel accountsViewModel;
  late DashboardViewModel dashboardViewModel;
  late TransactionsViewModel transactionsViewModel;

  setUp(() async {
    accountRepository = InMemoryAccountRepository();
    transactionRepository = InMemoryTransactionRepository(
      accountRepository: accountRepository,
      pendingSmsRepository: InMemoryPendingSmsRepository(),
    );
    accountsViewModel = AccountsViewModel(accountRepository: accountRepository);
    dashboardViewModel = DashboardViewModel(
      transactionRepository: transactionRepository,
    );
    transactionsViewModel = TransactionsViewModel(
      transactionRepository: transactionRepository,
      clock: () => fixedNow,
      onLedgerChanged: () async {
        await Future.wait([
          dashboardViewModel.loadTransactions(),
          accountsViewModel.loadAccounts(),
        ]);
      },
    );

    await accountsViewModel.loadAccounts();
    await dashboardViewModel.loadTransactions();
    await transactionsViewModel.loadTransactions();
  });

  tearDown(() {
    transactionsViewModel.dispose();
    dashboardViewModel.dispose();
    accountsViewModel.dispose();
  });

  test('loads transactions with loading, error recovery, and stale/disposal safety', () async {
    final _ControlledTransactionRepository controlled =
        _ControlledTransactionRepository(transactionRepository);
    final Completer<List<TransactionRecord>> completer =
        Completer<List<TransactionRecord>>();
    controlled.customFetch = () => completer.future;

    final TransactionsViewModel vm = TransactionsViewModel(
      transactionRepository: controlled,
    );

    expect(vm.isLoading, isTrue);
    final Future<void> loadFuture = vm.loadTransactions();
    completer.completeError(StateError('Read failed'));
    await loadFuture;

    expect(vm.isLoading, isFalse);
    expect(vm.hasError, isTrue);
    expect(vm.errorMessage, 'Failed to load transactions.');

    controlled.customFetch = null;
    await vm.loadTransactions();
    expect(vm.hasError, isFalse);
    expect(vm.transactions, isEmpty);

    // Post-dispose async load does not throw.
    final Completer<List<TransactionRecord>> lateCompleter =
        Completer<List<TransactionRecord>>();
    controlled.customFetch = () => lateCompleter.future;
    final Future<void> lateLoad = vm.loadTransactions();
    vm.dispose();
    lateCompleter.complete(const []);
    await lateLoad;
  });

  test(
    'addTransaction records minor units and refreshes Dashboard and Accounts',
    () async {
      final Account sampath = accountsViewModel.accounts.firstWhere(
        (Account a) => a.id == 'acc_sampath',
      );
      final Account commercial = accountsViewModel.accounts.firstWhere(
        (Account a) => a.id == 'acc_commercial',
      );

      final bool debitOk = await transactionsViewModel.addTransaction(
        account: sampath,
        transactionType: TransactionDirection.debit,
        amountMinor: 12550,
        description: 'Keells Groceries',
        category: TransactionCategory.groceries,
        occurredAt: fixedNow.subtract(const Duration(hours: 1)),
      );
      expect(debitOk, isTrue);
      expect(transactionsViewModel.hasMutationError, isFalse);

      final bool creditOk = await transactionsViewModel.addTransaction(
        account: commercial,
        transactionType: TransactionDirection.credit,
        amountMinor: 50000,
        description: 'Freelance Payout',
        category: TransactionCategory.bills,
        occurredAt: fixedNow,
      );
      expect(creditOk, isTrue);

      // TransactionsViewModel reflects both newest-first.
      expect(transactionsViewModel.transactions, hasLength(2));
      expect(
        transactionsViewModel.transactions.first.description,
        'Freelance Payout',
      );
      expect(
        transactionsViewModel.transactions.last.description,
        'Keells Groceries',
      );

      // DashboardViewModel and AccountsViewModel refreshed automatically.
      expect(dashboardViewModel.transactions, hasLength(2));
      expect(
        dashboardViewModel.transactions.first.description,
        'Freelance Payout',
      );

      final Account updatedSampath = accountsViewModel.accounts.firstWhere(
        (Account a) => a.id == 'acc_sampath',
      );
      final Account updatedCommercial = accountsViewModel.accounts.firstWhere(
        (Account a) => a.id == 'acc_commercial',
      );
      expect(updatedSampath.balanceMinor, 240000 - 12550);
      expect(updatedSampath.transactionCount, 2);
      expect(updatedCommercial.balanceMinor, 895000 + 50000);
      expect(updatedCommercial.transactionCount, 2);
      expect(
        accountsViewModel.totalLiquidBalanceMinor,
        (240000 - 12550) + (895000 + 50000) + 186000,
      );
    },
  );

  test('editTransaction preserves SMS provenance metadata, rejects SMS account/direction changes, and reconciles manual cross-account move', () async {
    final DateTime smsCreated = DateTime(2026, 12, 5, 9, 0);
    final TransactionRecord smsOriginated = TransactionRecord(
      id: 'txn_sms_1',
      accountId: 'acc_sampath',
      transactionType: TransactionDirection.debit,
      amountMinor: 270000,
      currency: Currency.lkr.code,
      bankName: 'Bank of Ceylon (BOC)',
      accountReference: 'XXXXXXXXXX906',
      availableBalanceMinor: 577913,
      description: 'Online Transfer',
      category: TransactionCategory.bills,
      occurredAt: smsCreated,
      source: TransactionSource.smsReview,
      pendingSmsId: 'pend_boc_906',
      smsDedupKey: 'fp_boc_906',
      createdAt: smsCreated,
      updatedAt: smsCreated,
    );
    await transactionRepository.recordTransaction(smsOriginated);
    await accountsViewModel.loadAccounts();
    await dashboardViewModel.loadTransactions();
    await transactionsViewModel.loadTransactions();

    final Account sampath = accountsViewModel.accounts.firstWhere(
      (Account a) => a.id == 'acc_sampath',
    );
    final DateTime editedAt = DateTime(2026, 12, 5, 11, 30);

    // Edit on the same account: preserve SMS metadata, bankName, and category.
    final bool editedSameAccount = await transactionsViewModel.editTransaction(
      original: smsOriginated,
      account: sampath,
      transactionType: TransactionDirection.debit,
      amountMinor: 300000,
      description: 'BOC Utility Transfer',
      category: TransactionCategory.shopping,
      occurredAt: editedAt,
    );
    expect(editedSameAccount, isTrue);

    final TransactionRecord persisted =
        transactionsViewModel.transactions.single;
    expect(persisted.id, 'txn_sms_1');
    expect(persisted.source, TransactionSource.smsReview);
    expect(persisted.pendingSmsId, 'pend_boc_906');
    expect(persisted.smsDedupKey, 'fp_boc_906');
    expect(persisted.accountReference, 'XXXXXXXXXX906');
    expect(persisted.availableBalanceMinor, 577913);
    expect(persisted.bankName, 'Bank of Ceylon (BOC)');
    expect(persisted.createdAt, smsCreated);
    expect(persisted.updatedAt, fixedNow);
    expect(persisted.amountMinor, 300000);
    expect(persisted.description, 'BOC Utility Transfer');
    expect(persisted.category, TransactionCategory.bills);
    expect(persisted.occurredAt, editedAt);

    // Balance should reflect 240000 - 300000 = -60000.
    expect(
      accountsViewModel.accounts
          .firstWhere((Account a) => a.id == 'acc_sampath')
          .balanceMinor,
      240000 - 300000,
    );

    // Attempting to redirect an SMS transaction to another account or flip direction is rejected.
    final Account commercial = accountsViewModel.accounts.firstWhere(
      (Account a) => a.id == 'acc_commercial',
    );
    final bool movedSmsAccount = await transactionsViewModel.editTransaction(
      original: persisted,
      account: commercial,
      transactionType: TransactionDirection.credit,
      amountMinor: 300000,
      description: 'Refunded Utility Transfer',
      category: TransactionCategory.bills,
      occurredAt: editedAt,
    );
    expect(movedSmsAccount, isFalse);
    expect(
      accountsViewModel.accounts
          .firstWhere((Account a) => a.id == 'acc_sampath')
          .balanceMinor,
      240000 - 300000,
    );
    expect(
      accountsViewModel.accounts
          .firstWhere((Account a) => a.id == 'acc_commercial')
          .balanceMinor,
      895000,
    );

    // Manual transactions CAN still move across accounts and switch direction.
    final bool addedManual = await transactionsViewModel.addTransaction(
      account: sampath,
      transactionType: TransactionDirection.debit,
      amountMinor: 50000,
      description: 'Manual Expense',
      category: TransactionCategory.shopping,
      occurredAt: editedAt,
    );
    expect(addedManual, isTrue);
    final TransactionRecord manualRecord = transactionsViewModel.transactions
        .firstWhere((TransactionRecord t) => !t.isSmsImported);
    final bool movedManual = await transactionsViewModel.editTransaction(
      original: manualRecord,
      account: commercial,
      transactionType: TransactionDirection.credit,
      amountMinor: 50000,
      description: 'Manual Refund',
      category: TransactionCategory.bills,
      occurredAt: editedAt,
    );
    expect(movedManual, isTrue);
    expect(
      accountsViewModel.accounts
          .firstWhere((Account a) => a.id == 'acc_sampath')
          .balanceMinor,
      240000 - 300000,
    );
    expect(
      accountsViewModel.accounts
          .firstWhere((Account a) => a.id == 'acc_commercial')
          .balanceMinor,
      895000 + 50000,
    );
  });

  test(
    'deleteTransaction reverses account balance and updates filters cleanly',
    () async {
      final Account sampath = accountsViewModel.accounts.firstWhere(
        (Account a) => a.id == 'acc_sampath',
      );
      final Account commercial = accountsViewModel.accounts.firstWhere(
        (Account a) => a.id == 'acc_commercial',
      );

      await transactionsViewModel.addTransaction(
        account: sampath,
        transactionType: TransactionDirection.debit,
        amountMinor: 10000,
        description: 'Coffee',
        category: TransactionCategory.dining,
      );
      await transactionsViewModel.addTransaction(
        account: commercial,
        transactionType: TransactionDirection.debit,
        amountMinor: 25000,
        description: 'Train Ticket',
        category: TransactionCategory.transport,
      );

      expect(transactionsViewModel.hasTransactions, isTrue);
      transactionsViewModel.setAccountFilter('acc_sampath');
      expect(transactionsViewModel.hasActiveFilters, isTrue);
      expect(transactionsViewModel.transactions, hasLength(1));
      expect(transactionsViewModel.transactions.single.description, 'Coffee');

      transactionsViewModel.setCategoryFilter(TransactionCategory.transport);
      expect(transactionsViewModel.transactions, isEmpty);

      transactionsViewModel.clearFilters();
      expect(transactionsViewModel.hasActiveFilters, isFalse);
      expect(transactionsViewModel.transactions, hasLength(2));

      final String coffeeId = transactionsViewModel.transactions
          .firstWhere((TransactionRecord t) => t.description == 'Coffee')
          .id;
      final bool deleted = await transactionsViewModel.deleteTransaction(
        coffeeId,
      );
      expect(deleted, isTrue);
      expect(transactionsViewModel.transactions, hasLength(1));
      expect(dashboardViewModel.transactions, hasLength(1));
      expect(
        accountsViewModel.accounts
            .firstWhere((Account a) => a.id == 'acc_sampath')
            .balanceMinor,
        240000,
      );
    },
  );

  test(
    'validates inputs and surfaces mutation errors without corrupting state',
    () async {
      final _ControlledTransactionRepository controlled =
          _ControlledTransactionRepository(transactionRepository);
      final TransactionsViewModel vm = TransactionsViewModel(
        transactionRepository: controlled,
      );
      addTearDown(vm.dispose);
      await vm.loadTransactions();

      final Account sampath = accountsViewModel.accounts.firstWhere(
        (Account a) => a.id == 'acc_sampath',
      );

      expect(
        await vm.addTransaction(
          account: sampath,
          transactionType: TransactionDirection.debit,
          amountMinor: 0,
          description: 'Zero Amount',
          category: TransactionCategory.bills,
        ),
        isFalse,
      );
      expect(vm.mutationErrorMessage, 'Amount must be greater than zero.');

      expect(
        await vm.addTransaction(
          account: sampath,
          transactionType: TransactionDirection.debit,
          amountMinor: 100,
          description: '   ',
          category: TransactionCategory.bills,
        ),
        isFalse,
      );
      expect(vm.mutationErrorMessage, 'Description must not be empty.');

      vm.clearMutationError();
      expect(vm.hasMutationError, isFalse);

      controlled.failMutations = true;
      expect(
        await vm.addTransaction(
          account: sampath,
          transactionType: TransactionDirection.debit,
          amountMinor: 5000,
          description: 'Should Fail',
          category: TransactionCategory.bills,
        ),
        isFalse,
      );
      expect(vm.hasMutationError, isTrue);
      expect(vm.isSaving, isFalse);
      expect(vm.transactions, isEmpty);
    },
  );
}
