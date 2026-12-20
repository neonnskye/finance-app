import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:finance_app/data/repositories/account_repository.dart';
import 'package:finance_app/data/repositories/deferred_sms_repository.dart';
import 'package:finance_app/data/repositories/pending_sms_repository.dart';
import 'package:finance_app/data/repositories/sms_account_mapping_repository.dart';
import 'package:finance_app/data/repositories/sms_sync_settings_repository.dart';
import 'package:finance_app/data/repositories/transaction_repository.dart';
import 'package:finance_app/domain/models/account.dart';
import 'package:finance_app/domain/models/currency.dart';
import 'package:finance_app/domain/models/dashboard_transaction.dart';
import 'package:finance_app/domain/models/deferred_sms_interpretation.dart';
import 'package:finance_app/domain/models/pending_sms_transaction.dart';
import 'package:finance_app/domain/models/sms_account_mapping.dart';
import 'package:finance_app/domain/models/sms_parsing_provenance.dart';
import 'package:finance_app/domain/models/sms_sync_settings.dart';
import 'package:finance_app/domain/models/transaction_record.dart';
import 'package:finance_app/sms_parser/domain/models/incoming_sms_notification.dart';
import 'package:finance_app/sms_parser/domain/models/sms_bank_format.dart';
import 'package:finance_app/sms_parser/domain/services/bank_format_detector.dart';
import 'package:finance_app/sms_parser/domain/services/sms_notification_source.dart';
import 'package:finance_app/sms_parser/domain/services/sms_sync_processor.dart';
import 'package:finance_app/sms_parser/domain/services/sms_transaction_parser.dart';
import 'package:finance_app/ui/features/accounts/view_models/accounts_view_model.dart';
import 'package:finance_app/ui/features/dashboard/view_models/dashboard_view_model.dart';
import 'package:finance_app/ui/features/profile/view_models/profile_view_model.dart';
import 'package:finance_app/ui/features/sms_sync/view_models/sms_sync_coordinator.dart';
import 'package:finance_app/ui/features/transactions/view_models/transactions_view_model.dart';

class _DelayedFakeSmsNotificationSource extends FakeSmsNotificationSource {
  _DelayedFakeSmsNotificationSource({super.clock});

  Completer<void>? claimGate;
  int claimIncomingCalls = 0;
  int maxConcurrentClaims = 0;
  int _activeClaims = 0;

  @override
  Future<List<IncomingSmsNotification>> claimNextIncomingBatch({
    required String ownerToken,
    int limit = 20,
  }) async {
    _activeClaims += 1;
    if (_activeClaims > maxConcurrentClaims) {
      maxConcurrentClaims = _activeClaims;
    }
    claimIncomingCalls += 1;
    final Completer<void>? gate = claimGate;
    if (gate != null && !gate.isCompleted) {
      await gate.future;
    }
    try {
      return await super.claimNextIncomingBatch(
        ownerToken: ownerToken,
        limit: limit,
      );
    } finally {
      _activeClaims -= 1;
    }
  }
}

class _FlakyPendingSmsRepository implements PendingSmsRepository {
  _FlakyPendingSmsRepository(this._delegate);

  final InMemoryPendingSmsRepository _delegate;
  bool failInserts = false;

  @override
  Future<List<PendingSmsTransaction>> getPendingTransactions({
    PendingSmsStatus? status,
  }) => _delegate.getPendingTransactions(status: status);

  @override
  Future<PendingSmsTransaction?> getById(String id) => _delegate.getById(id);

  @override
  Future<bool> insertIfAbsent(PendingSmsTransaction pending) async {
    if (failInserts) {
      throw StateError('Simulated SQLite failure');
    }
    return _delegate.insertIfAbsent(pending);
  }

  @override
  Future<PendingSmsTransaction?> findRecentSimilar({
    required String bankName,
    required String transactionType,
    required int amountMinor,
    required String currency,
    String? accountReference,
    String? matchedAccountId,
    required DateTime occurredAt,
    required String excludeFingerprint,
    Duration window = const Duration(minutes: 5),
  }) => _delegate.findRecentSimilar(
    bankName: bankName,
    transactionType: transactionType,
    amountMinor: amountMinor,
    currency: currency,
    accountReference: accountReference,
    matchedAccountId: matchedAccountId,
    occurredAt: occurredAt,
    excludeFingerprint: excludeFingerprint,
    window: window,
  );

  @override
  Future<bool> markDismissed(String id, {DateTime? resolvedAt}) =>
      _delegate.markDismissed(id, resolvedAt: resolvedAt);

  @override
  Future<int> scrubExpiredRawSms(DateTime cutoff) =>
      _delegate.scrubExpiredRawSms(cutoff);
}

