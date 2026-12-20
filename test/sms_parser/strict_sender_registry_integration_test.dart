import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:finance_app/data/repositories/account_repository.dart';
import 'package:finance_app/data/repositories/deferred_sms_repository.dart';
import 'package:finance_app/data/repositories/learned_sms_template_repository.dart';
import 'package:finance_app/data/repositories/pending_sms_repository.dart';
import 'package:finance_app/data/repositories/sms_account_mapping_repository.dart';
import 'package:finance_app/data/repositories/sms_sync_settings_repository.dart';
import 'package:finance_app/data/repositories/transaction_repository.dart';
import 'package:finance_app/domain/models/account.dart';
import 'package:finance_app/domain/models/currency.dart';
import 'package:finance_app/domain/models/dashboard_transaction.dart';
import 'package:finance_app/domain/models/deferred_sms_interpretation.dart';
import 'package:finance_app/domain/models/learned_sms_template.dart';
import 'package:finance_app/domain/models/pending_sms_transaction.dart';
import 'package:finance_app/domain/models/sms_account_mapping.dart';
import 'package:finance_app/domain/models/sms_parsing_provenance.dart';
import 'package:finance_app/domain/models/sms_sync_settings.dart';
import 'package:finance_app/domain/models/transaction_record.dart';
import 'package:finance_app/sms_parser/domain/models/incoming_sms_notification.dart';
import 'package:finance_app/sms_parser/domain/models/llm_sms_interpretation.dart';
import 'package:finance_app/sms_parser/domain/models/parsed_sms_transaction.dart';
import 'package:finance_app/sms_parser/domain/models/sms_bank_format.dart';
import 'package:finance_app/sms_parser/domain/services/bank_format_detector.dart';
import 'package:finance_app/sms_parser/domain/services/deferred_sms_processor.dart';
import 'package:finance_app/sms_parser/domain/services/llm_sms_api_client.dart';
import 'package:finance_app/sms_parser/domain/services/llm_sms_interpreter.dart';
import 'package:finance_app/sms_parser/domain/services/local_sms_template_matcher.dart';
import 'package:finance_app/sms_parser/domain/services/reviewed_llm_template_learner.dart';
import 'package:finance_app/sms_parser/domain/services/sms_account_matcher.dart';
import 'package:finance_app/sms_parser/domain/services/sms_auto_sync_eligibility_evaluator.dart';
import 'package:finance_app/sms_parser/domain/services/sms_deferral_evaluator.dart';
import 'package:finance_app/sms_parser/domain/services/sms_fingerprint.dart';
import 'package:finance_app/sms_parser/domain/services/sms_notification_source.dart';
import 'package:finance_app/sms_parser/domain/services/sms_sync_processor.dart';
import 'package:finance_app/sms_parser/domain/services/sms_transaction_parser.dart';
import 'package:finance_app/sms_parser/domain/services/sms_transaction_validator.dart';
import 'package:finance_app/sms_parser/domain/services/trusted_bank_sender_registry.dart';
import 'package:finance_app/ui/features/sms_sync/view_models/sms_sync_coordinator.dart';

import 'test_trusted_sender_registry.dart';

class _CountingLlmApiClient implements LlmSmsApiClient {
  @override
  bool get isAvailable => true;

  int callCount = 0;

  @override
  Future<LlmApiResult> interpretSms({
    required String idempotencyKey,
    required String redactedBody,
    required String sanitizedSender,
    required SmsBankFormat trustedBankFormat,
    required DateTime notificationReceivedAt,
    String? expectedCurrencyHint,
    String? requestedModel,
  }) async {
    callCount += 1;
    return const LlmApiResult.success(
      LlmInterpretationApiResponse(
        modelIdentifier: 'deepseek-v4.1-flash',
        durationMs: 100,
        extraction: LlmExtractionPayload(
          transactionType: 'debit',
          amount: 1200.00,
          currency: 'LKR',
          description: 'Test Merchant',
          transactionDate: '2026-12-10',
          transactionTime: '14:00',
          extractionConfidence: 0.9,
        ),
      ),
    );
  }
}

