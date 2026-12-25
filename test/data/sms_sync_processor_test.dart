import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:finance_app/data/repositories/account_repository.dart';
import 'package:finance_app/data/repositories/pending_sms_repository.dart';
import 'package:finance_app/data/repositories/sms_account_mapping_repository.dart';
import 'package:finance_app/data/repositories/sms_sync_settings_repository.dart';
import 'package:finance_app/data/repositories/transaction_repository.dart';
import 'package:finance_app/domain/models/account.dart';
import 'package:finance_app/domain/models/currency.dart';
import 'package:finance_app/domain/models/dashboard_transaction.dart';
import 'package:finance_app/domain/models/pending_sms_transaction.dart';
import 'package:finance_app/domain/models/sms_account_mapping.dart';
import 'package:finance_app/domain/models/sms_sync_settings.dart';
import 'package:finance_app/domain/models/transaction_record.dart';
import 'package:finance_app/sms_parser/domain/models/incoming_sms_notification.dart';
import 'package:finance_app/sms_parser/domain/models/parsed_sms_transaction.dart';
import 'package:finance_app/sms_parser/domain/models/sms_bank_format.dart';
import 'package:finance_app/sms_parser/domain/services/bank_format_detector.dart';
import 'package:finance_app/sms_parser/domain/services/sms_account_matcher.dart';
import 'package:finance_app/sms_parser/domain/services/sms_auto_sync_eligibility_evaluator.dart';
import 'package:finance_app/sms_parser/domain/services/sms_notification_source.dart';
import 'package:finance_app/sms_parser/domain/services/sms_sync_processor.dart';
import 'package:finance_app/sms_parser/domain/services/sms_transaction_parser.dart';
import 'package:finance_app/sms_parser/domain/services/sms_transaction_validator.dart';
import 'package:finance_app/sms_parser/domain/services/trusted_bank_sender_registry.dart';

import '../sms_parser/test_trusted_sender_registry.dart';

class _FailingPendingRepository implements PendingSmsRepository {
  _FailingPendingRepository(this._delegate);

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
      throw StateError('Simulated SQLite insert failure');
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
  final DateTime baseTime = DateTime(2026, 12, 6, 12, 0);