void main() {
  final DateTime baseTime = DateTime(2026, 12, 6, 14, 0);

  late InMemoryAccountRepository accountRepository;
  late InMemoryPendingSmsRepository pendingRepository;
  late InMemoryTransactionRepository transactionRepository;
  late InMemorySmsSyncSettingsRepository settingsRepository;
  late InMemorySmsAccountMappingRepository mappingRepository;
  late _DelayedFakeSmsNotificationSource notificationSource;
  late AccountsViewModel accountsViewModel;
  late DashboardViewModel dashboardViewModel;
  late TransactionsViewModel transactionsViewModel;
  late SmsSyncCoordinator coordinator;
  late ProfileViewModel profileViewModel;

  Future<void> refreshLedgerViews() async {
    await Future.wait([
      dashboardViewModel.loadTransactions(),
      accountsViewModel.loadAccounts(),
      transactionsViewModel.loadTransactions(),
    ]);
  }

  IncomingSmsNotification bocDebitNotification({
    String key = 'sms_boc_1',
    String? exactFingerprint,
    DateTime? timestamp,
    String body =
        'Online Transfer Debit Rs 2700.00 From A/C No XXXXXXXXXX906. '
        'Balance available Rs 5779.13 - Thank you for banking with BOC',
  }) {
    final DateTime time = timestamp ?? baseTime;
    return IncomingSmsNotification(
      notificationKey: key,
      packageName: 'com.google.android.apps.messaging',
      sender: 'BOC',
      body: body,
      receivedAt: time,
      exactFingerprint: exactFingerprint,
    );
  }

  setUp(() async {
    accountRepository = InMemoryAccountRepository(
      initialAccounts: const [
        Account(
          id: 'acc_boc',
          name: 'Bank of Ceylon',
          subtitle: 'Savings •••• 0906',
          color: Color(0xFFF59E0B),
          balanceMinor: 1000000, // LKR 10,000.00
          currency: Currency.lkr,
          isPrimary: true,
        ),
        Account(
          id: 'acc_commercial',
          name: 'Commercial Bank',
          subtitle: 'Savings •••• 4401',
          color: Color(0xFF0077C8),
          balanceMinor: 500000, // LKR 5,000.00
          currency: Currency.lkr,
        ),
      ],
    );
    pendingRepository = InMemoryPendingSmsRepository();
    transactionRepository = InMemoryTransactionRepository(
      accountRepository: accountRepository,
      pendingSmsRepository: pendingRepository,
    );
    settingsRepository = InMemorySmsSyncSettingsRepository(
      initialSettings: SmsSyncSettings(
        isEnabled: true,
        syncMode: SmsSyncMode.review,
        bocEnabled: true,
        showPostRecordAlerts: true,
        rawSmsRetentionDays: 30,
        updatedAt: baseTime,
      ),
    );
    mappingRepository = InMemorySmsAccountMappingRepository(
      initial: [
        SmsAccountMapping(
          id: 'map_boc_906',
          bankFormat: SmsBankFormat.bankOfCeylon.name,
          accountReferenceNormalized: 'XXXXXXXXXX906',
          accountId: 'acc_boc',
          allowAutoSync: true,
          createdAt: baseTime,
        ),
      ],
    );
    notificationSource = _DelayedFakeSmsNotificationSource(
      clock: () => baseTime,
    );
    notificationSource.setAccessEnabled(true);
    notificationSource.setAppNotificationsEnabled(true);

    accountsViewModel = AccountsViewModel(accountRepository: accountRepository);
    dashboardViewModel = DashboardViewModel(
      transactionRepository: transactionRepository,
    );
    transactionsViewModel = TransactionsViewModel(
      transactionRepository: transactionRepository,
      onLedgerChanged: refreshLedgerViews,
    );

    await refreshLedgerViews();

    coordinator = SmsSyncCoordinator(
      notificationSource: notificationSource,
      settingsRepository: settingsRepository,
      mappingRepository: mappingRepository,
      pendingSmsRepository: pendingRepository,
      transactionRepository: transactionRepository,
      accountRepository: accountRepository,
      processor: SmsSyncProcessor(
        notificationSource: notificationSource,
        settingsRepository: settingsRepository,
        mappingRepository: mappingRepository,
        pendingSmsRepository: pendingRepository,
        transactionRepository: transactionRepository,
        accountRepository: accountRepository,
        parser: const SmsTransactionParser(
          formatDetector: BankFormatDetector(
            allowLegacyUnverifiedSenders: true,
          ),
        ),
        clock: () => baseTime,
      ),
      onLedgerChanged: refreshLedgerViews,
      clock: () => baseTime,
    );
    profileViewModel = ProfileViewModel(smsSyncCoordinator: coordinator);
  });

  tearDown(() async {
    profileViewModel.dispose();
    coordinator.dispose();
    transactionsViewModel.dispose();
    dashboardViewModel.dispose();
    accountsViewModel.dispose();
    await notificationSource.dispose();
  });

  Future<void> flushEventLoop() async {
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
  }

  test('initialize loads state and incoming notification triggers review save', () async {
    notificationSource.enqueueIncomingForSync(
      bocDebitNotification(key: 'k_init', exactFingerprint: 'fp_init'),
      emitLiveEvent: false,
    );

    await coordinator.initialize();

    expect(coordinator.isLoading, isFalse);
    expect(coordinator.isNotificationAccessEnabled, isTrue);
    expect(coordinator.areAppNotificationsEnabled, isTrue);
    expect(coordinator.pendingCount, 1);
    expect(coordinator.pendingTransactions.single.amountMinor, 270000);
    expect(profileViewModel.isSmsSyncEnabled, isTrue);
    expect(profileViewModel.smsSyncStatusBadge, 'Review');
    expect(profileViewModel.smsSyncSubtitle, 'Review mode active · 1 pending');

    // A second live incoming notification in Auto-Sync updates all ledger VMs.
    await coordinator.setSyncMode(SmsSyncMode.autoSync);
    notificationSource.enqueueIncomingForSync(
      bocDebitNotification(
        key: 'k_live_auto',
        exactFingerprint: 'fp_live_auto',
        timestamp: baseTime.add(const Duration(minutes: 10)),
        body:
            'Online Transfer Debit Rs 500.00 From A/C No XXXXXXXXXX906. '
            'Balance available Rs 5279.13 - Thank you for banking with BOC',
      ),
      emitLiveEvent: true,
    );
    await flushEventLoop();

    expect(transactionsViewModel.transactions.length, 1);
    expect(transactionsViewModel.transactions.single.amountMinor, 50000);
    expect(dashboardViewModel.transactions.length, 1);
    expect(
      accountsViewModel.accounts
          .firstWhere((Account a) => a.id == 'acc_boc')
          .balanceMinor,
      950000,
    );
    expect(profileViewModel.smsSyncStatusBadge, 'Auto');
    expect(profileViewModel.budgetMode, 'Auto-Sync');
  });

  test(
    'drainRequests wakes coordinator to drain silent native queue items',
    () async {
      await coordinator.initialize();
      await coordinator.setSyncMode(SmsSyncMode.autoSync);

      notificationSource.enqueueIncomingForSync(
        bocDebitNotification(key: 'k_drain', exactFingerprint: 'fp_drain'),
        emitLiveEvent: false,
      );
      expect(transactionsViewModel.transactions, isEmpty);

      notificationSource.emitDrainRequest();
      await flushEventLoop();

      expect(transactionsViewModel.transactions.length, 1);
      expect(transactionsViewModel.transactions.single.amountMinor, 270000);
    },
  );

  test('serializes concurrent drains and schedules follow-up pass', () async {
    await coordinator.initialize();
    await coordinator.setSyncMode(SmsSyncMode.autoSync);

    notificationSource.claimGate = Completer<void>();
    notificationSource.enqueueIncomingForSync(
      bocDebitNotification(key: 'k_seq_1', exactFingerprint: 'fp_seq_1'),
      emitLiveEvent: false,
    );

    final Future<SmsSyncCycleResult?> first = coordinator.syncPendingQueue();
    final Future<SmsSyncCycleResult?> second = coordinator.syncPendingQueue();

    // Wait until first pass reaches the claim gate.
    await Future<void>.delayed(Duration.zero);
    expect(identical(first, second), isTrue);
    expect(coordinator.isSyncing, isTrue);

    // Enqueue a second item mid-drain, triggering _resyncRequested via wakeup.
    notificationSource.enqueueIncomingForSync(
      bocDebitNotification(
        key: 'k_seq_2',
        exactFingerprint: 'fp_seq_2',
        timestamp: baseTime.add(const Duration(minutes: 10)),
        body:
            'Online Transfer Debit Rs 300.00 From A/C No XXXXXXXXXX906. '
            'Balance available Rs 5479.13 - Thank you for banking with BOC',
      ),
      emitLiveEvent: true,
    );

    notificationSource.claimGate!.complete();
    notificationSource.claimGate = null;
    await first;
    await flushEventLoop();

    expect(notificationSource.maxConcurrentClaims, 1);
    expect(coordinator.isSyncing, isFalse);
    expect(transactionsViewModel.transactions.length, 2);
    expect(
      accountsViewModel.accounts
          .firstWhere((Account a) => a.id == 'acc_boc')
          .balanceMinor,
      1000000 - 270000 - 30000,
    );
  });

  test('respects active headless sync lease without stealing queue', () async {
    await coordinator.initialize();

    final bool headlessAcquired = await notificationSource.acquireSyncLease(
      engineKind: SmsEngineKind.headless,
      ownerToken: 'worker_1',
    );
    expect(headlessAcquired, isTrue);

    notificationSource.enqueueIncomingForSync(
      bocDebitNotification(key: 'k_lease', exactFingerprint: 'fp_lease'),
      emitLiveEvent: false,
    );

    final SmsSyncCycleResult? blockedResult = await coordinator
        .syncPendingQueue();
    expect(blockedResult, isNotNull);
    expect(blockedResult!.leaseAcquired, isFalse);
    expect(coordinator.pendingCount, 0);
    expect(
      (await notificationSource.getQueueDiagnostics()).queuedIncomingCount,
      1,
    );

    await notificationSource.releaseSyncLease('worker_1');
    final SmsSyncCycleResult? resumedResult = await coordinator
        .syncPendingQueue();
    expect(resumedResult!.leaseAcquired, isTrue);
    expect(coordinator.pendingCount, 1);
  });

  test('onAppResumed consumes navigation intent, drains queue, and refreshes after background commit', () async {
    await coordinator.initialize();

    // Simulate WorkManager recording a transaction while app was backgrounded.
    await transactionRepository.recordTransaction(
      TransactionRecord(
        id: 'bg_txn_1',
        accountId: 'acc_boc',
        transactionType: TransactionDirection.debit,
        amountMinor: 125000,
        currency: 'LKR',
        bankName: 'Bank of Ceylon',
        description: 'Background Auto-Synced Txn',
        category: TransactionCategory.bills,
        occurredAt: baseTime,
        source: TransactionSource.smsAuto,
        createdAt: baseTime,
        updatedAt: baseTime,
      ),
    );
    notificationSource.setAccessEnabled(false);
    notificationSource.setPendingNavigationIntent(
      NativeNotificationNavigationIntent(
        action: SmsConfirmationActionType.review,
        transactionId: 'pending_bg_1',
        notificationId: 77,
      ),
    );

    await coordinator.onAppResumed();

    expect(coordinator.isNotificationAccessEnabled, isFalse);
    final NativeNotificationNavigationIntent? intent = coordinator
        .consumePendingNavigationIntent();
    expect(intent, isNotNull);
    expect(intent!.action, SmsConfirmationActionType.review);
    expect(intent.transactionId, 'pending_bg_1');
    expect(coordinator.consumePendingNavigationIntent(), isNull);

    // Even though native queue was empty during resume, ledger views refreshed.
    expect(transactionsViewModel.transactions.length, 1);
    expect(dashboardViewModel.transactions.length, 1);
    expect(
      accountsViewModel.accounts
          .firstWhere((Account a) => a.id == 'acc_boc')
          .balanceMinor,
      875000,
    );

    // Live confirmation review action also stores and clears navigation intent.
    notificationSource.emitConfirmationAction(
      const SmsConfirmationNotificationAction(
        action: SmsConfirmationActionType.viewDetails,
        transactionId: 'bg_txn_1',
        notificationId: 88,
      ),
    );
    await flushEventLoop();
    final NativeNotificationNavigationIntent? liveIntent = coordinator
        .consumePendingNavigationIntent();
    expect(liveIntent?.action, SmsConfirmationActionType.viewDetails);
    expect(liveIntent?.transactionId, 'bg_txn_1');
  });

  test('processes native Accept and Dismiss actions via commitPendingSmsTransaction idempotently', () async {
    await coordinator.initialize();

    // Capture two pending review transactions.
    notificationSource.enqueueIncomingForSync(
      bocDebitNotification(key: 'k_act_1', exactFingerprint: 'fp_act_1'),
    );
    notificationSource.enqueueIncomingForSync(
      bocDebitNotification(
        key: 'k_act_2',
        exactFingerprint: 'fp_act_2',
        timestamp: baseTime.add(const Duration(minutes: 10)),
        body:
            'Online Transfer Debit Rs 900.00 From A/C No XXXXXXXXXX906. '
            'Balance available Rs 4879.13 - Thank you for banking with BOC',
      ),
    );
    await flushEventLoop();
    expect(coordinator.pendingCount, 2);

    final PendingSmsTransaction firstPending = coordinator.pendingTransactions
        .firstWhere(
          (PendingSmsTransaction p) => p.exactFingerprint == 'fp_act_1',
        );
    final PendingSmsTransaction secondPending = coordinator.pendingTransactions
        .firstWhere(
          (PendingSmsTransaction p) => p.exactFingerprint == 'fp_act_2',
        );

    // Accept firstPending via native action + confirmation event.
    notificationSource.enqueueNativeActionForSync(
      NativePendingAction(
        pendingTxId: firstPending.id,
        actionType: NativeSmsActionType.accept,
        notificationId: 101,
        createdAt: baseTime,
      ),
    );
    notificationSource.emitConfirmationAction(
      SmsConfirmationNotificationAction(
        action: SmsConfirmationActionType.accept,
        transactionId: firstPending.id,
        notificationId: 101,
      ),
    );
    await flushEventLoop();

    expect(transactionsViewModel.transactions.length, 1);
    expect(
      transactionsViewModel.transactions.single.pendingSmsId,
      firstPending.id,
    );
    expect(
      accountsViewModel.accounts
          .firstWhere((Account a) => a.id == 'acc_boc')
          .balanceMinor,
      1000000 - firstPending.amountMinor,
    );

    // Replaying Accept for already-confirmed item must not double-commit.
    final Account bocAccount = accountsViewModel.accounts.firstWhere(
      (Account a) => a.id == 'acc_boc',
    );
    final bool duplicateConfirm = await coordinator.confirmPendingTransaction(
      pending: firstPending,
      account: bocAccount,
      transactionType: TransactionDirection.debit,
      amountMinor: firstPending.amountMinor,
      description: 'Duplicate retry',
      category: TransactionCategory.bills,
      occurredAt: firstPending.occurredAt,
    );
    expect(duplicateConfirm, isFalse);
    expect(transactionsViewModel.transactions.length, 1);
    expect(
      accountsViewModel.accounts
          .firstWhere((Account a) => a.id == 'acc_boc')
          .balanceMinor,
      1000000 - firstPending.amountMinor,
    );

    // Dismiss secondPending via native action without mutating ledger.
    notificationSource.enqueueNativeActionForSync(
      NativePendingAction(
        pendingTxId: secondPending.id,
        actionType: NativeSmsActionType.dismiss,
        notificationId: 102,
        createdAt: baseTime,
      ),
    );
    await coordinator.syncPendingQueue();

    expect(coordinator.pendingCount, 0);
    expect(transactionsViewModel.transactions.length, 1);
    expect(
      (await pendingRepository.getById(secondPending.id))?.status,
      PendingSmsStatus.dismissed,
    );
  });

  test('settings persistence, mapping CRUD, validation, and profile view model sync', () async {
    await coordinator.initialize();

    // Disable global sync -> ignores incoming notification & updates profile VM.
    expect(await coordinator.setSyncEnabled(false), isTrue);
    expect(profileViewModel.isSmsSyncEnabled, isFalse);
    expect(profileViewModel.smsSyncStatusBadge, 'Off');
    expect(profileViewModel.budgetMode, 'Manual');

    notificationSource.enqueueIncomingForSync(
      bocDebitNotification(key: 'k_off', exactFingerprint: 'fp_off'),
    );
    await flushEventLoop();
    expect(coordinator.pendingCount, 0);

    // Enqueue while disabled, then re-enable with Auto-Sync mode.
    await coordinator.setSyncMode(SmsSyncMode.autoSync);
    await coordinator.setBocEnabled(true);
    await coordinator.setShowPostRecordAlerts(false);
    await coordinator.setMinAutoSyncConfidence(0.85);
    await coordinator.setRawSmsRetentionDays(14);
    expect(await coordinator.setRawSmsRetentionDays(-1), isFalse);
    expect(coordinator.errorMessage, isNotNull);
    coordinator.clearError();
    expect(coordinator.errorMessage, isNull);

    notificationSource.enqueueIncomingForSync(
      bocDebitNotification(key: 'k_re_enable', exactFingerprint: 'fp_on'),
      emitLiveEvent: false,
    );
    expect(await coordinator.setSyncEnabled(true), isTrue);
    await flushEventLoop();
    expect(transactionsViewModel.transactions.length, 1);

    final SmsSyncSettings persisted = await settingsRepository.getSettings();
    expect(persisted.isEnabled, isTrue);
    expect(persisted.syncMode, SmsSyncMode.autoSync);
    expect(persisted.showPostRecordAlerts, isFalse);
    expect(persisted.minAutoSyncConfidence, 0.85);
    expect(persisted.rawSmsRetentionDays, 14);

    // Mapping CRUD operations.
    expect(
      await coordinator.upsertAccountMapping(
        bankFormat: 'commercialBank',
        accountReference: 'acct *4401',
        accountId: 'acc_commercial',
        allowAutoSync: true,
      ),
      isTrue,
    );
    expect(coordinator.mappings.length, 2);
    final SmsAccountMapping added = coordinator.mappings.firstWhere(
      (SmsAccountMapping m) => m.accountId == 'acc_commercial',
    );
    expect(added.accountReferenceNormalized, 'ACCT*4401');

    expect(
      await coordinator.upsertAccountMapping(
        bankFormat: ' ',
        accountId: 'acc_commercial',
      ),
      isFalse,
    );
    coordinator.clearError();

    expect(await coordinator.deleteAccountMapping(added.id), isTrue);
    expect(coordinator.mappings.length, 1);
  });

  test('preserves failed items on error and recovers cleanly via retryFailedQueueItems', () async {
    final _FlakyPendingSmsRepository flakyPending = _FlakyPendingSmsRepository(
      pendingRepository,
    );
    final SmsSyncCoordinator flakyCoordinator = SmsSyncCoordinator(
      notificationSource: notificationSource,
      settingsRepository: settingsRepository,
      mappingRepository: mappingRepository,
      pendingSmsRepository: flakyPending,
      transactionRepository: transactionRepository,
      accountRepository: accountRepository,
      processor: SmsSyncProcessor(
        notificationSource: notificationSource,
        settingsRepository: settingsRepository,
        mappingRepository: mappingRepository,
        pendingSmsRepository: flakyPending,
        transactionRepository: transactionRepository,
        accountRepository: accountRepository,
        parser: const SmsTransactionParser(
          formatDetector: BankFormatDetector(
            allowLegacyUnverifiedSenders: true,
          ),
        ),
        clock: () => baseTime,
      ),
      onLedgerChanged: refreshLedgerViews,
      clock: () => baseTime,
    );
    addTearDown(flakyCoordinator.dispose);

    await flakyCoordinator.initialize();
    flakyPending.failInserts = true;

    notificationSource.enqueueIncomingForSync(
      bocDebitNotification(key: 'k_fail', exactFingerprint: 'fp_fail'),
      emitLiveEvent: false,
    );

    // Exhaust 3 failure attempts so native queue moves item to 'failed'.
    await flakyCoordinator.syncPendingQueue();
    await flakyCoordinator.syncPendingQueue();
    await flakyCoordinator.syncPendingQueue();

    final NativeQueueDiagnostics failedDiag = await notificationSource
        .getQueueDiagnostics();
    expect(failedDiag.failedIncomingCount, 1);
    expect(flakyCoordinator.queueDiagnostics.failedIncomingCount, 1);
    expect(flakyCoordinator.pendingCount, 0);

    // Recover persistence and retry failed queue items.
    flakyPending.failInserts = false;
    final int resetCount = await flakyCoordinator.retryFailedQueueItems();
    expect(resetCount, 1);
    expect(flakyCoordinator.queueDiagnostics.failedIncomingCount, 0);
    expect(flakyCoordinator.pendingCount, 1);
    expect(flakyCoordinator.pendingTransactions.single.amountMinor, 270000);
  });

  test(
    'prevents duplicate transaction recording across foreground events',
    () async {
      await coordinator.initialize();
      await coordinator.setSyncMode(SmsSyncMode.autoSync);

      notificationSource.enqueueIncomingForSync(
        bocDebitNotification(key: 'k_dup_1', exactFingerprint: 'fp_dup_1'),
      );
      await flushEventLoop();
      expect(transactionsViewModel.transactions.length, 1);

      // Fuzzy duplicate within 5-minute window arrives with a different key.
      notificationSource.enqueueIncomingForSync(
        bocDebitNotification(
          key: 'k_dup_2',
          exactFingerprint: 'fp_dup_2',
          timestamp: baseTime.add(const Duration(minutes: 2)),
        ),
      );
      await flushEventLoop();

      // Auto-Sync must NOT record the possible duplicate automatically.
      expect(transactionsViewModel.transactions.length, 1);
      expect(coordinator.pendingCount, 1);
      expect(
        coordinator.pendingTransactions.single.isPossibleDuplicate,
        isTrue,
      );
      expect(
        accountsViewModel.accounts
            .firstWhere((Account a) => a.id == 'acc_boc')
            .balanceMinor,
        1000000 - 270000,
      );
    },
  );

  test('confirmPendingTransaction enforces matching currency and valid targetStatus', () async {
    await accountRepository.addAccount(
      const Account(
        id: 'acc_usd',
        name: 'Global Travel USD',
        subtitle: 'Card •••• 9912',
        color: Color(0xFF2563EB),
        balanceMinor: 50000, // USD 500.00
        currency: Currency.usd,
      ),
    );
    await accountsViewModel.loadAccounts();

    await coordinator.initialize();
    notificationSource.enqueueIncomingForSync(
      bocDebitNotification(key: 'k_curr_1', exactFingerprint: 'fp_curr_1'),
    );
    await flushEventLoop();
    expect(coordinator.pendingCount, 1);

    final PendingSmsTransaction lkrPending =
        coordinator.pendingTransactions.single;
    final Account usdAccount = accountsViewModel.accounts.firstWhere(
      (Account a) => a.id == 'acc_usd',
    );
    final Account lkrAccount = accountsViewModel.accounts.firstWhere(
      (Account a) => a.id == 'acc_boc',
    );

    // Mismatching currency (LKR pending confirmed against USD account) fails cleanly.
    final bool mismatched = await coordinator.confirmPendingTransaction(
      pending: lkrPending,
      account: usdAccount,
      transactionType: TransactionDirection.debit,
      amountMinor: lkrPending.amountMinor,
      description: 'Currency mismatch attempt',
      category: TransactionCategory.bills,
      occurredAt: lkrPending.occurredAt,
    );
    expect(mismatched, isFalse);
    expect(
      coordinator.errorMessage,
      contains('does not match SMS currency LKR'),
    );
    expect(coordinator.pendingCount, 1);
    expect(transactionsViewModel.transactions, isEmpty);
    expect(
      (await accountRepository.getAccountById('acc_usd'))!.balanceMinor,
      50000,
    );

    // Unsupported targetStatus (pending / dismissed) fails cleanly without mutating state.
    for (final PendingSmsStatus invalidStatus in [
      PendingSmsStatus.pending,
      PendingSmsStatus.dismissed,
    ]) {
      final bool badStatus = await coordinator.confirmPendingTransaction(
        pending: lkrPending,
        account: lkrAccount,
        transactionType: TransactionDirection.debit,
        amountMinor: lkrPending.amountMinor,
        description: 'Invalid status attempt',
        category: TransactionCategory.bills,
        occurredAt: lkrPending.occurredAt,
        targetStatus: invalidStatus,
      );
      expect(badStatus, isFalse);
      expect(coordinator.errorMessage, isNotNull);
      expect(coordinator.pendingCount, 1);
      expect(transactionsViewModel.transactions, isEmpty);
    }

    // Matching LKR currency succeeds atomically and clears error state.
    final bool matched = await coordinator.confirmPendingTransaction(
      pending: lkrPending,
      account: lkrAccount,
      transactionType: TransactionDirection.debit,
      amountMinor: lkrPending.amountMinor,
      description: 'Confirmed BOC Debit',
      category: TransactionCategory.bills,
      occurredAt: lkrPending.occurredAt,
    );
    expect(matched, isTrue);
    expect(coordinator.errorMessage, isNull);
    expect(coordinator.pendingCount, 0);
    expect(transactionsViewModel.transactions, hasLength(1));
    expect(transactionsViewModel.transactions.single.currency, 'LKR');
    expect(
      accountsViewModel.accounts
          .firstWhere((Account a) => a.id == 'acc_boc')
          .balanceMinor,
      1000000 - lkrPending.amountMinor,
    );
  });

  test('prevents Auto-Sync when a matching manual transaction already exists before SMS arrives', () async {
    await coordinator.initialize();
    await coordinator.setSyncMode(SmsSyncMode.autoSync);

    final Account bocAccount = accountsViewModel.accounts.firstWhere(
      (Account a) => a.id == 'acc_boc',
    );

    // Create a manual transaction via TransactionsViewModel first.
    final bool addedManual = await transactionsViewModel.addTransaction(
      account: bocAccount,
      transactionType: TransactionDirection.debit,
      amountMinor: 270000,
      description: 'Manual BOC Debit',
      category: TransactionCategory.bills,
      occurredAt: baseTime.subtract(const Duration(minutes: 3)),
    );
    expect(addedManual, isTrue);
    expect(transactionsViewModel.transactions, hasLength(1));
    final String manualId = transactionsViewModel.transactions.single.id;

    // Matching Auto-Sync SMS arrives within 5-minute window -> held as possible duplicate.
    notificationSource.enqueueIncomingForSync(
      bocDebitNotification(
        key: 'k_man_coord',
        exactFingerprint: 'fp_man_coord',
      ),
    );
    await flushEventLoop();

    expect(transactionsViewModel.transactions, hasLength(1));
    expect(coordinator.pendingCount, 1);
    expect(coordinator.pendingTransactions.single.isPossibleDuplicate, isTrue);
    expect(
      coordinator.pendingTransactions.single.possibleDuplicateOfId,
      manualId,
    );
    expect(
      accountsViewModel.accounts
          .firstWhere((Account a) => a.id == 'acc_boc')
          .balanceMinor,
      1000000 - 270000,
    );
  });

  test('confirmPendingTransaction propagates provenance and notificationReceivedAt to ledger record', () async {
    await coordinator.initialize();
    final DateTime notifTime = baseTime.add(const Duration(seconds: 45));
    final DateTime txnTime = baseTime;
    final PendingSmsTransaction item = PendingSmsTransaction(
      id: 'psms_prov_coord',
      exactFingerprint: 'fp_prov_coord',
      notificationKey: 'k_prov_coord',
      sender: 'BOC',
      bankFormat: SmsBankFormat.bankOfCeylon.name,
      bankName: SmsBankFormat.bankOfCeylon.bankName,
      transactionType: 'debit',
      amountMinor: 35000,
      currency: 'LKR',
      description: 'Dialog Bill',
      occurredAt: txnTime,
      confidence: 0.95,
      matchedAccountId: 'acc_boc',
      matchConfidence: AccountMatchConfidence.exactMapping,
      parsingSource: SmsParsingSource.learnedTemplate,
      templateId: 'tpl_boc_1',
      templateVersion: 3,
      notificationReceivedAt: notifTime,
      createdAt: notifTime,
    );
    await pendingRepository.insertIfAbsent(item);

    final Account bocAccount = accountsViewModel.accounts.firstWhere(
      (Account a) => a.id == 'acc_boc',
    );
    final bool confirmed = await coordinator.confirmPendingTransaction(
      pending: item,
      account: bocAccount,
      transactionType: TransactionDirection.debit,
      amountMinor: 35000,
      description: 'Dialog Bill',
      category: TransactionCategory.bills,
      occurredAt: txnTime,
    );
    expect(confirmed, isTrue);
    final TransactionRecord recorded =
        transactionsViewModel.transactions.single;
    expect(recorded.parsingSource, SmsParsingSource.learnedTemplate);
    expect(recorded.templateId, 'tpl_boc_1');
    expect(recorded.templateVersion, 3);
    expect(recorded.notificationReceivedAt, notifTime);
    expect(recorded.occurredAt, txnTime);
  });

  test('onAppResumed drains eligible due deferred records cleanly', () async {
    final InMemoryDeferredSmsRepository
    deferredRepo = InMemoryDeferredSmsRepository(
      initial: [
        DeferredSmsInterpretation(
          id: 'def_resume_boc',
          idempotencyFingerprint: 'fp_def_resume_boc',
          originalSender: 'BOC',
          normalizedSender: 'BOC',
          originalBody:
              'Online Transfer Debit Rs 1500.00 From A/C No XXXXXXXXXX906. '
              'Balance available Rs 8500.00 - Thank you for banking with BOC',
          normalizedBody:
              'Online Transfer Debit Rs 1500.00 From A/C No XXXXXXXXXX906. '
              'Balance available Rs 8500.00 - Thank you for banking with BOC',
          notificationReceivedAt: baseTime,
          bankFormat: SmsBankFormat.bankOfCeylon.name,
          senderTrustStatus: 'legacy_unverified',
          processingStatus: DeferredSmsProcessingStatus.deferred,
          deferralReason: 'unrecognized_trusted_bank_template',
          nextRetryAt: baseTime.subtract(const Duration(minutes: 1)),
          createdAt: baseTime.subtract(const Duration(minutes: 10)),
          updatedAt: baseTime.subtract(const Duration(minutes: 10)),
          expiresAt: baseTime.add(const Duration(days: 30)),
        ),
      ],
    );

    final SmsSyncCoordinator resumeCoordinator = SmsSyncCoordinator(
      notificationSource: notificationSource,
      settingsRepository: settingsRepository,
      mappingRepository: mappingRepository,
      pendingSmsRepository: pendingRepository,
      transactionRepository: transactionRepository,
      accountRepository: accountRepository,
      deferredSmsRepository: deferredRepo,
      processor: SmsSyncProcessor(
        notificationSource: notificationSource,
        settingsRepository: settingsRepository,
        mappingRepository: mappingRepository,
        pendingSmsRepository: pendingRepository,
        transactionRepository: transactionRepository,
        accountRepository: accountRepository,
        deferredSmsRepository: deferredRepo,
        parser: const SmsTransactionParser(
          formatDetector: BankFormatDetector(
            allowLegacyUnverifiedSenders: true,
          ),
        ),
        clock: () => baseTime,
      ),
      onLedgerChanged: refreshLedgerViews,
      clock: () => baseTime,
    );
    addTearDown(resumeCoordinator.dispose);

    await resumeCoordinator.initialize();
    await resumeCoordinator.onAppResumed();

    expect(resumeCoordinator.pendingCount, 1);
    expect(resumeCoordinator.pendingTransactions.single.amountMinor, 150000);
    final DeferredSmsInterpretation? resolved = await deferredRepo.getById(
      'def_resume_boc',
    );
    expect(resolved?.processingStatus, DeferredSmsProcessingStatus.resolved);
  });
}
