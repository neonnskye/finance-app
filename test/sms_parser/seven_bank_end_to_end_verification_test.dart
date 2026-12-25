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
import 'package:finance_app/sms_parser/data/mock_sms_samples.dart';
import 'package:finance_app/sms_parser/domain/models/incoming_sms_notification.dart';
import 'package:finance_app/sms_parser/domain/models/sms_bank_format.dart';
import 'package:finance_app/sms_parser/domain/services/bank_format_detector.dart';
import 'package:finance_app/sms_parser/domain/services/sms_notification_source.dart';
import 'package:finance_app/sms_parser/domain/services/sms_sync_processor.dart';
import 'package:finance_app/sms_parser/domain/services/sms_transaction_parser.dart';
import 'package:finance_app/sms_parser/domain/services/trusted_bank_sender_registry.dart';
import 'package:finance_app/ui/features/sms_sync/view_models/sms_sync_coordinator.dart';

import 'test_trusted_sender_registry.dart';

class _TransientFailurePendingSmsRepository implements PendingSmsRepository {
  _TransientFailurePendingSmsRepository(this._delegate);

  final PendingSmsRepository _delegate;
  bool failNextInsert = false;

  @override
  Future<List<PendingSmsTransaction>> getPendingTransactions({
    PendingSmsStatus? status,
  }) => _delegate.getPendingTransactions(status: status);

  @override
  Future<PendingSmsTransaction?> getById(String id) => _delegate.getById(id);