  late InMemoryAccountRepository accountRepository;
  late InMemoryPendingSmsRepository pendingRepository;
  late InMemoryTransactionRepository transactionRepository;
  late InMemorySmsSyncSettingsRepository settingsRepository;
  late InMemorySmsAccountMappingRepository mappingRepository;
  late FakeSmsNotificationSource notificationSource;
  late SmsSyncProcessor processor;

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
          id: 'acc_sampath',
          name: 'Sampath Bank',
          subtitle: 'Savings •••• 8122',
          color: Color(0xFF0077C8),
          balanceMinor: 50000,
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
    notificationSource = FakeSmsNotificationSource(clock: () => baseTime);
    // Non-release strict processor explicitly enabling legacy BOC aliases for
    // pre-verification BOC sync/deduplication/Auto-Sync fixture tests.
    processor = SmsSyncProcessor(
      notificationSource: notificationSource,
      settingsRepository: settingsRepository,
      mappingRepository: mappingRepository,
      pendingSmsRepository: pendingRepository,
      transactionRepository: transactionRepository,
      accountRepository: accountRepository,
      parser: const SmsTransactionParser(
        formatDetector: BankFormatDetector(allowLegacyUnverifiedSenders: true),
      ),
      clock: () => baseTime,
    );
  });

  // Explicit development content-matching processor (with open-sender
  // disabled) for legacy Phase 2D-2F tests covering banks without verified
  // production sender aliases yet.
  SmsSyncProcessor createDevContentProcessor() {
    return SmsSyncProcessor(
      notificationSource: notificationSource,
      settingsRepository: settingsRepository,
      mappingRepository: mappingRepository,
      pendingSmsRepository: pendingRepository,
      transactionRepository: transactionRepository,
      accountRepository: accountRepository,
      parser: const SmsTransactionParser.development(
        allowOpenSenderFallback: false,
      ),
      clock: () => baseTime,
    );
  }

  tearDown(() async {
    await notificationSource.dispose();
  });

  IncomingSmsNotification bocNotification({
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

  test('respects global sync toggle and per-bank BOC setting', () async {
    // 1. Disabled globally -> acks without saving pending or showing alerts.
    await settingsRepository.saveSettings(
      SmsSyncSettings(isEnabled: false, bocEnabled: true, updatedAt: baseTime),
    );
    notificationSource.enqueueIncomingForSync(
      bocNotification(key: 'k_disabled'),
    );

    final SmsSyncCycleResult disabledResult = await processor
        .processPendingQueue(
          engineKind: SmsEngineKind.main,
          ownerToken: 'main_1',
        );
    expect(disabledResult.leaseAcquired, isTrue);
    expect(disabledResult.incomingSkipped, 1);
    expect(disabledResult.pendingSaved, 0);
    expect(await pendingRepository.getPendingTransactions(), isEmpty);
    expect(notificationSource.shownConfirmationNotifications, isEmpty);
    expect(
      (await notificationSource.getQueueDiagnostics()).queuedIncomingCount,
      0,
    );

    // 2. Enabled globally, BOC disabled -> skips BOC while processing Sampath.
    await settingsRepository.saveSettings(
      SmsSyncSettings(isEnabled: true, bocEnabled: false, updatedAt: baseTime),
    );
    notificationSource.enqueueIncomingForSync(
      bocNotification(key: 'k_boc_off', exactFingerprint: 'fp_boc_off'),
    );
    notificationSource.enqueueIncomingForSync(
      IncomingSmsNotification(
        notificationKey: 'k_sampath_on',
        packageName: 'com.google.android.apps.messaging',
        sender: '+94770000001',
        body:
            'LKR 1,430.00 debited from AC 8122 via ATM at ICBS CASH SET '
            '03/11/2026 07:52:49 To Inq Call 0112303050 Get protected '
            '-Do not Share OTP',
        receivedAt: baseTime,
        exactFingerprint: 'fp_sampath_on',
      ),
    );

    final SmsSyncCycleResult perBankResult = await createDevContentProcessor()
        .processPendingQueue(
          engineKind: SmsEngineKind.main,
          ownerToken: 'main_2',
        );
    expect(perBankResult.incomingSkipped, 1);
    expect(perBankResult.pendingSaved, 1);
    final List<PendingSmsTransaction> items = await pendingRepository
        .getPendingTransactions();
    expect(items.single.bankFormat, SmsBankFormat.sampathBank.name);
  });

  test('Review mode saves pending without altering account balance and supports Accept/Dismiss idempotency', () async {
    notificationSource.enqueueIncomingForSync(
      bocNotification(key: 'k_review', exactFingerprint: 'fp_boc_review'),
    );

    final SmsSyncCycleResult result = await processor.processPendingQueue(
      engineKind: SmsEngineKind.main,
      ownerToken: 'main_review',
    );
    expect(result.pendingSaved, 1);
    expect(result.autoRecorded, 0);
    expect(notificationSource.shownConfirmationNotifications, hasLength(1));
    expect(notificationSource.shownConfirmationCanAcceptFlags, [true]);

    final PendingSmsTransaction savedPending =
        (await pendingRepository.getPendingTransactions()).single;
    expect(savedPending.status, PendingSmsStatus.pending);
    expect(savedPending.amountMinor, 270000);
    expect(savedPending.availableBalanceMinor, 577913);
    expect(savedPending.matchedAccountId, 'acc_boc');
    // Account balance remains untouched while pending review.
    expect(
      (await accountRepository.getAccountById('acc_boc'))!.balanceMinor,
      1000000,
    );

    // Enqueue native Accept action (simulating tap on notification Accept button).
    notificationSource.enqueueNativeActionForSync(
      NativePendingAction(
        pendingTxId: savedPending.id,
        actionType: NativeSmsActionType.accept,
        notificationId: 101,
        createdAt: baseTime,
      ),
    );
    final SmsSyncCycleResult acceptResult = await processor.processPendingQueue(
      engineKind: SmsEngineKind.main,
      ownerToken: 'main_accept',
    );
    expect(acceptResult.nativeActionsProcessed, 1);

    // Account balance adjusted ONLY by transaction amount (-270000 -> 730000),
    // NOT overwritten by SMS availableBalanceMinor (577913).
    final Account? afterAcceptAccount = await accountRepository.getAccountById(
      'acc_boc',
    );
    expect(afterAcceptAccount!.balanceMinor, 1000000 - 270000);
    expect(afterAcceptAccount.transactionCount, 1);
    expect(
      (await pendingRepository.getById(savedPending.id))!.status,
      PendingSmsStatus.accepted,
    );

    final List<TransactionRecord> ledger = await transactionRepository
        .getTransactions();
    expect(ledger.single.source, TransactionSource.smsAccept);
    expect(ledger.single.availableBalanceMinor, 577913);
    expect(ledger.single.pendingSmsId, savedPending.id);

    // Replaying duplicate Accept on resolved item is a no-op.
    notificationSource.enqueueNativeActionForSync(
      NativePendingAction(
        pendingTxId: savedPending.id,
        actionType: NativeSmsActionType.accept,
        notificationId: 101,
        createdAt: baseTime,
      ),
    );
    final SmsSyncCycleResult duplicateAction = await processor
        .processPendingQueue(
          engineKind: SmsEngineKind.main,
          ownerToken: 'main_dup_action',
        );
    expect(duplicateAction.nativeActionsProcessed, 1);
    expect(await transactionRepository.getTransactions(), hasLength(1));
    expect(
      (await accountRepository.getAccountById('acc_boc'))!.balanceMinor,
      1000000 - 270000,
    );

    // Native Dismiss marks a fresh pending row dismissed without touching balance.
    notificationSource.enqueueIncomingForSync(
      bocNotification(
        key: 'k_dismiss_case',
        exactFingerprint: 'fp_boc_dismiss_case',
        timestamp: baseTime.add(const Duration(hours: 2)),
      ),
    );
    await processor.processPendingQueue(
      engineKind: SmsEngineKind.main,
      ownerToken: 'main_dismiss_prep',
    );
    final PendingSmsTransaction toDismiss =
        (await pendingRepository.getPendingTransactions(
          status: PendingSmsStatus.pending,
        )).single;
    notificationSource.enqueueNativeActionForSync(
      NativePendingAction(
        pendingTxId: toDismiss.id,
        actionType: NativeSmsActionType.dismiss,
        notificationId: 102,
        createdAt: baseTime.add(const Duration(hours: 2)),
      ),
    );
    await processor.processPendingQueue(
      engineKind: SmsEngineKind.main,
      ownerToken: 'main_dismiss',
    );
    expect(
      (await pendingRepository.getById(toDismiss.id))!.status,
      PendingSmsStatus.dismissed,
    );
    expect(
      (await accountRepository.getAccountById('acc_boc'))!.balanceMinor,
      1000000 - 270000,
    );
  });

  test('Auto-Sync commits eligible matched SMS and blocks fuzzy duplicates and currency mismatches', () async {
    await settingsRepository.saveSettings(
      SmsSyncSettings(
        isEnabled: true,
        syncMode: SmsSyncMode.autoSync,
        minAutoSyncConfidence: 0.85,
        bocEnabled: true,
        showPostRecordAlerts: true,
        updatedAt: baseTime,
      ),
    );

    // Map USD BOC account wrongly to Sampath LKR SMS to verify currency guard.
    await accountRepository.addAccount(
      const Account(
        id: 'acc_boc_usd',
        name: 'BOC Foreign Currency',
        subtitle: 'USD Account',
        color: Color(0xFF2563EB),
        balanceMinor: 50000,
        currency: Currency.usd,
      ),
    );
    await mappingRepository.upsertMapping(
      SmsAccountMapping(
        id: 'map_currency_mismatch',
        bankFormat: SmsBankFormat.sampathBank.name,
        accountReferenceNormalized: '8122',
        accountId: 'acc_boc_usd',
        allowAutoSync: true,
        createdAt: baseTime,
      ),
    );

    // 1. Valid trusted BOC transaction -> auto-recorded.
    notificationSource.enqueueIncomingForSync(
      bocNotification(key: 'k_auto_1', exactFingerprint: 'fp_auto_1'),
    );
    // 2. Fuzzy duplicate arriving 2 minutes later with different fingerprint -> blocked from Auto-Sync.
    notificationSource.enqueueIncomingForSync(
      bocNotification(
        key: 'k_fuzzy_dup',
        exactFingerprint: 'fp_fuzzy_2',
        timestamp: baseTime.add(const Duration(minutes: 2)),
      ),
    );
    // 3. Currency mismatch LKR SMS mapped to USD account -> blocked from Auto-Sync.
    notificationSource.enqueueIncomingForSync(
      IncomingSmsNotification(
        notificationKey: 'k_currency_mismatch',
        packageName: 'com.google.android.apps.messaging',
        sender: '+94770000002',
        body:
            'LKR 1,430.00 debited from AC 8122 via ATM at ICBS CASH SET '
            '03/11/2026 07:52:49 To Inq Call 0112303050 Get protected '
            '-Do not Share OTP',
        receivedAt: baseTime.add(const Duration(minutes: 3)),
        exactFingerprint: 'fp_currency_mismatch',
      ),
    );

    final SmsSyncCycleResult result = await createDevContentProcessor()
        .processPendingQueue(
          engineKind: SmsEngineKind.main,
          ownerToken: 'main_auto',
        );
    expect(result.autoRecorded, 1);
    expect(result.duplicatesFlagged, 1);
    expect(result.pendingSaved, 2);

    // Only 1 ledger entry was committed.
    final List<TransactionRecord> ledger = await transactionRepository
        .getTransactions();
    expect(ledger, hasLength(1));
    expect(ledger.single.source, TransactionSource.smsAuto);
    expect(
      (await accountRepository.getAccountById('acc_boc'))!.balanceMinor,
      1000000 - 270000,
    );
    expect(notificationSource.shownAddedNotifications, hasLength(1));

    // Fuzzy duplicate posts a Duplicate Transaction Detected alert (never
    // Transaction Added), while currency mismatch stays pending with canAccept == false.
    expect(notificationSource.shownDuplicateNotifications, hasLength(1));
    expect(
      notificationSource.shownDuplicateNotifications.single.title,
      'Dhare – Duplicate Transaction Detected',
    );
    expect(notificationSource.shownConfirmationCanAcceptFlags, [false]);
    final List<PendingSmsTransaction> pendingOnly = await pendingRepository
        .getPendingTransactions(status: PendingSmsStatus.pending);
    expect(pendingOnly, hasLength(2));
    expect(
      pendingOnly.any((PendingSmsTransaction p) => p.isPossibleDuplicate),
      isTrue,
    );
  });

  test('leaves queue item unacknowledged on failure so retry succeeds, and prevents concurrent engine execution', () async {
    final _FailingPendingRepository failingPending = _FailingPendingRepository(
      pendingRepository,
    )..failInserts = true;

    final SmsSyncProcessor failingProcessor = SmsSyncProcessor(
      notificationSource: notificationSource,
      settingsRepository: settingsRepository,
      mappingRepository: mappingRepository,
      pendingSmsRepository: failingPending,
      transactionRepository: transactionRepository,
      accountRepository: accountRepository,
      parser: const SmsTransactionParser(
        formatDetector: BankFormatDetector(allowLegacyUnverifiedSenders: true),
      ),
      clock: () => baseTime,
    );

    notificationSource.enqueueIncomingForSync(
      bocNotification(key: 'k_retry', exactFingerprint: 'fp_retry'),
    );

    // Concurrent lease held by headless worker -> main returns without claiming.
    expect(
      await notificationSource.acquireSyncLease(
        engineKind: SmsEngineKind.headless,
        ownerToken: 'bg_owner',
      ),
      isTrue,
    );
    final SmsSyncCycleResult blocked = await failingProcessor
        .processPendingQueue(
          engineKind: SmsEngineKind.main,
          ownerToken: 'main_blocked',
        );
    expect(blocked.leaseAcquired, isFalse);
    expect(blocked.incomingClaimed, 0);
    await notificationSource.releaseSyncLease('bg_owner');

    // Failure keeps item in native queue (not acked).
    final SmsSyncCycleResult failed = await failingProcessor
        .processPendingQueue(
          engineKind: SmsEngineKind.main,
          ownerToken: 'main_fail',
        );
    expect(failed.failedCount, 1);
    expect(failed.pendingSaved, 0);
    expect(
      (await notificationSource.getQueueDiagnostics()).queuedIncomingCount,
      1,
    );

    // Retry on the same queue recovers cleanly once persistence succeeds.
    failingPending.failInserts = false;
    final SmsSyncCycleResult recovered = await failingProcessor
        .processPendingQueue(
          engineKind: SmsEngineKind.main,
          ownerToken: 'main_recover',
        );
    expect(recovered.pendingSaved, 1);
    expect(recovered.failedCount, 0);
    expect(
      (await notificationSource.getQueueDiagnostics()).queuedIncomingCount,
      0,
    );
    expect(await pendingRepository.getPendingTransactions(), hasLength(1));
  });

  test('exact duplicate incoming notification is acked without duplicate PendingSms or balance change and expires rawSms cleanly', () async {
    await settingsRepository.saveSettings(
      SmsSyncSettings(
        isEnabled: true,
        syncMode: SmsSyncMode.autoSync,
        rawSmsRetentionDays: 30,
        updatedAt: baseTime,
      ),
    );

    final DateTime oldResolvedAt = baseTime.subtract(const Duration(days: 35));
    await pendingRepository.insertIfAbsent(
      PendingSmsTransaction(
        id: 'psms_old_resolved',
        exactFingerprint: 'fp_old_resolved',
        notificationKey: 'k_old',
        sender: 'BOC',
        bankFormat: SmsBankFormat.bankOfCeylon.name,
        bankName: 'Bank of Ceylon (BOC)',
        transactionType: 'debit',
        amountMinor: 10000,
        currency: 'LKR',
        description: 'Old Transfer',
        occurredAt: oldResolvedAt,
        rawSms: 'Sensitive raw SMS text',
        confidence: 0.95,
        status: PendingSmsStatus.autoRecorded,
        createdAt: oldResolvedAt,
        resolvedAt: oldResolvedAt,
      ),
    );

    notificationSource.enqueueIncomingForSync(
      bocNotification(key: 'k_exact_1', exactFingerprint: 'fp_exact_same'),
    );
    final SmsSyncCycleResult first = await processor.processPendingQueue(
      engineKind: SmsEngineKind.main,
      ownerToken: 'main_1',
    );
    expect(first.autoRecorded, 1);
    expect(first.scrubbedRawSmsCount, 1);
    expect(
      (await pendingRepository.getById('psms_old_resolved'))?.rawSms,
      isNull,
    );

    // Re-deliver exact same fingerprint through a fresh native queue entry.
    notificationSource.enqueueIncomingForSync(
      bocNotification(key: 'k_exact_2', exactFingerprint: 'fp_exact_same'),
    );
    final SmsSyncCycleResult second = await processor.processPendingQueue(
      engineKind: SmsEngineKind.main,
      ownerToken: 'main_2',
    );
    expect(second.incomingSkipped, 1);
    expect(second.autoRecorded, 0);
    expect(await transactionRepository.getTransactions(), hasLength(1));
    expect(
      (await accountRepository.getAccountById('acc_boc'))!.balanceMinor,
      1000000 - 270000,
    );
  });

  test('flags SMS arriving near a matching manual transaction and never auto-records it', () async {
    await settingsRepository.saveSettings(
      SmsSyncSettings(
        isEnabled: true,
        syncMode: SmsSyncMode.autoSync,
        updatedAt: baseTime,
      ),
    );
    notificationSource.setAppNotificationsEnabled(true);

    // Existing manual debit of Rs 2,700.00 on acc_boc (even with custom bank label & no accountReference).
    await transactionRepository.recordTransaction(
      TransactionRecord(
        id: 'manual_tx_1',
        accountId: 'acc_boc',
        transactionType: TransactionDirection.debit,
        amountMinor: 270000,
        currency: 'LKR',
        bankName: 'My BOC Wallet',
        description: 'Manual transfer entry',
        category: TransactionCategory.bills,
        occurredAt: baseTime.subtract(const Duration(minutes: 2)),
        source: TransactionSource.manual,
        createdAt: baseTime.subtract(const Duration(minutes: 2)),
        updatedAt: baseTime.subtract(const Duration(minutes: 2)),
      ),
    );

    // Matching Auto-Sync SMS arrives 2 minutes later -> flagged as possible duplicate.
    notificationSource.enqueueIncomingForSync(
      bocNotification(
        key: 'k_manual_dup',
        exactFingerprint: 'fp_manual_dup',
        timestamp: baseTime,
      ),
    );
    final SmsSyncCycleResult dupResult = await processor.processPendingQueue(
      engineKind: SmsEngineKind.main,
      ownerToken: 'main_manual_dup',
    );
    expect(dupResult.autoRecorded, 0);
    expect(dupResult.pendingSaved, 1);
    expect(dupResult.duplicatesFlagged, 1);
    expect(notificationSource.shownConfirmationNotifications, isEmpty);
    expect(notificationSource.shownAddedNotifications, isEmpty);
    expect(notificationSource.shownDuplicateNotifications, hasLength(1));
    expect(
      notificationSource.shownDuplicateNotifications.single.title,
      'Dhare – Duplicate Transaction Detected',
    );

    final List<PendingSmsTransaction> pending = await pendingRepository
        .getPendingTransactions();
    expect(pending.single.isPossibleDuplicate, isTrue);
    expect(pending.single.possibleDuplicateOfId, 'manual_tx_1');
    expect(await transactionRepository.getTransactions(), hasLength(1));
    expect(
      (await accountRepository.getAccountById('acc_boc'))!.balanceMinor,
      1000000 - 270000,
    );

    // Genuine subsequent SMS with progressed resulting balance auto-records normally.
    notificationSource.enqueueIncomingForSync(
      bocNotification(
        key: 'k_outside_window',
        exactFingerprint: 'fp_outside_window',
        body:
            'Online Transfer Debit Rs 2700.00 From A/C No XXXXXXXXXX906. '
            'Balance available Rs 3079.13 - Thank you for banking with BOC',
        timestamp: baseTime.add(const Duration(minutes: 10)),
      ),
    );
    final SmsSyncCycleResult okResult = await processor.processPendingQueue(
      engineKind: SmsEngineKind.main,
      ownerToken: 'main_outside',
    );
    expect(okResult.autoRecorded, 1);
    expect(await transactionRepository.getTransactions(), hasLength(2));
  });

  test('duplicate redelivery of existing pending SMS does not repost confirmation or double-count pendingSaved', () async {
    await settingsRepository.saveSettings(
      SmsSyncSettings(
        isEnabled: true,
        syncMode: SmsSyncMode.review,
        updatedAt: baseTime,
      ),
    );
    notificationSource.setAppNotificationsEnabled(true);

    notificationSource.enqueueIncomingForSync(
      bocNotification(key: 'k_rep_1', exactFingerprint: 'fp_rep_same'),
    );
    final SmsSyncCycleResult first = await processor.processPendingQueue(
      engineKind: SmsEngineKind.main,
      ownerToken: 'main_rep_1',
    );
    expect(first.pendingSaved, 1);
    expect(first.incomingSkipped, 0);
    expect(notificationSource.shownConfirmationNotifications, hasLength(1));
    expect(
      (await notificationSource.getQueueDiagnostics()).queuedIncomingCount,
      0,
    );

    // Same exactFingerprint re-delivered while item is still 'pending'.
    notificationSource.enqueueIncomingForSync(
      bocNotification(key: 'k_rep_2', exactFingerprint: 'fp_rep_same'),
    );
    final SmsSyncCycleResult second = await processor.processPendingQueue(
      engineKind: SmsEngineKind.main,
      ownerToken: 'main_rep_2',
    );
    expect(second.pendingSaved, 0);
    expect(second.incomingSkipped, 1);
    expect(second.failedCount, 0);
    expect(notificationSource.shownConfirmationNotifications, hasLength(1));
    expect(
      (await notificationSource.getQueueDiagnostics()).queuedIncomingCount,
      0,
    );
    final List<PendingSmsTransaction> pending = await pendingRepository
        .getPendingTransactions(status: PendingSmsStatus.pending);
    expect(pending, hasLength(1));
    expect(pending.single.exactFingerprint, 'fp_rep_same');
  });

  group('Phase 2D HNB and People\'s Bank sync safety', () {
    test(
      'holds ambiguous HNB Internet alert for review even in Auto-Sync mode',
      () async {
        await accountRepository.addAccount(
          const Account(
            id: 'acc_hnb',
            name: 'Hatton National Bank',
            subtitle: 'Savings ****9498',
            color: Color(0xFF0057B8),
            balanceMinor: 2000000,
            currency: Currency.lkr,
          ),
        );
        await mappingRepository.upsertMapping(
          SmsAccountMapping(
            id: 'map_hnb_9498',
            bankFormat: SmsBankFormat.hattonNationalBank.name,
            accountReferenceNormalized: '1980***9498',
            accountId: 'acc_hnb',
            allowAutoSync: true,
            createdAt: baseTime,
          ),
        );
        await settingsRepository.saveSettings(
          SmsSyncSettings(
            isEnabled: true,
            syncMode: SmsSyncMode.autoSync,
            bocEnabled: true,
            showPostRecordAlerts: true,
            rawSmsRetentionDays: 30,
            updatedAt: baseTime,
          ),
        );
        notificationSource.setAppNotificationsEnabled(true);

        notificationSource.enqueueIncomingForSync(
          IncomingSmsNotification(
            notificationKey: 'hnb_internet_1',
            packageName: 'com.google.android.apps.messaging',
            sender: '+94770000010',
            body:
                'HNB SMS ALERT:INTERNET, Account:1980***9498,'
                'Location:GOOGLE *Google One, US,Amount(Approx.):1600.00 LKR,'
                'Av.Bal:16774.57 LKR,Date:02.12.26,Time:16:10, Hot Line:0112462462',
            receivedAt: baseTime,
            exactFingerprint: 'fp_hnb_internet_1',
          ),
        );

        final SmsSyncCycleResult result = await createDevContentProcessor()
            .processPendingQueue(
              engineKind: SmsEngineKind.main,
              ownerToken: 'main_hnb_internet',
            );
        expect(result.autoRecorded, 0);
        expect(result.pendingSaved, 1);
        expect(await transactionRepository.getTransactions(), isEmpty);

        final List<PendingSmsTransaction> pending = await pendingRepository
            .getPendingTransactions(status: PendingSmsStatus.pending);
        expect(pending, hasLength(1));
        expect(
          pending.single.bankFormat,
          SmsBankFormat.hattonNationalBank.name,
        );
        expect(pending.single.transactionType, 'unknown');
        expect(pending.single.matchedAccountId, 'acc_hnb');
        expect(pending.single.confidence, lessThan(0.75));
        expect(pending.single.validationErrors, isNotEmpty);
        expect(pending.single.validationWarnings, isNotEmpty);
        expect(notificationSource.shownConfirmationNotifications, hasLength(1));
        expect(notificationSource.shownConfirmationCanAcceptFlags, [false]);
      },
    );

    test(
      "skips People's Bank OTP and leaves LankaPay destination A/C unmatched",
      () async {
        await accountRepository.addAccount(
          const Account(
            id: 'acc_pb_095',
            name: "People's Bank",
            subtitle: 'Savings ****0095',
            color: Color(0xFF991B1B),
            balanceMinor: 5000000,
            currency: Currency.lkr,
          ),
        );
        await settingsRepository.saveSettings(
          SmsSyncSettings(
            isEnabled: true,
            syncMode: SmsSyncMode.autoSync,
            bocEnabled: true,
            showPostRecordAlerts: true,
            rawSmsRetentionDays: 30,
            updatedAt: baseTime,
          ),
        );

        notificationSource.enqueueIncomingForSync(
          IncomingSmsNotification(
            notificationKey: 'pb_otp_1',
            packageName: 'com.google.android.apps.messaging',
            sender: '+94770000011',
            body:
                "Please don't share this with anyone. මෙය කිසිවෙකු වෙත ලබා නොදෙන්න. "
                "இதை யாருடனும் பகிர வேண்டாம். use 998877 as OTP. [for People's Wave] "
                'Didn’t request? Call 1961.',
            receivedAt: baseTime,
            exactFingerprint: 'fp_pb_otp_1',
          ),
        );
        notificationSource.enqueueIncomingForSync(
          IncomingSmsNotification(
            notificationKey: 'pb_lankapay_1',
            packageName: 'com.google.android.apps.messaging',
            sender: '+94770000012',
            body:
                'LANKAPAY - ONLINE Transfer of LKR 7000.00 to A/C 8**095 on '
                '2026-09-22 09:07 Ref 2609221687633134 is successful. '
                'CallCentre 1961.',
            receivedAt: baseTime,
            exactFingerprint: 'fp_pb_lankapay_1',
          ),
        );

        final SmsSyncCycleResult result = await createDevContentProcessor()
            .processPendingQueue(
              engineKind: SmsEngineKind.main,
              ownerToken: 'main_pb_phase2d',
            );
        expect(result.incomingClaimed, 2);
        expect(result.incomingSkipped, 1);
        expect(result.pendingSaved, 1);
        expect(result.autoRecorded, 0);
        expect(await transactionRepository.getTransactions(), isEmpty);

        final List<PendingSmsTransaction> pending = await pendingRepository
            .getPendingTransactions(status: PendingSmsStatus.pending);
        expect(pending, hasLength(1));
        expect(pending.single.bankFormat, SmsBankFormat.peoplesBank.name);
        expect(pending.single.transactionType, 'debit');
        expect(pending.single.amountMinor, 700000);
        expect(pending.single.accountReference, isNull);
        expect(pending.single.matchedAccountId, isNull);
        expect(
          (await pendingRepository.getPendingTransactions()).any(
            (PendingSmsTransaction p) => (p.rawSms ?? '').contains('998877'),
          ),
          isFalse,
        );
      },
    );
  });

  group('Phase 2E PABC and Seylan Bank sync and account matching', () {
    test(
      'auto-syncs mapped PABC debit cleanly, holds unmapped Seylan heuristic '
      'for review, and skips Seylan non-transaction notices',
      () async {
        await accountRepository.addAccount(
          const Account(
            id: 'acc_pabc_1000',
            name: 'Pan Asia Bank',
            subtitle: 'Savings ****1000',
            color: Color(0xFF0F766E),
            balanceMinor: 5000000,
            currency: Currency.lkr,
          ),
        );
        await accountRepository.addAccount(
          const Account(
            id: 'acc_seylan_0120',
            name: 'Seylan Bank',
            subtitle: 'Savings ****0120',
            color: Color(0xFF1D4ED8),
            balanceMinor: 2000000,
            currency: Currency.lkr,
          ),
        );
        await accountRepository.addAccount(
          const Account(
            id: 'acc_cash_0120',
            name: 'Cash on Hand',
            subtitle: 'Wallet 0120',
            color: Color(0xFF16A34A),
            balanceMinor: 100000,
            currency: Currency.lkr,
            type: AccountType.cash,
          ),
        );
        await mappingRepository.upsertMapping(
          SmsAccountMapping(
            id: 'map_pabc_1000',
            bankFormat: SmsBankFormat.panAsiaBank.name,
            accountReferenceNormalized: '**1000',
            accountId: 'acc_pabc_1000',
            allowAutoSync: true,
            createdAt: baseTime,
          ),
        );
        await settingsRepository.saveSettings(
          SmsSyncSettings(
            isEnabled: true,
            syncMode: SmsSyncMode.autoSync,
            bocEnabled: true,
            showPostRecordAlerts: true,
            rawSmsRetentionDays: 30,
            updatedAt: baseTime,
          ),
        );

        notificationSource.enqueueIncomingForSync(
          IncomingSmsNotification(
            notificationKey: 'seylan_update_skip',
            packageName: 'com.google.android.apps.messaging',
            sender: '+94770000040',
            body:
                'Dear Valued Customer, We kindly request you to update your '
                'Seylan Mobile Banking Android app today to guarantee '
                'uninterrupted service. Your cooperation is greatly '
                'appreciated. Please visit the Google Play Store to complete '
                'the update. Thank you!',
            receivedAt: baseTime,
            exactFingerprint: 'fp_seylan_update_skip',
          ),
        );
        notificationSource.enqueueIncomingForSync(
          IncomingSmsNotification(
            notificationKey: 'seylan_login_skip',
            packageName: 'com.google.android.apps.messaging',
            sender: '+94770000041',
            body:
                'Dear MASTER SILVA, You have logged in to Seylan Online '
                'Banking/Mobile Banking at 18:44 Hrs. (+5.30 GMT) on '
                '2024-05-28 Not you? Call us on +94112008888',
            receivedAt: baseTime,
            exactFingerprint: 'fp_seylan_login_skip',
          ),
        );
        notificationSource.enqueueIncomingForSync(
          IncomingSmsNotification(
            notificationKey: 'pabc_ceft_auto',
            packageName: 'com.google.android.apps.messaging',
            sender: '+94770000042',
            body:
                'Yr A/C **1000 Debited  Rs. 3,935.00:'
                '[CEFTOUT/6010/0004681906/shoe rack and ba/CFT] on 23-11 '
                '20:56:40\nAs of available bal :Rs. 21,394.56 -0114667222',
            receivedAt: DateTime(2026, 11, 23, 20, 56, 45),
            exactFingerprint: 'fp_pabc_ceft_auto',
          ),
        );
        notificationSource.enqueueIncomingForSync(
          IncomingSmsNotification(
            notificationKey: 'seylan_debit_review',
            packageName: 'com.google.android.apps.messaging',
            sender: '+94770000043',
            body:
                'Your Account 036012815850120 was debited by LKR 9,500.00 '
                'DEBIT - IB CEFTS on 31/01/2024 01:37:45 PM. Thank you. '
                'SEYLAN SMS ALERT',
            receivedAt: DateTime(2024, 1, 31, 13, 38),
            exactFingerprint: 'fp_seylan_debit_review',
          ),
        );

        final SmsSyncCycleResult result = await createDevContentProcessor()
            .processPendingQueue(
              engineKind: SmsEngineKind.main,
              ownerToken: 'main_phase2e',
            );
        expect(result.incomingClaimed, 4);
        expect(result.incomingSkipped, 2);
        expect(result.autoRecorded, 1);
        expect(result.pendingSaved, 1);

        // PABC exact-mapped debit commits atomically by exact minor units.
        final Account? pabcAccount = await accountRepository.getAccountById(
          'acc_pabc_1000',
        );
        expect(pabcAccount!.balanceMinor, 5000000 - 393500);

        // Seylan debit heuristic-matches Seylan bank account (ignoring cash
        // wallet with matching 0120 digits) and holds in pending review.
        final List<PendingSmsTransaction> pending = await pendingRepository
            .getPendingTransactions(status: PendingSmsStatus.pending);
        expect(pending, hasLength(1));
        expect(pending.single.bankFormat, SmsBankFormat.seylanBank.name);
        expect(pending.single.matchedAccountId, 'acc_seylan_0120');
        expect(
          pending.single.matchConfidence,
          AccountMatchConfidence.heuristic,
        );
        expect(pending.single.amountMinor, 950000);
        expect(
          (await accountRepository.getAccountById('acc_cash_0120'))!
              .balanceMinor,
          100000,
        );
      },
    );
  });

  test('Review First notifications fire for valid queued transactions, skip invalid/duplicate SMS, and preserve pending items on notification UI dismissal', () async {
    // 1. Two valid transactions (BOC + Sampath) -> 2 review notifications, 0 ledger commits.
    notificationSource.enqueueIncomingForSync(
      bocNotification(key: 'k_rf_1', exactFingerprint: 'fp_rf_1'),
    );
    notificationSource.enqueueIncomingForSync(
      IncomingSmsNotification(
        notificationKey: 'k_rf_2',
        packageName: 'com.google.android.apps.messaging',
        sender: '+94770000099',
        body:
            'LKR 1,430.00 debited from AC 8122 via ATM at ICBS CASH SET '
            '03/11/2026 07:52:49 To Inq Call 0112303050 Get protected '
            '-Do not Share OTP',
        receivedAt: baseTime.add(const Duration(minutes: 10)),
        exactFingerprint: 'fp_rf_2',
      ),
    );
    // 2. Invalid OTP & unsupported bank SMS -> skipped without notifications.
    notificationSource.enqueueIncomingForSync(
      IncomingSmsNotification(
        notificationKey: 'k_rf_otp',
        packageName: 'com.google.android.apps.messaging',
        sender: 'BOC',
        body: 'Your OTP is 123456 for LKR 1,000.00. Do not share.',
        receivedAt: baseTime.add(const Duration(minutes: 11)),
        exactFingerprint: 'fp_rf_otp',
      ),
    );
    notificationSource.enqueueIncomingForSync(
      IncomingSmsNotification(
        notificationKey: 'k_rf_unknown',
        packageName: 'com.google.android.apps.messaging',
        sender: 'PromoClub',
        body: 'Enjoy 20% off today only!',
        receivedAt: baseTime.add(const Duration(minutes: 12)),
        exactFingerprint: 'fp_rf_unknown',
      ),
    );

    final SmsSyncCycleResult firstCycle = await createDevContentProcessor()
        .processPendingQueue(
          engineKind: SmsEngineKind.main,
          ownerToken: 'main_rf_1',
        );
    expect(firstCycle.pendingSaved, 2);
    expect(firstCycle.incomingSkipped, 2);
    expect(firstCycle.autoRecorded, 0);
    expect(notificationSource.shownConfirmationNotifications, hasLength(2));
    expect(notificationSource.shownAddedNotifications, isEmpty);
    expect(await transactionRepository.getTransactions(), isEmpty);

    // 3. Replaying exact same fingerprint does NOT post duplicate review notification.
    notificationSource.enqueueIncomingForSync(
      bocNotification(key: 'k_rf_1_dup', exactFingerprint: 'fp_rf_1'),
    );
    final SmsSyncCycleResult dupCycle = await processor.processPendingQueue(
      engineKind: SmsEngineKind.main,
      ownerToken: 'main_rf_dup',
    );
    expect(dupCycle.incomingSkipped, 1);
    expect(dupCycle.pendingSaved, 0);
    expect(notificationSource.shownConfirmationNotifications, hasLength(2));

    // 4. Dismissing notification UI alone leaves pending transactions available for review.
    final List<PendingSmsTransaction> pendingBeforeDismiss =
        await pendingRepository.getPendingTransactions(
          status: PendingSmsStatus.pending,
        );
    expect(pendingBeforeDismiss, hasLength(2));
    await notificationSource.dismissTransactionConfirmationNotification(
      pendingBeforeDismiss.first.id,
    );
    final List<PendingSmsTransaction> pendingAfterDismiss =
        await pendingRepository.getPendingTransactions(
          status: PendingSmsStatus.pending,
        );
    expect(pendingAfterDismiss, hasLength(2));
  });

  test('Auto-Sync records transactions and posts Transaction Added Alerts independently without Review First notifications', () async {
    await settingsRepository.saveSettings(
      SmsSyncSettings(
        isEnabled: true,
        syncMode: SmsSyncMode.autoSync,
        bocEnabled: true,
        showPostRecordAlerts: true,
        rawSmsRetentionDays: 30,
        updatedAt: baseTime,
      ),
    );

    notificationSource.enqueueIncomingForSync(
      bocNotification(key: 'k_auto_only_1', exactFingerprint: 'fp_auto_only_1'),
    );
    final SmsSyncCycleResult onResult = await processor.processPendingQueue(
      engineKind: SmsEngineKind.main,
      ownerToken: 'main_auto_on',
    );
    expect(onResult.autoRecorded, 1);
    expect(notificationSource.shownConfirmationNotifications, isEmpty);
    expect(notificationSource.shownAddedNotifications, hasLength(1));
    expect(
      notificationSource.shownAddedNotifications.single.title,
      'Dhare – Transaction Added',
    );

    // With Transaction Added Alerts disabled, Auto-Sync still records silently.
    await settingsRepository.saveSettings(
      SmsSyncSettings(
        isEnabled: true,
        syncMode: SmsSyncMode.autoSync,
        bocEnabled: true,
        showPostRecordAlerts: false,
        rawSmsRetentionDays: 30,
        updatedAt: baseTime,
      ),
    );
    notificationSource.enqueueIncomingForSync(
      bocNotification(
        key: 'k_auto_only_2',
        exactFingerprint: 'fp_auto_only_2',
        body:
            'Online Transfer Debit Rs 2700.00 From A/C No XXXXXXXXXX906. '
            'Balance available Rs 3079.13 - Thank you for banking with BOC',
        timestamp: baseTime.add(const Duration(minutes: 15)),
      ),
    );
    final SmsSyncCycleResult offResult = await processor.processPendingQueue(
      engineKind: SmsEngineKind.main,
      ownerToken: 'main_auto_off',
    );
    expect(offResult.autoRecorded, 1);
    expect(notificationSource.shownConfirmationNotifications, isEmpty);
    expect(notificationSource.shownAddedNotifications, hasLength(1));
  });

  test('strict production SmsSyncProcessor rejects unknown senders, arbitrary phone numbers, and open-sender alerts', () async {
    await settingsRepository.saveSettings(
      SmsSyncSettings(
        isEnabled: true,
        syncMode: SmsSyncMode.autoSync,
        bocEnabled: true,
        updatedAt: baseTime,
      ),
    );
    notificationSource.setAppNotificationsEnabled(true);

    // 1. Arbitrary phone number with familiar Sampath body -> rejected.
    notificationSource.enqueueIncomingForSync(
      IncomingSmsNotification(
        notificationKey: 'strict_phone_1',
        packageName: 'com.google.android.apps.messaging',
        sender: '+94770000001',
        body:
            'LKR 1,430.00 debited from AC 8122 via ATM at ICBS CASH SET '
            '03/11/2026 07:52:49 To Inq Call 0112303050 Get protected '
            '-Do not Share OTP',
        receivedAt: baseTime,
        exactFingerprint: 'fp_strict_phone_1',
      ),
    );
    // 2. Open-sender merchant alert -> rejected.
    notificationSource.enqueueIncomingForSync(
      IncomingSmsNotification(
        notificationKey: 'strict_merchant_1',
        packageName: 'com.google.android.apps.messaging',
        sender: 'PickMe',
        body: 'PickMe: Paid LKR 890.00 for your ride via Visa ****4102.',
        receivedAt: baseTime.add(const Duration(minutes: 1)),
        exactFingerprint: 'fp_strict_merchant_1',
      ),
    );

    final SmsSyncCycleResult result = await processor.processPendingQueue(
      engineKind: SmsEngineKind.main,
      ownerToken: 'main_strict_reject',
    );
    // Non-bank senders never enter the bank SMS pipeline: skipped, not held.
    expect(result.incomingClaimed, 2);
    expect(result.incomingSkipped, 2);
    expect(result.incomingRejected, 0);
    expect(result.pendingSaved, 0);
    expect(result.autoRecorded, 0);
    expect(await pendingRepository.getPendingTransactions(), isEmpty);
    expect(await transactionRepository.getTransactions(), isEmpty);
    expect(notificationSource.shownConfirmationNotifications, isEmpty);
    expect(notificationSource.shownAddedNotifications, isEmpty);

    // Even if a dev parser with open-sender enabled were supplied,
    // SmsSyncProcessor never records or queues unknown-sender notifications.
    final SmsSyncProcessor devOpenProcessor = SmsSyncProcessor(
      notificationSource: notificationSource,
      settingsRepository: settingsRepository,
      mappingRepository: mappingRepository,
      pendingSmsRepository: pendingRepository,
      transactionRepository: transactionRepository,
      accountRepository: accountRepository,
      parser: const SmsTransactionParser.development(
        allowOpenSenderFallback: true,
      ),
      clock: () => baseTime,
    );
    notificationSource.enqueueIncomingForSync(
      IncomingSmsNotification(
        notificationKey: 'strict_open_guard',
        packageName: 'com.google.android.apps.messaging',
        sender: 'PickMe',
        body: 'PickMe: Paid LKR 890.00 for your ride via Visa ****4102.',
        receivedAt: baseTime.add(const Duration(minutes: 2)),
        exactFingerprint: 'fp_strict_open_guard',
      ),
    );
    final SmsSyncCycleResult guarded = await devOpenProcessor
        .processPendingQueue(
          engineKind: SmsEngineKind.main,
          ownerToken: 'main_open_guard',
        );
    expect(guarded.incomingSkipped, 1);
    expect(guarded.incomingRejected, 0);
    expect(guarded.pendingSaved, 0);
    expect(guarded.autoRecorded, 0);
  });

  test('strict production fails closed across all six unconfigured banks without creating transactions or selecting unrelated accounts', () async {
    await settingsRepository.saveSettings(
      SmsSyncSettings(
        isEnabled: true,
        syncMode: SmsSyncMode.autoSync,
        bocEnabled: true,
        updatedAt: baseTime,
      ),
    );
    notificationSource.setAppNotificationsEnabled(true);

    final List<({String id, String sender, String body})> unconfiguredSms = [
      (
        id: 'comb',
        sender: 'COMB',
        body: 'Dear Cardholder, Purchase at My Fees lk COLOMBO 01 LK for LKR 22,500.00 on 15/07/26 08:09 PM has been authorised on your debit card ending #**.',
      ),
      (
        id: 'hnb',
        sender: 'HNB_UNCONF',
        body: 'HNB SMS ALERT: PURCHASE, Debit account : 1980***9498, Location : SUPER MART, LK, Amount : 4530.00 LKR, Av.Bal : 7792.66 LKR, Date : 16.11.26, Time : 20:33',
      ),
      (
        id: 'pb',
        sender: 'PB',
        body: 'Dear Sir/Madam, Your A/C 053-2001****18 has been Credited by Rs. 1,000.00 (CDM @09:20 04/09/2026 at Nawalapitiya). [Av_Bal: Rs. 91,593.63 as of SMS]',
      ),
      (
        id: 'pabc',
        sender: 'PABC',
        body: 'Yr A/C **1000 Debited LKR 3,935.00:[CEFTOUT/6010/0004681906/shoe rack/CFT] on 10-08 14:20:00 As of available bal : 21,394.56 - 0114667222',
      ),
      (
        id: 'seylan',
        sender: 'SEYLAN',
        body: 'Your Account 036012815850120 was debited by LKR 9,500.00 DEBIT - IB CEFTS on 31/01/2024 01:37:45 PM. Thank you. SEYLAN SMS ALERT',
      ),
      (
        id: 'sampath',
        sender: 'SAMPATH',
        body: 'LKR 1,430.00 debited from AC 8122 via ATM at ICBS CASH SET 03/11/2026 07:52:49 To Inq Call 0112303050 Get protected -Do not Share OTP',
      ),
    ];

    for (final item in unconfiguredSms) {
      notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'strict_unconf_${item.id}',
          packageName: 'com.google.android.apps.messaging',
          sender: item.sender,
          body: item.body,
          receivedAt: baseTime,
          exactFingerprint: 'fp_strict_unconf_${item.id}',
        ),
      );
    }

    final SmsSyncProcessor strictUnconfiguredProcessor = SmsSyncProcessor(
      notificationSource: notificationSource,
      settingsRepository: settingsRepository,
      mappingRepository: mappingRepository,
      pendingSmsRepository: pendingRepository,
      transactionRepository: transactionRepository,
      accountRepository: accountRepository,
      parser: SmsTransactionParser(
        isReleaseBuild: true,
        formatDetector: BankFormatDetector(
          senderRegistry: buildLegacyUnverifiedBocRegistry(),
          isReleaseBuild: true,
        ),
      ),
      clock: () => baseTime,
    );

    final SmsSyncCycleResult result = await strictUnconfiguredProcessor
        .processPendingQueue(
          engineKind: SmsEngineKind.main,
          ownerToken: 'main_unconf_6',
        );
    expect(result.incomingClaimed, 6);
    expect(result.incomingSkipped, 6);
    expect(result.incomingRejected, 0);
    expect(result.pendingSaved, 0);
    expect(result.autoRecorded, 0);
    expect(await pendingRepository.getPendingTransactions(), isEmpty);
    expect(await transactionRepository.getTransactions(), isEmpty);
    expect(
      (await accountRepository.getAccountById('acc_boc'))!.balanceMinor,
      1000000,
    );
    expect(
      (await accountRepository.getAccountById('acc_sampath'))!.balanceMinor,
      50000,
    );
    expect(notificationSource.shownConfirmationNotifications, isEmpty);
    expect(notificationSource.shownAddedNotifications, isEmpty);
  });

  group('Phase B4.8 — Rejected notification retention & retry safety', () {
    test('retains unverified BOC sender in rejected status without retry loop, preserves Auto-Sync block, and rechecks cleanly on explicit retry', () async {
      await settingsRepository.saveSettings(
        SmsSyncSettings(
          isEnabled: true,
          syncMode: SmsSyncMode.autoSync,
          bocEnabled: true,
          updatedAt: baseTime,
        ),
      );
      final FakeSmsNotificationSource dedupSource = FakeSmsNotificationSource(
        clock: () => baseTime,
        deduplicateProcessedFingerprints: true,
      );
      addTearDown(dedupSource.dispose);

      // Strict production processor with explicit legacyUnverified BOC registry.
      final SmsSyncProcessor strictProcessor = SmsSyncProcessor(
        notificationSource: dedupSource,
        settingsRepository: settingsRepository,
        mappingRepository: mappingRepository,
        pendingSmsRepository: pendingRepository,
        transactionRepository: transactionRepository,
        accountRepository: accountRepository,
        parser: SmsTransactionParser(
          isReleaseBuild: true,
          formatDetector: BankFormatDetector(
            senderRegistry: buildLegacyUnverifiedBocRegistry(),
            isReleaseBuild: true,
          ),
        ),
        clock: () => baseTime,
      );

      final IncomingSmsNotification genuineBocCredit = IncomingSmsNotification(
        notificationKey: 'nk_b48_boc_1',
        packageName: 'com.google.android.apps.messaging',
        sender: 'BOCSMS',
        body:
            'Online Transfer Credit Rs 5000.00 To A/C No XXXXXXXXXX906. '
            'Balance available Rs 15000.00 - Thank you for banking with BOC',
        receivedAt: baseTime,
        exactFingerprint: 'fp_b48_boc_1',
      );
      dedupSource.enqueueIncomingForSync(genuineBocCredit);

      final SmsSyncCycleResult first = await strictProcessor
          .processPendingQueue(
            engineKind: SmsEngineKind.main,
            ownerToken: 'b48_strict_1',
          );
      expect(first.incomingClaimed, 1);
      expect(first.incomingRejected, 1);
      expect(first.incomingSkipped, 0);
      expect(first.pendingSaved, 0);
      expect(first.autoRecorded, 0);
      expect(first.failedCount, 0);
      expect(await pendingRepository.getPendingTransactions(), isEmpty);
      expect(await transactionRepository.getTransactions(), isEmpty);

      final NativeQueueDiagnostics diag1 = await dedupSource
          .getQueueDiagnostics();
      expect(diag1.queuedIncomingCount, 0);
      expect(diag1.failedIncomingCount, 0);
      expect(diag1.rejectedIncomingCount, 1);
      expect(diag1.rejectedIncomingItems.single.sender, 'BOCSMS');
      expect(
        diag1.rejectedIncomingItems.single.rejectionReason,
        NativeIncomingRejectionReason.unverifiedSender,
      );
      expect(
        diag1.rejectedIncomingItems.single.detectedBankFormat,
        'bankOfCeylon',
      );

      // Re-draining does NOT enter an automatic retry loop.
      final SmsSyncCycleResult idle = await strictProcessor.processPendingQueue(
        engineKind: SmsEngineKind.main,
        ownerToken: 'b48_strict_idle',
      );
      expect(idle.incomingClaimed, 0);

      // Duplicate OS callback is ignored cleanly while row is rejected.
      dedupSource.enqueueIncomingForSync(genuineBocCredit);
      expect(
        (await dedupSource.getQueueDiagnostics()).rejectedIncomingCount,
        1,
      );

      // Explicit retry while still unverified rechecks and returns to rejected.
      expect(await dedupSource.retryRejectedQueueItems(), 1);
      final SmsSyncCycleResult retriedStillUnverified = await strictProcessor
          .processPendingQueue(
            engineKind: SmsEngineKind.main,
            ownerToken: 'b48_strict_retry_1',
          );
      expect(retriedStillUnverified.incomingRejected, 1);
      expect(
        (await dedupSource.getQueueDiagnostics()).rejectedIncomingCount,
        1,
      );
      expect(await transactionRepository.getTransactions(), isEmpty);

      // Explicit production Auto-Sync evaluator never permits unknown senders or
      // unverified legacy senders in release/production builds.
      const SmsAutoSyncEligibilityEvaluator strictEvaluator =
          SmsAutoSyncEligibilityEvaluator();
      final SmsAccountMatchResult bocMatchForCheck = SmsAccountMatchResult(
        status: SmsAccountMatchStatus.matched,
        confidence: AccountMatchConfidence.exactMapping,
        matchedAccount: await accountRepository.getAccountById('acc_boc'),
        mapping: (await mappingRepository.getMappings()).first,
        allowAutoSync: true,
      );
      final SmsSyncSettings currentSettings = await settingsRepository
          .getSettings();
      expect(
        strictEvaluator
            .evaluate(
              settings: currentSettings,
              parseSuccess: true,
              bankFormat: SmsBankFormat.bankOfCeylon,
              amountMinor: 250000,
              transactionType: SmsTransactionType.credit,
              confidence: 0.99,
              validation: SmsValidationResult(),
              isPossibleDuplicate: false,
              accountMatch: bocMatchForCheck,
              senderVerificationStatus:
                  SenderAliasVerificationStatus.legacyUnverified,
              allowLegacyUnverifiedSenders: false,
              isReleaseBuild: true,
            )
            .isEligible,
        isFalse,
      );
      expect(
        strictEvaluator
            .evaluate(
              settings: currentSettings,
              parseSuccess: true,
              bankFormat: SmsBankFormat.bankOfCeylon,
              amountMinor: 250000,
              transactionType: SmsTransactionType.credit,
              confidence: 0.99,
              validation: SmsValidationResult(),
              isPossibleDuplicate: false,
              accountMatch: bocMatchForCheck,
              senderVerificationStatus:
                  SenderAliasVerificationStatus.unconfigured,
              allowLegacyUnverifiedSenders: true,
              isReleaseBuild: false,
            )
            .isEligible,
        isFalse,
      );

      // Even if BOC is explicitly permitted in non-release testing under Review
      // First mode, explicit retry clears the rejected item without Auto-Sync.
      await settingsRepository.saveSettings(
        currentSettings.copyWith(syncMode: SmsSyncMode.review),
      );
      final SmsSyncProcessor legacyOptInProcessor = SmsSyncProcessor(
        notificationSource: dedupSource,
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
      );
      expect(await dedupSource.retryRejectedQueueItems(), 1);
      final SmsSyncCycleResult retriedOptIn = await legacyOptInProcessor
          .processPendingQueue(
            engineKind: SmsEngineKind.main,
            ownerToken: 'b48_opt_in_retry',
          );
      expect(retriedOptIn.pendingSaved, 1);
      expect(retriedOptIn.autoRecorded, 0);
      expect(
        (await dedupSource.getQueueDiagnostics()).rejectedIncomingCount,
        0,
      );
    });

    test('retains unsupported BOC formats and financial unknown-sender SMS as rejected while discarding OTPs and non-financial unknown SMS', () async {
      await settingsRepository.saveSettings(
        SmsSyncSettings(
          isEnabled: true,
          syncMode: SmsSyncMode.autoSync,
          bocEnabled: true,
          updatedAt: baseTime,
        ),
      );

      final SmsSyncProcessor legacyOptInProcessor = SmsSyncProcessor(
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
      );

      // 1. Unsupported BOC format (real-world style wording not in regex).
      notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_boc_unsupported',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body:
              'BOC Alert: Your A/C XXXXXXXXXX906 credited with LKR 12,500.00 '
              'via CEFT Ref 998811 on 2026-12-21.',
          receivedAt: baseTime,
          exactFingerprint: 'fp_boc_unsupported',
        ),
      );
      // 2. Financial-looking SMS from unknown phone sender -> retained as unknown_sender, sanitized in diagnostics.
      notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_unknown_fin',
          packageName: 'com.google.android.apps.messaging',
          sender: '+94771234567',
          body: 'Your A/C ****9911 was debited LKR 3,400.00 at Coffee Shop.',
          receivedAt: baseTime,
          exactFingerprint: 'fp_unknown_fin',
        ),
      );
      // 3. Non-financial personal SMS from unknown phone sender -> discarded cleanly.
      notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_unknown_chat',
          packageName: 'com.google.android.apps.messaging',
          sender: '+94779998888',
          body: 'Hey, are we meeting for lunch at 1pm?',
          receivedAt: baseTime,
          exactFingerprint: 'fp_unknown_chat',
        ),
      );
      // 4. OTP from BOC -> discarded cleanly, never retained.
      notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_boc_otp',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body: 'Your BOC OTP is 445566 for LKR 1,000.00. Do not share.',
          receivedAt: baseTime,
          exactFingerprint: 'fp_boc_otp',
        ),
      );

      final SmsSyncCycleResult cycle = await legacyOptInProcessor
          .processPendingQueue(
            engineKind: SmsEngineKind.main,
            ownerToken: 'b48_mixed',
          );
      expect(cycle.incomingClaimed, 4);
      // Only the recognised-bank format mismatch is held; non-bank senders
      // (unknown phone numbers) are ignored entirely.
      expect(cycle.incomingRejected, 1);
      expect(cycle.incomingSkipped, 3);
      expect(cycle.pendingSaved, 0);
      expect(cycle.autoRecorded, 0);
      expect(await pendingRepository.getPendingTransactions(), isEmpty);
      expect(await transactionRepository.getTransactions(), isEmpty);

      final NativeQueueDiagnostics diag = await notificationSource
          .getQueueDiagnostics();
      expect(diag.rejectedIncomingCount, 1);
      expect(diag.rejectedIncomingItems[0].sender, 'BOC');
      expect(
        diag.rejectedIncomingItems[0].rejectionReason,
        NativeIncomingRejectionReason.unsupportedBankFormat,
      );
    });

    test('Phase B4.9 Task 1 — NewUI targetAccountType-only mappings support unique Auto-Sync, deduplication, allowAutoSync=false, and Review First fallback on ambiguity', () async {
      await settingsRepository.saveSettings(
        SmsSyncSettings(
          isEnabled: true,
          syncMode: SmsSyncMode.autoSync,
          updatedAt: baseTime,
        ),
      );
      await accountRepository.addAccount(
        const Account(
          id: 'acc_comb_sav',
          name: 'Commercial Bank',
          subtitle: 'Savings •••• 1122',
          color: Color(0xFF0077C8),
          balanceMinor: 500000,
          currency: Currency.lkr,
        ),
      );
      await accountRepository.addAccount(
        const Account(
          id: 'acc_cash_com',
          name: 'Cash on Hand',
          subtitle: 'Physical Wallet (Daily)',
          color: Color(0xFFB45309),
          balanceMinor: 20000,
          currency: Currency.lkr,
          type: AccountType.cash,
        ),
      );
      await mappingRepository.upsertMapping(
        SmsAccountMapping(
          id: 'map_newui_comb_sav',
          bankFormat: SmsBankFormat.commercialBankOfCeylon.name,
          accountId: null,
          targetAccountType: 'savings',
          allowAutoSync: true,
          createdAt: baseTime,
        ),
      );

      final TrustedBankSenderRegistry testVerifiedRegistry =
          TrustedBankSenderRegistry.fromEntries(
            entries: const [
              TrustedSenderAliasEntry(
                bankFormat: SmsBankFormat.commercialBankOfCeylon,
                alias: 'TESTCOMB',
                verificationStatus: SenderAliasVerificationStatus.verified,
                verificationNote: 'Test-only synthetic verified sender',
              ),
            ],
          );

      final SmsSyncProcessor verifiedProcessor = SmsSyncProcessor(
        notificationSource: notificationSource,
        settingsRepository: settingsRepository,
        mappingRepository: mappingRepository,
        pendingSmsRepository: pendingRepository,
        transactionRepository: transactionRepository,
        accountRepository: accountRepository,
        parser: SmsTransactionParser(
          formatDetector: BankFormatDetector(
            senderRegistry: testVerifiedRegistry,
          ),
        ),
        clock: () => baseTime,
      );

      const String combCreditBody =
          'Credit for LKR 2,500.00 to 11223344 at 10:15 at COLOMBO.';

      // 1. Unique verified Commercial Savings rule with allowAutoSync=true records & updates balance,
      // and duplicate redelivery does not create a second transaction.
      notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_b49_comb_1',
          packageName: 'com.google.android.apps.messaging',
          sender: 'TESTCOMB',
          body: combCreditBody,
          receivedAt: baseTime,
          exactFingerprint: 'fp_b49_comb_1',
        ),
      );

      final SmsSyncCycleResult uniqueAutoCycle = await verifiedProcessor
          .processPendingQueue(
            engineKind: SmsEngineKind.main,
            ownerToken: 'b49_unique_auto',
          );
      expect(uniqueAutoCycle.incomingClaimed, 1);
      expect(uniqueAutoCycle.failedCount, 0);
      expect(uniqueAutoCycle.incomingRejected, 0);
      expect(uniqueAutoCycle.pendingSaved, 0);
      expect(uniqueAutoCycle.autoRecorded, 1);
      expect(
        (await accountRepository.getAccountById('acc_comb_sav'))!.balanceMinor,
        500000 + 250000,
      );
      expect(await transactionRepository.getTransactions(), hasLength(1));

      notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_b49_comb_1_dup',
          packageName: 'com.google.android.apps.messaging',
          sender: 'TESTCOMB',
          body: combCreditBody,
          receivedAt: baseTime,
          exactFingerprint: 'fp_b49_comb_1',
        ),
      );
      final SmsSyncCycleResult duplicateAutoCycle = await verifiedProcessor
          .processPendingQueue(
            engineKind: SmsEngineKind.main,
            ownerToken: 'b49_dup_auto',
          );
      expect(duplicateAutoCycle.incomingSkipped, 1);
      expect(duplicateAutoCycle.autoRecorded, 0);
      expect(await transactionRepository.getTransactions(), hasLength(1));
      expect(
        (await accountRepository.getAccountById('acc_comb_sav'))!.balanceMinor,
        500000 + 250000,
      );

      // 2. allowAutoSync=false routes matched transaction to Review First instead of ledger.
      await mappingRepository.upsertMapping(
        SmsAccountMapping(
          id: 'map_newui_comb_sav',
          bankFormat: SmsBankFormat.commercialBankOfCeylon.name,
          accountId: null,
          targetAccountType: 'savings',
          allowAutoSync: false,
          createdAt: baseTime,
        ),
      );
      notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_b49_comb_2',
          packageName: 'com.google.android.apps.messaging',
          sender: 'TESTCOMB',
          body: 'Credit for LKR 1,200.00 to 11223344 at 11:00 at KANDY.',
          receivedAt: baseTime.add(const Duration(minutes: 45)),
          exactFingerprint: 'fp_b49_comb_2',
        ),
      );
      final SmsSyncCycleResult disallowedCycle = await verifiedProcessor
          .processPendingQueue(
            engineKind: SmsEngineKind.main,
            ownerToken: 'b49_disallowed_auto',
          );
      expect(disallowedCycle.autoRecorded, 0);
      expect(disallowedCycle.pendingSaved, 1);
      final pendingAfterDisallowed = await pendingRepository
          .getPendingTransactions(status: PendingSmsStatus.pending);
      expect(pendingAfterDisallowed, hasLength(1));
      expect(pendingAfterDisallowed.single.matchedAccountId, 'acc_comb_sav');

      // 3. Second Commercial LKR Savings account makes matching ambiguous -> blocks Auto-Sync
      // even when allowAutoSync=true and saves in Review First with unmatched account & warning.
      await mappingRepository.upsertMapping(
        SmsAccountMapping(
          id: 'map_newui_comb_sav',
          bankFormat: SmsBankFormat.commercialBankOfCeylon.name,
          accountId: null,
          targetAccountType: 'savings',
          allowAutoSync: true,
          createdAt: baseTime,
        ),
      );
      await accountRepository.addAccount(
        const Account(
          id: 'acc_comb_sav_2',
          name: 'Commercial Bank Plus',
          subtitle: 'Savings •••• 3344',
          color: Color(0xFF0077C8),
          balanceMinor: 100000,
          currency: Currency.lkr,
        ),
      );
      notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_b49_comb_3',
          packageName: 'com.google.android.apps.messaging',
          sender: 'TESTCOMB',
          body: 'Credit for LKR 3,000.00 to 11223344 at 12:00 at GALLE.',
          receivedAt: baseTime.add(const Duration(minutes: 105)),
          exactFingerprint: 'fp_b49_comb_3',
        ),
      );
      final SmsSyncCycleResult ambiguousCycle = await verifiedProcessor
          .processPendingQueue(
            engineKind: SmsEngineKind.main,
            ownerToken: 'b49_ambiguous',
          );
      expect(ambiguousCycle.autoRecorded, 0);
      expect(ambiguousCycle.pendingSaved, 1);
      final pendingAll = await pendingRepository.getPendingTransactions(
        status: PendingSmsStatus.pending,
      );
      expect(pendingAll, hasLength(2));
      final PendingSmsTransaction ambiguousPending = pendingAll.firstWhere(
        (PendingSmsTransaction item) => item.notificationKey == 'nk_b49_comb_3',
      );
      expect(ambiguousPending.matchedAccountId, isNull);
      expect(
        ambiguousPending.validationWarnings.any(
          (String w) => w.contains('Multiple'),
        ),
        isTrue,
      );
    });

    test('Phase B4.9 Task 2 — enforces evidence-based sender verification, package/source checks, spoofing isolation, and B4.8 retention/retry/dismiss', () async {
      await settingsRepository.saveSettings(
        SmsSyncSettings(
          isEnabled: true,
          syncMode: SmsSyncMode.autoSync,
          updatedAt: baseTime,
        ),
      );
      await accountRepository.addAccount(
        const Account(
          id: 'acc_comb_sav_t2',
          name: 'Commercial Bank',
          subtitle: 'Savings •••• 1122',
          color: Color(0xFF0077C8),
          balanceMinor: 500000,
          currency: Currency.lkr,
        ),
      );
      await mappingRepository.upsertMapping(
        SmsAccountMapping(
          id: 'map_comb_t2',
          bankFormat: SmsBankFormat.commercialBankOfCeylon.name,
          accountId: null,
          targetAccountType: 'savings',
          allowAutoSync: true,
          createdAt: baseTime,
        ),
      );

      final FakeSmsNotificationSource dedupSource = FakeSmsNotificationSource(
        deduplicateProcessedFingerprints: true,
        clock: () => baseTime,
      );
      addTearDown(dedupSource.dispose);

      final TrustedBankSenderRegistry strictCustomRegistry =
          buildLegacyUnverifiedBocRegistry().withAdditionalEntries([
            const TrustedSenderAliasEntry(
              bankFormat: SmsBankFormat.commercialBankOfCeylon,
              alias: 'TEST-COMB-VERIFIED',
              verificationStatus: SenderAliasVerificationStatus.verified,
              alertChannel: 'core_account',
              verificationEvidence: 'synthetic_carrier_trace_2',
              verificationNote: 'Test package & source verified alias.',
              allowedPackageNames: {'com.google.android.apps.messaging'},
              supportedSenderSources: {'messaging_person'},
            ),
          ]);

      final SmsSyncProcessor task2Processor = SmsSyncProcessor(
        notificationSource: dedupSource,
        settingsRepository: settingsRepository,
        mappingRepository: mappingRepository,
        pendingSmsRepository: pendingRepository,
        transactionRepository: transactionRepository,
        accountRepository: accountRepository,
        parser: SmsTransactionParser(
          formatDetector: BankFormatDetector(
            senderRegistry: strictCustomRegistry,
            isReleaseBuild: true,
          ),
          isReleaseBuild: true,
        ),
        clock: () => baseTime,
      );

      // 1. Verified sender + matching package/source + recognized format -> Auto-Syncs safely.
      dedupSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_t2_verified_ok',
          packageName: 'com.google.android.apps.messaging',
          sender: 'test_comb_verified',
          senderSource: 'messaging_person',
          body: 'Credit for LKR 2,500.00 to 11223344 at 10:15 at COLOMBO.',
          receivedAt: baseTime,
          exactFingerprint: 'fp_t2_verified_ok',
        ),
      );
      // 2. Verified sender + unsupported format -> held in B4.8 rejected (unsupportedBankFormat).
      dedupSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_t2_verified_unsupported',
          packageName: 'com.google.android.apps.messaging',
          sender: 'TEST-COMB-VERIFIED',
          senderSource: 'messaging_person',
          body: 'COMB Transfer of LKR 1,100.00 completed from your account.',
          receivedAt: baseTime,
          exactFingerprint: 'fp_t2_verified_unsupported',
        ),
      );
      // 3. Verified sender delivered via unauthorized app package -> held as unverifiedSender, never Auto-Syncs.
      dedupSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_t2_wrong_pkg',
          packageName: 'com.untrusted.thirdparty.sms',
          sender: 'TEST-COMB-VERIFIED',
          senderSource: 'messaging_person',
          body: 'Credit for LKR 9,999.00 to 11223344 at 10:16 at COLOMBO.',
          receivedAt: baseTime,
          exactFingerprint: 'fp_t2_wrong_pkg',
        ),
      );
      // 4. Legacy non-candidate BOC sender in release mode -> held as unverifiedSender.
      dedupSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_t2_boc_legacy',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOCSMS',
          body:
              'Online Transfer Credit Rs 5000.00 To A/C No XXXXXXXXXX906. '
              'Balance available Rs 15000.00 - Thank you for banking with BOC',
          receivedAt: baseTime,
          exactFingerprint: 'fp_t2_boc',
        ),
      );
      // 5. Spoofing attempt using Commercial Bank signature from unknown sender -> held as unknownSender with bank hint.
      dedupSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_t2_spoof_body',
          packageName: 'com.google.android.apps.messaging',
          sender: 'ALERTMSG',
          senderSource: 'messaging_person',
          body:
              'Dear Cardholder, Purchase at My Fees lk COLOMBO 01 LK for '
              'LKR 4,500.00 on 15/07/26 08:09 PM has been authorised on your '
              'debit card ending #**12.',
          receivedAt: baseTime,
          exactFingerprint: 'fp_t2_spoof_body',
        ),
      );
      // 6. Unknown sender + non-financial message -> ACK-skipped, not retained.
      dedupSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_t2_unknown_chat',
          packageName: 'com.google.android.apps.messaging',
          sender: '+94771234567',
          senderSource: 'messaging_person',
          body: 'See you tomorrow at 5pm!',
          receivedAt: baseTime,
          exactFingerprint: 'fp_t2_unknown_chat',
        ),
      );

      final SmsSyncCycleResult firstCycle = await task2Processor
          .processPendingQueue(
            engineKind: SmsEngineKind.main,
            ownerToken: 'b49_t2_cycle1',
          );
      expect(firstCycle.autoRecorded, 1);
      expect(firstCycle.incomingRejected, 3);
      expect(firstCycle.incomingSkipped, 2);
      expect(await transactionRepository.getTransactions(), hasLength(1));

      final NativeQueueDiagnostics diag = await dedupSource
          .getQueueDiagnostics();
      expect(diag.rejectedIncomingCount, 3);
      expect(
        diag.rejectedIncomingItems.any(
          (RejectedIncomingQueueItem item) =>
              item.rejectionReason ==
                  NativeIncomingRejectionReason.unsupportedBankFormat &&
              item.detectedBankFormat ==
                  SmsBankFormat.commercialBankOfCeylon.name,
        ),
        isTrue,
      );
      // Spoofed body from a non-bank sender is ignored, never held.
      expect(
        diag.rejectedIncomingItems.any(
          (RejectedIncomingQueueItem item) =>
              item.rejectionReason ==
              NativeIncomingRejectionReason.unknownSender,
        ),
        isFalse,
      );

      // Explicit retry keeps still-unverified items rejected; dismiss removes and blocks redelivery.
      expect(await dedupSource.retryRejectedQueueItems(), 3);
      final SmsSyncCycleResult retryCycle = await task2Processor
          .processPendingQueue(
            engineKind: SmsEngineKind.main,
            ownerToken: 'b49_t2_retry',
          );
      expect(retryCycle.incomingRejected, 3);
      expect(retryCycle.autoRecorded, 0);

      final RejectedIncomingQueueItem firstRejected =
          (await dedupSource.getQueueDiagnostics()).rejectedIncomingItems.first;
      expect(
        await dedupSource.dismissRejectedQueueItem(
          queueId: firstRejected.queueId,
        ),
        isTrue,
      );
      expect(
        (await dedupSource.getQueueDiagnostics()).rejectedIncomingCount,
        2,
      );
      // Repeated notification callback after dismiss stays blocked.
      dedupSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_t2_verified_unsupported',
          packageName: 'com.google.android.apps.messaging',
          sender: 'TEST-COMB-VERIFIED',
          senderSource: 'messaging_person',
          body: 'COMB Transfer of LKR 1,100.00 completed from your account.',
          receivedAt: baseTime,
          exactFingerprint: 'fp_t2_verified_unsupported',
        ),
      );
      final SmsSyncCycleResult postDismissCycle = await task2Processor
          .processPendingQueue(
            engineKind: SmsEngineKind.main,
            ownerToken: 'b49_t2_post_dismiss',
          );
      expect(postDismissCycle.incomingClaimed, 0);
    });

    test('Phase B4.9 Task 2 follow-up — fails closed when required senderSource is missing/invalid and supports unrestricted & recovered native queue rows', () async {
      await settingsRepository.saveSettings(
        SmsSyncSettings(
          isEnabled: true,
          syncMode: SmsSyncMode.autoSync,
          updatedAt: baseTime,
        ),
      );
      await accountRepository.addAccount(
        const Account(
          id: 'acc_comb_followup',
          name: 'Commercial Bank',
          subtitle: 'Savings •••• 1122',
          color: Color(0xFF0077C8),
          balanceMinor: 500000,
          currency: Currency.lkr,
        ),
      );
      await mappingRepository.upsertMapping(
        SmsAccountMapping(
          id: 'map_comb_followup',
          bankFormat: SmsBankFormat.commercialBankOfCeylon.name,
          accountId: null,
          targetAccountType: 'savings',
          allowAutoSync: true,
          createdAt: baseTime,
        ),
      );

      final FakeSmsNotificationSource dedupSource = FakeSmsNotificationSource(
        deduplicateProcessedFingerprints: true,
        clock: () => baseTime,
      );
      addTearDown(dedupSource.dispose);

      final TrustedBankSenderRegistry registry =
          const TrustedBankSenderRegistry().withAdditionalEntries([
            const TrustedSenderAliasEntry(
              bankFormat: SmsBankFormat.commercialBankOfCeylon,
              alias: 'TEST-SRC-REQUIRED',
              verificationStatus: SenderAliasVerificationStatus.verified,
              allowedPackageNames: {'com.google.android.apps.messaging'},
              supportedSenderSources: {'messaging_person'},
            ),
            const TrustedSenderAliasEntry(
              bankFormat: SmsBankFormat.commercialBankOfCeylon,
              alias: 'TEST-SRC-ANY',
              verificationStatus: SenderAliasVerificationStatus.verified,
              allowedPackageNames: {'com.google.android.apps.messaging'},
            ),
          ]);

      final SmsSyncProcessor followUpProcessor = SmsSyncProcessor(
        notificationSource: dedupSource,
        settingsRepository: settingsRepository,
        mappingRepository: mappingRepository,
        pendingSmsRepository: pendingRepository,
        transactionRepository: transactionRepository,
        accountRepository: accountRepository,
        parser: SmsTransactionParser(
          formatDetector: BankFormatDetector(
            senderRegistry: registry,
            isReleaseBuild: true,
          ),
          isReleaseBuild: true,
        ),
        clock: () => baseTime,
      );

      // 1. Required source present and valid -> Auto-Syncs.
      dedupSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_fu_valid_src',
          packageName: 'com.google.android.apps.messaging',
          sender: 'TEST-SRC-REQUIRED',
          senderSource: 'messaging_person',
          body: 'Credit for LKR 1,000.00 to 11223344 at 09:00 at COLOMBO.',
          receivedAt: baseTime,
          exactFingerprint: 'fp_fu_valid_src',
        ),
      );
      // 2. Required source missing -> fails closed into B4.8 rejected (unverifiedSender).
      dedupSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_fu_missing_src',
          packageName: 'com.google.android.apps.messaging',
          sender: 'TEST-SRC-REQUIRED',
          senderSource: null,
          body: 'Credit for LKR 2,000.00 to 11223344 at 09:05 at HEAD OFFICE.',
          receivedAt: baseTime.add(const Duration(minutes: 5)),
          exactFingerprint: 'fp_fu_missing_src',
        ),
      );
      // 3. Required source invalid -> fails closed into B4.8 rejected (unverifiedSender).
      dedupSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_fu_invalid_src',
          packageName: 'com.google.android.apps.messaging',
          sender: 'TEST-SRC-REQUIRED',
          senderSource: 'notification_title',
          body: 'Credit for LKR 3,000.00 to 11223344 at 09:10 at HEAD OFFICE.',
          receivedAt: baseTime.add(const Duration(minutes: 10)),
          exactFingerprint: 'fp_fu_invalid_src',
        ),
      );
      // 4. Alias without source restrictions allows missing senderSource -> Auto-Syncs.
      dedupSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_fu_unrestricted_missing_src',
          packageName: 'com.google.android.apps.messaging',
          sender: 'TEST-SRC-ANY',
          senderSource: null,
          body: 'Credit for LKR 4,000.00 to 11223344 at 09:15 at COLOMBO.',
          receivedAt: baseTime.add(const Duration(minutes: 15)),
          exactFingerprint: 'fp_fu_unrestricted_missing_src',
        ),
      );

      final SmsSyncCycleResult cycle = await followUpProcessor
          .processPendingQueue(
            engineKind: SmsEngineKind.main,
            ownerToken: 'b49_t2_followup_1',
          );
      expect(cycle.autoRecorded, 2);
      expect(cycle.incomingRejected, 2);
      expect(await transactionRepository.getTransactions(), hasLength(2));
      expect(
        (await accountRepository.getAccountById('acc_comb_followup'))!
            .balanceMinor,
        500000 + 100000 + 400000,
      );
      final NativeQueueDiagnostics diag1 = await dedupSource
          .getQueueDiagnostics();
      expect(diag1.rejectedIncomingCount, 2);
      expect(
        diag1.rejectedIncomingItems.every(
          (RejectedIncomingQueueItem item) =>
              item.rejectionReason ==
                  NativeIncomingRejectionReason.unverifiedSender &&
              item.detectedBankFormat ==
                  SmsBankFormat.commercialBankOfCeylon.name,
        ),
        isTrue,
      );

      // 5. Native queue recovery after stale processing lease with missing senderSource
      // fails closed for source-restricted alias and succeeds cleanly for unrestricted alias.
      dedupSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_fu_recovered_restricted',
          packageName: 'com.google.android.apps.messaging',
          sender: 'TEST-SRC-REQUIRED',
          senderSource: null,
          body: 'Credit for LKR 5,000.00 to 11223344 at 09:20 at COLOMBO.',
          receivedAt: baseTime.add(const Duration(minutes: 20)),
          exactFingerprint: 'fp_fu_recovered_restricted',
        ),
      );
      dedupSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_fu_recovered_unrestricted',
          packageName: 'com.google.android.apps.messaging',
          sender: 'TEST-SRC-ANY',
          senderSource: null,
          body: 'Credit for LKR 6,000.00 to 11223344 at 09:25 at COLOMBO.',
          receivedAt: baseTime.add(const Duration(minutes: 25)),
          exactFingerprint: 'fp_fu_recovered_unrestricted',
        ),
      );
      // Simulate interrupted worker claiming rows then releasing before completion.
      expect(
        await dedupSource.acquireSyncLease(
          engineKind: SmsEngineKind.headless,
          ownerToken: 'crashed_worker',
        ),
        isTrue,
      );
      final List<IncomingSmsNotification> abandoned = await dedupSource
          .claimNextIncomingBatch(ownerToken: 'crashed_worker');
      expect(abandoned, hasLength(2));
      expect(await dedupSource.releaseSyncLease('crashed_worker'), isTrue);

      final SmsSyncCycleResult recoveryCycle = await followUpProcessor
          .processPendingQueue(
            engineKind: SmsEngineKind.main,
            ownerToken: 'b49_t2_followup_recovery',
          );
      expect(recoveryCycle.autoRecorded, 1);
      expect(recoveryCycle.incomingRejected, 1);
      expect(
        (await dedupSource.getQueueDiagnostics()).rejectedIncomingCount,
        3,
      );
      expect(
        (await accountRepository.getAccountById('acc_comb_followup'))!
            .balanceMinor,
        500000 + 100000 + 400000 + 600000,
      );
    });
  });
}
