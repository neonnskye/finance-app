import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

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

void main() {
  final DateTime baseTime = DateTime(2026, 12, 10, 14, 0);

  // Reused BOC fixtures matching existing parser test and MockSmsSamples cases.
  final String bocDebitSample = MockSmsSamples.all
      .firstWhere((MockSmsSample s) => s.id == 'sms_boc_debit')
      .message;
  final String bocMalformedSample = MockSmsSamples.all
      .firstWhere((MockSmsSample s) => s.id == 'sms_malformed')
      .message;
  const String bocCreditFixture =
      'Online Transfer Credit Rs 600.00 To A/C No XXXXXXXXXX906. '
      'Balance available Rs 6074.13 - Thank you for banking with BOC';
  const String bocAtmFixture =
      'ATM Withdrawal Rs 500.00 From A/C No XXXXXXXXXX906. '
      'Balance available Rs 6069.13 - Thank you for banking with BOC';
  const String bocMissingRefFixture =
      'Online Transfer Debit Rs 2700.00. '
      'Balance available Rs 5779.13 - Thank you for banking with BOC';
  const String bocAccountNoWithoutBalanceFixture =
      'Online Transfer Debit Rs 2700.00 From Account No XXXXXXXXXX906.';
  const String bocPreprocessedInvisibleCharsFixture =
      'Online\u200B Transfer  Debit\u00A0 Rs 2,500.50\r\n'
      'From A/C No XXXXXXXXXX906.\uFEFF\n'
      'Balance available Rs 10,000.00 - Thank you for banking with BOC';
  const String bocOtpFixture =
      'Your OTP for Visa ****4102 payment of LKR 5,000.00 is 482910.';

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
          isPrimary: true,
        ),
        Account(
          id: 'acc_cash',
          name: 'Cash on Hand',
          subtitle: 'Physical Wallet (Daily)',
          color: Color(0xFFB45309),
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
          id: 'map_newui_boc_sav',
          bankFormat: SmsBankFormat.bankOfCeylon.name,
          accountId: null,
          targetAccountType: 'savings',
          allowAutoSync: false,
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

  group('B4.9 Task 3 — BOC End-to-End Pipeline Verification', () {
    // Strictly test-local verified BOC registry simulating a verified alias
    // while keeping the production TrustedBankSenderRegistry legacyUnverified.
    final TrustedBankSenderRegistry testVerifiedBocRegistry =
        TrustedBankSenderRegistry.fromEntries(
          entries: const [
            TrustedSenderAliasEntry(
              bankFormat: SmsBankFormat.bankOfCeylon,
              alias: 'BOC',
              verificationStatus: SenderAliasVerificationStatus.verified,
              alertChannel: 'core_account',
              verificationEvidence: 'synthetic_test_only_boc_fixture_suite',
              verificationNote: 'Test-only simulated verified BOC alias.',
              allowedPackageNames: {'com.google.android.apps.messaging'},
              supportedSenderSources: {'messaging_person'},
            ),
          ],
        );

    SmsSyncProcessor buildTestVerifiedProcessor() {
      return SmsSyncProcessor(
        notificationSource: notificationSource,
        settingsRepository: settingsRepository,
        mappingRepository: mappingRepository,
        pendingSmsRepository: pendingRepository,
        transactionRepository: transactionRepository,
        accountRepository: accountRepository,
        parser: SmsTransactionParser(
          formatDetector: BankFormatDetector(
            senderRegistry: testVerifiedBocRegistry,
            isReleaseBuild: true,
          ),
          isReleaseBuild: true,
        ),
        clock: () => baseTime,
      );
    }

    test('processes BOC credit, debit, ATM, and balance/ref variations cleanly through Review First and NewUI targetAccountType matching', () async {
      final SmsSyncProcessor testProcessor = buildTestVerifiedProcessor();

      final List<({String key, String body, Duration offset})> fixtures = [
        (key: 'k_credit', body: bocCreditFixture, offset: Duration.zero),
        (
          key: 'k_debit',
          body: bocDebitSample,
          offset: const Duration(minutes: 10),
        ),
        (
          key: 'k_atm',
          body: bocAtmFixture,
          offset: const Duration(minutes: 20),
        ),
        (
          key: 'k_no_ref',
          body: bocMissingRefFixture,
          offset: const Duration(minutes: 30),
        ),
        (
          key: 'k_no_bal',
          body: bocAccountNoWithoutBalanceFixture,
          offset: const Duration(minutes: 40),
        ),
        (
          key: 'k_preproc',
          body: bocPreprocessedInvisibleCharsFixture,
          offset: const Duration(minutes: 50),
        ),
      ];

      for (final f in fixtures) {
        notificationSource.enqueueIncomingForSync(
          IncomingSmsNotification(
            notificationKey: f.key,
            packageName: 'com.google.android.apps.messaging',
            sender: 'BOC',
            senderSource: 'messaging_person',
            body: f.body,
            receivedAt: baseTime.add(f.offset),
            exactFingerprint: 'fp_${f.key}',
          ),
        );
      }

      final SmsSyncCycleResult reviewCycle = await testProcessor
          .processPendingQueue(
            engineKind: SmsEngineKind.main,
            ownerToken: 'boc_e2e_review',
          );
      expect(reviewCycle.incomingClaimed, 6);
      expect(reviewCycle.pendingSaved, 6);
      expect(reviewCycle.autoRecorded, 0);
      expect(reviewCycle.incomingRejected, 0);
      expect(await transactionRepository.getTransactions(), isEmpty);

      final List<PendingSmsTransaction> pending = await pendingRepository
          .getPendingTransactions(status: PendingSmsStatus.pending);
      expect(pending, hasLength(6));

      PendingSmsTransaction byKey(String key) => pending.firstWhere(
        (PendingSmsTransaction p) => p.notificationKey == key,
      );

      final PendingSmsTransaction credit = byKey('k_credit');
      expect(credit.transactionType, 'credit');
      expect(credit.amountMinor, 60000);
      expect(credit.availableBalanceMinor, 607413);
      expect(credit.accountReference, 'XXXXXXXXXX906');
      expect(credit.matchedAccountId, 'acc_boc_sav');
      expect(
        credit.matchConfidence,
        AccountMatchConfidence.bankDefaultUntrusted,
      );
      expect(credit.description, 'Online Transfer');

      final PendingSmsTransaction debit = byKey('k_debit');
      expect(debit.transactionType, 'debit');
      expect(debit.amountMinor, 270000);
      expect(debit.availableBalanceMinor, 577913);
      expect(debit.matchedAccountId, 'acc_boc_sav');

      final PendingSmsTransaction atm = byKey('k_atm');
      expect(atm.transactionType, 'debit');
      expect(atm.amountMinor, 50000);
      expect(atm.availableBalanceMinor, 606913);
      expect(atm.description, 'ATM Withdrawal');

      final PendingSmsTransaction noRef = byKey('k_no_ref');
      expect(noRef.accountReference, isNull);
      expect(noRef.matchedAccountId, 'acc_boc_sav');
      expect(noRef.amountMinor, 270000);

      final PendingSmsTransaction noBal = byKey('k_no_bal');
      expect(noBal.availableBalanceMinor, isNull);
      expect(noBal.accountReference, 'XXXXXXXXXX906');
      expect(noBal.amountMinor, 270000);

      final PendingSmsTransaction preproc = byKey('k_preproc');
      expect(preproc.amountMinor, 250050);
      expect(preproc.availableBalanceMinor, 1000000);
      expect(preproc.rawSms, bocPreprocessedInvisibleCharsFixture);
    });

    test('supports Auto-Sync via NewUI targetAccountType mapping when unique, enforces allowAutoSync=false, blocks duplicates, and retains malformed BOC in rejected', () async {
      await settingsRepository.saveSettings(
        SmsSyncSettings(
          isEnabled: true,
          syncMode: SmsSyncMode.autoSync,
          bocEnabled: true,
          updatedAt: baseTime,
        ),
      );
      await mappingRepository.upsertMapping(
        SmsAccountMapping(
          id: 'map_newui_boc_sav',
          bankFormat: SmsBankFormat.bankOfCeylon.name,
          accountId: null,
          targetAccountType: 'savings',
          allowAutoSync: true,
          createdAt: baseTime,
        ),
      );

      final SmsSyncProcessor testProcessor = buildTestVerifiedProcessor();

      // Credit +600.00 -> Auto-Synced.
      notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_auto_credit',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          senderSource: 'messaging_person',
          body: bocCreditFixture,
          receivedAt: baseTime,
          exactFingerprint: 'fp_auto_credit',
        ),
      );
      // ATM -500.00 -> Auto-Synced.
      notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_auto_atm',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          senderSource: 'messaging_person',
          body: bocAtmFixture,
          receivedAt: baseTime.add(const Duration(minutes: 10)),
          exactFingerprint: 'fp_auto_atm',
        ),
      );
      // Malformed BOC missing amount -> retained in B4.8 rejected (missingAmount).
      notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_malformed_boc',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          senderSource: 'messaging_person',
          body: bocMalformedSample,
          receivedAt: baseTime.add(const Duration(minutes: 20)),
          exactFingerprint: 'fp_malformed_boc',
        ),
      );

      final SmsSyncCycleResult firstAuto = await testProcessor
          .processPendingQueue(
            engineKind: SmsEngineKind.main,
            ownerToken: 'boc_auto_1',
          );
      expect(firstAuto.autoRecorded, 2);
      expect(firstAuto.incomingRejected, 1);
      expect(firstAuto.pendingSaved, 0);
      expect(
        (await accountRepository.getAccountById('acc_boc_sav'))!.balanceMinor,
        1000000 + 60000 - 50000,
      );
      expect(await transactionRepository.getTransactions(), hasLength(2));
      expect(
        (await notificationSource.getQueueDiagnostics())
            .rejectedIncomingItems
            .single
            .rejectionReason,
        NativeIncomingRejectionReason.missingAmount,
      );

      // Duplicate notification redelivery does not create duplicate transaction.
      notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_auto_credit_redelivery',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          senderSource: 'messaging_person',
          body: bocCreditFixture,
          receivedAt: baseTime,
          exactFingerprint: 'fp_auto_credit',
        ),
      );
      // Same amount within 5-minute fuzzy window with new fingerprint -> flagged & blocked from Auto-Sync.
      notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_auto_credit_near_dup',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          senderSource: 'messaging_person',
          body: bocCreditFixture,
          receivedAt: baseTime.add(const Duration(minutes: 2)),
          exactFingerprint: 'fp_auto_credit_near_dup',
        ),
      );

      final SmsSyncCycleResult dupCycle = await testProcessor
          .processPendingQueue(
            engineKind: SmsEngineKind.main,
            ownerToken: 'boc_auto_dup',
          );
      expect(dupCycle.autoRecorded, 0);
      expect(dupCycle.pendingSaved, 1);
      expect(dupCycle.duplicatesFlagged, 1);
      expect(await transactionRepository.getTransactions(), hasLength(2));

      // Ambiguity check: second BOC LKR Savings account forces manual Review First even with allowAutoSync=true.
      await accountRepository.addAccount(
        const Account(
          id: 'acc_boc_sav_2',
          name: 'BOC Super Savings',
          subtitle: 'Savings •••• 1234',
          color: Color(0xFFF59E0B),
          balanceMinor: 200000,
          currency: Currency.lkr,
        ),
      );
      notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_ambig_debit',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          senderSource: 'messaging_person',
          body: bocDebitSample,
          receivedAt: baseTime.add(const Duration(hours: 2)),
          exactFingerprint: 'fp_ambig_debit',
        ),
      );
      final SmsSyncCycleResult ambigCycle = await testProcessor
          .processPendingQueue(
            engineKind: SmsEngineKind.main,
            ownerToken: 'boc_ambig',
          );
      expect(ambigCycle.autoRecorded, 0);
      expect(ambigCycle.pendingSaved, 1);
      final PendingSmsTransaction ambigPending =
          (await pendingRepository.getPendingTransactions()).firstWhere(
            (PendingSmsTransaction p) => p.notificationKey == 'nk_ambig_debit',
          );
      expect(ambigPending.matchedAccountId, isNull);
    });
  });

  group('B4.9 Task 3 — BOC Production Security & B4.8 Regression Matrix', () {
    test('default production registry keeps BOC unverified, holds valid/spoofed/unauthorized/missing-metadata in rejected, blocks retry bypass & dismiss resurrection, and skips OTPs', () async {
      // Production strict settings (Auto-Sync enabled + matching BOC account still must NEVER allow unverified BOC).
      await settingsRepository.saveSettings(
        SmsSyncSettings(
          isEnabled: true,
          syncMode: SmsSyncMode.autoSync,
          bocEnabled: true,
          updatedAt: baseTime,
        ),
      );
      await mappingRepository.upsertMapping(
        SmsAccountMapping(
          id: 'map_newui_boc_sav',
          bankFormat: SmsBankFormat.bankOfCeylon.name,
          accountId: null,
          targetAccountType: 'savings',
          allowAutoSync: true,
          createdAt: baseTime,
        ),
      );

      final SmsSyncProcessor productionProcessor = SmsSyncProcessor(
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
                TrustedSenderAliasEntry(
                  bankFormat: SmsBankFormat.bankOfCeylon,
                  alias: 'BOCSMS',
                  verificationStatus:
                      SenderAliasVerificationStatus.legacyUnverified,
                ),
              ],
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
      expect(productionProcessor.parser.effectiveIsReleaseBuild, isTrue);

      // 1. Real-style BOC sender (observed candidate) with valid BOC body -> enters Review First (never Auto-Synced!).
      notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_sec_boc_valid',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          senderSource: 'messaging_person',
          body: bocCreditFixture,
          receivedAt: baseTime,
          exactFingerprint: 'fp_sec_boc_valid',
        ),
      );
      // 1b. Non-candidate legacy BOC alias -> held in B4.8 rejected (unverifiedSender).
      notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_sec_boc_legacy_non_cand',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOCSMS',
          senderSource: 'messaging_person',
          body: bocCreditFixture,
          receivedAt: baseTime,
          exactFingerprint: 'fp_sec_boc_legacy_non_cand',
        ),
      );
      // 2. Unknown phone sender with BOC-looking body -> held in B4.8 rejected (unknownSender).
      notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_sec_boc_unknown',
          packageName: 'com.google.android.apps.messaging',
          sender: '+94771234567',
          senderSource: 'messaging_person',
          body: bocDebitSample,
          receivedAt: baseTime,
          exactFingerprint: 'fp_sec_boc_unknown',
        ),
      );
      // 3. Missing sender metadata (empty sender) with valid BOC body -> held in rejected (unknownSender).
      notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_sec_boc_empty_sender',
          packageName: 'com.google.android.apps.messaging',
          sender: '',
          body: bocAtmFixture,
          receivedAt: baseTime,
          exactFingerprint: 'fp_sec_boc_empty_sender',
        ),
      );
      // 4. BOC OTP -> ACK-skipped, never retained or parsed.
      notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_sec_boc_otp',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body: bocOtpFixture,
          receivedAt: baseTime,
          exactFingerprint: 'fp_sec_boc_otp',
        ),
      );

      final SmsSyncCycleResult prodCycle = await productionProcessor
          .processPendingQueue(
            engineKind: SmsEngineKind.main,
            ownerToken: 'boc_prod_sec_1',
          );
      expect(prodCycle.autoRecorded, 0);
      expect(prodCycle.pendingSaved, 1);
      expect(prodCycle.incomingRejected, 1);
      expect(prodCycle.incomingSkipped, 3);
      expect(await transactionRepository.getTransactions(), isEmpty);
      final List<PendingSmsTransaction> reviewPending = await pendingRepository
          .getPendingTransactions();
      expect(reviewPending, hasLength(1));
      expect(
        reviewPending.single.validationWarnings,
        isNot(contains(SmsSyncProcessor.unverifiedSenderReviewWarning)),
      );

      final NativeQueueDiagnostics prodDiag = await notificationSource
          .getQueueDiagnostics();
      expect(prodDiag.rejectedIncomingCount, 1);
      expect(
        prodDiag.rejectedIncomingItems.any(
          (RejectedIncomingQueueItem item) =>
              item.sender == 'BOCSMS' &&
              item.rejectionReason ==
                  NativeIncomingRejectionReason.unverifiedSender,
        ),
        isTrue,
      );
      // Non-bank senders (unknown phone / empty sender) are ignored, never held.
      expect(
        prodDiag.rejectedIncomingItems.any(
          (RejectedIncomingQueueItem item) =>
              item.rejectionReason ==
              NativeIncomingRejectionReason.unknownSender,
        ),
        isFalse,
      );

      // 5. Explicit Retry must NOT bypass sender verification.
      expect(await notificationSource.retryRejectedQueueItems(), 1);
      final SmsSyncCycleResult retryCycle = await productionProcessor
          .processPendingQueue(
            engineKind: SmsEngineKind.main,
            ownerToken: 'boc_prod_retry',
          );
      expect(retryCycle.autoRecorded, 0);
      expect(retryCycle.pendingSaved, 0);
      expect(retryCycle.incomingRejected, 1);

      // 6. Dismissed notification must not reappear even on redelivery.
      final RejectedIncomingQueueItem bocHeld =
          (await notificationSource.getQueueDiagnostics()).rejectedIncomingItems
              .firstWhere(
                (RejectedIncomingQueueItem item) => item.sender == 'BOCSMS',
              );
      expect(
        await notificationSource.dismissRejectedQueueItem(
          queueId: bocHeld.queueId,
        ),
        isTrue,
      );
      expect(
        (await notificationSource.getQueueDiagnostics()).rejectedIncomingCount,
        0,
      );
      notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_sec_boc_legacy_non_cand',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOCSMS',
          senderSource: 'messaging_person',
          body: bocCreditFixture,
          receivedAt: baseTime,
          exactFingerprint: 'fp_sec_boc_legacy_non_cand',
        ),
      );
      final SmsSyncCycleResult redeliveryCycle = await productionProcessor
          .processPendingQueue(
            engineKind: SmsEngineKind.main,
            ownerToken: 'boc_prod_post_dismiss',
          );
      expect(redeliveryCycle.incomingClaimed, 0);
      expect(
        (await notificationSource.getQueueDiagnostics()).rejectedIncomingCount,
        0,
      );
    });

    test('package-restricted verified BOC fails closed on unauthorized package and missing senderSource metadata without reaching Auto-Sync', () async {
      await settingsRepository.saveSettings(
        SmsSyncSettings(
          isEnabled: true,
          syncMode: SmsSyncMode.autoSync,
          bocEnabled: true,
          updatedAt: baseTime,
        ),
      );
      await mappingRepository.upsertMapping(
        SmsAccountMapping(
          id: 'map_newui_boc_sav',
          bankFormat: SmsBankFormat.bankOfCeylon.name,
          accountId: null,
          targetAccountType: 'savings',
          allowAutoSync: true,
          createdAt: baseTime,
        ),
      );

      final TrustedBankSenderRegistry scopedTestRegistry =
          TrustedBankSenderRegistry.fromEntries(
            entries: const [
              TrustedSenderAliasEntry(
                bankFormat: SmsBankFormat.bankOfCeylon,
                alias: 'BOC',
                verificationStatus: SenderAliasVerificationStatus.verified,
                allowedPackageNames: {'com.google.android.apps.messaging'},
                supportedSenderSources: {'messaging_person'},
              ),
            ],
          );

      final SmsSyncProcessor scopedProcessor = SmsSyncProcessor(
        notificationSource: notificationSource,
        settingsRepository: settingsRepository,
        mappingRepository: mappingRepository,
        pendingSmsRepository: pendingRepository,
        transactionRepository: transactionRepository,
        accountRepository: accountRepository,
        parser: SmsTransactionParser(
          formatDetector: BankFormatDetector(
            senderRegistry: scopedTestRegistry,
            isReleaseBuild: true,
          ),
          isReleaseBuild: true,
        ),
        clock: () => baseTime,
      );

      // Unauthorized package delivering 'BOC' header.
      notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_unauth_pkg',
          packageName: 'com.evil.spoofed.app',
          sender: 'BOC',
          senderSource: 'messaging_person',
          body: bocCreditFixture,
          receivedAt: baseTime,
          exactFingerprint: 'fp_unauth_pkg',
        ),
      );
      // Authorized package missing required senderSource metadata (e.g. native queue DB v3 recovery).
      notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_missing_src',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          senderSource: null,
          body: bocDebitSample,
          receivedAt: baseTime.add(const Duration(minutes: 5)),
          exactFingerprint: 'fp_missing_src',
        ),
      );

      final SmsSyncCycleResult cycle = await scopedProcessor
          .processPendingQueue(
            engineKind: SmsEngineKind.main,
            ownerToken: 'boc_scoped_sec',
          );
      expect(cycle.autoRecorded, 0);
      expect(cycle.pendingSaved, 0);
      expect(cycle.incomingRejected, 2);
      expect(await transactionRepository.getTransactions(), isEmpty);
      expect(
        (await notificationSource.getQueueDiagnostics()).rejectedIncomingItems
            .every(
              (RejectedIncomingQueueItem i) =>
                  i.rejectionReason ==
                  NativeIncomingRejectionReason.unverifiedSender,
            ),
        isTrue,
      );
    });

    test('SYNTHETIC unsupported BOC card/POS, USD/EUR FX, fee, and reversal alerts remain held in B4.8 rejected recovery under both production and verified pipelines without Auto-Sync or wrong currency/classification', () async {
      await settingsRepository.saveSettings(
        SmsSyncSettings(
          isEnabled: true,
          syncMode: SmsSyncMode.autoSync,
          bocEnabled: true,
          updatedAt: baseTime,
        ),
      );
      await mappingRepository.upsertMapping(
        SmsAccountMapping(
          id: 'map_newui_boc_sav',
          bankFormat: SmsBankFormat.bankOfCeylon.name,
          accountId: null,
          targetAccountType: 'savings',
          allowAutoSync: true,
          createdAt: baseTime,
        ),
      );

      final TrustedBankSenderRegistry testVerifiedBocRegistry =
          TrustedBankSenderRegistry.fromEntries(
            entries: const [
              TrustedSenderAliasEntry(
                bankFormat: SmsBankFormat.bankOfCeylon,
                alias: 'BOC',
                verificationStatus: SenderAliasVerificationStatus.verified,
                allowedPackageNames: {'com.google.android.apps.messaging'},
                supportedSenderSources: {'messaging_person'},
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
            senderRegistry: testVerifiedBocRegistry,
            isReleaseBuild: true,
          ),
          isReleaseBuild: true,
        ),
        clock: () => baseTime,
      );

      final List<({String key, String body})> syntheticUnsupported = [
        (
          key: 'nk_syn_card',
          body: 'SYNTHETIC BOC Card Alert: Purchase at SuperMart for LKR 3,500.00 on Card ****1234.',
        ),
        (
          key: 'nk_syn_usd',
          body: 'Online Transfer Debit USD 25.00 From A/C No XXXXXXXXXX906. Balance available USD 100.00 - Thank you for banking with BOC',
        ),
        (
          key: 'nk_syn_eur',
          body: 'Online Transfer Debit EUR 50.00 From A/C No XXXXXXXXXX906. Balance available EUR 200.00 - Thank you for banking with BOC',
        ),
        (
          key: 'nk_syn_fee',
          body: 'SYNTHETIC Annual Fee Debit Rs 1,500.00 From A/C No XXXXXXXXXX906. Balance available Rs 4279.13 - Thank you for banking with BOC',
        ),
        (
          key: 'nk_syn_rev',
          body: 'SYNTHETIC Transaction Reversal Credit Rs 2,700.00 To A/C No XXXXXXXXXX906. Balance available Rs 8479.13 - Thank you for banking with BOC',
        ),
      ];

      for (final f in syntheticUnsupported) {
        notificationSource.enqueueIncomingForSync(
          IncomingSmsNotification(
            notificationKey: f.key,
            packageName: 'com.google.android.apps.messaging',
            sender: 'BOC',
            senderSource: 'messaging_person',
            body: f.body,
            receivedAt: baseTime,
            exactFingerprint: 'fp_${f.key}',
          ),
        );
      }

      final SmsSyncCycleResult verifiedCycle = await verifiedProcessor
          .processPendingQueue(
            engineKind: SmsEngineKind.main,
            ownerToken: 'boc_syn_verified',
          );
      expect(verifiedCycle.autoRecorded, 0);
      expect(verifiedCycle.pendingSaved, 0);
      expect(verifiedCycle.incomingRejected, 5);
      expect(await transactionRepository.getTransactions(), isEmpty);

      final NativeQueueDiagnostics diag = await notificationSource
          .getQueueDiagnostics();
      expect(diag.rejectedIncomingCount, 5);
      expect(
        diag.rejectedIncomingItems.every(
          (RejectedIncomingQueueItem item) =>
              item.rejectionReason ==
                  NativeIncomingRejectionReason.unsupportedBankFormat &&
              item.detectedBankFormat == SmsBankFormat.bankOfCeylon.name,
        ),
        isTrue,
      );

      // Production strict mode (`legacyUnverified` BOC) retains the same alerts under unverifiedSender.
      final FakeSmsNotificationSource prodSource = FakeSmsNotificationSource(
        deduplicateProcessedFingerprints: true,
        clock: () => baseTime,
      );
      addTearDown(prodSource.dispose);
      final SmsSyncProcessor prodProcessor = SmsSyncProcessor(
        notificationSource: prodSource,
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
                TrustedSenderAliasEntry(
                  bankFormat: SmsBankFormat.bankOfCeylon,
                  alias: 'BOCSMS',
                  verificationStatus:
                      SenderAliasVerificationStatus.legacyUnverified,
                ),
              ],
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
      for (final f in syntheticUnsupported) {
        prodSource.enqueueIncomingForSync(
          IncomingSmsNotification(
            notificationKey: '${f.key}_prod',
            packageName: 'com.google.android.apps.messaging',
            sender: 'BOC',
            senderSource: 'messaging_person',
            body: f.body,
            receivedAt: baseTime,
            exactFingerprint: 'fp_${f.key}_prod',
          ),
        );
      }
      final SmsSyncCycleResult prodCycle = await prodProcessor
          .processPendingQueue(
            engineKind: SmsEngineKind.main,
            ownerToken: 'boc_syn_prod',
          );
      expect(prodCycle.autoRecorded, 0);
      expect(prodCycle.pendingSaved, 0);
      expect(prodCycle.incomingRejected, 5);
      expect(
        (await prodSource.getQueueDiagnostics()).rejectedIncomingItems.every(
          (RejectedIncomingQueueItem item) =>
              item.rejectionReason ==
              NativeIncomingRejectionReason.unsupportedBankFormat,
        ),
        isTrue,
      );
    });
  });
}
