import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:finance_app/data/database/app_database.dart';
import 'package:finance_app/data/repositories/account_repository.dart';
import 'package:finance_app/data/repositories/pending_sms_repository.dart';
import 'package:finance_app/data/repositories/sms_account_mapping_repository.dart';
import 'package:finance_app/data/repositories/sms_sync_settings_repository.dart';
import 'package:finance_app/data/repositories/transaction_repository.dart';
import 'package:finance_app/domain/models/account.dart';
import 'package:finance_app/domain/models/currency.dart';
import 'package:finance_app/domain/models/pending_sms_transaction.dart';
import 'package:finance_app/domain/models/sms_account_mapping.dart';
import 'package:finance_app/domain/models/sms_sync_settings.dart';
import 'package:finance_app/domain/models/transaction_record.dart';
import 'package:finance_app/sms_parser/domain/models/incoming_sms_notification.dart';
import 'package:finance_app/sms_parser/domain/models/sms_bank_format.dart';
import 'package:finance_app/sms_parser/domain/services/bank_format_detector.dart';
import 'package:finance_app/sms_parser/domain/services/sms_notification_source.dart';
import 'package:finance_app/sms_parser/domain/services/sms_sync_processor.dart';
import 'package:finance_app/sms_parser/domain/services/sms_transaction_parser.dart';
import 'package:finance_app/sms_parser/domain/services/trusted_bank_sender_registry.dart';
import 'package:finance_app/ui/features/sms_sync/view_models/sms_sync_coordinator.dart';

class _FlakyTransactionRepository implements TransactionRepository {
  _FlakyTransactionRepository(this._delegate);

  final TransactionRepository _delegate;
  bool failNextCommit = false;

  @override
  Future<bool> commitPendingSmsTransaction({
    required String pendingSmsId,
    required PendingSmsStatus targetStatus,
    required TransactionRecord record,
  }) async {
    if (failNextCommit) {
      failNextCommit = false;
      throw StateError('Simulated Drift write failure');
    }
    return _delegate.commitPendingSmsTransaction(
      pendingSmsId: pendingSmsId,
      targetStatus: targetStatus,
      record: record,
    );
  }

  @override
  Future<void> deleteTransaction(String id) => _delegate.deleteTransaction(id);

  @override
  Future<TransactionRecord?> getById(String id) => _delegate.getById(id);

  @override
  Future<List<TransactionRecord>> getTransactions({
    String? accountId,
    int? limit,
  }) => _delegate.getTransactions(accountId: accountId, limit: limit);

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

  @override
  Future<void> recordTransaction(TransactionRecord record) =>
      _delegate.recordTransaction(record);

  @override
  Future<void> updateTransaction(TransactionRecord updated) =>
      _delegate.updateTransaction(updated);
}

