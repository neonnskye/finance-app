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
import 'package:finance_app/sms_parser/domain/models/incoming_sms_notification.dart';
import 'package:finance_app/sms_parser/domain/models/sms_bank_format.dart';
import 'package:finance_app/sms_parser/domain/services/bank_format_detector.dart';
import 'package:finance_app/sms_parser/domain/services/sender_verification_evidence_collector.dart';
import 'package:finance_app/sms_parser/domain/services/sms_notification_source.dart';
import 'package:finance_app/sms_parser/domain/services/sms_sync_processor.dart';
import 'package:finance_app/sms_parser/domain/services/sms_transaction_parser.dart';
import 'package:finance_app/sms_parser/domain/services/trusted_bank_sender_registry.dart';

import 'test_trusted_sender_registry.dart';

void main() {
  final DateTime baseTime = DateTime(2026, 12, 22, 12, 0);

  const String bocDebitBody =
      'Online Transfer Debit Rs 2700.00 From A/C No XXXXXXXXXX906. '
      'Balance available Rs 5779.13 - Thank you for banking with BOC';
  const String hnbPurchaseBody =
      'HNB SMS ALERT: PURCHASE, Debit account:1980***9498,'
      'Location:SUPER MART               , LK,'
      'Amount(Approx.):4530.00 LKR,Av.Bal:7792.66 LKR,'
      'Date:16.11.26,Time:20:33, Hot Line:0112462462';
  const String sampathAtmBody =
      'LKR 1,430.00 debited from AC 8122 via ATM at ICBS CASH SET '
      '03/11/2026 07:52:49 To Inq Call 0112303050 Get protected '
      '-Do not Share OTP';

  group('B5 Task 4 — Seven-Bank Candidate Configuration & Readiness Matrix', () {
    final TrustedBankSenderRegistry prodRegistry =
        buildLegacyUnverifiedBocRegistry(
          observedCandidates: const <BankSenderCandidateEntry>[
            BankSenderCandidateEntry(
              bankFormat: SmsBankFormat.bankOfCeylon,
              alias: 'BOC',
            ),
            BankSenderCandidateEntry(
              bankFormat: SmsBankFormat.hattonNationalBank,
              alias: 'HNB',
            ),
            BankSenderCandidateEntry(
              bankFormat: SmsBankFormat.sampathBank,
              alias: 'SAMPATHTXN',
            ),
            BankSenderCandidateEntry(
              bankFormat: SmsBankFormat.commercialBankOfCeylon,
              alias: 'COMBANK',
            ),
            BankSenderCandidateEntry(
              bankFormat: SmsBankFormat.peoplesBank,
              alias: 'PeoplesBank',
            ),
            BankSenderCandidateEntry(
              bankFormat: SmsBankFormat.panAsiaBank,
              alias: 'PABC ALERTS',
            ),
          ],
        );

    test('registers only the three user-supplied candidates without inventing IDs for the remaining four banks or bypassing verification', () {
      expect(
        prodRegistry
            .observedCandidatesFor(SmsBankFormat.bankOfCeylon)
            .map((BankSenderCandidateEntry c) => (c.alias, c.identifierType)),
        equals(const [('BOC', SenderIdentifierType.alphanumeric)]),
      );
      expect(
        prodRegistry
            .observedCandidatesFor(SmsBankFormat.hattonNationalBank)
            .map((BankSenderCandidateEntry c) => (c.alias, c.identifierType)),
        equals(const [('HNB', SenderIdentifierType.alphanumeric)]),
      );
      expect(
        prodRegistry
            .observedCandidatesFor(SmsBankFormat.sampathBank)
            .map((BankSenderCandidateEntry c) => (c.alias, c.identifierType)),
        equals(const [('SAMPATHTXN', SenderIdentifierType.alphanumeric)]),
      );

      expect(
        prodRegistry
            .observedCandidatesFor(SmsBankFormat.commercialBankOfCeylon)
            .map((BankSenderCandidateEntry c) => (c.alias, c.identifierType)),
        equals(const [('COMBANK', SenderIdentifierType.alphanumeric)]),
      );
      expect(
        prodRegistry
            .observedCandidatesFor(SmsBankFormat.peoplesBank)
            .map((BankSenderCandidateEntry c) => (c.alias, c.identifierType)),
        equals(const [('PEOPLESBANK', SenderIdentifierType.alphanumeric)]),
      );
      expect(
        prodRegistry
            .observedCandidatesFor(SmsBankFormat.panAsiaBank)
            .map((BankSenderCandidateEntry c) => (c.alias, c.identifierType)),
        equals(const [('PABCALERTS', SenderIdentifierType.alphanumeric)]),
      );

      // Seylan Bank remains pending without any invented candidate or alias.
      expect(
        prodRegistry.observedCandidatesFor(SmsBankFormat.seylanBank),
        isEmpty,
      );
      for (final SmsBankFormat unconfiguredBank in const [
        SmsBankFormat.commercialBankOfCeylon,
        SmsBankFormat.hattonNationalBank,
        SmsBankFormat.peoplesBank,
        SmsBankFormat.sampathBank,
        SmsBankFormat.panAsiaBank,
        SmsBankFormat.seylanBank,
      ]) {
        expect(
          prodRegistry.aliasesFor(unconfiguredBank),
          isEmpty,
          reason: '${unconfiguredBank.name} must not have invented aliases',
        );
      }

      // Candidates NEVER bypass resolveSender: HNB & SAMPATHTXN remain unknown,
      // BOC remains legacyUnverified.
      expect(
        prodRegistry.resolveSender('HNB').status,
        TrustedSenderMatchStatus.unknown,
      );
      expect(
        prodRegistry.resolveSender('SAMPATHTXN').status,
        TrustedSenderMatchStatus.unknown,
      );
      expect(
        prodRegistry.resolveSender('BOC').verificationStatus,
        SenderAliasVerificationStatus.legacyUnverified,
      );

      // Even with allowLegacyUnverifiedSenders: true in debug, user-observed
      // candidates HNB and SAMPATHTXN must NEVER bypass verification.
      final BankFormatDetector debugLegacyDetector = BankFormatDetector(
        mode: BankFormatDetectionMode.strictProduction,
        senderRegistry: prodRegistry,
        allowLegacyUnverifiedSenders: true,
        isReleaseBuild: false,
      );
      expect(
        debugLegacyDetector
            .detect(sender: 'HNB', message: hnbPurchaseBody)
            .isRecognized,
        isFalse,
      );
      expect(
        debugLegacyDetector
            .detect(sender: 'SAMPATHTXN', message: sampathAtmBody)
            .isRecognized,
        isFalse,
      );
    });

    test('surfaces all seven banks transparently in readiness matrix without auto-promotion and supports adding remaining four banks later', () {
      final SenderVerificationEvidenceCollector collector =
          SenderVerificationEvidenceCollector(
            isDebugMode: true,
            registry: prodRegistry,
          );
      final List<BankVerificationMatrixEntry> matrix = collector
          .buildSevenBankMatrix();
      expect(matrix, hasLength(7));

      BankVerificationMatrixEntry rowFor(SmsBankFormat bank) => matrix
          .firstWhere((BankVerificationMatrixEntry e) => e.bankFormat == bank);

      expect(
        rowFor(SmsBankFormat.bankOfCeylon).observedCandidates,
        hasLength(1),
      );
      expect(
        rowFor(SmsBankFormat.bankOfCeylon).isReadyForManualVerification,
        isFalse,
      );

      expect(
        rowFor(SmsBankFormat.hattonNationalBank)
            .observedCandidates
            .single
            .alias,
        'HNB',
      );
      expect(
        rowFor(SmsBankFormat.hattonNationalBank).bankStatus,
        SenderAliasVerificationStatus.unconfigured,
      );
      expect(
        rowFor(SmsBankFormat.hattonNationalBank).isReadyForManualVerification,
        isFalse,
      );

      expect(
        rowFor(SmsBankFormat.sampathBank).observedCandidates.single.alias,
        'SAMPATHTXN',
      );
      expect(
        rowFor(SmsBankFormat.sampathBank).bankStatus,
        SenderAliasVerificationStatus.unconfigured,
      );
      expect(
        rowFor(SmsBankFormat.sampathBank).isReadyForManualVerification,
        isFalse,
      );

      final BankVerificationMatrixEntry seylanEntry = rowFor(
        SmsBankFormat.seylanBank,
      );
      expect(seylanEntry.observedCandidates, isEmpty);
      expect(seylanEntry.knownAliases, isEmpty);
      expect(
        seylanEntry.bankStatus,
        SenderAliasVerificationStatus.unconfigured,
      );
      expect(seylanEntry.isReadyForManualVerification, isFalse);

      // Easy extension for pending banks (both alphanumeric and numeric),
      // while silently filtering out personal mobile numbers and generic headers.
      final TrustedBankSenderRegistry extendedCandidates = prodRegistry
          .withObservedCandidates(const [
            BankSenderCandidateEntry(
              bankFormat: SmsBankFormat.seylanBank,
              alias: 'TEST-SEYLAN-CAND',
              identifierType: SenderIdentifierType.alphanumeric,
            ),
            BankSenderCandidateEntry(
              bankFormat: SmsBankFormat.peoplesBank,
              alias: '1961',
              identifierType: SenderIdentifierType.numeric,
            ),
            // Must be ignored (personal mobile & generic header).
            BankSenderCandidateEntry(
              bankFormat: SmsBankFormat.seylanBank,
              alias: '+94771234567',
              identifierType: SenderIdentifierType.numeric,
            ),
            BankSenderCandidateEntry(
              bankFormat: SmsBankFormat.panAsiaBank,
              alias: 'SMS ALERT',
              identifierType: SenderIdentifierType.alphanumeric,
            ),
          ]);

      expect(
        extendedCandidates
            .observedCandidatesFor(SmsBankFormat.seylanBank)
            .single
            .alias,
        'TESTSEYLANCAND',
      );
      expect(
        extendedCandidates
            .observedCandidatesFor(SmsBankFormat.peoplesBank)
            .map((BankSenderCandidateEntry c) => c.alias),
        containsAll(const ['PEOPLESBANK', '1961']),
      );
      expect(
        extendedCandidates
            .observedCandidatesFor(SmsBankFormat.panAsiaBank)
            .map((BankSenderCandidateEntry c) => c.alias),
        equals(const ['PABCALERTS']),
      );
    });

    test('collects non-PII evidence and promotes verified aliases with package restrictions and empty supportedSenderSources for Native Queue DB v3 compatibility', () {
      const SenderVerificationEvidenceCollector collector =
          SenderVerificationEvidenceCollector(isDebugMode: true);

      final List<ObservedNotificationSenderHeader> captures = [
        for (int i = 0; i < 3; i++)
          collector.captureHeaderFromDebugNotification(
            IncomingSmsNotification(
              notificationKey: 'nk_samp_$i',
              packageName: 'com.google.android.apps.messaging',
              sender: 'SAMPATHTXN',
              senderSource: 'messaging_person',
              body: sampathAtmBody,
              receivedAt: baseTime.add(Duration(hours: i)),
            ),
            deviceModel: 'Samsung SM-A346E',
            androidVersion: '14',
            androidSdkInt: 34,
          )!,
      ];

      final SenderVerificationEvidenceRecord record = collector
          .aggregateHeaders(captures)
          .single;
      expect(record.normalizedSender, 'SAMPATHTXN');
      expect(record.bankCandidate, SmsBankFormat.sampathBank);
      expect(record.observationCount, 3);
      expect(record.distinctTimestampCount, 3);

      final SenderAliasPromotionReadiness readiness = collector
          .assessPromotionReadiness(
            record: record,
            targetBankFormat: SmsBankFormat.sampathBank,
          );
      expect(readiness.isReady, isTrue);

      // Default buildVerifiedAliasEntry keeps package restriction and omits
      // supportedSenderSources so Native Queue DB v3 (senderSource == null) works.
      final TrustedSenderAliasEntry entry = readiness.buildVerifiedAliasEntry(
        verificationNote: 'Test-only simulated multi-capture verification.',
      );
      expect(entry.allowedPackageNames, {'com.google.android.apps.messaging'});
      expect(entry.supportedSenderSources, isEmpty);
      expect(entry.isCarrierVerified, isTrue);
    });
  });

  group('B5 Task 4 — Processing Verification & Unverified Security Gates', () {
    test('holds unverified BOC, HNB, and SAMPATHTXN safely in B4.8 rejected without Auto-Sync, then processes all three cleanly through Review First once verified with senderSource=null', () async {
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
            id: 'acc_hnb_sav',
            name: 'Hatton National Bank',
            subtitle: 'Savings •••• 9498',
            color: Color(0xFF0057B8),
            balanceMinor: 1500000,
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
                id: 'map_boc',
                bankFormat: SmsBankFormat.bankOfCeylon.name,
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
                id: 'map_sampath',
                bankFormat: SmsBankFormat.sampathBank.name,
                targetAccountType: 'savings',
                allowAutoSync: true,
                createdAt: baseTime,
              ),
            ],
          );
      final FakeSmsNotificationSource source = FakeSmsNotificationSource(
        deduplicateProcessedFingerprints: true,
        clock: () => baseTime,
      );
      addTearDown(source.dispose);

      // 1. Default production registry: all three candidates stay held in B4.8
      //    and NEVER reach pending or Auto-Sync.
      final SmsSyncProcessor prodProcessor = SmsSyncProcessor(
        notificationSource: source,
        settingsRepository: settingsRepo,
        mappingRepository: mappingRepo,
        pendingSmsRepository: pendingRepo,
        transactionRepository: txRepo,
        accountRepository: accountRepo,
        parser: SmsTransactionParser(
          isReleaseBuild: true,
          formatDetector: BankFormatDetector(
            senderRegistry: buildLegacyUnverifiedBocRegistry(
              observedCandidates: const <BankSenderCandidateEntry>[
                BankSenderCandidateEntry(
                  bankFormat: SmsBankFormat.bankOfCeylon,
                  alias: 'BOC',
                ),
                BankSenderCandidateEntry(
                  bankFormat: SmsBankFormat.hattonNationalBank,
                  alias: 'HNB',
                ),
                BankSenderCandidateEntry(
                  bankFormat: SmsBankFormat.sampathBank,
                  alias: 'SAMPATHTXN',
                ),
              ],
            ),
            isReleaseBuild: true,
          ),
        ),
        clock: () => baseTime,
      );

      source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_b54_boc',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          senderSource: null,
          body: bocDebitBody,
          receivedAt: baseTime,
          exactFingerprint: 'fp_b54_boc',
        ),
      );
      source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_b54_hnb',
          packageName: 'com.google.android.apps.messaging',
          sender: 'HNB',
          senderSource: null,
          body: hnbPurchaseBody,
          receivedAt: baseTime,
          exactFingerprint: 'fp_b54_hnb',
        ),
      );
      source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_b54_sampath',
          packageName: 'com.google.android.apps.messaging',
          sender: 'SAMPATHTXN',
          senderSource: null,
          body: sampathAtmBody,
          receivedAt: baseTime,
          exactFingerprint: 'fp_b54_sampath',
        ),
      );

      final SmsSyncCycleResult heldCycle = await prodProcessor
          .processPendingQueue(
            engineKind: SmsEngineKind.main,
            ownerToken: 'b54_prod_hold',
          );
      // B6 Task 1: Valid observed candidates enter Review First (never Auto-Sync).
      expect(heldCycle.incomingRejected, 0);
      expect(heldCycle.pendingSaved, 3);
      expect(heldCycle.autoRecorded, 0);
      expect(await txRepo.getTransactions(), isEmpty);
      final List<PendingSmsTransaction> candidatePending = await pendingRepo
          .getPendingTransactions(status: PendingSmsStatus.pending);
      expect(candidatePending, hasLength(3));
      expect(
        candidatePending.every(
          (PendingSmsTransaction p) => !p.validationWarnings.contains(
            SmsSyncProcessor.unverifiedSenderReviewWarning,
          ),
        ),
        isTrue,
      );

      // 2. Verify exact-match / no-partial-match rules for verified aliases.
      await settingsRepo.saveSettings(
        SmsSyncSettings(
          isEnabled: true,
          syncMode: SmsSyncMode.review,
          bocEnabled: true,
          showPostRecordAlerts: false,
          updatedAt: baseTime,
        ),
      );

      final TrustedBankSenderRegistry verifiedThreeRegistry =
          const TrustedBankSenderRegistry.fromEntries(
                entries: <TrustedSenderAliasEntry>[],
              )
              .withVerifiedAlias(
                bankFormat: SmsBankFormat.bankOfCeylon,
                alias: 'BOC',
                verificationEvidence: 'com.google.android.apps.messaging:messaging_person:BOC;count=3',
                allowedPackageNames: const {
                  'com.google.android.apps.messaging',
                },
                verificationNote: 'Test-only verified BOC.',
              )
              .withVerifiedAlias(
                bankFormat: SmsBankFormat.hattonNationalBank,
                alias: 'HNB',
                verificationEvidence: 'com.google.android.apps.messaging:messaging_person:HNB;count=3',
                allowedPackageNames: const {
                  'com.google.android.apps.messaging',
                },
                verificationNote: 'Test-only verified HNB.',
              )
              .withVerifiedAlias(
                bankFormat: SmsBankFormat.sampathBank,
                alias: 'SAMPATHTXN',
                verificationEvidence: 'com.google.android.apps.messaging:messaging_person:SAMPATHTXN;count=3',
                allowedPackageNames: const {
                  'com.google.android.apps.messaging',
                },
                verificationNote: 'Test-only verified SAMPATHTXN.',
              );

      // Partial/spoofed variants must NOT match any of the verified aliases.
      for (final String nonExact in const [
        'HNBALERT',
        'SAMPATH',
        'SAMPATHTXN2',
        'BOCALERT',
      ]) {
        expect(
          verifiedThreeRegistry
              .resolveSender(
                nonExact,
                packageName: 'com.google.android.apps.messaging',
              )
              .isMatched,
          isFalse,
          reason: nonExact,
        );
      }

      expect(
        candidatePending
            .firstWhere(
              (PendingSmsTransaction p) =>
                  p.bankFormat == SmsBankFormat.bankOfCeylon.name,
            )
            .matchedAccountId,
        'acc_boc_sav',
      );
      expect(
        candidatePending
            .firstWhere(
              (PendingSmsTransaction p) =>
                  p.bankFormat == SmsBankFormat.hattonNationalBank.name,
            )
            .matchedAccountId,
        'acc_hnb_sav',
      );
      expect(
        candidatePending
            .firstWhere(
              (PendingSmsTransaction p) =>
                  p.bankFormat == SmsBankFormat.sampathBank.name,
            )
            .matchedAccountId,
        'acc_sampath_sav',
      );
    });
  });
}
