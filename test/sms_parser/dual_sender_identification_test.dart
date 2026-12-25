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
import 'package:finance_app/sms_parser/domain/models/incoming_sms_notification.dart';
import 'package:finance_app/sms_parser/domain/models/sms_bank_format.dart';
import 'package:finance_app/sms_parser/domain/services/bank_format_detector.dart';
import 'package:finance_app/sms_parser/domain/services/sender_verification_evidence_collector.dart';
import 'package:finance_app/sms_parser/domain/services/sms_notification_source.dart';
import 'package:finance_app/sms_parser/domain/services/sms_preprocessor.dart';
import 'package:finance_app/sms_parser/domain/services/sms_sync_processor.dart';
import 'package:finance_app/sms_parser/domain/services/sms_transaction_parser.dart';
import 'package:finance_app/sms_parser/domain/services/trusted_bank_sender_registry.dart';
import 'package:finance_app/ui/features/sms_sync/view_models/sms_sync_coordinator.dart';

import 'test_trusted_sender_registry.dart';

void main() {
  final DateTime baseTime = DateTime(2026, 12, 22, 10, 0);

  const String bocDebitBody =
      'Online Transfer Debit Rs 2700.00 From A/C No XXXXXXXXXX906. '
      'Balance available Rs 5779.13 - Thank you for banking with BOC';
  const String bocCreditBody =
      'Online Transfer Credit Rs 1500.00 To A/C No XXXXXXXXXX906. '
      'Balance available Rs 7279.13 - Thank you for banking with BOC';
  const String bocMalformedBody =
      'Online Transfer Debit From A/C No XXXXXXXXXX906. '
      'Thank you for banking with BOC';
  const String bocOtpBody =
      'Your OTP for Visa ****4102 payment of LKR 5,000.00 is 482910.';
  const String sampathAtmBody =
      'LKR 1,430.00 debited from AC 8122 via ATM at ICBS CASH SET '
      '03/11/2026 07:52:49 To Inq Call 0112303050 Get protected '
      '-Do not Share OTP';
  const String seylanDebitBody =
      'Your Account 036012815850120 was debited by LKR 9,500.00 '
      'DEBIT - IB CEFTS on 31/01/2024 01:37:45 PM. Thank you. '
      'SEYLAN SMS ALERT';

  group('B5 Task 3 — Dual Sender Normalization & Registry Security', () {
    const SmsPreprocessor preprocessor = SmsPreprocessor();

    test('normalizes numeric sender formatting safely without partial matching', () {
      expect(
        preprocessor.normalizeNumericSender('+94 11 234 5678'),
        '+94112345678',
      );
      expect(
        preprocessor.normalizeNumericSender('+94-11-234-5678'),
        '+94112345678',
      );
      expect(
        preprocessor.normalizeNumericSender('(+94) 11 234.5678'),
        '+94112345678',
      );
      expect(
        preprocessor.normalizeNumericSender('  011-234-5678  '),
        '0112345678',
      );
      expect(preprocessor.normalizeNumericSender(' 19-75 '), '1975');
      expect(
        preprocessor.normalizeNumericSender('\u200B\uFF11\uFF19\uFF17\uFF15'),
        '1975',
      );
      expect(preprocessor.normalizeNumericSender('123+456'), '');
      expect(preprocessor.normalizeNumericSender('++94112345678'), '');
      expect(preprocessor.normalizeNumericSender('BOC1975'), '');
      expect(preprocessor.normalizeNumericSender('<PHONE:****4567>'), '');

      final TrustedBankSenderRegistry
      registry = const TrustedBankSenderRegistry()
          .withVerifiedNumericAlias(
            bankFormat: SmsBankFormat.sampathBank,
            numericSenderId: '+94 11 230 3050',
            verificationEvidence: 'com.google.android.apps.messaging:messaging_person:+94112303050;count=3',
            allowedPackageNames: const {'com.google.android.apps.messaging'},
            verificationNote:
                'Test-only dedicated bank landline numeric sender.',
          )
          .withVerifiedNumericAlias(
            bankFormat: SmsBankFormat.peoplesBank,
            numericSenderId: '1961',
            verificationEvidence: 'com.google.android.apps.messaging:messaging_person:1961;count=3',
            allowedPackageNames: const {'com.google.android.apps.messaging'},
            verificationNote: 'Test-only dedicated short code sender.',
          );

      // Exact normalized matches succeed across harmless formatting variations.
      for (final String formatted in const [
        '+94112303050',
        '+94 11 230 3050',
        '(+94) 11-230.3050',
        '\u200B+94\u00A011\u00A02303050',
      ]) {
        final TrustedBankSenderMatchResult match = registry.resolveSender(
          formatted,
          packageName: 'com.google.android.apps.messaging',
        );
        expect(match.isMatched, isTrue, reason: formatted);
        expect(match.isCarrierVerified, isTrue, reason: formatted);
        expect(match.format, SmsBankFormat.sampathBank, reason: formatted);
        expect(match.identifierType, SenderIdentifierType.numeric);
      }

      final TrustedBankSenderMatchResult shortCodeMatch = registry
          .resolveSender(
            ' 19-61 ',
            packageName: 'com.google.android.apps.messaging',
          );
      expect(shortCodeMatch.isMatched, isTrue);
      expect(shortCodeMatch.format, SmsBankFormat.peoplesBank);
      expect(shortCodeMatch.identifierType, SenderIdentifierType.numeric);

      // No partial matching, prefix/suffix matching, or country-code guessing.
      for (final String nonExact in const [
        '94112303050',
        '0112303050',
        '112303050',
        '2303050',
        '+9411230305',
        '+941123030500',
        '196',
        '19610',
        '+1961',
      ]) {
        final TrustedBankSenderMatchResult noMatch = registry.resolveSender(
          nonExact,
          packageName: 'com.google.android.apps.messaging',
        );
        expect(noMatch.isMatched, isFalse, reason: nonExact);
        expect(
          noMatch.status,
          TrustedSenderMatchStatus.unknown,
          reason: nonExact,
        );
      }
    });

    test('blocks ordinary personal mobile numbers and redacted masks from numeric registration', () {
      for (final String personalMobile in const [
        '+94771234567',
        '+94 77 123 4567',
        '0771234567',
        '071-234-5678',
        '94761234567',
      ]) {
        expect(
          TrustedBankSenderRegistry.isLikelyPersonalMobileNumber(
            personalMobile,
          ),
          isTrue,
          reason: personalMobile,
        );
        expect(
          () => TrustedBankSenderRegistry.createVerifiedNumericEntry(
            bankFormat: SmsBankFormat.bankOfCeylon,
            numericSenderId: personalMobile,
            verificationEvidence: 'ev_mobile',
            allowedPackageNames: const {'com.google.android.apps.messaging'},
            verificationNote: 'Should reject personal mobile.',
          ),
          throwsArgumentError,
          reason: personalMobile,
        );
      }

      // Redacted placeholder and invalid short/long numeric values fail closed.
      for (final String badNumeric in const [
        '<PHONE:****4567>',
        '12',
        '+1234',
        '1234567890123456',
        'BOC',
        '',
      ]) {
        expect(
          () => TrustedBankSenderRegistry.createVerifiedNumericEntry(
            bankFormat: SmsBankFormat.bankOfCeylon,
            numericSenderId: badNumeric,
            verificationEvidence: 'ev_bad',
            allowedPackageNames: const {'com.google.android.apps.messaging'},
            verificationNote: 'Should reject invalid numeric ID.',
          ),
          throwsArgumentError,
          reason: badNumeric,
        );
      }

      // Default alphanumeric createVerifiedEntry still rejects numeric IDs.
      expect(
        () => TrustedBankSenderRegistry.createVerifiedEntry(
          bankFormat: SmsBankFormat.peoplesBank,
          alias: '1961',
          verificationEvidence: 'ev_short_as_alpha',
          allowedPackageNames: const {'com.google.android.apps.messaging'},
          verificationNote: 'Numeric must use explicit numeric registration.',
        ),
        throwsArgumentError,
      );
    });

    test('supports evidence-backed numeric registration via SenderVerificationEvidenceCollector', () {
      const SenderVerificationEvidenceCollector collector =
          SenderVerificationEvidenceCollector(isDebugMode: true);

      final List<ObservedNotificationSenderHeader> shortCodeCaptures = [
        ObservedNotificationSenderHeader(
          rawSender: '1961',
          normalizedSender: '1961',
          packageName: 'com.google.android.apps.messaging',
          senderSource: 'messaging_person',
          capturedAt: DateTime(2026, 12, 20, 9, 0),
          observationCount: 1,
          contentCandidateFormat: SmsBankFormat.peoplesBank,
        ),
        ObservedNotificationSenderHeader(
          rawSender: '1961',
          normalizedSender: '1961',
          packageName: 'com.google.android.apps.messaging',
          senderSource: 'messaging_person',
          capturedAt: DateTime(2026, 12, 21, 10, 0),
          observationCount: 2,
          contentCandidateFormat: SmsBankFormat.peoplesBank,
        ),
        ObservedNotificationSenderHeader(
          rawSender: '1961',
          normalizedSender: '1961',
          packageName: 'com.google.android.apps.messaging',
          senderSource: 'messaging_person',
          capturedAt: DateTime(2026, 12, 22, 11, 0),
          observationCount: 3,
          contentCandidateFormat: SmsBankFormat.peoplesBank,
        ),
      ];

      final SenderVerificationEvidenceRecord record = collector
          .aggregateHeaders(shortCodeCaptures)
          .single;

      // Without allowNumericIdentifier: true, numeric sender is rejected as alphanumeric.
      final SenderAliasPromotionReadiness alphaAttempt = collector
          .assessPromotionReadiness(
            record: record,
            targetBankFormat: SmsBankFormat.peoplesBank,
          );
      expect(alphaAttempt.isReady, isFalse);

      // With allowNumericIdentifier: true, evidence-backed short code is ready.
      final SenderAliasPromotionReadiness numericReadiness = collector
          .assessPromotionReadiness(
            record: record,
            targetBankFormat: SmsBankFormat.peoplesBank,
            allowNumericIdentifier: true,
          );
      expect(numericReadiness.isReady, isTrue);
      expect(numericReadiness.identifierType, SenderIdentifierType.numeric);

      // Building with restrictSenderSources: false works with Native Queue DB v3.
      final TrustedSenderAliasEntry entry = numericReadiness
          .buildVerifiedAliasEntry(
            verificationNote: 'Evidence-backed People\'s Bank short code.',
            restrictSenderSources: false,
          );
      expect(entry.isNumericIdentifier, isTrue);
      expect(entry.isCarrierVerified, isTrue);
      expect(entry.supportedSenderSources, isEmpty);
      expect(entry.allowedPackageNames, {'com.google.android.apps.messaging'});
    });

    test('safe BOC registration supersedes legacyUnverified BOC only while keeping other BOC aliases unverified and enforcing package restrictions', () {
      final TrustedBankSenderRegistry legacyBase =
          buildLegacyUnverifiedBocRegistry();
      final TrustedBankSenderRegistry
      bocVerifiedRegistry = legacyBase.withVerifiedAlias(
        bankFormat: SmsBankFormat.bankOfCeylon,
        alias: 'BOC',
        verificationEvidence:
            'com.google.android.apps.messaging:messaging_person:BOC;count=3',
        allowedPackageNames: const {'com.google.android.apps.messaging'},
        verificationNote: 'Test-only simulated verified BOC registration.',
        alertChannel: 'core_account',
      );

      // Verified BOC matches case/formatting variations on allowed package (even with senderSource == null as from Native Queue DB v3).
      for (final String variant in const ['BOC', 'boc', ' BoC ', 'B\u200BOC']) {
        final TrustedBankSenderMatchResult match = bocVerifiedRegistry
            .resolveSender(
              variant,
              packageName: 'com.google.android.apps.messaging',
              senderSource: null,
            );
        expect(match.isMatched, isTrue, reason: variant);
        expect(match.isCarrierVerified, isTrue, reason: variant);
        expect(match.format, SmsBankFormat.bankOfCeylon, reason: variant);
        expect(match.identifierType, SenderIdentifierType.alphanumeric);
      }

      // Spoofed/partial bank names do NOT match BOC.
      for (final String spoofed in const [
        'BOCALERT',
        'MYBOC',
        'FAKEBOC',
        'BOC OFFICIAL',
      ]) {
        final TrustedBankSenderMatchResult res = bocVerifiedRegistry
            .resolveSender(
              spoofed,
              packageName: 'com.google.android.apps.messaging',
            );
        expect(res.isMatched, isFalse, reason: spoofed);
        expect(res.status, TrustedSenderMatchStatus.unknown, reason: spoofed);
      }

      // Unauthorized package fails closed as untrustedSource (not legacy fallback).
      final TrustedBankSenderMatchResult wrongPkg = bocVerifiedRegistry
          .resolveSender('BOC', packageName: 'com.evil.spoofed.app');
      expect(wrongPkg.isMatched, isFalse);
      expect(wrongPkg.status, TrustedSenderMatchStatus.untrustedSource);

      // Other legacy BOC aliases remain legacyUnverified (not silently promoted).
      for (final String otherLegacy in const [
        'BOCSMS',
        'BOCLANKA',
        'BANKOFCEYLON',
      ]) {
        final TrustedBankSenderMatchResult res = bocVerifiedRegistry
            .resolveSender(
              otherLegacy,
              packageName: 'com.google.android.apps.messaging',
            );
        expect(res.isLegacyUnverified, isTrue, reason: otherLegacy);
      }
    });
  });

  group('B5 Task 3 — End-to-End Processing, Drift Persistence, B4.8 Recovery & Auto-Sync Gates', () {
    test('verified alphanumeric (BOC) and verified numeric senders flow end-to-end through Drift persistence, dashboard refresh, Review First Quick Accept, and Auto-Sync with senderSource=null', () async {
      final AppDatabase db = AppDatabase(NativeDatabase.memory(), false);
      addTearDown(db.close);

      final DriftAccountRepository accountRepo = DriftAccountRepository(
        database: db,
      );
      final DriftPendingSmsRepository pendingRepo = DriftPendingSmsRepository(
        database: db,
      );
      final DriftTransactionRepository txRepo = DriftTransactionRepository(
        database: db,
      );
      final DriftSmsSyncSettingsRepository settingsRepo =
          DriftSmsSyncSettingsRepository(database: db);
      final DriftSmsAccountMappingRepository mappingRepo =
          DriftSmsAccountMappingRepository(database: db);

      await accountRepo.addAccount(
        const Account(
          id: 'acc_boc_sav',
          name: 'Bank of Ceylon',
          subtitle: 'Savings •••• 0906',
          color: Color(0xFFF59E0B),
          balanceMinor: 1000000,
          currency: Currency.lkr,
        ),
      );
      await accountRepo.addAccount(
        const Account(
          id: 'acc_sampath_sav',
          name: 'Sampath Bank',
          subtitle: 'Savings •••• 8122',
          color: Color(0xFFD97706),
          balanceMinor: 2000000,
          currency: Currency.lkr,
        ),
      );
      await accountRepo.addAccount(
        const Account(
          id: 'acc_cash',
          name: 'Cash on Hand',
          subtitle: 'Physical Wallet',
          color: Color(0xFF16A34A),
          balanceMinor: 50000,
          currency: Currency.lkr,
          type: AccountType.cash,
        ),
      );

      await settingsRepo.saveSettings(
        SmsSyncSettings(
          isEnabled: true,
          syncMode: SmsSyncMode.review,
          bocEnabled: true,
          showPostRecordAlerts: false,
          updatedAt: baseTime,
        ),
      );
      await mappingRepo.upsertMapping(
        SmsAccountMapping(
          id: 'map_boc_sav',
          bankFormat: SmsBankFormat.bankOfCeylon.name,
          targetAccountType: 'savings',
          allowAutoSync: true,
          createdAt: baseTime,
        ),
      );
      await mappingRepo.upsertMapping(
        SmsAccountMapping(
          id: 'map_sampath_sav',
          bankFormat: SmsBankFormat.sampathBank.name,
          targetAccountType: 'savings',
          allowAutoSync: true,
          createdAt: baseTime,
        ),
      );

      final TrustedBankSenderRegistry
      dualRegistry = const TrustedBankSenderRegistry()
          .withVerifiedAlias(
            bankFormat: SmsBankFormat.bankOfCeylon,
            alias: 'BOC',
            verificationEvidence: 'com.google.android.apps.messaging:messaging_person:BOC;count=3',
            allowedPackageNames: const {'com.google.android.apps.messaging'},
            verificationNote: 'Test-only verified alphanumeric BOC.',
          )
          .withVerifiedNumericAlias(
            bankFormat: SmsBankFormat.sampathBank,
            numericSenderId: '+94112303050',
            verificationEvidence: 'com.google.android.apps.messaging:messaging_person:+94112303050;count=3',
            allowedPackageNames: const {'com.google.android.apps.messaging'},
            verificationNote: 'Test-only verified numeric Sampath sender.',
          );

      final FakeSmsNotificationSource notificationSource =
          FakeSmsNotificationSource(
            deduplicateProcessedFingerprints: true,
            clock: () => baseTime,
          );
      addTearDown(notificationSource.dispose);

      int dashboardRefreshCount = 0;
      final SmsSyncProcessor processor = SmsSyncProcessor(
        notificationSource: notificationSource,
        settingsRepository: settingsRepo,
        mappingRepository: mappingRepo,
        pendingSmsRepository: pendingRepo,
        transactionRepository: txRepo,
        accountRepository: accountRepo,
        parser: SmsTransactionParser(
          formatDetector: BankFormatDetector(
            senderRegistry: dualRegistry,
            isReleaseBuild: true,
          ),
          isReleaseBuild: true,
        ),
        clock: () => baseTime,
      );

      final SmsSyncCoordinator coordinator = SmsSyncCoordinator(
        notificationSource: notificationSource,
        settingsRepository: settingsRepo,
        mappingRepository: mappingRepo,
        pendingSmsRepository: pendingRepo,
        transactionRepository: txRepo,
        accountRepository: accountRepo,
        processor: processor,
        onLedgerChanged: () {
          dashboardRefreshCount += 1;
        },
        clock: () => baseTime,
      );
      addTearDown(coordinator.dispose);

      // 1. Review First: enqueue verified BOC (alphanumeric) & verified Sampath (formatted numeric)
      //    with senderSource: null to match real NativeIncomingSmsQueueDb v3 claim behavior.
      notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_e2e_boc_1',
          packageName: 'com.google.android.apps.messaging',
          sender: 'boc',
          senderSource: null,
          body: bocDebitBody,
          receivedAt: baseTime,
          exactFingerprint: 'fp_e2e_boc_1',
        ),
      );
      notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_e2e_sampath_1',
          packageName: 'com.google.android.apps.messaging',
          sender: '+94 (11) 230-3050',
          senderSource: null,
          body: sampathAtmBody,
          receivedAt: baseTime.add(const Duration(minutes: 5)),
          exactFingerprint: 'fp_e2e_sampath_1',
        ),
      );

      await coordinator.initialize();
      expect(coordinator.pendingTransactions, hasLength(2));

      final PendingSmsTransaction bocPending = coordinator.pendingTransactions
          .firstWhere(
            (PendingSmsTransaction p) => p.notificationKey == 'nk_e2e_boc_1',
          );
      final PendingSmsTransaction sampathPending = coordinator
          .pendingTransactions
          .firstWhere(
            (PendingSmsTransaction p) =>
                p.notificationKey == 'nk_e2e_sampath_1',
          );
      expect(bocPending.amountMinor, 270000);
      expect(bocPending.matchedAccountId, 'acc_boc_sav');
      expect(sampathPending.amountMinor, 143000);
      expect(sampathPending.matchedAccountId, 'acc_sampath_sav');

      // 2. Quick Accept from Android notification shade must succeed for package-restricted
      //    verified alphanumeric & numeric senders even though Drift v6 omits packageName.
      notificationSource.enqueueNativeActionForSync(
        NativePendingAction(
          pendingTxId: bocPending.id,
          actionType: NativeSmsActionType.accept,
          notificationId: 101,
          createdAt: baseTime,
        ),
      );
      notificationSource.enqueueNativeActionForSync(
        NativePendingAction(
          pendingTxId: sampathPending.id,
          actionType: NativeSmsActionType.accept,
          notificationId: 102,
          createdAt: baseTime,
        ),
      );

      final SmsSyncCycleResult? acceptCycle = await coordinator
          .syncPendingQueue();
      expect(acceptCycle, isNotNull);
      expect(acceptCycle!.nativeActionsProcessed, 2);
      expect(dashboardRefreshCount, greaterThanOrEqualTo(1));
      expect(await txRepo.getTransactions(), hasLength(2));
      expect(
        (await accountRepo.getAccountById('acc_boc_sav'))!.balanceMinor,
        1000000 - 270000,
      );
      expect(
        (await accountRepo.getAccountById('acc_sampath_sav'))!.balanceMinor,
        2000000 - 143000,
      );

      // 3. Auto-Sync mode: verified BOC credit + verified numeric Sampath debit auto-record
      //    and trigger dashboard refresh; duplicate redelivery is blocked.
      await coordinator.setSyncMode(SmsSyncMode.autoSync);
      final int refreshBeforeAuto = dashboardRefreshCount;

      notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_e2e_boc_auto',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          senderSource: null,
          body: bocCreditBody,
          receivedAt: baseTime.add(const Duration(hours: 1)),
          exactFingerprint: 'fp_e2e_boc_auto',
        ),
      );
      // Duplicate redelivery of same fingerprint must be ignored.
      notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_e2e_boc_auto_dup',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          senderSource: null,
          body: bocCreditBody,
          receivedAt: baseTime.add(const Duration(hours: 1)),
          exactFingerprint: 'fp_e2e_boc_auto',
        ),
      );

      await coordinator.syncPendingQueue();
      expect(dashboardRefreshCount, greaterThan(refreshBeforeAuto));
      expect(await txRepo.getTransactions(), hasLength(3));
      expect(
        (await accountRepo.getAccountById('acc_boc_sav'))!.balanceMinor,
        1000000 - 270000 + 150000,
      );
    });

    test('rejects spoofed names, unknown numeric senders, bad formats, and conflicts into B4.8 while allowing recovery after verification', () async {
      final InMemoryAccountRepository accountRepo = InMemoryAccountRepository(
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
            id: 'acc_cash',
            name: 'Cash on Hand',
            subtitle: 'Physical Wallet',
            color: Color(0xFF16A34A),
            balanceMinor: 50000,
            currency: Currency.lkr,
            type: AccountType.cash,
          ),
        ],
      );
      final InMemoryPendingSmsRepository pendingRepo =
          InMemoryPendingSmsRepository();
      final InMemoryTransactionRepository txRepo =
          InMemoryTransactionRepository(
            accountRepository: accountRepo,
            pendingSmsRepository: pendingRepo,
          );
      final InMemorySmsSyncSettingsRepository settingsRepo =
          InMemorySmsSyncSettingsRepository(
            initialSettings: SmsSyncSettings(
              isEnabled: true,
              syncMode: SmsSyncMode.autoSync,
              bocEnabled: true,
              showPostRecordAlerts: false,
              updatedAt: baseTime,
            ),
          );
      final InMemorySmsAccountMappingRepository mappingRepo =
          InMemorySmsAccountMappingRepository(
            initial: [
              SmsAccountMapping(
                id: 'map_boc_sav',
                bankFormat: SmsBankFormat.bankOfCeylon.name,
                targetAccountType: 'savings',
                allowAutoSync: true,
                createdAt: baseTime,
              ),
            ],
          );
      final FakeSmsNotificationSource notificationSource =
          FakeSmsNotificationSource(
            deduplicateProcessedFingerprints: true,
            clock: () => baseTime,
          );
      addTearDown(notificationSource.dispose);

      // Step A: Unverified BOC registry holds unverified BOC in B4.8 rejected.
      final TrustedBankSenderRegistry legacyBocRegistry =
          buildLegacyUnverifiedBocRegistry();
      final SmsSyncProcessor prodProcessor = SmsSyncProcessor(
        notificationSource: notificationSource,
        settingsRepository: settingsRepo,
        mappingRepository: mappingRepo,
        pendingSmsRepository: pendingRepo,
        transactionRepository: txRepo,
        accountRepository: accountRepo,
        parser: SmsTransactionParser(
          formatDetector: BankFormatDetector(
            senderRegistry: legacyBocRegistry,
            isReleaseBuild: true,
          ),
          isReleaseBuild: true,
        ),
        clock: () => baseTime,
      );

      notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_unver_boc',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOCSMS',
          body: bocDebitBody,
          receivedAt: baseTime,
          exactFingerprint: 'fp_unver_boc',
        ),
      );
      // Unknown personal mobile number with valid BOC body -> ignored (skipped).
      notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_personal_num',
          packageName: 'com.google.android.apps.messaging',
          sender: '+94771234567',
          body: bocCreditBody,
          receivedAt: baseTime,
          exactFingerprint: 'fp_personal_num',
        ),
      );
      // Spoofed unknown bank name -> ignored (skipped).
      notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_spoof_name',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC-OFFICIAL',
          body: bocDebitBody,
          receivedAt: baseTime,
          exactFingerprint: 'fp_spoof_name',
        ),
      );
      // OTP -> skipped cleanly.
      notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_otp',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body: bocOtpBody,
          receivedAt: baseTime,
          exactFingerprint: 'fp_otp',
        ),
      );

      final SmsSyncCycleResult initialCycle = await prodProcessor
          .processPendingQueue(
            engineKind: SmsEngineKind.main,
            ownerToken: 'owner_b48_init',
          );
      expect(initialCycle.autoRecorded, 0);
      expect(initialCycle.pendingSaved, 0);
      expect(initialCycle.incomingRejected, 1);
      expect(initialCycle.incomingSkipped, 3);

      final NativeQueueDiagnostics diag = await notificationSource
          .getQueueDiagnostics();
      final RejectedIncomingQueueItem heldBoc = diag.rejectedIncomingItems
          .firstWhere((RejectedIncomingQueueItem i) => i.sender == 'BOCSMS');
      expect(
        heldBoc.rejectionReason,
        NativeIncomingRejectionReason.unverifiedSender,
      );

      // Step B: Once BOCSMS is safely registered with evidence, retrying that rejected
      //         queue item processes it cleanly without losing the notification.
      final TrustedBankSenderRegistry
      verifiedBocRegistry = const TrustedBankSenderRegistry()
          .withVerifiedAlias(
            bankFormat: SmsBankFormat.bankOfCeylon,
            alias: 'BOCSMS',
            verificationEvidence: 'com.google.android.apps.messaging:messaging_person:BOCSMS;count=3',
            allowedPackageNames: const {'com.google.android.apps.messaging'},
            verificationNote:
                'Verified BOCSMS alias after evidence collection.',
          )
          .withVerifiedAlias(
            bankFormat: SmsBankFormat.bankOfCeylon,
            alias: 'BOC',
            verificationEvidence: 'com.google.android.apps.messaging:messaging_person:BOC;count=3',
            allowedPackageNames: const {'com.google.android.apps.messaging'},
            verificationNote: 'Verified BOC alias after evidence collection.',
          );

      final SmsSyncProcessor postVerifyProcessor = SmsSyncProcessor(
        notificationSource: notificationSource,
        settingsRepository: settingsRepo,
        mappingRepository: mappingRepo,
        pendingSmsRepository: pendingRepo,
        transactionRepository: txRepo,
        accountRepository: accountRepo,
        parser: SmsTransactionParser(
          formatDetector: BankFormatDetector(
            senderRegistry: verifiedBocRegistry,
            isReleaseBuild: true,
          ),
          isReleaseBuild: true,
        ),
        clock: () => baseTime,
      );

      expect(
        await notificationSource.retryRejectedQueueItems(
          queueId: heldBoc.queueId,
        ),
        1,
      );
      final SmsSyncCycleResult recoveryCycle = await postVerifyProcessor
          .processPendingQueue(
            engineKind: SmsEngineKind.main,
            ownerToken: 'owner_b48_recover',
          );
      expect(recoveryCycle.autoRecorded, 1);
      expect(
        (await accountRepo.getAccountById('acc_boc_sav'))!.balanceMinor,
        1000000 - 270000,
      );

      // Step C: Even with verified BOC, malformed body and cross-bank body conflict
      //         still fail closed into B4.8 rejected.
      notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_ver_malformed',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body: bocMalformedBody,
          receivedAt: baseTime,
          exactFingerprint: 'fp_ver_malformed',
        ),
      );
      notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_ver_conflict',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body: seylanDebitBody,
          receivedAt: baseTime,
          exactFingerprint: 'fp_ver_conflict',
        ),
      );

      final SmsSyncCycleResult badFormatCycle = await postVerifyProcessor
          .processPendingQueue(
            engineKind: SmsEngineKind.main,
            ownerToken: 'owner_bad_fmt',
          );
      expect(badFormatCycle.autoRecorded, 0);
      expect(badFormatCycle.pendingSaved, 0);
      expect(badFormatCycle.incomingRejected, 2);

      final List<RejectedIncomingQueueItem> rejectedAfter =
          (await notificationSource.getQueueDiagnostics())
              .rejectedIncomingItems;
      expect(
        rejectedAfter.any(
          (RejectedIncomingQueueItem i) =>
              i.rejectionReason == NativeIncomingRejectionReason.missingAmount,
        ),
        isTrue,
      );
      expect(
        rejectedAfter.any(
          (RejectedIncomingQueueItem i) =>
              i.rejectionReason ==
              NativeIncomingRejectionReason.senderBodyConflict,
        ),
        isTrue,
      );

      // Step D: Auto-Sync security restriction — Cash-on-Hand wallet is always blocked.
      await mappingRepo.upsertMapping(
        SmsAccountMapping(
          id: 'map_boc_sav',
          bankFormat: SmsBankFormat.bankOfCeylon.name,
          accountId: 'acc_cash',
          allowAutoSync: true,
          createdAt: baseTime,
        ),
      );
      notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_cash_blocked',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body: bocCreditBody,
          receivedAt: baseTime.add(const Duration(hours: 2)),
          exactFingerprint: 'fp_cash_blocked',
        ),
      );
      final SmsSyncCycleResult cashCycle = await postVerifyProcessor
          .processPendingQueue(
            engineKind: SmsEngineKind.main,
            ownerToken: 'owner_cash_block',
          );
      expect(cashCycle.autoRecorded, 0);
      expect(cashCycle.pendingSaved, 1);
      expect(
        (await accountRepo.getAccountById('acc_cash'))!.balanceMinor,
        50000,
      );
    });
  });
}