void main() {
  final DateTime baseTime = DateTime(2026, 12, 23, 9, 0);

  const Account bocAccount = Account(
    id: 'acc_boc_sav',
    name: 'Bank of Ceylon',
    subtitle: 'Savings •••• 0906',
    color: Color(0xFFD97706),
    balanceMinor: 1000000,
    currency: Currency.lkr,
  );

  final TrustedBankSenderRegistry verifiedRegistry =
      TrustedBankSenderRegistry.fromEntries(
        entries: const [
          TrustedSenderAliasEntry(
            bankFormat: SmsBankFormat.bankOfCeylon,
            alias: 'BOC',
            verificationStatus: SenderAliasVerificationStatus.verified,
            verificationEvidence: 'auto-sync-alerts-test',
            verificationNote: 'Test verified BOC sender.',
            allowedPackageNames: {'com.google.android.apps.messaging'},
          ),
        ],
      );

  Future<
    ({
      AppDatabase db,
      DriftAccountRepository accounts,
      DriftPendingSmsRepository pending,
      _FlakyTransactionRepository txRepo,
      DriftSmsSyncSettingsRepository settings,
      DriftSmsAccountMappingRepository mappings,
      FakeSmsNotificationSource source,
      SmsSyncProcessor processor,
    })
  >
  createHarness({
    required SmsSyncMode mode,
    required bool showPostRecordAlerts,
    SmsTransactionParser? parser,
    DateTime Function()? clock,
  }) async {
    final DateTime Function() effectiveClock = clock ?? () => baseTime;
    final AppDatabase db = AppDatabase(NativeDatabase.memory(), false);
    final DriftAccountRepository accounts = DriftAccountRepository(
      database: db,
    );
    final DriftPendingSmsRepository pending = DriftPendingSmsRepository(
      database: db,
    );
    final _FlakyTransactionRepository txRepo = _FlakyTransactionRepository(
      DriftTransactionRepository(database: db),
    );
    final DriftSmsSyncSettingsRepository settings =
        DriftSmsSyncSettingsRepository(database: db);
    final DriftSmsAccountMappingRepository mappings =
        DriftSmsAccountMappingRepository(database: db);

    await accounts.addAccount(bocAccount);
    await mappings.upsertMapping(
      SmsAccountMapping(
        id: 'map_boc_auto',
        bankFormat: SmsBankFormat.bankOfCeylon.name,
        accountId: bocAccount.id,
        allowAutoSync: true,
        createdAt: baseTime,
      ),
    );
    await settings.saveSettings(
      SmsSyncSettings(
        isEnabled: true,
        syncMode: mode,
        bocEnabled: true,
        showPostRecordAlerts: showPostRecordAlerts,
        updatedAt: baseTime,
      ),
    );

    final FakeSmsNotificationSource source = FakeSmsNotificationSource(
      deduplicateProcessedFingerprints: true,
      clock: effectiveClock,
    );
    final SmsSyncProcessor processor = SmsSyncProcessor(
      notificationSource: source,
      settingsRepository: settings,
      mappingRepository: mappings,
      pendingSmsRepository: pending,
      transactionRepository: txRepo,
      accountRepository: accounts,
      parser:
          parser ??
          SmsTransactionParser(
            isReleaseBuild: true,
            formatDetector: BankFormatDetector(
              senderRegistry: verifiedRegistry,
            ),
          ),
      clock: effectiveClock,
    );

    return (
      db: db,
      accounts: accounts,
      pending: pending,
      txRepo: txRepo,
      settings: settings,
      mappings: mappings,
      source: source,
      processor: processor,
    );
  }

  IncomingSmsNotification bocDebit({
    required String key,
    required String fp,
    String balance = '7300.00',
    String sender = 'BOC',
    DateTime? at,
  }) {
    return IncomingSmsNotification(
      notificationKey: key,
      packageName: 'com.google.android.apps.messaging',
      sender: sender,
      body:
          'Online Transfer Debit Rs 2700.00 From A/C No XXXXXXXXXX906. '
          'Balance available Rs $balance - Thank you for banking with BOC',
      receivedAt: at ?? baseTime,
      exactFingerprint: fp,
    );
  }

  group('Auto-Sync Processing & Transaction Added Notifications', () {
    test('Review First mode with alerts ON and OFF queues to Pending SMS Review and never auto-records or posts Transaction Added alert', () async {
      for (final bool alertsOn in [true, false]) {
        final h = await createHarness(
          mode: SmsSyncMode.review,
          showPostRecordAlerts: alertsOn,
        );
        addTearDown(() async {
          h.source.dispose();
          await h.db.close();
        });

        h.source.enqueueIncomingForSync(
          bocDebit(key: 'nk_rev_$alertsOn', fp: 'fp_rev_$alertsOn'),
        );

        final SmsSyncCycleResult res = await h.processor.processPendingQueue(
          engineKind: SmsEngineKind.main,
          ownerToken: 'rev_$alertsOn',
        );

        expect(res.autoRecorded, 0);
        expect(res.pendingSaved, 1);
        expect(await h.txRepo.getTransactions(), isEmpty);
        expect(
          (await h.accounts.getAccountById(bocAccount.id))!.balanceMinor,
          1000000,
        );
        expect(h.source.shownAddedNotifications, isEmpty);
        expect(h.source.shownConfirmationNotifications, hasLength(1));
      }
    });

    test('Auto-Sync with alerts ON persists transaction, updates balance once, and posts privacy-safe Transaction Added notification with bank, direction, and amount', () async {
      final h = await createHarness(
        mode: SmsSyncMode.autoSync,
        showPostRecordAlerts: true,
      );
      addTearDown(() async {
        h.source.dispose();
        await h.db.close();
      });

      h.source.enqueueIncomingForSync(
        bocDebit(key: 'nk_auto_on', fp: 'fp_auto_on'),
      );

      final SmsSyncCycleResult res = await h.processor.processPendingQueue(
        engineKind: SmsEngineKind.main,
        ownerToken: 'auto_on',
      );

      expect(res.autoRecorded, 1);
      expect(await h.txRepo.getTransactions(), hasLength(1));
      expect(
        (await h.accounts.getAccountById(bocAccount.id))!.balanceMinor,
        1000000 - 270000,
      );
      expect(h.source.shownConfirmationNotifications, isEmpty);
      expect(h.source.shownAddedNotifications, hasLength(1));

      final added = h.source.shownAddedNotifications.single;
      expect(added.title, 'Dhare – Transaction Added');
      expect(added.body, contains('Bank of Ceylon (BOC)'));
      expect(added.body, contains('Debit'));
      expect(added.body, contains('-LKR 2,700.00'));
      // Must not expose sensitive account numbers or references.
      expect(added.body, isNot(contains('XXXXXXXXXX906')));
      expect(added.body, isNot(contains('0906')));
    });

    test('Auto-Sync with alerts OFF still auto-persists and updates balance without posting any Transaction Added notification', () async {
      final h = await createHarness(
        mode: SmsSyncMode.autoSync,
        showPostRecordAlerts: false,
      );
      addTearDown(() async {
        h.source.dispose();
        await h.db.close();
      });

      h.source.enqueueIncomingForSync(
        bocDebit(key: 'nk_auto_off', fp: 'fp_auto_off'),
      );

      final SmsSyncCycleResult res = await h.processor.processPendingQueue(
        engineKind: SmsEngineKind.main,
        ownerToken: 'auto_off',
      );

      expect(res.autoRecorded, 1);
      expect(await h.txRepo.getTransactions(), hasLength(1));
      expect(
        (await h.accounts.getAccountById(bocAccount.id))!.balanceMinor,
        1000000 - 270000,
      );
      expect(h.source.shownAddedNotifications, isEmpty);
      expect(h.source.shownConfirmationNotifications, isEmpty);
    });

    test('duplicates suppress both balance updates and Transaction Added notifications', () async {
      final h = await createHarness(
        mode: SmsSyncMode.autoSync,
        showPostRecordAlerts: true,
      );
      addTearDown(() async {
        h.source.dispose();
        await h.db.close();
      });

      h.source.enqueueIncomingForSync(
        bocDebit(key: 'nk_dup_1', fp: 'fp_dup_1', balance: '7300.00'),
      );
      // Duplicate with different fingerprint and unchanged resulting balance.
      h.source.enqueueIncomingForSync(
        bocDebit(
          key: 'nk_dup_2',
          fp: 'fp_dup_2',
          balance: '7300.00',
          at: baseTime.add(const Duration(minutes: 15)),
        ),
      );

      final SmsSyncCycleResult res = await h.processor.processPendingQueue(
        engineKind: SmsEngineKind.main,
        ownerToken: 'dup_suppress',
      );

      expect(res.autoRecorded, 1);
      expect(res.duplicatesFlagged, 1);
      expect(await h.txRepo.getTransactions(), hasLength(1));
      expect(
        (await h.accounts.getAccountById(bocAccount.id))!.balanceMinor,
        1000000 - 270000,
      );
      expect(h.source.shownAddedNotifications, hasLength(1));
    });

    test('failed database persistence suppresses notification, and retry recovers cleanly with exactly one commit and one notification', () async {
      DateTime now = baseTime;
      final h = await createHarness(
        mode: SmsSyncMode.autoSync,
        showPostRecordAlerts: true,
        clock: () => now,
      );
      addTearDown(() async {
        h.source.dispose();
        await h.db.close();
      });

      h.txRepo.failNextCommit = true;
      h.source.enqueueIncomingForSync(
        bocDebit(key: 'nk_retry_1', fp: 'fp_retry_1'),
      );

      // Attempt 1: DB write fails -> NO ledger write, NO balance update, NO notification.
      final SmsSyncCycleResult failedCycle = await h.processor
          .processPendingQueue(
            engineKind: SmsEngineKind.main,
            ownerToken: 'retry_fail',
          );
      expect(failedCycle.failedCount, 1);
      expect(failedCycle.autoRecorded, 0);
      expect(await h.txRepo.getTransactions(), isEmpty);
      expect(
        (await h.accounts.getAccountById(bocAccount.id))!.balanceMinor,
        1000000,
      );
      expect(h.source.shownAddedNotifications, isEmpty);

      // Attempt 2: Advance past native retry backoff -> recovers cleanly, commits once, notifies once.
      now = now.add(const Duration(minutes: 5));
      final SmsSyncCycleResult recoveredCycle = await h.processor
          .processPendingQueue(
            engineKind: SmsEngineKind.main,
            ownerToken: 'retry_recover',
          );
      expect(recoveredCycle.autoRecorded, 1);
      expect(recoveredCycle.failedCount, 0);
      expect(await h.txRepo.getTransactions(), hasLength(1));
      expect(
        (await h.accounts.getAccountById(bocAccount.id))!.balanceMinor,
        1000000 - 270000,
      );
      expect(h.source.shownAddedNotifications, hasLength(1));

      // Attempt 3: Redelivery of same fingerprint after recovery -> skipped, no second alert.
      h.source.enqueueIncomingForSync(
        bocDebit(key: 'nk_retry_1_redeliv', fp: 'fp_retry_1'),
      );
      final SmsSyncCycleResult redelivCycle = await h.processor
          .processPendingQueue(
            engineKind: SmsEngineKind.main,
            ownerToken: 'retry_redeliv',
          );
      expect(redelivCycle.autoRecorded, 0);
      expect(await h.txRepo.getTransactions(), hasLength(1));
      expect(
        (await h.accounts.getAccountById(bocAccount.id))!.balanceMinor,
        1000000 - 270000,
      );
      expect(h.source.shownAddedNotifications, hasLength(1));
    });

    test('unverified sender and unsupported bank never Auto-Sync or post Transaction Added notifications', () async {
      final h = await createHarness(
        mode: SmsSyncMode.autoSync,
        showPostRecordAlerts: true,
        // Explicit unverified observed-only registry to verify that unverified
        // senders and unknown banks never Auto-Sync.
        parser: const SmsTransactionParser(
          isReleaseBuild: true,
          formatDetector: BankFormatDetector(
            senderRegistry: TrustedBankSenderRegistry.fromEntries(
              entries: <TrustedSenderAliasEntry>[],
              observedCandidates: <BankSenderCandidateEntry>[
                BankSenderCandidateEntry(
                  bankFormat: SmsBankFormat.bankOfCeylon,
                  alias: 'BOC',
                ),
              ],
            ),
          ),
        ),
      );
      addTearDown(() async {
        h.source.dispose();
        await h.db.close();
      });

      // 1. Unverified observed BOC sender -> Review First only, no Auto-Sync, no Added alert.
      h.source.enqueueIncomingForSync(
        bocDebit(key: 'nk_unver_boc', fp: 'fp_unver_boc', sender: 'BOC'),
      );
      // 2. Unsupported bank / unknown sender -> rejected, no Auto-Sync, no Added alert.
      h.source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_unsup',
          packageName: 'com.google.android.apps.messaging',
          sender: 'UNKNOWNBANK',
          body: 'Your account was debited LKR 5,000.00 at Shop.',
          receivedAt: baseTime,
          exactFingerprint: 'fp_unsup',
        ),
      );

      final SmsSyncCycleResult res = await h.processor.processPendingQueue(
        engineKind: SmsEngineKind.main,
        ownerToken: 'safety_guards',
      );

      expect(res.autoRecorded, 0);
      expect(res.pendingSaved, 1);
      expect(res.incomingRejected, 1);
      expect(await h.txRepo.getTransactions(), isEmpty);
      expect(
        (await h.accounts.getAccountById(bocAccount.id))!.balanceMinor,
        1000000,
      );
      expect(h.source.shownAddedNotifications, isEmpty);
    });

    test('end-to-end coordinator mode propagation: Review First vs Auto-Sync (Alert ON/OFF) vs Auto-Sync with unverified sender', () async {
      final AppDatabase db = AppDatabase(NativeDatabase.memory(), false);
      final DriftAccountRepository accounts = DriftAccountRepository(
        database: db,
      );
      final DriftPendingSmsRepository pending = DriftPendingSmsRepository(
        database: db,
      );
      final DriftTransactionRepository txRepo = DriftTransactionRepository(
        database: db,
      );
      final DriftSmsSyncSettingsRepository settings =
          DriftSmsSyncSettingsRepository(database: db);
      final DriftSmsAccountMappingRepository mappings =
          DriftSmsAccountMappingRepository(database: db);
      final FakeSmsNotificationSource source = FakeSmsNotificationSource(
        deduplicateProcessedFingerprints: true,
        clock: () => baseTime,
      );
      final SmsSyncProcessor verifiedProcessor = SmsSyncProcessor(
        notificationSource: source,
        settingsRepository: settings,
        mappingRepository: mappings,
        pendingSmsRepository: pending,
        transactionRepository: txRepo,
        accountRepository: accounts,
        parser: SmsTransactionParser(
          isReleaseBuild: true,
          formatDetector: BankFormatDetector(senderRegistry: verifiedRegistry),
        ),
        clock: () => baseTime,
      );
      final SmsSyncCoordinator coordinator = SmsSyncCoordinator(
        notificationSource: source,
        settingsRepository: settings,
        mappingRepository: mappings,
        pendingSmsRepository: pending,
        transactionRepository: txRepo,
        accountRepository: accounts,
        processor: verifiedProcessor,
        clock: () => baseTime,
      );
      addTearDown(() async {
        coordinator.dispose();
        source.dispose();
        await db.close();
      });

      await coordinator.initialize();
      await coordinator.setSyncEnabled(true);
      await coordinator.setSyncMode(SmsSyncMode.review);
      await coordinator.setShowPostRecordAlerts(true);

      // User adds BOC Savings via NewUI Monitored Banks (allowAutoSync defaults to false,
      // and no separate BOC account exists in account_entries).
      expect(
        await coordinator.upsertAccountMapping(
          bankFormat: SmsBankFormat.bankOfCeylon.name,
          targetAccountType: 'savings',
        ),
        isTrue,
      );
      expect(coordinator.mappings.single.allowAutoSync, isFalse);

      // 1. Review First: creates Pending Review item + Review First notification; no ledger commit.
      source.enqueueIncomingForSync(
        bocDebit(key: 'nk_e2e_rev', fp: 'fp_e2e_rev', balance: '9000.00'),
      );
      await coordinator.syncPendingQueue();
      expect(coordinator.pendingCount, 1);
      expect(await txRepo.getTransactions(), isEmpty);
      expect(source.shownConfirmationNotifications, hasLength(1));
      expect(source.shownAddedNotifications, isEmpty);

      // Dismiss the review item before testing Auto-Sync.
      await coordinator.dismissPendingTransaction(
        coordinator.pendingTransactions.single.id,
      );
      expect(coordinator.pendingCount, 0);

      // 2. Switch to Auto-Sync + Alert ON: propagates allowAutoSync to monitored bank,
      //    auto-commits verified SMS with ZERO pending review items, ZERO Review First
      //    notifications, and ONE Transaction Added notification.
      await coordinator.setSyncMode(SmsSyncMode.autoSync);
      expect(coordinator.mappings.single.allowAutoSync, isTrue);

      source.enqueueIncomingForSync(
        bocDebit(
          key: 'nk_e2e_auto_on',
          fp: 'fp_e2e_auto_on',
          balance: '6300.00',
        ),
      );
      await coordinator.syncPendingQueue();
      expect(coordinator.pendingCount, 0);
      expect(await txRepo.getTransactions(), hasLength(1));
      expect(source.shownConfirmationNotifications, hasLength(1));
      expect(source.shownAddedNotifications, hasLength(1));
      expect(
        (await accounts.getAccountById('acc_sms_bankOfCeylon_savings_lkr'))!
            .balanceMinor,
        -270000,
      );

      // 3. Auto-Sync + Alert OFF: auto-commits verified SMS with ZERO new notifications.
      await coordinator.setShowPostRecordAlerts(false);
      source.enqueueIncomingForSync(
        bocDebit(
          key: 'nk_e2e_auto_off',
          fp: 'fp_e2e_auto_off',
          balance: '3600.00',
        ),
      );
      await coordinator.syncPendingQueue();
      expect(coordinator.pendingCount, 0);
      expect(await txRepo.getTransactions(), hasLength(2));
      expect(source.shownConfirmationNotifications, hasLength(1));
      expect(source.shownAddedNotifications, hasLength(1));
      expect(
        (await accounts.getAccountById('acc_sms_bankOfCeylon_savings_lkr'))!
            .balanceMinor,
        -540000,
      );

      // 4. Auto-Sync + unverified sender: safety hold ->
      //    Pending SMS Review, NOT automatic commit, and ZERO Transaction Added alerts.
      final SmsSyncProcessor unverifiedProcessor = SmsSyncProcessor(
        notificationSource: source,
        settingsRepository: settings,
        mappingRepository: mappings,
        pendingSmsRepository: pending,
        transactionRepository: txRepo,
        accountRepository: accounts,
        parser: const SmsTransactionParser(
          isReleaseBuild: true,
          formatDetector: BankFormatDetector(
            senderRegistry: TrustedBankSenderRegistry.fromEntries(
              entries: <TrustedSenderAliasEntry>[],
              observedCandidates: <BankSenderCandidateEntry>[
                BankSenderCandidateEntry(
                  bankFormat: SmsBankFormat.bankOfCeylon,
                  alias: 'BOC',
                ),
              ],
            ),
          ),
        ),
        clock: () => baseTime,
      );
      await coordinator.setShowPostRecordAlerts(true);
      source.enqueueIncomingForSync(
        bocDebit(key: 'nk_e2e_unver', fp: 'fp_e2e_unver', balance: '900.00'),
      );
      final SmsSyncCycleResult unverRes = await unverifiedProcessor
          .processPendingQueue(
            engineKind: SmsEngineKind.main,
            ownerToken: 'e2e_unver',
          );
      expect(unverRes.autoRecorded, 0);
      expect(unverRes.pendingSaved, 1);
      expect(await txRepo.getTransactions(), hasLength(2));
      expect(source.shownAddedNotifications, hasLength(1));
      expect(source.shownConfirmationNotifications, hasLength(2));
    });

    test('repeated mode toggling stays consistent, Review First immediately stops background Auto-Sync, existing account takes priority, and same-batch Auto-Sync creates no duplicate accounts', () async {
      final AppDatabase db = AppDatabase(NativeDatabase.memory(), false);
      final DriftAccountRepository accounts = DriftAccountRepository(
        database: db,
      );
      final DriftPendingSmsRepository pending = DriftPendingSmsRepository(
        database: db,
      );
      final DriftTransactionRepository txRepo = DriftTransactionRepository(
        database: db,
      );
      final DriftSmsSyncSettingsRepository settings =
          DriftSmsSyncSettingsRepository(database: db);
      final DriftSmsAccountMappingRepository mappings =
          DriftSmsAccountMappingRepository(database: db);
      final FakeSmsNotificationSource source = FakeSmsNotificationSource(
        deduplicateProcessedFingerprints: true,
        clock: () => baseTime,
      );
      final SmsSyncProcessor verifiedProcessor = SmsSyncProcessor(
        notificationSource: source,
        settingsRepository: settings,
        mappingRepository: mappings,
        pendingSmsRepository: pending,
        transactionRepository: txRepo,
        accountRepository: accounts,
        parser: SmsTransactionParser(
          isReleaseBuild: true,
          formatDetector: BankFormatDetector(senderRegistry: verifiedRegistry),
        ),
        clock: () => baseTime,
      );
      final SmsSyncCoordinator coordinator = SmsSyncCoordinator(
        notificationSource: source,
        settingsRepository: settings,
        mappingRepository: mappings,
        pendingSmsRepository: pending,
        transactionRepository: txRepo,
        accountRepository: accounts,
        processor: verifiedProcessor,
        clock: () => baseTime,
      );
      addTearDown(() async {
        coordinator.dispose();
        source.dispose();
        await db.close();
      });

      await coordinator.initialize();
      await coordinator.setSyncEnabled(true);
      await coordinator.upsertAccountMapping(
        bankFormat: SmsBankFormat.bankOfCeylon.name,
        targetAccountType: 'savings',
      );

      // Toggle Review -> Auto-Sync -> Review -> Auto-Sync repeatedly.
      await coordinator.setSyncMode(SmsSyncMode.autoSync);
      expect(coordinator.mappings.single.allowAutoSync, isTrue);

      await coordinator.setSyncMode(SmsSyncMode.review);
      expect(coordinator.mappings.single.allowAutoSync, isFalse);

      // Background processor running immediately after switch to Review First
      // MUST NOT Auto-Sync.
      source.enqueueIncomingForSync(
        bocDebit(key: 'nk_bg_rev', fp: 'fp_bg_rev', balance: '9500.00'),
      );
      final SmsSyncCycleResult bgReviewRes = await verifiedProcessor
          .processPendingQueue(
            engineKind: SmsEngineKind.headless,
            ownerToken: 'bg_review_check',
          );
      expect(bgReviewRes.autoRecorded, 0);
      expect(bgReviewRes.pendingSaved, 1);
      expect(await accounts.getAccounts(), isEmpty);

      // Switch back to Auto-Sync and process TWO verified transactions in the SAME batch.
      await coordinator.setSyncMode(SmsSyncMode.autoSync);
      expect(coordinator.mappings.single.allowAutoSync, isTrue);

      source.enqueueIncomingForSync(
        bocDebit(key: 'nk_batch_1', fp: 'fp_batch_1', balance: '6800.00'),
      );
      source.enqueueIncomingForSync(
        bocDebit(key: 'nk_batch_2', fp: 'fp_batch_2', balance: '4100.00'),
      );
      await coordinator.syncPendingQueue();

      // Only ONE deterministic backing account created; balance updated twice (-540000).
      final List<Account> allAccounts = await accounts.getAccounts();
      expect(allAccounts, hasLength(1));
      expect(allAccounts.single.id, 'acc_sms_bankOfCeylon_savings_lkr');
      expect(allAccounts.single.balanceMinor, -540000);
      expect(allAccounts.single.transactionCount, 2);

      // Verify existing matching account takes priority over deterministic creation.
      final AppDatabase db2 = AppDatabase(NativeDatabase.memory(), false);
      addTearDown(db2.close);
      final DriftAccountRepository accounts2 = DriftAccountRepository(
        database: db2,
      );
      final DriftPendingSmsRepository pending2 = DriftPendingSmsRepository(
        database: db2,
      );
      final DriftTransactionRepository txRepo2 = DriftTransactionRepository(
        database: db2,
      );
      final DriftSmsSyncSettingsRepository settings2 =
          DriftSmsSyncSettingsRepository(database: db2);
      final DriftSmsAccountMappingRepository mappings2 =
          DriftSmsAccountMappingRepository(database: db2);
      final FakeSmsNotificationSource source2 = FakeSmsNotificationSource(
        deduplicateProcessedFingerprints: true,
        clock: () => baseTime,
      );
      addTearDown(source2.dispose);

      await accounts2.addAccount(bocAccount);
      await mappings2.upsertMapping(
        SmsAccountMapping(
          id: 'map_boc_existing_prio',
          bankFormat: SmsBankFormat.bankOfCeylon.name,
          targetAccountType: 'savings',
          allowAutoSync: true,
          createdAt: baseTime,
        ),
      );
      await settings2.saveSettings(
        SmsSyncSettings(
          isEnabled: true,
          syncMode: SmsSyncMode.autoSync,
          bocEnabled: true,
          showPostRecordAlerts: true,
          updatedAt: baseTime,
        ),
      );
      final SmsSyncProcessor proc2 = SmsSyncProcessor(
        notificationSource: source2,
        settingsRepository: settings2,
        mappingRepository: mappings2,
        pendingSmsRepository: pending2,
        transactionRepository: txRepo2,
        accountRepository: accounts2,
        parser: SmsTransactionParser(
          isReleaseBuild: true,
          formatDetector: BankFormatDetector(senderRegistry: verifiedRegistry),
        ),
        clock: () => baseTime,
      );
      source2.enqueueIncomingForSync(
        bocDebit(key: 'nk_prio', fp: 'fp_prio', balance: '7300.00'),
      );
      final SmsSyncCycleResult prioRes = await proc2.processPendingQueue(
        engineKind: SmsEngineKind.main,
        ownerToken: 'prio_check',
      );
      expect(prioRes.autoRecorded, 1);
      expect(await accounts2.getAccounts(), hasLength(1));
      expect((await accounts2.getAccounts()).single.id, bocAccount.id);
      expect(
        (await accounts2.getAccountById(bocAccount.id))!.balanceMinor,
        1000000 - 270000,
      );
    });
  });
}