  @override
  Future<bool> insertIfAbsent(PendingSmsTransaction pending) async {
    if (failNextInsert) {
      failNextInsert = false;
      throw StateError('Simulated transient Drift write failure');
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
  final DateTime baseTime = DateTime(2026, 12, 10, 14, 0);

  String sampleBody(String id) => MockSmsSamples.all
      .firstWhere((MockSmsSample sample) => sample.id == id)
      .message;

  late InMemoryAccountRepository accountRepository;
  late InMemoryPendingSmsRepository pendingRepository;
  late InMemoryTransactionRepository transactionRepository;
  late InMemorySmsSyncSettingsRepository settingsRepository;
  late InMemorySmsAccountMappingRepository mappingRepository;
  late FakeSmsNotificationSource notificationSource;

  setUp(() async {
    accountRepository = InMemoryAccountRepository(
      initialAccounts: const [
        Account(
          id: 'acc_boc_sav',
          name: 'Bank of Ceylon',
          subtitle: 'Savings •••• 0906',
          color: Color(0xFFF59E0B),
          balanceMinor: 1000000,
          currency: Currency.lkr,
        ),
        Account(
          id: 'acc_comb_sav',
          name: 'Commercial Bank',
          subtitle: 'Savings •••• 5074',
          color: Color(0xFF0077C8),
          balanceMinor: 2000000,
          currency: Currency.lkr,
        ),
        Account(
          id: 'acc_hnb_sav',
          name: 'Hatton National Bank',
          subtitle: 'Savings •••• 9498',
          color: Color(0xFF0057B8),
          balanceMinor: 1500000,
          currency: Currency.lkr,
        ),
        Account(
          id: 'acc_pb_sav',
          name: "People's Bank",
          subtitle: 'Savings •••• 0018',
          color: Color(0xFF991B1B),
          balanceMinor: 1200000,
          currency: Currency.lkr,
        ),
        Account(
          id: 'acc_sampath_sav',
          name: 'Sampath Bank',
          subtitle: 'Savings •••• 8122',
          color: Color(0xFFD97706),
          balanceMinor: 1800000,
          currency: Currency.lkr,
        ),
        Account(
          id: 'acc_pabc_sav',
          name: 'Pan Asia Bank',
          subtitle: 'Savings •••• 1000',
          color: Color(0xFF0F766E),
          balanceMinor: 900000,
          currency: Currency.lkr,
        ),
        Account(
          id: 'acc_seylan_cur',
          name: 'Seylan Bank',
          subtitle: 'Current •••• 0120',
          color: Color(0xFF1D4ED8),
          balanceMinor: 1400000,
          currency: Currency.lkr,
        ),
        Account(
          id: 'acc_cash',
          name: 'Cash on Hand',
          subtitle: 'Physical Wallet 8122',
          color: Color(0xFF16A34A),
          balanceMinor: 50000,
          currency: Currency.lkr,
          type: AccountType.cash,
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
        updatedAt: baseTime,
      ),
    );
    mappingRepository = InMemorySmsAccountMappingRepository(
      initial: [
        SmsAccountMapping(
          id: 'map_boc_sav',
          bankFormat: SmsBankFormat.bankOfCeylon.name,
          accountId: null,
          targetAccountType: 'savings',
          allowAutoSync: true,
          createdAt: baseTime,
        ),
        SmsAccountMapping(
          id: 'map_comb_sav',
          bankFormat: SmsBankFormat.commercialBankOfCeylon.name,
          accountId: null,
          targetAccountType: 'savings',
          allowAutoSync: true,
          createdAt: baseTime,
        ),
        SmsAccountMapping(
          id: 'map_hnb_sav',
          bankFormat: SmsBankFormat.hattonNationalBank.name,
          accountId: null,
          targetAccountType: 'savings',
          allowAutoSync: true,
          createdAt: baseTime,
        ),
        SmsAccountMapping(
          id: 'map_pb_sav',
          bankFormat: SmsBankFormat.peoplesBank.name,
          accountId: null,
          targetAccountType: 'savings',
          allowAutoSync: true,
          createdAt: baseTime,
        ),
        SmsAccountMapping(
          id: 'map_sampath_sav',
          bankFormat: SmsBankFormat.sampathBank.name,
          accountId: null,
          targetAccountType: 'savings',
          allowAutoSync: true,
          createdAt: baseTime,
        ),
        SmsAccountMapping(
          id: 'map_pabc_sav',
          bankFormat: SmsBankFormat.panAsiaBank.name,
          accountId: null,
          targetAccountType: 'savings',
          allowAutoSync: true,
          createdAt: baseTime,
        ),
        SmsAccountMapping(
          id: 'map_seylan_cur',
          bankFormat: SmsBankFormat.seylanBank.name,
          accountId: null,
          targetAccountType: 'current',
          allowAutoSync: true,
          createdAt: baseTime,
        ),
      ],
    );
    notificationSource = FakeSmsNotificationSource(
      deduplicateProcessedFingerprints: true,
      clock: () => baseTime,
    );
  });

  tearDown(() async {
    await notificationSource.dispose();
  });

  group('B5 — Seven-Bank End-to-End Verification', () {
    test('processes genuine formats across all seven banks in Review First using synthetic test-only verified senders and NewUI targetAccountType rules', () async {
      final TrustedBankSenderRegistry syntheticRegistry =
          buildSyntheticSevenBankRegistry();
      final SmsSyncProcessor testProcessor = SmsSyncProcessor(
        notificationSource: notificationSource,
        settingsRepository: settingsRepository,
        mappingRepository: mappingRepository,
        pendingSmsRepository: pendingRepository,
        transactionRepository: transactionRepository,
        accountRepository: accountRepository,
        parser: SmsTransactionParser(
          formatDetector: BankFormatDetector(
            senderRegistry: syntheticRegistry,
            isReleaseBuild: true,
          ),
          isReleaseBuild: true,
        ),
        clock: () => baseTime,
      );

      final List<
        ({
          String key,
          String sender,
          String body,
          String expectedBank,
          String expectedType,
          int expectedAmountMinor,
          String expectedAccountId,
        })
      >
      genuineCases = [
        (
          key: 'k_boc_credit',
          sender: SyntheticTestSenders.boc,
          body:
              'Online Transfer Credit Rs 600.00 To A/C No XXXXXXXXXX906. '
              'Balance available Rs 6074.13 - Thank you for banking with BOC',
          expectedBank: SmsBankFormat.bankOfCeylon.name,
          expectedType: 'credit',
          expectedAmountMinor: 60000,
          expectedAccountId: 'acc_boc_sav',
        ),
        (
          key: 'k_comb_card',
          sender: SyntheticTestSenders.combCards,
          body: sampleBody('sms_comb_card_purchase'),
          expectedBank: SmsBankFormat.commercialBankOfCeylon.name,
          expectedType: 'debit',
          expectedAmountMinor: 2250000,
          expectedAccountId: 'acc_comb_sav',
        ),
        (
          key: 'k_comb_fee',
          sender: SyntheticTestSenders.comb,
          body:
              'SMS Alert Annual Fee Debit for Rs. 1,000.00 to 8016215074 at '
              '16:01 at HEAD OFFICE',
          expectedBank: SmsBankFormat.commercialBankOfCeylon.name,
          expectedType: 'debit',
          expectedAmountMinor: 100000,
          expectedAccountId: 'acc_comb_sav',
        ),
        (
          key: 'k_hnb_reversal',
          sender: SyntheticTestSenders.hnb,
          body:
              'TRANSACTION REVERSAL, Credit account:1980**9498,'
              'Location:CANVA PAAAAHBED3FYRG4, US,Amount:300.00 LKR,'
              'Av.Bal:4744.58 LKR,Date:24.02.26,Time:22:33, Hot Line:0112462462',
          expectedBank: SmsBankFormat.hattonNationalBank.name,
          expectedType: 'credit',
          expectedAmountMinor: 30000,
          expectedAccountId: 'acc_hnb_sav',
        ),
        (
          key: 'k_pb_cdm',
          sender: SyntheticTestSenders.pb,
          body: sampleBody('sms_pb_cdm_credit'),
          expectedBank: SmsBankFormat.peoplesBank.name,
          expectedType: 'credit',
          expectedAmountMinor: 100000,
          expectedAccountId: 'acc_pb_sav',
        ),
        (
          key: 'k_sampath_atm',
          sender: SyntheticTestSenders.sampath,
          body: sampleBody('sms_sampath_atm_debit'),
          expectedBank: SmsBankFormat.sampathBank.name,
          expectedType: 'debit',
          expectedAmountMinor: 143000,
          expectedAccountId: 'acc_sampath_sav',
        ),
        (
          key: 'k_pabc_ceft',
          sender: SyntheticTestSenders.pabc,
          body: sampleBody('sms_pabc_ceft_debit'),
          expectedBank: SmsBankFormat.panAsiaBank.name,
          expectedType: 'debit',
          expectedAmountMinor: 393500,
          expectedAccountId: 'acc_pabc_sav',
        ),
        (
          key: 'k_seylan_credit',
          sender: SyntheticTestSenders.seylan,
          body:
              'Your Account 036012815850120 was credited by LKR 12,500.00 '
              'CREDIT - SLIPS TRANSFER on 02/02/2024 09:15:30 AM. Thank you. '
              'SEYLAN SMS ALERT',
          expectedBank: SmsBankFormat.seylanBank.name,
          expectedType: 'credit',
          expectedAmountMinor: 1250000,
          expectedAccountId: 'acc_seylan_cur',
        ),
      ];

      for (int i = 0; i < genuineCases.length; i++) {
        final item = genuineCases[i];
        notificationSource.enqueueIncomingForSync(
          IncomingSmsNotification(
            notificationKey: item.key,
            packageName: 'com.google.android.apps.messaging',
            sender: item.sender,
            body: item.body,
            receivedAt: baseTime.add(Duration(minutes: i * 10)),
            exactFingerprint: 'fp_${item.key}',
          ),
        );
      }

      final SmsSyncCycleResult reviewCycle = await testProcessor
          .processPendingQueue(
            engineKind: SmsEngineKind.main,
            ownerToken: 'b5_seven_review',
          );
      expect(reviewCycle.incomingClaimed, genuineCases.length);
      expect(reviewCycle.pendingSaved, genuineCases.length);
      expect(reviewCycle.autoRecorded, 0);
      expect(reviewCycle.incomingRejected, 0);
      expect(await transactionRepository.getTransactions(), isEmpty);

      final List<PendingSmsTransaction> pending = await pendingRepository
          .getPendingTransactions(status: PendingSmsStatus.pending);
      expect(pending, hasLength(genuineCases.length));

      for (final item in genuineCases) {
        final PendingSmsTransaction saved = pending.firstWhere(
          (PendingSmsTransaction p) => p.notificationKey == item.key,
        );
        expect(saved.bankFormat, item.expectedBank, reason: item.key);
        expect(saved.transactionType, item.expectedType, reason: item.key);
        expect(saved.amountMinor, item.expectedAmountMinor, reason: item.key);
        expect(saved.currency, 'LKR', reason: item.key);
        expect(
          saved.matchedAccountId,
          item.expectedAccountId,
          reason: item.key,
        );
      }
    });

    test('supports Auto-Sync across verified eligible formats while holding low-confidence HNB Internet, flagging duplicates, and blocking spoofing/malformed/unsupported inputs into B4.8', () async {
      await settingsRepository.saveSettings(
        SmsSyncSettings(
          isEnabled: true,
          syncMode: SmsSyncMode.autoSync,
          bocEnabled: true,
          updatedAt: baseTime,
        ),
      );

      final TrustedBankSenderRegistry syntheticRegistry =
          buildSyntheticSevenBankRegistry();
      final SmsSyncProcessor autoProcessor = SmsSyncProcessor(
        notificationSource: notificationSource,
        settingsRepository: settingsRepository,
        mappingRepository: mappingRepository,
        pendingSmsRepository: pendingRepository,
        transactionRepository: transactionRepository,
        accountRepository: accountRepository,
        parser: SmsTransactionParser(
          formatDetector: BankFormatDetector(
            senderRegistry: syntheticRegistry,
            isReleaseBuild: true,
          ),
          isReleaseBuild: true,
        ),
        clock: () => baseTime,
      );

      // 7 deterministic eligible transactions across all 7 banks -> Auto-Sync.
      notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'auto_boc',
          packageName: 'com.google.android.apps.messaging',
          sender: SyntheticTestSenders.boc,
          body: sampleBody('sms_boc_debit'),
          receivedAt: baseTime,
          exactFingerprint: 'fp_auto_boc',
        ),
      );
      notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'auto_comb',
          packageName: 'com.google.android.apps.messaging',
          sender: SyntheticTestSenders.comb,
          body: 'Credit for Rs. 4,414.32 to 8016215074 at 01:03 at HEAD OFFICE',
          receivedAt: baseTime,
          exactFingerprint: 'fp_auto_comb',
        ),
      );
      notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'auto_hnb',
          packageName: 'com.google.android.apps.messaging',
          sender: SyntheticTestSenders.hnb,
          body: sampleBody('sms_hnb_purchase'),
          receivedAt: baseTime,
          exactFingerprint: 'fp_auto_hnb',
        ),
      );
      notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'auto_pb',
          packageName: 'com.google.android.apps.messaging',
          sender: SyntheticTestSenders.pb,
          body:
              'Dear Sir/Madam, Your A/C 053-2001****18 has been debited by '
              'Rs. 530.00 (ATM @13:55 04/09/2026 at KATUBEDDA).[Av_Bal: Rs. 91063.63 as of SMS]',
          receivedAt: baseTime,
          exactFingerprint: 'fp_auto_pb',
        ),
      );
      notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'auto_sampath',
          packageName: 'com.google.android.apps.messaging',
          sender: SyntheticTestSenders.sampath,
          body: sampleBody('sms_sampath_credit'),
          receivedAt: baseTime,
          exactFingerprint: 'fp_auto_sampath',
        ),
      );
      notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'auto_pabc',
          packageName: 'com.google.android.apps.messaging',
          sender: SyntheticTestSenders.pabc,
          body: 'Yr A/C **1000 Credited  Rs. 411.92:[203011001000:Int.Pd:06-11-2026 to 20-11-2026] on 21-11 01:48:36\n-0114667222',
          receivedAt: DateTime(2026, 11, 21, 1, 49),
          exactFingerprint: 'fp_auto_pabc',
        ),
      );
      notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'auto_seylan',
          packageName: 'com.google.android.apps.messaging',
          sender: SyntheticTestSenders.seylan,
          body: sampleBody('sms_seylan_debit'),
          receivedAt: baseTime,
          exactFingerprint: 'fp_auto_seylan',
        ),
      );

      // Ambiguous HNB Internet alert -> saved in Review First (NOT Auto-Synced).
      notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'rev_hnb_internet',
          packageName: 'com.google.android.apps.messaging',
          sender: SyntheticTestSenders.hnb,
          body:
              'HNB SMS ALERT:INTERNET, Account:1980***9498,'
              'Location:GOOGLE *Google One, US,Amount(Approx.):1600.00 LKR,'
              'Av.Bal:16774.57 LKR,Date:02.12.26,Time:16:10, Hot Line:0112462462',
          receivedAt: baseTime,
          exactFingerprint: 'fp_rev_hnb_internet',
        ),
      );

      // Spoofed unknown sender with Sampath body -> ignored as non-bank sender (skipped, never held or recorded).
      notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'rej_spoof_sampath',
          packageName: 'com.google.android.apps.messaging',
          sender: '+94770000999',
          body: sampleBody('sms_sampath_atm_debit'),
          receivedAt: baseTime,
          exactFingerprint: 'fp_rej_spoof_sampath',
        ),
      );
      // Malformed BOC missing amount -> B4.8 rejected (missingAmount).
      notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'rej_malformed_boc',
          packageName: 'com.google.android.apps.messaging',
          sender: SyntheticTestSenders.boc,
          body: sampleBody('sms_malformed'),
          receivedAt: baseTime,
          exactFingerprint: 'fp_rej_malformed_boc',
        ),
      );
      // Unsupported verified Seylan format -> B4.8 rejected (unsupportedBankFormat).
      notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'rej_unsupported_seylan',
          packageName: 'com.google.android.apps.messaging',
          sender: SyntheticTestSenders.seylan,
          body: 'Seylan Bank: Your account debited Rs. 5,000.00 today. SEYLAN SMS ALERT',
          receivedAt: baseTime,
          exactFingerprint: 'fp_rej_unsupported_seylan',
        ),
      );
      // Cross-bank conflict -> B4.8 rejected (senderBodyConflict).
      notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'rej_conflict',
          packageName: 'com.google.android.apps.messaging',
          sender: SyntheticTestSenders.boc,
          body: sampleBody('sms_seylan_debit'),
          receivedAt: baseTime,
          exactFingerprint: 'fp_rej_conflict',
        ),
      );

      final SmsSyncCycleResult autoCycle = await autoProcessor
          .processPendingQueue(
            engineKind: SmsEngineKind.main,
            ownerToken: 'b5_seven_auto',
          );
      expect(autoCycle.autoRecorded, 7);
      expect(autoCycle.pendingSaved, 1);
      expect(autoCycle.incomingRejected, 3);
      expect(autoCycle.incomingSkipped, 1);
      expect(await transactionRepository.getTransactions(), hasLength(7));
      expect(
        (await accountRepository.getAccountById('acc_boc_sav'))!.balanceMinor,
        1000000 - 270000,
      );
      expect(
        (await accountRepository.getAccountById('acc_comb_sav'))!.balanceMinor,
        2000000 + 441432,
      );
      expect(
        (await accountRepository.getAccountById('acc_hnb_sav'))!.balanceMinor,
        1500000 - 453000,
      );
      expect(
        (await accountRepository.getAccountById('acc_pb_sav'))!.balanceMinor,
        1200000 - 53000,
      );
      expect(
        (await accountRepository.getAccountById('acc_sampath_sav'))!
            .balanceMinor,
        1800000 + 300000,
      );
      expect(
        (await accountRepository.getAccountById('acc_pabc_sav'))!.balanceMinor,
        900000 + 41192,
      );
      expect(
        (await accountRepository.getAccountById('acc_seylan_cur'))!
            .balanceMinor,
        1400000 - 950000,
      );
      expect(
        (await accountRepository.getAccountById('acc_cash'))!.balanceMinor,
        50000,
      );

      // Duplicate redelivery after Auto-Sync does not create duplicate transactions.
      notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'auto_sampath_dup',
          packageName: 'com.google.android.apps.messaging',
          sender: SyntheticTestSenders.sampath,
          body: sampleBody('sms_sampath_credit'),
          receivedAt: baseTime,
          exactFingerprint: 'fp_auto_sampath',
        ),
      );
      final SmsSyncCycleResult dupCycle = await autoProcessor
          .processPendingQueue(
            engineKind: SmsEngineKind.main,
            ownerToken: 'b5_seven_dup',
          );
      expect(dupCycle.incomingClaimed, 0);
      expect(dupCycle.autoRecorded, 0);
      expect(await transactionRepository.getTransactions(), hasLength(7));
    });

    test('default production registry holds unverified BOC and all six unconfigured banks cleanly in B4.8 rejected recovery with non-PII bank hints', () async {
      await settingsRepository.saveSettings(
        SmsSyncSettings(
          isEnabled: true,
          syncMode: SmsSyncMode.autoSync,
          bocEnabled: true,
          updatedAt: baseTime,
        ),
      );

      final SmsSyncProcessor prodProcessor = SmsSyncProcessor(
        notificationSource: notificationSource,
        settingsRepository: settingsRepository,
        mappingRepository: mappingRepository,
        pendingSmsRepository: pendingRepository,
        transactionRepository: transactionRepository,
        accountRepository: accountRepository,
        parser: const SmsTransactionParser(
          isReleaseBuild: true,
          formatDetector: BankFormatDetector(
            senderRegistry: TrustedBankSenderRegistry.fromEntries(
              entries: <TrustedSenderAliasEntry>[
                TrustedSenderAliasEntry(
                  bankFormat: SmsBankFormat.bankOfCeylon,
                  alias: 'BOC',
                  verificationStatus:
                      SenderAliasVerificationStatus.legacyUnverified,
                ),
              ],
              observedCandidates: <BankSenderCandidateEntry>[
                BankSenderCandidateEntry(
                  bankFormat: SmsBankFormat.bankOfCeylon,
                  alias: 'BOC',
                ),
                BankSenderCandidateEntry(
                  bankFormat: SmsBankFormat.commercialBankOfCeylon,
                  alias: 'COMBANK',
                ),
                BankSenderCandidateEntry(
                  bankFormat: SmsBankFormat.hattonNationalBank,
                  alias: 'HNB',
                ),
                BankSenderCandidateEntry(
                  bankFormat: SmsBankFormat.peoplesBank,
                  alias: 'PeoplesBank',
                ),
                BankSenderCandidateEntry(
                  bankFormat: SmsBankFormat.sampathBank,
                  alias: 'SAMPATHTXN',
                ),
                BankSenderCandidateEntry(
                  bankFormat: SmsBankFormat.panAsiaBank,
                  alias: 'PABC ALERTS',
                ),
              ],
            ),
          ),
        ),
        clock: () => baseTime,
      );

      notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'prod_boc',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body: sampleBody('sms_boc_debit'),
          receivedAt: baseTime,
          exactFingerprint: 'fp_prod_boc',
        ),
      );
      notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'prod_comb',
          packageName: 'com.google.android.apps.messaging',
          sender: 'COMBANK',
          body: sampleBody('sms_comb_card_purchase'),
          receivedAt: baseTime,
          exactFingerprint: 'fp_prod_comb',
        ),
      );
      notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'prod_hnb',
          packageName: 'com.google.android.apps.messaging',
          sender: 'HNB',
          body: sampleBody('sms_hnb_purchase'),
          receivedAt: baseTime,
          exactFingerprint: 'fp_prod_hnb',
        ),
      );
      notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'prod_pb',
          packageName: 'com.google.android.apps.messaging',
          sender: 'PEOPLESBANK',
          body: sampleBody('sms_pb_cdm_credit'),
          receivedAt: baseTime,
          exactFingerprint: 'fp_prod_pb',
        ),
      );
      notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'prod_sampath',
          packageName: 'com.google.android.apps.messaging',
          sender: 'SAMPATH',
          body: sampleBody('sms_sampath_atm_debit'),
          receivedAt: baseTime,
          exactFingerprint: 'fp_prod_sampath',
        ),
      );
      notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'prod_pabc',
          packageName: 'com.google.android.apps.messaging',
          sender: 'PABC',
          body: sampleBody('sms_pabc_ceft_debit'),
          receivedAt: baseTime,
          exactFingerprint: 'fp_prod_pabc',
        ),
      );
      notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'prod_seylan',
          packageName: 'com.google.android.apps.messaging',
          sender: 'SEYLAN',
          body: sampleBody('sms_seylan_debit'),
          receivedAt: baseTime,
          exactFingerprint: 'fp_prod_seylan',
        ),
      );

      final SmsSyncCycleResult prodCycle = await prodProcessor
          .processPendingQueue(
            engineKind: SmsEngineKind.main,
            ownerToken: 'b5_prod_hold_all',
          );
      // B6 Task 1 + Issue 3: Exact observed candidates (BOC, COMBANK, HNB,
      // PEOPLESBANK) enter Review First (never Auto-Synced); unknown
      // non-candidates (SAMPATH, PABC, SEYLAN) are ignored (skipped, never held).
      expect(prodCycle.autoRecorded, 0);
      expect(prodCycle.pendingSaved, 4);
      expect(prodCycle.incomingRejected, 0);
      expect(prodCycle.incomingSkipped, 3);
      expect(await transactionRepository.getTransactions(), isEmpty);
      final List<PendingSmsTransaction> reviewItems = await pendingRepository
          .getPendingTransactions();
      expect(reviewItems, hasLength(4));
      expect(
        reviewItems.every(
          (PendingSmsTransaction p) => !p.validationWarnings.contains(
            SmsSyncProcessor.unverifiedSenderReviewWarning,
          ),
        ),
        isTrue,
      );

      final NativeQueueDiagnostics diag = await notificationSource
          .getQueueDiagnostics();
      expect(diag.rejectedIncomingCount, 0);
    });
  });

  group('B5 Task 5 — Complete Seven-Bank Drift, Dual-Sender, B4.8 & Failure-Retention Validation', () {
    test('validates all 11 pipeline stages across all 7 banks with real Drift v6 persistence, dual alphanumeric+numeric senders, exact-once balances, ambiguous mapping protection, B4.8 recovery/dismissal, and transient failure retention', () async {
      final AppDatabase db = AppDatabase(NativeDatabase.memory(), false);
      addTearDown(db.close);

      final DriftAccountRepository driftAccounts = DriftAccountRepository(
        database: db,
      );
      final DriftPendingSmsRepository baseDriftPending =
          DriftPendingSmsRepository(database: db);
      final _TransientFailurePendingSmsRepository driftPending =
          _TransientFailurePendingSmsRepository(baseDriftPending);
      final DriftTransactionRepository driftTransactions =
          DriftTransactionRepository(database: db);
      final DriftSmsSyncSettingsRepository driftSettings =
          DriftSmsSyncSettingsRepository(database: db);
      final DriftSmsAccountMappingRepository driftMappings =
          DriftSmsAccountMappingRepository(database: db);

      // Seed accounts for all 7 banks + Cash on Hand.
      const List<Account> initialAccounts = [
        Account(
          id: 'acc_boc_sav',
          name: 'Bank of Ceylon',
          subtitle: 'Savings •••• 0906',
          color: Color(0xFFF59E0B),
          balanceMinor: 1000000,
          currency: Currency.lkr,
        ),
        Account(
          id: 'acc_comb_sav',
          name: 'Commercial Bank',
          subtitle: 'Savings •••• 5074',
          color: Color(0xFF0077C8),
          balanceMinor: 2000000,
          currency: Currency.lkr,
        ),
        Account(
          id: 'acc_hnb_sav',
          name: 'Hatton National Bank',
          subtitle: 'Savings •••• 9498',
          color: Color(0xFF0057B8),
          balanceMinor: 1500000,
          currency: Currency.lkr,
        ),
        Account(
          id: 'acc_pb_sav',
          name: "People's Bank",
          subtitle: 'Savings •••• 0018',
          color: Color(0xFF991B1B),
          balanceMinor: 1200000,
          currency: Currency.lkr,
        ),
        Account(
          id: 'acc_sampath_sav',
          name: 'Sampath Bank',
          subtitle: 'Savings •••• 8122',
          color: Color(0xFFD97706),
          balanceMinor: 1800000,
          currency: Currency.lkr,
        ),
        Account(
          id: 'acc_pabc_sav',
          name: 'Pan Asia Bank',
          subtitle: 'Savings •••• 1000',
          color: Color(0xFF0F766E),
          balanceMinor: 900000,
          currency: Currency.lkr,
        ),
        Account(
          id: 'acc_seylan_cur',
          name: 'Seylan Bank',
          subtitle: 'Current •••• 0120',
          color: Color(0xFF1D4ED8),
          balanceMinor: 1400000,
          currency: Currency.lkr,
        ),
        Account(
          id: 'acc_cash',
          name: 'Cash on Hand',
          subtitle: 'Physical Wallet',
          color: Color(0xFF16A34A),
          balanceMinor: 50000,
          currency: Currency.lkr,
          type: AccountType.cash,
        ),
      ];
      for (final Account acc in initialAccounts) {
        await driftAccounts.addAccount(acc);
      }

      await driftSettings.saveSettings(
        SmsSyncSettings(
          isEnabled: true,
          syncMode: SmsSyncMode.autoSync,
          bocEnabled: true,
          showPostRecordAlerts: false,
          updatedAt: baseTime,
        ),
      );

      // NewUI targetAccountType mappings across all 7 banks.
      final List<SmsAccountMapping> newUiMappings = [
        SmsAccountMapping(
          id: 'map_boc',
          bankFormat: SmsBankFormat.bankOfCeylon.name,
          targetAccountType: 'savings',
          allowAutoSync: true,
          createdAt: baseTime,
        ),
        SmsAccountMapping(
          id: 'map_comb',
          bankFormat: SmsBankFormat.commercialBankOfCeylon.name,
          targetAccountType: 'savings',
          allowAutoSync: true,
          createdAt: baseTime,
        ),
        SmsAccountMapping(
          id: 'map_hnb',
          bankFormat: SmsBankFormat.hattonNationalBank.name,
          targetAccountType: 'savings',
          allowAutoSync: true,
          createdAt: baseTime,
        ),
        SmsAccountMapping(
          id: 'map_pb',
          bankFormat: SmsBankFormat.peoplesBank.name,
          targetAccountType: 'savings',
          allowAutoSync: true,
          createdAt: baseTime,
        ),
        SmsAccountMapping(
          id: 'map_sampath',
          bankFormat: SmsBankFormat.sampathBank.name,
          targetAccountType: 'savings',
          allowAutoSync: true,
          createdAt: baseTime,
        ),
        SmsAccountMapping(
          id: 'map_pabc',
          bankFormat: SmsBankFormat.panAsiaBank.name,
          targetAccountType: 'savings',
          allowAutoSync: true,
          createdAt: baseTime,
        ),
        SmsAccountMapping(
          id: 'map_seylan',
          bankFormat: SmsBankFormat.seylanBank.name,
          targetAccountType: 'current',
          allowAutoSync: true,
          createdAt: baseTime,
        ),
      ];
      for (final SmsAccountMapping mapping in newUiMappings) {
        await driftMappings.upsertMapping(mapping);
      }

      // Synthetic verified dual-sender registry covering all 7 banks:
      // 5 alphanumeric + 2 numeric (short code '1961' & dedicated '+94114667222'),
      // all package-restricted with empty supportedSenderSources (Native Queue DB v3).
      final TrustedBankSenderRegistry
      dualSevenBankRegistry = const TrustedBankSenderRegistry()
          .withVerifiedAlias(
            bankFormat: SmsBankFormat.bankOfCeylon,
            alias: 'BOC',
            verificationEvidence: 'synthetic:boc',
            allowedPackageNames: const {'com.google.android.apps.messaging'},
            verificationNote: 'Synthetic test verified BOC.',
          )
          .withVerifiedAlias(
            bankFormat: SmsBankFormat.commercialBankOfCeylon,
            alias: SyntheticTestSenders.comb,
            verificationEvidence: 'synthetic:comb',
            allowedPackageNames: const {'com.google.android.apps.messaging'},
            verificationNote: 'Synthetic test verified COMB.',
          )
          .withVerifiedAlias(
            bankFormat: SmsBankFormat.hattonNationalBank,
            alias: 'HNB',
            verificationEvidence: 'synthetic:hnb',
            allowedPackageNames: const {'com.google.android.apps.messaging'},
            verificationNote: 'Synthetic test verified HNB.',
          )
          .withVerifiedNumericAlias(
            bankFormat: SmsBankFormat.peoplesBank,
            numericSenderId: '1961',
            verificationEvidence: 'synthetic:pb_1961',
            allowedPackageNames: const {'com.google.android.apps.messaging'},
            verificationNote: 'Synthetic test verified PB numeric short code.',
          )
          .withVerifiedAlias(
            bankFormat: SmsBankFormat.sampathBank,
            alias: 'SAMPATHTXN',
            verificationEvidence: 'synthetic:sampath',
            allowedPackageNames: const {'com.google.android.apps.messaging'},
            verificationNote: 'Synthetic test verified SAMPATHTXN.',
          )
          .withVerifiedNumericAlias(
            bankFormat: SmsBankFormat.panAsiaBank,
            numericSenderId: '+94114667222',
            verificationEvidence: 'synthetic:pabc_num',
            allowedPackageNames: const {'com.google.android.apps.messaging'},
            verificationNote: 'Synthetic test verified PABC numeric ID.',
          )
          .withVerifiedAlias(
            bankFormat: SmsBankFormat.seylanBank,
            alias: SyntheticTestSenders.seylan,
            verificationEvidence: 'synthetic:seylan',
            allowedPackageNames: const {'com.google.android.apps.messaging'},
            verificationNote: 'Synthetic test verified Seylan.',
          );

      final FakeSmsNotificationSource driftSource = FakeSmsNotificationSource(
        deduplicateProcessedFingerprints: true,
        clock: () => baseTime,
      );
      addTearDown(driftSource.dispose);

      int ledgerRefreshCount = 0;
      final SmsSyncProcessor driftProcessor = SmsSyncProcessor(
        notificationSource: driftSource,
        settingsRepository: driftSettings,
        mappingRepository: driftMappings,
        pendingSmsRepository: driftPending,
        transactionRepository: driftTransactions,
        accountRepository: driftAccounts,
        parser: SmsTransactionParser(
          formatDetector: BankFormatDetector(
            senderRegistry: dualSevenBankRegistry,
            isReleaseBuild: true,
          ),
          isReleaseBuild: true,
        ),
        clock: () => baseTime,
      );

      final SmsSyncCoordinator coordinator = SmsSyncCoordinator(
        notificationSource: driftSource,
        settingsRepository: driftSettings,
        mappingRepository: driftMappings,
        pendingSmsRepository: driftPending,
        transactionRepository: driftTransactions,
        accountRepository: driftAccounts,
        processor: driftProcessor,
        onLedgerChanged: () {
          ledgerRefreshCount += 1;
        },
        clock: () => baseTime,
      );
      addTearDown(coordinator.dispose);

      // Enqueue 7 verified notifications (5 alphanumeric + 2 formatted numeric)
      // with senderSource: null (exact Native Queue DB v3 claim behavior).
      final List<({String key, String sender, String body, String fp})>
      sevenVerified = [
        (
          key: 'd_boc',
          sender: 'boc',
          body: sampleBody('sms_boc_debit'), // -2700.00
          fp: 'fp_d_boc',
        ),
        (
          key: 'd_comb',
          sender: SyntheticTestSenders.comb,
          body: 'Credit for Rs. 4,414.32 to 8016215074 at 01:03 at HEAD OFFICE', // +4414.32
          fp: 'fp_d_comb',
        ),
        (
          key: 'd_hnb',
          sender: ' HNB ',
          body: sampleBody('sms_hnb_purchase'), // -4530.00
          fp: 'fp_d_hnb',
        ),
        (
          key: 'd_pb',
          sender: ' 19-61 ', // formatted numeric short code
          body: sampleBody('sms_pb_cdm_credit'), // +1000.00
          fp: 'fp_d_pb',
        ),
        (
          key: 'd_sampath',
          sender: 'sampathtxn',
          body: sampleBody('sms_sampath_credit'), // +3000.00
          fp: 'fp_d_sampath',
        ),
        (
          key: 'd_pabc',
          sender: '+94 (11) 466-7222', // formatted dedicated numeric ID
          body: sampleBody('sms_pabc_ceft_debit'), // -3935.00
          fp: 'fp_d_pabc',
        ),
        (
          key: 'd_seylan',
          sender: SyntheticTestSenders.seylan,
          body: sampleBody('sms_seylan_debit'), // -9500.00
          fp: 'fp_d_seylan',
        ),
      ];

      // Simulate transient Drift write failure on the very first notification:
      // it MUST stay retained in the native queue (failed/retryable), NEVER silently lost!
      driftPending.failNextInsert = true;
      for (final item in sevenVerified) {
        driftSource.enqueueIncomingForSync(
          IncomingSmsNotification(
            notificationKey: item.key,
            packageName: 'com.google.android.apps.messaging',
            sender: item.sender,
            senderSource: null,
            body: item.body,
            receivedAt: baseTime,
            exactFingerprint: item.fp,
          ),
        );
      }

      await coordinator.initialize();
      // First pass: 6 auto-recorded, 1 failed transiently and retained in native queue.
      expect(await driftTransactions.getTransactions(), hasLength(6));
      final NativeQueueDiagnostics afterTransientFail = await driftSource
          .getQueueDiagnostics();
      expect(afterTransientFail.queuedIncomingCount, 1);

      // Second sync drains the retained notification cleanly -> all 7 recorded exactly once.
      await coordinator.syncPendingQueue();
      expect(await driftTransactions.getTransactions(), hasLength(7));
      expect(ledgerRefreshCount, greaterThanOrEqualTo(2));

      // Re-delivering duplicates of all 7 fingerprints changes ZERO balances.
      for (final item in sevenVerified) {
        driftSource.enqueueIncomingForSync(
          IncomingSmsNotification(
            notificationKey: '${item.key}_dup',
            packageName: 'com.google.android.apps.messaging',
            sender: item.sender,
            senderSource: null,
            body: item.body,
            receivedAt: baseTime,
            exactFingerprint: item.fp,
          ),
        );
      }
      await coordinator.syncPendingQueue();
      expect(await driftTransactions.getTransactions(), hasLength(7));

      // Exact-once Drift account balance verification across all 7 banks + Cash untouched.
      expect(
        (await driftAccounts.getAccountById('acc_boc_sav'))!.balanceMinor,
        1000000 - 270000,
      );
      expect(
        (await driftAccounts.getAccountById('acc_comb_sav'))!.balanceMinor,
        2000000 + 441432,
      );
      expect(
        (await driftAccounts.getAccountById('acc_hnb_sav'))!.balanceMinor,
        1500000 - 453000,
      );
      expect(
        (await driftAccounts.getAccountById('acc_pb_sav'))!.balanceMinor,
        1200000 + 100000,
      );
      expect(
        (await driftAccounts.getAccountById('acc_sampath_sav'))!.balanceMinor,
        1800000 + 300000,
      );
      expect(
        (await driftAccounts.getAccountById('acc_pabc_sav'))!.balanceMinor,
        900000 - 393500,
      );
      expect(
        (await driftAccounts.getAccountById('acc_seylan_cur'))!.balanceMinor,
        1400000 - 950000,
      );
      expect(
        (await driftAccounts.getAccountById('acc_cash'))!.balanceMinor,
        50000,
      );

      // Ambiguous mapping check: adding a second Sampath LKR Savings account forces
      // Review First even when Auto-Sync is ON and sender is verified.
      await driftAccounts.addAccount(
        const Account(
          id: 'acc_sampath_sav_2',
          name: 'Sampath Hit Saver',
          subtitle: 'Savings •••• 9999',
          color: Color(0xFFD97706),
          balanceMinor: 500000,
          currency: Currency.lkr,
        ),
      );
      driftSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'd_sampath_ambig',
          packageName: 'com.google.android.apps.messaging',
          sender: 'SAMPATHTXN',
          senderSource: null,
          body: sampleBody('sms_sampath_atm_debit'),
          receivedAt: baseTime.add(const Duration(hours: 2)),
          exactFingerprint: 'fp_d_sampath_ambig',
        ),
      );
      await coordinator.syncPendingQueue();
      expect(await driftTransactions.getTransactions(), hasLength(7));
      expect(
        (await baseDriftPending.getPendingTransactions(
          status: PendingSmsStatus.pending,
        )),
        hasLength(1),
      );

      // Non-bank / spoofed personal mobile number with a valid BOC body is
      // ignored completely (skipped — never recorded, queued, or held).
      driftSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'd_spoof_mobile',
          packageName: 'com.google.android.apps.messaging',
          sender: '+94771234567',
          senderSource: null,
          body: sampleBody('sms_boc_debit'),
          receivedAt: baseTime.add(const Duration(hours: 3)),
          exactFingerprint: 'fp_d_spoof_mobile',
        ),
      );
      await coordinator.syncPendingQueue();
      expect(await driftTransactions.getTransactions(), hasLength(7));
      expect(
        (await baseDriftPending.getPendingTransactions(
          status: PendingSmsStatus.pending,
        )),
        hasLength(1),
      );
      expect(
        (await driftSource.getQueueDiagnostics()).rejectedIncomingCount,
        0,
      );

      // B4.8 rejected recovery & dismissal: a recognised bank sender with a
      // cross-bank body conflict is held in rejected, and dismissing it
      // prevents redelivery resurrection.
      driftSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'd_boc_conflict',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          senderSource: null,
          body: sampleBody('sms_seylan_debit'),
          receivedAt: baseTime.add(const Duration(hours: 3, minutes: 5)),
          exactFingerprint: 'fp_d_boc_conflict',
        ),
      );
      await coordinator.syncPendingQueue();
      final NativeQueueDiagnostics rejectedDiag = await driftSource
          .getQueueDiagnostics();
      expect(rejectedDiag.rejectedIncomingCount, 1);
      final RejectedIncomingQueueItem conflictItem =
          rejectedDiag.rejectedIncomingItems.single;
      expect(
        conflictItem.rejectionReason,
        NativeIncomingRejectionReason.senderBodyConflict,
      );

      expect(
        await driftSource.dismissRejectedQueueItem(
          queueId: conflictItem.queueId,
        ),
        isTrue,
      );
      // Redelivery after dismiss does not resurrect.
      driftSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'd_boc_conflict',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          senderSource: null,
          body: sampleBody('sms_seylan_debit'),
          receivedAt: baseTime.add(const Duration(hours: 3, minutes: 5)),
          exactFingerprint: 'fp_d_boc_conflict',
        ),
      );
      await coordinator.syncPendingQueue();
      expect(
        (await driftSource.getQueueDiagnostics()).rejectedIncomingCount,
        0,
      );
    });
  });
}