void main() {
  final DateTime fixedNow = DateTime(2026, 12, 10, 14, 0);

  const Map<
    SmsBankFormat,
    ({String body, int expectedAmountMinor, SmsTransactionType expectedType})
  >
  sevenBankTemplates =
      <
        SmsBankFormat,
        ({
          String body,
          int expectedAmountMinor,
          SmsTransactionType expectedType,
        })
      >{
        SmsBankFormat.bankOfCeylon: (
          body:
              'Online Transfer Debit Rs 2700.00 From A/C No XXXXXXXXXX906. '
              'Balance available Rs 5779.13 - Thank you for banking with BOC',
          expectedAmountMinor: 270000,
          expectedType: SmsTransactionType.debit,
        ),
        SmsBankFormat.commercialBankOfCeylon: (
          body:
              'Dear Cardholder, Purchase at My Fees lk Visa Master COLOMBO 01 LK '
              'for LKR 22,500.00 on 15/07/26 08:09 PM has been authorised on '
              'your debit card ending #**.',
          expectedAmountMinor: 2250000,
          expectedType: SmsTransactionType.debit,
        ),
        SmsBankFormat.hattonNationalBank: (
          body:
              'HNB SMS ALERT: PURCHASE, Debit account:1980***9498,'
              'Location:SUPER MART               , LK,'
              'Amount(Approx.):4530.00 LKR,Av.Bal:7792.66 LKR,'
              'Date:16.11.26,Time:20:33, Hot Line:0112462462',
          expectedAmountMinor: 453000,
          expectedType: SmsTransactionType.debit,
        ),
        SmsBankFormat.peoplesBank: (
          body:
              'Dear Sir/Madam, Your A/C 053-2001****18 has been Credited by '
              'Rs. 1000.00 (CDM @09:20 04/09/2026 at Nawalapitiya).'
              '[Av_Bal: Rs. 91593.63 as of SMS]',
          expectedAmountMinor: 100000,
          expectedType: SmsTransactionType.credit,
        ),
        SmsBankFormat.panAsiaBank: (
          body:
              'Yr A/C **1000 Debited  Rs. 3,935.00:'
              '[CEFTOUT/6010/0004681906/shoe rack and ba/CFT] on 23-11 '
              '20:56:40\nAs of available bal :Rs. 21,394.56 -0114667222',
          expectedAmountMinor: 393500,
          expectedType: SmsTransactionType.debit,
        ),
        SmsBankFormat.seylanBank: (
          body:
              'Your Account 036012815850120 was debited by LKR 9,500.00 '
              'DEBIT - IB CEFTS on 31/01/2024 01:37:45 PM. Thank you. '
              'SEYLAN SMS ALERT',
          expectedAmountMinor: 950000,
          expectedType: SmsTransactionType.debit,
        ),
        SmsBankFormat.sampathBank: (
          body:
              'LKR 1,430.00 debited from AC 8122 via ATM at ICBS CASH SET '
              '03/11/2026 07:52:49 To Inq Call 0112303050 Get protected '
              '-Do not Share OTP',
          expectedAmountMinor: 143000,
          expectedType: SmsTransactionType.debit,
        ),
      };

  group('Phase B4.2E-1 — Strict Production 7-Bank Testing (Synthetic Registry)', () {
    test('identifies and deterministically parses all seven banks in strict production mode including multiple verified aliases per bank', () {
      final TrustedBankSenderRegistry syntheticRegistry =
          buildSyntheticSevenBankRegistry();
      expect(syntheticRegistry.findDuplicateOrAmbiguousAliases(), isEmpty);

      final BankFormatDetector strictDetector = BankFormatDetector(
        mode: BankFormatDetectionMode.strictProduction,
        senderRegistry: syntheticRegistry,
        allowLegacyUnverifiedSenders: false,
        isReleaseBuild: true,
      );
      final SmsTransactionParser strictParser = SmsTransactionParser(
        formatDetector: strictDetector,
        isReleaseBuild: true,
      );

      for (final MapEntry<SmsBankFormat, String> entry
          in SyntheticTestSenders.primaryByBank.entries) {
        final SmsBankFormat format = entry.key;
        final String sender = entry.value;
        final template = sevenBankTemplates[format]!;

        final BankFormatDetectionResult detected = strictDetector.detect(
          sender: sender,
          message: template.body,
        );
        expect(detected.format, format, reason: format.name);
        expect(detected.isRecognized, isTrue, reason: format.name);
        expect(detected.hasConflict, isFalse, reason: format.name);
        expect(
          detected.matchedClues,
          contains('verification:verified'),
          reason: format.name,
        );

        final SmsParseResult parsed = strictParser.parseIncomingNotification(
          IncomingSmsNotification(
            notificationKey: 'nk_${format.name}',
            packageName: 'com.google.android.apps.messaging',
            sender: sender,
            body: template.body,
            receivedAt: fixedNow,
          ),
        );
        expect(parsed.isSuccess, isTrue, reason: format.name);
        expect(parsed.transaction!.bankFormat, format, reason: format.name);
        expect(
          parsed.transaction!.amountMinor,
          template.expectedAmountMinor,
          reason: format.name,
        );
        expect(
          parsed.transaction!.transactionType,
          template.expectedType,
          reason: format.name,
        );
      }

      // Multiple verified aliases for Commercial Bank (core + card) both succeed strictly.
      final SmsParseResult
      combCardViaSecondAlias = strictParser.parseIncomingNotification(
        IncomingSmsNotification(
          notificationKey: 'nk_comb_card_2',
          packageName: 'com.google.android.apps.messaging',
          sender: SyntheticTestSenders.combCards,
          body: sevenBankTemplates[SmsBankFormat.commercialBankOfCeylon]!.body,
          receivedAt: fixedNow,
        ),
      );
      expect(combCardViaSecondAlias.isSuccess, isTrue);
      expect(
        combCardViaSecondAlias.transaction!.bankFormat,
        SmsBankFormat.commercialBankOfCeylon,
      );
    });

    test('rejects sender/body bank conflicts across all seven banks and rejects unknown/unconfigured senders', () {
      final TrustedBankSenderRegistry syntheticRegistry =
          buildSyntheticSevenBankRegistry();
      final BankFormatDetector strictDetector = BankFormatDetector(
        mode: BankFormatDetectionMode.strictProduction,
        senderRegistry: syntheticRegistry,
        allowLegacyUnverifiedSenders: false,
        isReleaseBuild: true,
      );
      final SmsTransactionParser strictParser = SmsTransactionParser(
        formatDetector: strictDetector,
        isReleaseBuild: true,
      );

      final List<SmsBankFormat> orderedBanks = SyntheticTestSenders
          .primaryByBank
          .keys
          .toList(growable: false);

      for (int i = 0; i < orderedBanks.length; i++) {
        final SmsBankFormat senderBank = orderedBanks[i];
        final SmsBankFormat bodyBank =
            orderedBanks[(i + 1) % orderedBanks.length];
        final String sender = SyntheticTestSenders.primaryByBank[senderBank]!;
        final String conflictingBody = sevenBankTemplates[bodyBank]!.body;

        final BankFormatDetectionResult detection = strictDetector.detect(
          sender: sender,
          message: conflictingBody,
        );
        expect(
          detection.hasConflict,
          isTrue,
          reason: '${senderBank.name} sender vs ${bodyBank.name} body',
        );
        expect(detection.format, SmsBankFormat.unknown);
        expect(detection.isRecognized, isFalse);

        final SmsParseResult parsed = strictParser.parseIncomingNotification(
          IncomingSmsNotification(
            notificationKey: 'nk_conflict_$i',
            packageName: 'com.google.android.apps.messaging',
            sender: sender,
            body: conflictingBody,
            receivedAt: fixedNow,
          ),
        );
        expect(parsed.isFailure, isTrue);
        expect(parsed.transaction, isNull);
        expect(parsed.detection.hasConflict, isTrue);
      }

      // Unknown / phone-number senders remain rejected even with valid bank bodies.
      for (final String badSender in const <String>[
        'UNKNOWN_BANK',
        '+94771234567',
        'SMS Alert',
        '',
      ]) {
        final SmsParseResult res = strictParser.parseIncomingNotification(
          IncomingSmsNotification(
            notificationKey: 'nk_unknown_$badSender',
            packageName: 'com.google.android.apps.messaging',
            sender: badSender,
            body: sevenBankTemplates[SmsBankFormat.hattonNationalBank]!.body,
            receivedAt: fixedNow,
          ),
        );
        expect(res.isFailure, isTrue, reason: badSender);
        expect(res.detection.format, SmsBankFormat.unknown);
      }
    });

    test('enforces allowLegacyUnverifiedSenders consistently across detector, parser, local template matcher, LLM interpreter, and sync processor for mixed-status banks', () async {
      final TrustedBankSenderRegistry mixedRegistry =
          buildSyntheticSevenBankRegistry(includeLegacyBocAlias: true);

      const String detBocBody =
          'Online Transfer Debit Rs 1200.00 From A/C No XXXXXXXXXX906. '
          'Balance available Rs 8800.00 - Thank you for banking with BOC';
      const String novelBocBody =
          'BOC Novel Alert: Paid LKR 1,200.00 from A/C XXXXXXXXXX906 at Test Merchant on 10/12/2026 14:00';

      // --- Policy A: allowLegacyUnverifiedSenders == true ---
      final BankFormatDetector allowLegacyDetector = BankFormatDetector(
        senderRegistry: mixedRegistry,
        allowLegacyUnverifiedSenders: true,
      );
      final SmsTransactionParser allowLegacyParser = SmsTransactionParser(
        formatDetector: allowLegacyDetector,
      );
      expect(
        allowLegacyParser
            .parseIncomingNotification(
              IncomingSmsNotification(
                notificationKey: 'nk_leg_on',
                packageName: 'com.google.android.apps.messaging',
                sender: SyntheticTestSenders.bocLegacy,
                body: detBocBody,
                receivedAt: fixedNow,
              ),
            )
            .isSuccess,
        isTrue,
      );

      // --- Policy B: allowLegacyUnverifiedSenders == false ---
      final BankFormatDetector blockLegacyDetector = BankFormatDetector(
        senderRegistry: mixedRegistry,
        allowLegacyUnverifiedSenders: false,
        isReleaseBuild: true,
      );
      final SmsTransactionParser blockLegacyParser = SmsTransactionParser(
        formatDetector: blockLegacyDetector,
        isReleaseBuild: true,
      );

      // Verified alias for the SAME bank still works!
      final SmsParseResult verifiedAllowed = blockLegacyParser
          .parseIncomingNotification(
            IncomingSmsNotification(
              notificationKey: 'nk_ver_ok',
              packageName: 'com.google.android.apps.messaging',
              sender: SyntheticTestSenders.boc,
              body: detBocBody,
              receivedAt: fixedNow,
            ),
          );
      expect(verifiedAllowed.isSuccess, isTrue);

      // Legacy alias for the SAME bank is rejected by detector & parser.
      final BankFormatDetectionResult legacyDetect = blockLegacyDetector.detect(
        sender: SyntheticTestSenders.bocLegacy,
        message: detBocBody,
      );
      expect(legacyDetect.format, SmsBankFormat.unknown);
      expect(legacyDetect.isRecognized, isFalse);

      final SmsParseResult legacyParse = blockLegacyParser
          .parseIncomingNotification(
            IncomingSmsNotification(
              notificationKey: 'nk_leg_blocked',
              packageName: 'com.google.android.apps.messaging',
              sender: SyntheticTestSenders.bocLegacy,
              body: detBocBody,
              receivedAt: fixedNow,
            ),
          );
      expect(legacyParse.isFailure, isTrue);

      // Full sync processor pipeline with active local template + Cloud LLM + Auto-Sync ON:
      // Legacy alias must NOT match deterministic parser, learned template, Auto-Sync, or Cloud LLM!
      final InMemoryAccountRepository accountRepo = InMemoryAccountRepository(
        initialAccounts: const [
          Account(
            id: 'acc_boc',
            name: 'BOC Savings',
            color: Color(0xFFF59E0B),
            balanceMinor: 5000000,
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
      final InMemoryDeferredSmsRepository deferredRepo =
          InMemoryDeferredSmsRepository();
      final InMemoryLearnedSmsTemplateRepository templateRepo =
          InMemoryLearnedSmsTemplateRepository();
      await templateRepo.insertIfAbsent(
        LearnedSmsTemplate(
          id: 'tpl_boc_novel',
          templateFingerprint: SmsFingerprint.templateFingerprint(
            bankFormat: SmsBankFormat.bankOfCeylon.name,
            structuralPreview: 'BOC Novel Alert: Paid LKR <AMOUNT>',
          ),
          bankFormat: SmsBankFormat.bankOfCeylon.name,
          extractionSpecJson: '{"version":1}',
          structuralPreview: 'BOC Novel Alert: Paid LKR <AMOUNT>',
          templateVersion: 1,
          templateGroupId: 'grp_boc_novel',
          lifecycleStatus: LearnedTemplateLifecycleStatus.active,
          approvedAt: fixedNow,
          createdAt: fixedNow,
          updatedAt: fixedNow,
        ),
      );
      final InMemorySmsSyncSettingsRepository settingsRepo =
          InMemorySmsSyncSettingsRepository(
            initialSettings: SmsSyncSettings(
              isEnabled: true,
              syncMode: SmsSyncMode.autoSync,
              minAutoSyncConfidence: 0.70,
              bocEnabled: true,
              showPostRecordAlerts: false,
              rawSmsRetentionDays: 30,
              updatedAt: fixedNow,
            ),
          );
      final InMemorySmsAccountMappingRepository mappingRepo =
          InMemorySmsAccountMappingRepository(
            initial: [
              SmsAccountMapping(
                id: 'map_boc',
                bankFormat: SmsBankFormat.bankOfCeylon.name,
                accountReferenceNormalized: 'XXXXXXXXXX906',
                accountId: 'acc_boc',
                allowAutoSync: true,
                createdAt: fixedNow,
              ),
            ],
          );
      final FakeSmsNotificationSource notificationSource =
          FakeSmsNotificationSource();
      addTearDown(notificationSource.dispose);

      final _CountingLlmApiClient llmClient = _CountingLlmApiClient();
      // Deliberately pass a matcher with default allowLegacyUnverifiedSenders=true
      // to prove SmsSyncProcessor / DeferredSmsProcessor also enforce blockLegacyDetector's policy.
      final RepositoryLocalSmsTemplateMatcher templateMatcher =
          RepositoryLocalSmsTemplateMatcher(
            templateRepository: templateRepo,
            allowLegacyUnverifiedSenders: true,
            extractor:
                ({
                  required LearnedSmsTemplate template,
                  required IncomingSmsNotification notification,
                  required preprocessed,
                  required SmsBankFormat trustedBankFormat,
                }) => ParsedSmsTransaction(
                  id: 'tpl_should_not_match',
                  transactionType: SmsTransactionType.debit,
                  amount: 1200.0,
                  amountMinor: 120000,
                  currency: 'LKR',
                  bankName: trustedBankFormat.bankName,
                  bankFormat: trustedBankFormat,
                  accountReference: 'XXXXXXXXXX906',
                  description: 'Test Merchant',
                  occurredAt: fixedNow,
                  rawSms: notification.body,
                  confidence: 0.95,
                ),
          );
      final LlmSmsInterpreter interpreter = LlmSmsInterpreter(
        apiClient: llmClient,
        senderRegistry: mixedRegistry,
        formatDetector: blockLegacyDetector,
        allowLegacyUnverifiedSenders: false,
      );
      final SmsSyncProcessor processor = SmsSyncProcessor(
        notificationSource: notificationSource,
        settingsRepository: settingsRepo,
        mappingRepository: mappingRepo,
        pendingSmsRepository: pendingRepo,
        transactionRepository: txRepo,
        accountRepository: accountRepo,
        deferredSmsRepository: deferredRepo,
        localTemplateMatcher: templateMatcher,
        learnedTemplateRepository: templateRepo,
        llmSmsInterpreter: interpreter,
        parser: blockLegacyParser,
        clock: () => fixedNow,
      );

      notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_leg_sync_1',
          packageName: 'com.google.android.apps.messaging',
          sender: SyntheticTestSenders.bocLegacy,
          body: novelBocBody,
          receivedAt: fixedNow,
        ),
      );

      final SmsSyncCycleResult cycle = await processor.processPendingQueue(
        engineKind: SmsEngineKind.main,
        ownerToken: 'owner_leg_block',
      );
      expect(cycle.pendingSaved, 0);
      expect(cycle.autoRecorded, 0);
      expect(llmClient.callCount, 0);
      expect(await pendingRepo.getPendingTransactions(), isEmpty);
      expect(await txRepo.getTransactions(), isEmpty);
      expect(
        (await accountRepo.getAccountById('acc_boc'))!.balanceMinor,
        5000000,
      );

      final List<DeferredSmsInterpretation> deferred = await deferredRepo
          .getRecords();
      expect(deferred, hasLength(1));
      expect(deferred.single.bankFormat, isNull);
      expect(
        deferred.single.deferralReason,
        'legacy_unverified_sender_blocked',
      );
      expect(
        deferred.single.processingStatus,
        DeferredSmsProcessingStatus.failed,
      );

      // Direct LlmSmsInterpreter also fails closed even if only formatDetector disables legacy.
      final LlmSmsInterpreter mismatchedFlagInterpreter = LlmSmsInterpreter(
        apiClient: llmClient,
        senderRegistry: mixedRegistry,
        formatDetector: blockLegacyDetector,
        allowLegacyUnverifiedSenders: true,
      );
      final LlmInterpretationOutcome directOut = await mismatchedFlagInterpreter
          .interpretDeferred(
            deferred: deferred.single,
            notification: IncomingSmsNotification(
              notificationKey: 'nk_direct_leg',
              packageName: 'com.google.android.apps.messaging',
              sender: SyntheticTestSenders.bocLegacy,
              body: novelBocBody,
              receivedAt: fixedNow,
            ),
          );
      expect(directOut.status, LlmInterpretationStatus.ineligibleOrUntrusted);
      expect(directOut.reason, 'legacy_unverified_sender_blocked');
      expect(llmClient.callCount, 0);
    });

    test('ambiguous sender fails closed end-to-end across registry, detector, parser, Auto-Sync, and Cloud LLM', () async {
      const String collidingAlias = 'TEST-SHARED-BANK-ALERT';
      const TrustedBankSenderRegistry ambiguousRegistry =
          TrustedBankSenderRegistry.fromEntries(
            entries: <TrustedSenderAliasEntry>[
              TrustedSenderAliasEntry(
                bankFormat: SmsBankFormat.bankOfCeylon,
                alias: collidingAlias,
                verificationStatus: SenderAliasVerificationStatus.verified,
              ),
              TrustedSenderAliasEntry(
                bankFormat: SmsBankFormat.hattonNationalBank,
                alias: 'test_shared_bank_alert',
                verificationStatus: SenderAliasVerificationStatus.verified,
              ),
            ],
          );

      // 1. Registry detects collision and fails closed.
      final Map<String, List<SmsBankFormat>> duplicates = ambiguousRegistry
          .findDuplicateOrAmbiguousAliases();
      expect(duplicates.keys, contains('TESTSHAREDBANKALERT'));
      expect(
        duplicates['TESTSHAREDBANKALERT'],
        containsAll(<SmsBankFormat>[
          SmsBankFormat.bankOfCeylon,
          SmsBankFormat.hattonNationalBank,
        ]),
      );

      final TrustedBankSenderMatchResult regMatch = ambiguousRegistry
          .resolveSender(collidingAlias);
      expect(regMatch.status, TrustedSenderMatchStatus.ambiguous);
      expect(regMatch.isMatched, isFalse);
      expect(regMatch.hasConflict, isTrue);
      expect(regMatch.format, SmsBankFormat.unknown);
      expect(
        ambiguousRegistry.verificationStatusForAlias(
          SmsBankFormat.bankOfCeylon,
          collidingAlias,
        ),
        SenderAliasVerificationStatus.unconfigured,
      );

      // 2. BankFormatDetector rejects with conflict.
      const BankFormatDetector detector = BankFormatDetector(
        mode: BankFormatDetectionMode.strictProduction,
        senderRegistry: ambiguousRegistry,
        isReleaseBuild: true,
      );
      final String bocBody =
          sevenBankTemplates[SmsBankFormat.bankOfCeylon]!.body;
      final BankFormatDetectionResult detResult = detector.detect(
        sender: collidingAlias,
        message: bocBody,
      );
      expect(detResult.format, SmsBankFormat.unknown);
      expect(detResult.isRecognized, isFalse);
      expect(detResult.hasConflict, isTrue);

      // 3. SmsTransactionParser produces no trusted bank identity.
      const SmsTransactionParser parser = SmsTransactionParser(
        formatDetector: detector,
        isReleaseBuild: true,
      );
      final IncomingSmsNotification incoming = IncomingSmsNotification(
        notificationKey: 'nk_ambig_1',
        packageName: 'com.google.android.apps.messaging',
        sender: collidingAlias,
        body: bocBody,
        receivedAt: fixedNow,
      );
      final SmsParseResult parseResult = parser.parseIncomingNotification(
        incoming,
      );
      expect(parseResult.isFailure, isTrue);
      expect(parseResult.transaction, isNull);
      expect(parseResult.detection.hasConflict, isTrue);

      // 4–6. Full SmsSyncProcessor pipeline with Auto-Sync + Cloud LLM enabled:
      //      no pending transaction, no Auto-Sync, no Cloud LLM call.
      final InMemoryAccountRepository accountRepo = InMemoryAccountRepository(
        initialAccounts: const [
          Account(
            id: 'acc_boc',
            name: 'BOC Savings',
            color: Color(0xFFF59E0B),
            balanceMinor: 5000000,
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
      final InMemoryDeferredSmsRepository deferredRepo =
          InMemoryDeferredSmsRepository();
      final InMemorySmsSyncSettingsRepository settingsRepo =
          InMemorySmsSyncSettingsRepository(
            initialSettings: SmsSyncSettings(
              isEnabled: true,
              syncMode: SmsSyncMode.autoSync,
              minAutoSyncConfidence: 0.70,
              bocEnabled: true,
              showPostRecordAlerts: false,
              rawSmsRetentionDays: 30,
              updatedAt: fixedNow,
            ),
          );
      final InMemorySmsAccountMappingRepository mappingRepo =
          InMemorySmsAccountMappingRepository(
            initial: [
              SmsAccountMapping(
                id: 'map_boc',
                bankFormat: SmsBankFormat.bankOfCeylon.name,
                accountReferenceNormalized: 'XXXXXXXXXX906',
                accountId: 'acc_boc',
                allowAutoSync: true,
                createdAt: fixedNow,
              ),
            ],
          );
      final FakeSmsNotificationSource notificationSource =
          FakeSmsNotificationSource();
      addTearDown(notificationSource.dispose);

      final _CountingLlmApiClient llmClient = _CountingLlmApiClient();
      final SmsSyncProcessor processor = SmsSyncProcessor(
        notificationSource: notificationSource,
        settingsRepository: settingsRepo,
        mappingRepository: mappingRepo,
        pendingSmsRepository: pendingRepo,
        transactionRepository: txRepo,
        accountRepository: accountRepo,
        deferredSmsRepository: deferredRepo,
        llmSmsInterpreter: LlmSmsInterpreter(
          apiClient: llmClient,
          senderRegistry: ambiguousRegistry,
          formatDetector: detector,
        ),
        parser: parser,
        clock: () => fixedNow,
      );

      notificationSource.enqueueIncomingForSync(incoming);
      final SmsSyncCycleResult cycle = await processor.processPendingQueue(
        engineKind: SmsEngineKind.main,
        ownerToken: 'owner_ambig_e2e',
      );

      expect(cycle.deferredCount, 1);
      expect(cycle.pendingSaved, 0);
      expect(cycle.autoRecorded, 0);
      expect(llmClient.callCount, 0);
      expect(await pendingRepo.getPendingTransactions(), isEmpty);
      expect(await txRepo.getTransactions(), isEmpty);
      expect(
        (await accountRepo.getAccountById('acc_boc'))!.balanceMinor,
        5000000,
      );
      expect(notificationSource.shownConfirmationNotifications, isEmpty);
      expect(notificationSource.shownAddedNotifications, isEmpty);

      // Preserved deferred record stays unclassified (bankFormat == null) and
      // is stopped without automatic retries.
      final List<DeferredSmsInterpretation> deferred = await deferredRepo
          .getRecords();
      expect(deferred, hasLength(1));
      expect(deferred.single.bankFormat, isNull);
      expect(deferred.single.isUnclassified, isTrue);
      expect(deferred.single.deferralReason, 'sender_body_conflict');
      expect(
        deferred.single.processingStatus,
        DeferredSmsProcessingStatus.failed,
      );
    });
  });

  group('Phase B4.2E-2A — Production Legacy Sender Security Hardening', () {
    const List<String> legacyBocAliases = <String>[
      'BOC',
      'BANKOFCEYLON',
      'BOCLANKA',
      'BOCSMS',
    ];
    const String detBocBody =
        'Online Transfer Debit Rs 1200.00 From A/C No XXXXXXXXXX906. '
        'Balance available Rs 8800.00 - Thank you for banking with BOC';
    const String novelBocBody =
        'BOC Novel Alert: Paid LKR 1,200.00 from A/C XXXXXXXXXX906 at Ceylon Roasters on 10/12/2026 14:00';

    test('rejects all four legacyUnverified BOC aliases by default in production across every pipeline component while preserving them as legacyUnverified', () async {
      const TrustedBankSenderRegistry prodRegistry =
          TrustedBankSenderRegistry();
      expect(
        prodRegistry.legacyUnverifiedAliasesFor(SmsBankFormat.bankOfCeylon),
        equals(legacyBocAliases.toSet()),
      );
      expect(
        prodRegistry.verifiedAliasesFor(SmsBankFormat.bankOfCeylon),
        isEmpty,
      );

      const BankFormatDetector defaultDetector = BankFormatDetector();
      const SmsTransactionParser defaultParser = SmsTransactionParser();
      expect(defaultDetector.allowLegacyUnverifiedSenders, isFalse);
      expect(defaultDetector.effectiveAllowLegacyUnverifiedSenders, isFalse);
      expect(defaultParser.effectiveAllowLegacyUnverifiedSenders, isFalse);

      final InMemoryLearnedSmsTemplateRepository templateRepo =
          InMemoryLearnedSmsTemplateRepository(
            initial: [
              LearnedSmsTemplate(
                id: 'tpl_boc_prod_test',
                templateFingerprint: SmsFingerprint.templateFingerprint(
                  bankFormat: SmsBankFormat.bankOfCeylon.name,
                  structuralPreview: 'BOC Novel Alert: Paid LKR <AMT>',
                ),
                bankFormat: SmsBankFormat.bankOfCeylon.name,
                extractionSpecJson: '{}',
                structuralPreview: 'BOC Novel Alert: Paid LKR <AMT>',
                templateVersion: 1,
                templateGroupId: 'grp_boc_prod_test',
                lifecycleStatus: LearnedTemplateLifecycleStatus.active,
                approvedAt: fixedNow,
                createdAt: fixedNow,
                updatedAt: fixedNow,
              ),
            ],
          );
      int templateExtractorCalls = 0;
      final RepositoryLocalSmsTemplateMatcher defaultMatcher =
          RepositoryLocalSmsTemplateMatcher(
            templateRepository: templateRepo,
            extractor:
                ({
                  required LearnedSmsTemplate template,
                  required IncomingSmsNotification notification,
                  required preprocessed,
                  required SmsBankFormat trustedBankFormat,
                }) {
                  templateExtractorCalls += 1;
                  return null;
                },
          );

      final _CountingLlmApiClient llmClient = _CountingLlmApiClient();
      final LlmSmsInterpreter defaultInterpreter = LlmSmsInterpreter(
        apiClient: llmClient,
      );
      const SmsDeferralEvaluator deferralEvaluator = SmsDeferralEvaluator();
      const SmsAutoSyncEligibilityEvaluator autoSyncEvaluator =
          SmsAutoSyncEligibilityEvaluator();

      final InMemoryAccountRepository accountRepo = InMemoryAccountRepository(
        initialAccounts: const [
          Account(
            id: 'acc_boc',
            name: 'BOC Savings',
            color: Color(0xFFF59E0B),
            balanceMinor: 5000000,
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
      final InMemoryDeferredSmsRepository deferredRepo =
          InMemoryDeferredSmsRepository();
      final InMemorySmsSyncSettingsRepository settingsRepo =
          InMemorySmsSyncSettingsRepository(
            initialSettings: SmsSyncSettings(
              isEnabled: true,
              syncMode: SmsSyncMode.autoSync,
              bocEnabled: true,
              showPostRecordAlerts: true,
              rawSmsRetentionDays: 30,
              updatedAt: fixedNow,
            ),
          );
      final InMemorySmsAccountMappingRepository mappingRepo =
          InMemorySmsAccountMappingRepository(
            initial: [
              SmsAccountMapping(
                id: 'map_boc',
                bankFormat: SmsBankFormat.bankOfCeylon.name,
                accountReferenceNormalized: 'XXXXXXXXXX906',
                accountId: 'acc_boc',
                allowAutoSync: true,
                createdAt: fixedNow,
              ),
            ],
          );
      final FakeSmsNotificationSource notificationSource =
          FakeSmsNotificationSource();
      addTearDown(notificationSource.dispose);

      final SmsSyncProcessor defaultProcessor = SmsSyncProcessor(
        notificationSource: notificationSource,
        settingsRepository: settingsRepo,
        mappingRepository: mappingRepo,
        pendingSmsRepository: pendingRepo,
        transactionRepository: txRepo,
        accountRepository: accountRepo,
        deferredSmsRepository: deferredRepo,
        localTemplateMatcher: defaultMatcher,
        llmSmsInterpreter: defaultInterpreter,
        clock: () => fixedNow,
      );

      final SmsSyncSettings autoSettings = await settingsRepo.getSettings();
      final SmsAccountMatchResult exactMatch = const SmsAccountMatcher().match(
        bankFormat: SmsBankFormat.bankOfCeylon,
        accountReference: 'XXXXXXXXXX906',
        transactionCurrency: 'LKR',
        accounts: await accountRepo.getAccounts(),
        mappings: await mappingRepo.getMappings(),
      );

      for (final String alias in legacyBocAliases) {
        final TrustedBankSenderMatchResult senderMatch = prodRegistry
            .resolveSender(alias);
        expect(senderMatch.isMatched, isTrue, reason: alias);
        expect(senderMatch.isLegacyUnverified, isTrue, reason: alias);

        // 1. BankFormatDetector rejects by default.
        final BankFormatDetectionResult det = defaultDetector.detect(
          sender: alias,
          message: detBocBody,
        );
        expect(det.format, SmsBankFormat.unknown, reason: alias);
        expect(det.isRecognized, isFalse, reason: alias);

        // 2. SmsTransactionParser rejects by default.
        final IncomingSmsNotification incoming = IncomingSmsNotification(
          notificationKey: 'nk_prod_legacy_$alias',
          packageName: 'com.google.android.apps.messaging',
          sender: alias,
          body: detBocBody,
          receivedAt: fixedNow,
        );
        final SmsParseResult parsed = defaultParser.parseIncomingNotification(
          incoming,
        );
        expect(parsed.isFailure, isTrue, reason: alias);
        expect(parsed.transaction, isNull, reason: alias);

        // 3. RepositoryLocalSmsTemplateMatcher rejects by default.
        final SmsParseResult? tplRes = await defaultMatcher.tryParse(
          notification: incoming,
          preprocessed: defaultParser.preprocessor.preprocess(
            sender: alias,
            body: novelBocBody,
          ),
          senderMatch: senderMatch,
          detection: det,
        );
        expect(tplRes, isNull, reason: alias);

        // 4. SmsDeferralEvaluator marks unclassified + legacy_unverified_sender_blocked.
        final SmsDeferralDecision deferral = deferralEvaluator.evaluate(
          notification: incoming,
          preprocessed: defaultParser.preprocessor.preprocess(
            sender: alias,
            body: detBocBody,
          ),
          senderMatch: senderMatch,
          detection: det,
          isNonTransactionMessage: false,
          now: fixedNow,
        );
        expect(deferral.shouldDefer, isTrue, reason: alias);
        expect(deferral.record!.bankFormat, isNull, reason: alias);
        expect(
          deferral.record!.deferralReason,
          'legacy_unverified_sender_blocked',
          reason: alias,
        );

        // 5. LlmSmsInterpreter blocks before hitting Cloud API.
        final LlmInterpretationOutcome llmRes = await defaultInterpreter
            .interpretDeferred(
              deferred: deferral.record!,
              notification: incoming,
            );
        expect(
          llmRes.status,
          LlmInterpretationStatus.ineligibleOrUntrusted,
          reason: alias,
        );
        expect(
          llmRes.reason,
          'legacy_unverified_sender_blocked',
          reason: alias,
        );

        // 6. Auto-Sync evaluator rejects legacyUnverified by default.
        final SmsAutoSyncEligibilityResult autoRes = autoSyncEvaluator.evaluate(
          settings: autoSettings,
          parseSuccess: true,
          bankFormat: SmsBankFormat.bankOfCeylon,
          amountMinor: 120000,
          transactionType: SmsTransactionType.debit,
          confidence: 0.99,
          validation: SmsValidationResult(),
          isPossibleDuplicate: false,
          accountMatch: exactMatch,
          senderVerificationStatus: senderMatch.verificationStatus,
        );
        expect(autoRes.isEligible, isFalse, reason: alias);
        expect(
          autoRes.rejectionReasons,
          contains(SmsAutoSyncRejectionReason.unverifiedSender),
          reason: alias,
        );

        // 7. Enqueue into full SmsSyncProcessor + DeferredSmsProcessor.
        notificationSource.enqueueIncomingForSync(incoming);
      }

      final SmsSyncCycleResult cycle = await defaultProcessor
          .processPendingQueue(
            engineKind: SmsEngineKind.main,
            ownerToken: 'owner_b42e2a_prod',
          );
      expect(cycle.deferredCount, legacyBocAliases.length);
      expect(cycle.pendingSaved, 0);
      expect(cycle.autoRecorded, 0);
      expect(templateExtractorCalls, 0);
      expect(llmClient.callCount, 0);
      expect(await pendingRepo.getPendingTransactions(), isEmpty);
      expect(await txRepo.getTransactions(), isEmpty);
      expect(
        (await accountRepo.getAccountById('acc_boc'))!.balanceMinor,
        5000000,
      );
      expect(notificationSource.shownConfirmationNotifications, isEmpty);
      expect(notificationSource.shownAddedNotifications, isEmpty);

      final List<DeferredSmsInterpretation> deferredRecords = await deferredRepo
          .getRecords();
      expect(deferredRecords, hasLength(legacyBocAliases.length));
      for (final DeferredSmsInterpretation rec in deferredRecords) {
        expect(rec.bankFormat, isNull);
        expect(rec.deferralReason, 'legacy_unverified_sender_blocked');
        expect(rec.processingStatus, DeferredSmsProcessingStatus.failed);
      }

      // 8. ReviewedLlmTemplateLearner also rejects legacyUnverified by default.
      final ReviewedLlmTemplateLearner learner = ReviewedLlmTemplateLearner(
        templateRepository: templateRepo,
        clock: () => fixedNow,
      );
      final ReviewedTemplateLearningResult learnRes = await learner
          .learnFromReviewedPending(
            reviewedPending: PendingSmsTransaction(
              id: 'psms_rev_leg',
              exactFingerprint: 'fp_rev_leg',
              notificationKey: 'nk_rev_leg',
              sender: 'BOC',
              bankFormat: SmsBankFormat.bankOfCeylon.name,
              bankName: SmsBankFormat.bankOfCeylon.bankName,
              transactionType: 'debit',
              amountMinor: 120000,
              currency: 'LKR',
              accountReference: 'XXXXXXXXXX906',
              description: 'Ceylon Roasters',
              occurredAt: fixedNow,
              rawSms: novelBocBody,
              confidence: 0.80,
              status: PendingSmsStatus.confirmed,
              parsingSource: SmsParsingSource.cloudLlm,
              createdAt: fixedNow,
            ),
          );
      expect(learnRes.status, ReviewedTemplateLearningStatus.rejected);
    });

    test('release builds stay fail-closed even if callers attempt to enable legacy aliases or development mode across all components', () async {
      const BankFormatDetector releaseExplicitLegacyDetector =
          BankFormatDetector(
            allowLegacyUnverifiedSenders: true,
            isReleaseBuild: true,
          );
      const BankFormatDetector releaseDevDetector =
          BankFormatDetector.development(
            allowLegacyUnverifiedSenders: true,
            isReleaseBuild: true,
          );
      expect(
        releaseExplicitLegacyDetector.effectiveAllowLegacyUnverifiedSenders,
        isFalse,
      );
      expect(releaseDevDetector.effectiveAllowLegacyUnverifiedSenders, isFalse);
      expect(
        releaseDevDetector.effectiveMode,
        BankFormatDetectionMode.strictProduction,
      );

      // Even injecting a non-release legacy-enabled detector into a release
      // parser MUST stay fail-closed.
      const BankFormatDetector nonReleaseLegacyDetector = BankFormatDetector(
        allowLegacyUnverifiedSenders: true,
        isReleaseBuild: false,
      );
      const SmsTransactionParser releaseParserWithNonReleaseDetector =
          SmsTransactionParser(
            formatDetector: nonReleaseLegacyDetector,
            isReleaseBuild: true,
          );
      const SmsTransactionParser releaseDevParser =
          SmsTransactionParser.development(isReleaseBuild: true);
      expect(
        releaseParserWithNonReleaseDetector
            .effectiveAllowLegacyUnverifiedSenders,
        isFalse,
      );
      expect(releaseDevParser.effectiveAllowLegacyUnverifiedSenders, isFalse);

      final InMemoryLearnedSmsTemplateRepository templateRepo =
          InMemoryLearnedSmsTemplateRepository(
            initial: [
              LearnedSmsTemplate(
                id: 'tpl_boc_rel_guard',
                templateFingerprint: SmsFingerprint.templateFingerprint(
                  bankFormat: SmsBankFormat.bankOfCeylon.name,
                  structuralPreview: 'BOC Novel Alert: Paid LKR <AMT>',
                ),
                bankFormat: SmsBankFormat.bankOfCeylon.name,
                extractionSpecJson: '{}',
                structuralPreview: 'BOC Novel Alert: Paid LKR <AMT>',
                templateVersion: 1,
                templateGroupId: 'grp_boc_rel_guard',
                lifecycleStatus: LearnedTemplateLifecycleStatus.active,
                approvedAt: fixedNow,
                createdAt: fixedNow,
                updatedAt: fixedNow,
              ),
            ],
          );
      int templateExtractorCalls = 0;
      final RepositoryLocalSmsTemplateMatcher releaseMatcher =
          RepositoryLocalSmsTemplateMatcher(
            templateRepository: templateRepo,
            allowLegacyUnverifiedSenders: true,
            isReleaseBuild: true,
            extractor:
                ({
                  required LearnedSmsTemplate template,
                  required IncomingSmsNotification notification,
                  required preprocessed,
                  required SmsBankFormat trustedBankFormat,
                }) {
                  templateExtractorCalls += 1;
                  return null;
                },
          );
      expect(releaseMatcher.effectiveAllowLegacyUnverifiedSenders, isFalse);

      final _CountingLlmApiClient llmClient = _CountingLlmApiClient();
      final LlmSmsInterpreter releaseInterpreter = LlmSmsInterpreter(
        apiClient: llmClient,
        formatDetector: nonReleaseLegacyDetector,
        allowLegacyUnverifiedSenders: true,
        isReleaseBuild: true,
      );
      expect(releaseInterpreter.effectiveAllowLegacyUnverifiedSenders, isFalse);

      const TrustedBankSenderRegistry prodRegistry =
          TrustedBankSenderRegistry();
      const SmsDeferralEvaluator deferralEvaluator = SmsDeferralEvaluator();
      const SmsAutoSyncEligibilityEvaluator autoSyncEvaluator =
          SmsAutoSyncEligibilityEvaluator();

      final InMemoryAccountRepository accountRepo = InMemoryAccountRepository(
        initialAccounts: const [
          Account(
            id: 'acc_boc',
            name: 'BOC Savings',
            color: Color(0xFFF59E0B),
            balanceMinor: 5000000,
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
      final InMemoryDeferredSmsRepository deferredRepo =
          InMemoryDeferredSmsRepository();
      final InMemorySmsSyncSettingsRepository settingsRepo =
          InMemorySmsSyncSettingsRepository(
            initialSettings: SmsSyncSettings(
              isEnabled: true,
              syncMode: SmsSyncMode.autoSync,
              bocEnabled: true,
              showPostRecordAlerts: false,
              rawSmsRetentionDays: 30,
              updatedAt: fixedNow,
            ),
          );
      final InMemorySmsAccountMappingRepository mappingRepo =
          InMemorySmsAccountMappingRepository(
            initial: [
              SmsAccountMapping(
                id: 'map_boc',
                bankFormat: SmsBankFormat.bankOfCeylon.name,
                accountReferenceNormalized: 'XXXXXXXXXX906',
                accountId: 'acc_boc',
                allowAutoSync: true,
                createdAt: fixedNow,
              ),
            ],
          );
      final FakeSmsNotificationSource notificationSource =
          FakeSmsNotificationSource();
      addTearDown(notificationSource.dispose);

      final SmsSyncSettings autoSettings = await settingsRepo.getSettings();
      final SmsAccountMatchResult exactMatch = const SmsAccountMatcher().match(
        bankFormat: SmsBankFormat.bankOfCeylon,
        accountReference: 'XXXXXXXXXX906',
        transactionCurrency: 'LKR',
        accounts: await accountRepo.getAccounts(),
        mappings: await mappingRepo.getMappings(),
      );

      for (final String alias in legacyBocAliases) {
        expect(
          releaseExplicitLegacyDetector
              .detect(sender: alias, message: detBocBody)
              .isRecognized,
          isFalse,
          reason: alias,
        );
        expect(
          releaseDevDetector
              .detect(sender: alias, message: detBocBody)
              .isRecognized,
          isFalse,
          reason: alias,
        );
        expect(
          releaseParserWithNonReleaseDetector
              .parse(sender: alias, message: detBocBody)
              .isFailure,
          isTrue,
          reason: alias,
        );
        expect(
          releaseDevParser.parse(sender: alias, message: detBocBody).isFailure,
          isTrue,
          reason: alias,
        );

        final IncomingSmsNotification incoming = IncomingSmsNotification(
          notificationKey: 'nk_rel_override_$alias',
          packageName: 'com.google.android.apps.messaging',
          sender: alias,
          body: detBocBody,
          receivedAt: fixedNow,
        );
        final TrustedBankSenderMatchResult senderMatch = prodRegistry
            .resolveSender(alias);
        final BankFormatDetectionResult det = releaseExplicitLegacyDetector
            .detect(sender: alias, message: detBocBody);

        expect(
          await releaseMatcher.tryParse(
            notification: incoming,
            preprocessed: releaseParserWithNonReleaseDetector.preprocessor
                .preprocess(sender: alias, body: novelBocBody),
            senderMatch: senderMatch,
            detection: det,
          ),
          isNull,
          reason: alias,
        );

        final SmsDeferralDecision deferral = deferralEvaluator.evaluate(
          notification: incoming,
          preprocessed: releaseParserWithNonReleaseDetector.preprocessor
              .preprocess(sender: alias, body: detBocBody),
          senderMatch: senderMatch,
          detection: det,
          isNonTransactionMessage: false,
          allowLegacyUnverifiedSenders: true,
          isReleaseBuild: true,
          now: fixedNow,
        );
        expect(deferral.record!.bankFormat, isNull, reason: alias);
        expect(
          deferral.record!.deferralReason,
          'legacy_unverified_sender_blocked',
          reason: alias,
        );

        final LlmInterpretationOutcome llmRes = await releaseInterpreter
            .interpretDeferred(
              deferred: deferral.record!,
              notification: incoming,
            );
        expect(
          llmRes.status,
          LlmInterpretationStatus.ineligibleOrUntrusted,
          reason: alias,
        );
        expect(
          llmRes.reason,
          'legacy_unverified_sender_blocked',
          reason: alias,
        );

        notificationSource.enqueueIncomingForSync(incoming);
      }

      // Auto-Sync evaluator also ignores allowLegacyUnverifiedSenders and
      // allowDevelopmentContentOnly when isReleaseBuild is true.
      final SmsAutoSyncEligibilityResult releaseAutoLegacy = autoSyncEvaluator
          .evaluate(
            settings: autoSettings,
            parseSuccess: true,
            bankFormat: SmsBankFormat.bankOfCeylon,
            amountMinor: 120000,
            transactionType: SmsTransactionType.debit,
            confidence: 0.99,
            validation: SmsValidationResult(),
            isPossibleDuplicate: false,
            accountMatch: exactMatch,
            senderVerificationStatus:
                SenderAliasVerificationStatus.legacyUnverified,
            allowLegacyUnverifiedSenders: true,
            isReleaseBuild: true,
          );
      expect(releaseAutoLegacy.isEligible, isFalse);
      expect(
        releaseAutoLegacy.rejectionReasons,
        contains(SmsAutoSyncRejectionReason.unverifiedSender),
      );

      final SmsAutoSyncEligibilityResult releaseAutoUnconfigured =
          autoSyncEvaluator.evaluate(
            settings: autoSettings,
            parseSuccess: true,
            bankFormat: SmsBankFormat.bankOfCeylon,
            amountMinor: 120000,
            transactionType: SmsTransactionType.debit,
            confidence: 0.99,
            validation: SmsValidationResult(),
            isPossibleDuplicate: false,
            accountMatch: exactMatch,
            senderVerificationStatus:
                SenderAliasVerificationStatus.unconfigured,
            allowDevelopmentContentOnly: true,
            isReleaseBuild: true,
          );
      expect(releaseAutoUnconfigured.isEligible, isFalse);
      expect(
        releaseAutoUnconfigured.rejectionReasons,
        contains(SmsAutoSyncRejectionReason.unverifiedSender),
      );

      final SmsSyncProcessor releaseProcessor = SmsSyncProcessor(
        notificationSource: notificationSource,
        settingsRepository: settingsRepo,
        mappingRepository: mappingRepo,
        pendingSmsRepository: pendingRepo,
        transactionRepository: txRepo,
        accountRepository: accountRepo,
        deferredSmsRepository: deferredRepo,
        parser: releaseParserWithNonReleaseDetector,
        localTemplateMatcher: releaseMatcher,
        llmSmsInterpreter: releaseInterpreter,
        clock: () => fixedNow,
      );
      final SmsSyncCycleResult cycle = await releaseProcessor
          .processPendingQueue(
            engineKind: SmsEngineKind.main,
            ownerToken: 'owner_b42e2a_rel',
          );
      expect(cycle.deferredCount, legacyBocAliases.length);
      expect(cycle.pendingSaved, 0);
      expect(cycle.autoRecorded, 0);
      expect(templateExtractorCalls, 0);
      expect(llmClient.callCount, 0);
      expect(await txRepo.getTransactions(), isEmpty);
      expect(await pendingRepo.getPendingTransactions(), isEmpty);

      // Standalone DeferredSmsProcessor with release parser also blocks legacy
      // deferred items without invoking LLM or creating transactions.
      final DeferredSmsProcessor standaloneDeferred = DeferredSmsProcessor(
        deferredRepository: deferredRepo,
        settingsRepository: settingsRepo,
        mappingRepository: mappingRepo,
        pendingSmsRepository: pendingRepo,
        transactionRepository: txRepo,
        accountRepository: accountRepo,
        parser: releaseParserWithNonReleaseDetector,
        localTemplateMatcher: releaseMatcher,
        llmSmsInterpreter: releaseInterpreter,
        clock: () => fixedNow,
      );
      await deferredRepo.enqueueIfAbsent(
        DeferredSmsInterpretation(
          id: 'def_rel_direct_boc',
          idempotencyFingerprint: 'fp_rel_direct_boc',
          originalSender: 'BOC',
          normalizedSender: 'BOC',
          originalBody: detBocBody,
          normalizedBody: detBocBody,
          notificationReceivedAt: fixedNow,
          bankFormat: SmsBankFormat.bankOfCeylon.name,
          senderTrustStatus: 'legacy_unverified',
          deferralReason: 'unrecognized_trusted_bank_template',
          createdAt: fixedNow,
          updatedAt: fixedNow,
          expiresAt: fixedNow.add(const Duration(days: 30)),
        ),
      );
      final DeferredSmsDrainResult drain = await standaloneDeferred
          .drainEligible(processingToken: 'tok_rel_direct');
      expect(drain.failedCount, 1);
      expect(drain.resolvedPendingCount, 0);
      expect(drain.resolvedAutoRecordedCount, 0);
      expect(llmClient.callCount, 0);
      expect(templateExtractorCalls, 0);
      final DeferredSmsInterpretation failedRec = (await deferredRepo.getById(
        'def_rel_direct_boc',
      ))!;
      expect(failedRec.processingStatus, DeferredSmsProcessingStatus.failed);
      expect(failedRec.deferralReason, 'legacy_unverified_sender_blocked');
    });

    test('keeps verified aliases working in release builds while allowing legacy aliases only in explicitly permitted non-release configs', () async {
      final TrustedBankSenderRegistry mixedRegistry =
          buildSyntheticSevenBankRegistry(includeLegacyBocAlias: true);

      // 1. Release mode: verified alias succeeds end-to-end (including Auto-Sync),
      // while legacy alias on the same bank is rejected.
      final BankFormatDetector releaseDetector = BankFormatDetector(
        senderRegistry: mixedRegistry,
        allowLegacyUnverifiedSenders: true,
        isReleaseBuild: true,
      );
      final SmsTransactionParser releaseParser = SmsTransactionParser(
        formatDetector: releaseDetector,
        isReleaseBuild: true,
      );

      final InMemoryAccountRepository accountRepo = InMemoryAccountRepository(
        initialAccounts: const [
          Account(
            id: 'acc_boc',
            name: 'BOC Savings',
            color: Color(0xFFF59E0B),
            balanceMinor: 5000000,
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
      final InMemoryDeferredSmsRepository deferredRepo =
          InMemoryDeferredSmsRepository();
      final InMemorySmsSyncSettingsRepository settingsRepo =
          InMemorySmsSyncSettingsRepository(
            initialSettings: SmsSyncSettings(
              isEnabled: true,
              syncMode: SmsSyncMode.autoSync,
              bocEnabled: true,
              showPostRecordAlerts: false,
              rawSmsRetentionDays: 30,
              updatedAt: fixedNow,
            ),
          );
      final InMemorySmsAccountMappingRepository mappingRepo =
          InMemorySmsAccountMappingRepository(
            initial: [
              SmsAccountMapping(
                id: 'map_boc',
                bankFormat: SmsBankFormat.bankOfCeylon.name,
                accountReferenceNormalized: 'XXXXXXXXXX906',
                accountId: 'acc_boc',
                allowAutoSync: true,
                createdAt: fixedNow,
              ),
            ],
          );
      final FakeSmsNotificationSource notificationSource =
          FakeSmsNotificationSource();
      addTearDown(notificationSource.dispose);

      final SmsSyncProcessor releaseProcessor = SmsSyncProcessor(
        notificationSource: notificationSource,
        settingsRepository: settingsRepo,
        mappingRepository: mappingRepo,
        pendingSmsRepository: pendingRepo,
        transactionRepository: txRepo,
        accountRepository: accountRepo,
        deferredSmsRepository: deferredRepo,
        parser: releaseParser,
        clock: () => fixedNow,
      );

      notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_rel_verified',
          packageName: 'com.google.android.apps.messaging',
          sender: SyntheticTestSenders.boc,
          body: detBocBody,
          receivedAt: fixedNow,
        ),
      );
      notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_rel_legacy',
          packageName: 'com.google.android.apps.messaging',
          sender: SyntheticTestSenders.bocLegacy,
          body: detBocBody,
          receivedAt: fixedNow.add(const Duration(minutes: 10)),
        ),
      );

      final SmsSyncCycleResult relCycle = await releaseProcessor
          .processPendingQueue(
            engineKind: SmsEngineKind.main,
            ownerToken: 'owner_rel_mix',
          );
      expect(relCycle.autoRecorded, 1);
      expect(relCycle.deferredCount, 1);
      expect(await txRepo.getTransactions(), hasLength(1));
      expect(
        (await accountRepo.getAccountById('acc_boc'))!.balanceMinor,
        5000000 - 120000,
      );

      // 2. Explicit non-release opt-in accepts the legacy alias.
      final BankFormatDetector debugLegacyDetector = BankFormatDetector(
        senderRegistry: mixedRegistry,
        allowLegacyUnverifiedSenders: true,
        isReleaseBuild: false,
      );
      final SmsTransactionParser debugLegacyParser = SmsTransactionParser(
        formatDetector: debugLegacyDetector,
        isReleaseBuild: false,
      );
      expect(
        debugLegacyParser
            .parse(sender: SyntheticTestSenders.bocLegacy, message: detBocBody)
            .isSuccess,
        isTrue,
      );
    });

    test('blocks native Accept for legacyUnverified pending items in production while preserving manual Review First confirmation', () async {
      final InMemoryAccountRepository accountRepo = InMemoryAccountRepository(
        initialAccounts: const [
          Account(
            id: 'acc_boc',
            name: 'BOC Savings',
            color: Color(0xFFF59E0B),
            balanceMinor: 5000000,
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
              syncMode: SmsSyncMode.review,
              bocEnabled: true,
              showPostRecordAlerts: false,
              rawSmsRetentionDays: 30,
              updatedAt: fixedNow,
            ),
          );
      final InMemorySmsAccountMappingRepository mappingRepo =
          InMemorySmsAccountMappingRepository(
            initial: [
              SmsAccountMapping(
                id: 'map_boc',
                bankFormat: SmsBankFormat.bankOfCeylon.name,
                accountReferenceNormalized: 'XXXXXXXXXX906',
                accountId: 'acc_boc',
                allowAutoSync: true,
                createdAt: fixedNow,
              ),
            ],
          );
      final FakeSmsNotificationSource notificationSource =
          FakeSmsNotificationSource();
      addTearDown(notificationSource.dispose);

      final PendingSmsTransaction legacyPending = PendingSmsTransaction(
        id: 'psms_legacy_boc_pending',
        exactFingerprint: 'fp_legacy_boc_pending',
        notificationKey: 'nk_legacy_boc_pending',
        sender: 'BOC',
        bankFormat: SmsBankFormat.bankOfCeylon.name,
        bankName: SmsBankFormat.bankOfCeylon.bankName,
        transactionType: 'debit',
        amountMinor: 120000,
        currency: 'LKR',
        accountReference: 'XXXXXXXXXX906',
        description: 'Online Transfer',
        occurredAt: fixedNow,
        rawSms: detBocBody,
        confidence: 0.95,
        matchedAccountId: 'acc_boc',
        matchConfidence: AccountMatchConfidence.exactMapping,
        status: PendingSmsStatus.pending,
        parsingSource: SmsParsingSource.deterministic,
        createdAt: fixedNow,
      );
      await pendingRepo.insertIfAbsent(legacyPending);

      // Default production SmsSyncProcessor blocks native Accept for legacy BOC.
      final SmsSyncProcessor prodProcessor = SmsSyncProcessor(
        notificationSource: notificationSource,
        settingsRepository: settingsRepo,
        mappingRepository: mappingRepo,
        pendingSmsRepository: pendingRepo,
        transactionRepository: txRepo,
        accountRepository: accountRepo,
        clock: () => fixedNow,
      );
      notificationSource.enqueueNativeActionForSync(
        NativePendingAction(
          pendingTxId: legacyPending.id,
          actionType: NativeSmsActionType.accept,
          notificationId: 401,
          createdAt: fixedNow,
        ),
      );
      await prodProcessor.processPendingQueue(
        engineKind: SmsEngineKind.main,
        ownerToken: 'owner_b42e2a_accept',
      );
      expect(await txRepo.getTransactions(), isEmpty);
      expect(
        (await pendingRepo.getById(legacyPending.id))!.status,
        PendingSmsStatus.pending,
      );

      // Manual in-app Review First confirmation remains preserved.
      final SmsSyncCoordinator coordinator = SmsSyncCoordinator(
        notificationSource: notificationSource,
        settingsRepository: settingsRepo,
        mappingRepository: mappingRepo,
        pendingSmsRepository: pendingRepo,
        transactionRepository: txRepo,
        accountRepository: accountRepo,
        processor: prodProcessor,
        clock: () => fixedNow,
      );
      addTearDown(coordinator.dispose);

      final Account bocAccount = (await accountRepo.getAccountById('acc_boc'))!;
      final bool confirmed = await coordinator.confirmPendingTransaction(
        pending: legacyPending,
        account: bocAccount,
        transactionType: TransactionDirection.debit,
        amountMinor: legacyPending.amountMinor,
        description: legacyPending.description,
        category: TransactionCategory.bills,
        occurredAt: legacyPending.occurredAt,
      );
      expect(confirmed, isTrue);
      expect(
        (await pendingRepo.getById(legacyPending.id))!.status,
        PendingSmsStatus.confirmed,
      );
      final List<TransactionRecord> ledger = await txRepo.getTransactions();
      expect(ledger, hasLength(1));
      expect(ledger.single.source, TransactionSource.smsReview);
    });
  });
}
