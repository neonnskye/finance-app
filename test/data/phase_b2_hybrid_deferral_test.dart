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
import 'package:finance_app/domain/models/deferred_sms_interpretation.dart';
import 'package:finance_app/domain/models/learned_sms_template.dart';
import 'package:finance_app/domain/models/pending_sms_transaction.dart';
import 'package:finance_app/domain/models/sms_account_mapping.dart';
import 'package:finance_app/domain/models/sms_parsing_provenance.dart';
import 'package:finance_app/domain/models/sms_sync_settings.dart';
import 'package:finance_app/sms_parser/domain/models/incoming_sms_notification.dart';
import 'package:finance_app/sms_parser/domain/models/parsed_sms_transaction.dart';
import 'package:finance_app/sms_parser/domain/models/sms_bank_format.dart';
import 'package:finance_app/sms_parser/domain/services/bank_format_detector.dart';
import 'package:finance_app/sms_parser/domain/services/deferred_sms_processor.dart';
import 'package:finance_app/sms_parser/domain/services/local_sms_template_matcher.dart';
import 'package:finance_app/sms_parser/domain/services/sms_fingerprint.dart';
import 'package:finance_app/sms_parser/domain/services/sms_notification_source.dart';
import 'package:finance_app/sms_parser/domain/services/sms_preprocessor.dart';
import 'package:finance_app/sms_parser/domain/services/sms_sync_processor.dart';
import 'package:finance_app/sms_parser/domain/services/sms_transaction_parser.dart';

class _ThrowingDeferredRepository extends InMemoryDeferredSmsRepository {
  bool failEnqueue = false;

  @override
  Future<bool> enqueueIfAbsent(DeferredSmsInterpretation record) async {
    if (failEnqueue) {
      throw StateError('Simulated SQLite deferred insert failure');
    }
    return super.enqueueIfAbsent(record);
  }
}

void main() {
  final DateTime baseTime = DateTime(2026, 12, 10, 14, 0);

  group('Phase B2 parsing provenance & timestamps', () {
    test('stamps deterministic provenance and keeps notificationReceivedAt separate from occurredAt', () {
      const SmsTransactionParser parser = SmsTransactionParser(
        formatDetector: BankFormatDetector(allowLegacyUnverifiedSenders: true),
      );
      final DateTime receivedAt = DateTime(2026, 12, 10, 15, 22);

      final SmsParseResult directBoc = parser.parse(
        sender: 'BOC',
        message:
            'Online Transfer Debit Rs 2700.00 From A/C No XXXXXXXXXX906. '
            'Balance available Rs 5779.13 - Thank you for banking with BOC',
      );
      expect(directBoc.isSuccess, isTrue);
      expect(
        directBoc.transaction!.parsingSource,
        SmsParsingSource.deterministic,
      );
      expect(directBoc.transaction!.occurredAt, isNull);
      expect(directBoc.transaction!.notificationReceivedAt, isNull);

      final SmsParseResult liveBoc = parser.parseIncomingNotification(
        IncomingSmsNotification(
          notificationKey: 'prov_boc_1',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body:
              'Online Transfer Debit Rs 2700.00 From A/C No XXXXXXXXXX906. '
              'Balance available Rs 5779.13 - Thank you for banking with BOC',
          receivedAt: receivedAt,
        ),
      );
      expect(liveBoc.isSuccess, isTrue);
      final ParsedSmsTransaction tx = liveBoc.transaction!;
      expect(tx.parsingSource, SmsParsingSource.deterministic);
      expect(tx.templateId, isNull);
      expect(tx.templateVersion, isNull);
      expect(tx.occurredAt, receivedAt);
      expect(tx.notificationReceivedAt, receivedAt);

      const SmsTransactionParser devParser = SmsTransactionParser.development(
        allowOpenSenderFallback: false,
      );
      final SmsParseResult hnbResult = devParser.parseIncomingNotification(
        IncomingSmsNotification(
          notificationKey: 'prov_hnb_1',
          packageName: 'com.google.android.apps.messaging',
          sender: 'HNB',
          body:
              'HNB SMS ALERT: PURCHASE, Debit account : 1980***9498, '
              'Location : SUPER MART, LK, Amount : 4530.00 LKR, '
              'Av.Bal : 7792.66 LKR, Date : 16.11.26, Time : 20:33',
          receivedAt: receivedAt,
        ),
      );
      expect(hnbResult.isSuccess, isTrue);
      expect(hnbResult.transaction!.occurredAt, DateTime(2026, 11, 16, 20, 33));
      expect(hnbResult.transaction!.notificationReceivedAt, receivedAt);

      final ParsedSmsTransaction? roundTripped =
          ParsedSmsTransaction.tryFromMap(hnbResult.transaction!.toMap());
      expect(roundTripped, isNotNull);
      expect(roundTripped!.parsingSource, SmsParsingSource.deterministic);
      expect(roundTripped.occurredAt, DateTime(2026, 11, 16, 20, 33));
      expect(roundTripped.notificationReceivedAt, receivedAt);
    });

    test('preserves nullable historical provenance compatibility', () {
      expect(SmsParsingSource.tryFromDbValue(null), isNull);
      expect(SmsParsingSource.tryFromDbValue(''), isNull);
      expect(
        SmsParsingSource.tryFromDbValue('deterministic'),
        SmsParsingSource.deterministic,
      );
      expect(
        SmsParsingSource.tryFromDbValue('learned_template'),
        SmsParsingSource.learnedTemplate,
      );
      expect(
        SmsParsingSource.tryFromDbValue('cloud_llm'),
        SmsParsingSource.cloudLlm,
      );

      final PendingSmsTransaction legacyPending = PendingSmsTransaction(
        id: 'psms_legacy',
        exactFingerprint: 'fp_legacy',
        notificationKey: 'k_legacy',
        sender: 'BOC',
        bankFormat: SmsBankFormat.bankOfCeylon.name,
        bankName: SmsBankFormat.bankOfCeylon.bankName,
        transactionType: 'debit',
        amountMinor: 10000,
        currency: 'LKR',
        description: 'Legacy',
        occurredAt: baseTime,
        confidence: 0.9,
        createdAt: baseTime,
      );
      expect(legacyPending.parsingSource, isNull);
      expect(legacyPending.templateId, isNull);
      expect(legacyPending.templateVersion, isNull);
      expect(legacyPending.notificationReceivedAt, isNull);
    });
  });

  group('Phase B2 learned template lifecycle & gating', () {
    test('enforces bank binding, active+approved gating, and rejects unapproved states', () async {
      final InMemoryLearnedSmsTemplateRepository templateRepo =
          InMemoryLearnedSmsTemplateRepository();
      final String preview =
          'BOC Transfer <DIRECTION> LKR <AMOUNT> A/C <ACCOUNT>';

      // Rejects unknown bankFormat.
      expect(
        () => templateRepo.insertIfAbsent(
          LearnedSmsTemplate(
            id: 'tpl_unknown',
            templateFingerprint: SmsFingerprint.templateFingerprint(
              bankFormat: 'unknown',
              structuralPreview: preview,
            ),
            bankFormat: 'unknown',
            extractionSpecJson: '{"version":1}',
            structuralPreview: preview,
            templateGroupId: 'grp_unknown',
            lifecycleStatus: LearnedTemplateLifecycleStatus.candidate,
            createdAt: baseTime,
            updatedAt: baseTime,
          ),
        ),
        throwsArgumentError,
      );

      // Rejects inserting active template without explicit approvedAt.
      expect(
        () => templateRepo.insertIfAbsent(
          LearnedSmsTemplate(
            id: 'tpl_unapproved_active',
            templateFingerprint: SmsFingerprint.templateFingerprint(
              bankFormat: SmsBankFormat.bankOfCeylon.name,
              structuralPreview: preview,
            ),
            bankFormat: SmsBankFormat.bankOfCeylon.name,
            extractionSpecJson: '{"version":1}',
            structuralPreview: preview,
            templateGroupId: 'grp_boc_1',
            lifecycleStatus: LearnedTemplateLifecycleStatus.active,
            createdAt: baseTime,
            updatedAt: baseTime,
          ),
        ),
        throwsArgumentError,
      );

      final LearnedSmsTemplate candidate = LearnedSmsTemplate(
        id: 'tpl_boc_v1',
        templateFingerprint: SmsFingerprint.templateFingerprint(
          bankFormat: SmsBankFormat.bankOfCeylon.name,
          structuralPreview: preview,
        ),
        bankFormat: SmsBankFormat.bankOfCeylon.name,
        extractionSpecJson: '{"amountPattern":"LKR ([0-9.]+)"}',
        structuralPreview: preview,
        templateVersion: 1,
        templateGroupId: 'grp_boc_new',
        lifecycleStatus: LearnedTemplateLifecycleStatus.candidate,
        createdAt: baseTime,
        updatedAt: baseTime,
      );
      expect(await templateRepo.insertIfAbsent(candidate), isTrue);
      // Duplicate group+version rejected.
      expect(await templateRepo.insertIfAbsent(candidate), isFalse);

      // Candidate / pendingApproval must never be returned as active.
      expect(
        await templateRepo.getActiveTemplatesForBank(
          SmsBankFormat.bankOfCeylon.name,
        ),
        isEmpty,
      );
      await templateRepo.transitionLifecycle(
        id: candidate.id,
        nextStatus: LearnedTemplateLifecycleStatus.pendingApproval,
        timestamp: baseTime.add(const Duration(minutes: 1)),
      );
      expect(
        await templateRepo.getActiveTemplatesForBank(
          SmsBankFormat.bankOfCeylon.name,
        ),
        isEmpty,
      );

      // Active with approvedAt is returned.
      final DateTime approvedTime = baseTime.add(const Duration(minutes: 2));
      await templateRepo.transitionLifecycle(
        id: candidate.id,
        nextStatus: LearnedTemplateLifecycleStatus.active,
        timestamp: approvedTime,
      );
      final List<LearnedSmsTemplate> active = await templateRepo
          .getActiveTemplatesForBank(SmsBankFormat.bankOfCeylon.name);
      expect(active, hasLength(1));
      expect(active.single.isUsableForLiveParsing, isTrue);
      expect(active.single.approvedAt, approvedTime);

      // Only active approved templates are invoked by RepositoryLocalSmsTemplateMatcher,
      // and only when sender identity is trusted and conflict-free.
      int extractorCalls = 0;
      final RepositoryLocalSmsTemplateMatcher matcher =
          RepositoryLocalSmsTemplateMatcher(
            templateRepository: templateRepo,
            allowLegacyUnverifiedSenders: true,
            extractor:
                ({
                  required LearnedSmsTemplate template,
                  required IncomingSmsNotification notification,
                  required PreprocessedSms preprocessed,
                  required SmsBankFormat trustedBankFormat,
                }) {
                  extractorCalls += 1;
                  return ParsedSmsTransaction(
                    id: 'lt_${template.id}',
                    transactionType: SmsTransactionType.debit,
                    amount: 4200.0,
                    amountMinor: 420000,
                    currency: 'LKR',
                    bankName: trustedBankFormat.bankName,
                    bankFormat: trustedBankFormat,
                    accountReference: 'XXXXXXXXXX906',
                    description: 'BOC Bill Pay',
                    occurredAt: DateTime(2026, 12, 10, 14, 5),
                    rawSms: notification.body,
                    confidence: 0.92,
                  );
                },
          );

      const SmsTransactionParser parser = SmsTransactionParser(
        formatDetector: BankFormatDetector(allowLegacyUnverifiedSenders: true),
      );
      const String novelBocBody =
          'BOC Alert: Debit of LKR 4,200.00 on A/C XXXXXXXXXX906 at 2026-12-10 14:05';
      final PreprocessedSms preprocUnknown = parser.preprocessor.preprocess(
        sender: '+94771234567',
        body: novelBocBody,
      );
      final SmsParseResult? blockedUnknown = await matcher.tryParse(
        notification: IncomingSmsNotification(
          notificationKey: 'k_untrusted_tpl',
          packageName: 'com.google.android.apps.messaging',
          sender: '+94771234567',
          body: novelBocBody,
          receivedAt: baseTime,
        ),
        preprocessed: preprocUnknown,
        senderMatch: parser.formatDetector.senderRegistry.resolveSender(
          '+94771234567',
        ),
        detection: parser.formatDetector.detect(
          sender: '+94771234567',
          message: preprocUnknown.normalizedBody,
        ),
      );
      expect(blockedUnknown, isNull);
      expect(extractorCalls, 0);

      final PreprocessedSms preprocBoc = parser.preprocessor.preprocess(
        sender: 'BOC',
        body: novelBocBody,
      );
      final SmsParseResult? matchedActive = await matcher.tryParse(
        notification: IncomingSmsNotification(
          notificationKey: 'k_trusted_tpl',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body: novelBocBody,
          receivedAt: baseTime.add(const Duration(minutes: 3)),
        ),
        preprocessed: preprocBoc,
        senderMatch: parser.formatDetector.senderRegistry.resolveSender('BOC'),
        detection: parser.formatDetector.detect(
          sender: 'BOC',
          message: preprocBoc.normalizedBody,
        ),
      );
      expect(matchedActive, isNotNull);
      expect(matchedActive!.isSuccess, isTrue);
      expect(
        matchedActive.transaction!.parsingSource,
        SmsParsingSource.learnedTemplate,
      );
      expect(matchedActive.transaction!.templateId, candidate.id);
      expect(matchedActive.transaction!.templateVersion, 1);

      // Suspended & retired templates stop parsing immediately.
      await templateRepo.transitionLifecycle(
        id: candidate.id,
        nextStatus: LearnedTemplateLifecycleStatus.suspended,
        timestamp: baseTime.add(const Duration(minutes: 4)),
      );
      expect(
        await templateRepo.getActiveTemplatesForBank(
          SmsBankFormat.bankOfCeylon.name,
        ),
        isEmpty,
      );
      await templateRepo.transitionLifecycle(
        id: candidate.id,
        nextStatus: LearnedTemplateLifecycleStatus.retired,
        timestamp: baseTime.add(const Duration(minutes: 5)),
      );
      expect(
        await templateRepo.getActiveTemplatesForBank(
          SmsBankFormat.bankOfCeylon.name,
        ),
        isEmpty,
      );
    });
  });

  group('Phase B2 durable deferral & deferred processor', () {
    late InMemoryAccountRepository accountRepo;
    late InMemoryPendingSmsRepository pendingRepo;
    late InMemoryTransactionRepository txRepo;
    late InMemorySmsSyncSettingsRepository settingsRepo;
    late InMemorySmsAccountMappingRepository mappingRepo;
    late InMemoryLearnedSmsTemplateRepository templateRepo;
    late _ThrowingDeferredRepository deferredRepo;
    late FakeSmsNotificationSource notificationSource;

    setUp(() {
      accountRepo = InMemoryAccountRepository(
        initialAccounts: const [
          Account(
            id: 'acc_boc',
            name: 'Bank of Ceylon',
            subtitle: 'Savings •••• 0906',
            color: Color(0xFFF59E0B),
            balanceMinor: 1000000,
            currency: Currency.lkr,
          ),
        ],
      );
      pendingRepo = InMemoryPendingSmsRepository();
      txRepo = InMemoryTransactionRepository(
        accountRepository: accountRepo,
        pendingSmsRepository: pendingRepo,
      );
      settingsRepo = InMemorySmsSyncSettingsRepository(
        initialSettings: SmsSyncSettings(
          isEnabled: true,
          syncMode: SmsSyncMode.review,
          bocEnabled: true,
          updatedAt: baseTime,
        ),
      );
      mappingRepo = InMemorySmsAccountMappingRepository(
        initial: [
          SmsAccountMapping(
            id: 'map_boc',
            bankFormat: SmsBankFormat.bankOfCeylon.name,
            accountReferenceNormalized: 'XXXXXXXXXX906',
            accountId: 'acc_boc',
            allowAutoSync: true,
            createdAt: baseTime,
          ),
        ],
      );
      templateRepo = InMemoryLearnedSmsTemplateRepository();
      deferredRepo = _ThrowingDeferredRepository();
      notificationSource = FakeSmsNotificationSource(clock: () => baseTime);
    });

    tearDown(() async {
      await notificationSource.dispose();
    });

    test('defers transaction-like unconfigured/unknown SMS as unclassified without creating transactions, while rejecting OTP/login/promo/failed alerts', () async {
      final SmsSyncProcessor processor = SmsSyncProcessor(
        notificationSource: notificationSource,
        settingsRepository: settingsRepo,
        mappingRepository: mappingRepo,
        pendingSmsRepository: pendingRepo,
        transactionRepository: txRepo,
        accountRepository: accountRepo,
        deferredSmsRepository: deferredRepo,
        clock: () => baseTime,
      );

      // 1. Unconfigured HNB transaction SMS -> deferred, unclassified (bankFormat == null).
      notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'k_hnb_defer',
          packageName: 'com.google.android.apps.messaging',
          sender: 'HNB',
          body:
              'HNB SMS ALERT: PURCHASE, Debit account : 1980***9498, '
              'Location : SUPER MART, LK, Amount : 4530.00 LKR, Av.Bal : 7792.66 LKR, '
              'Date : 16.11.26, Time : 20:33',
          receivedAt: baseTime,
          exactFingerprint: 'fp_hnb_defer',
        ),
      );
      // 2. Same normalized content delivered later with different timestamp -> deduplicated.
      notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'k_hnb_defer_dup',
          packageName: 'com.google.android.apps.messaging',
          sender: 'hnb',
          body:
              'HNB  SMS ALERT: PURCHASE, Debit account : 1980***9498, '
              'Location : SUPER MART, LK, Amount : 4530.00 LKR, Av.Bal : 7792.66 LKR, '
              'Date : 16.11.26, Time : 20:33',
          receivedAt: baseTime.add(const Duration(minutes: 4)),
          exactFingerprint: 'fp_hnb_defer_dup',
        ),
      );
      // 3. OTP message -> NOT deferred.
      notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'k_otp',
          packageName: 'com.google.android.apps.messaging',
          sender: 'HNB',
          body: 'Your OTP is 482910 for transaction of LKR 4,500.00. Do not share.',
          receivedAt: baseTime,
          exactFingerprint: 'fp_otp',
        ),
      );
      // 4. Login notification -> NOT deferred.
      notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'k_login',
          packageName: 'com.google.android.apps.messaging',
          sender: 'SEYLAN',
          body: 'You have logged in to Seylan Digital on 10/12/2026.',
          receivedAt: baseTime,
          exactFingerprint: 'fp_login',
        ),
      );
      // 5. Promo message -> NOT deferred.
      notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'k_promo',
          packageName: 'com.google.android.apps.messaging',
          sender: 'PromoClub',
          body: 'Flash sale! Enjoy 25% off LKR 1,000 today only! Unsubscribe anytime.',
          receivedAt: baseTime,
          exactFingerprint: 'fp_promo',
        ),
      );
      // 6. Failed transaction alert -> NOT deferred.
      notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'k_failed',
          packageName: 'com.google.android.apps.messaging',
          sender: 'COMB',
          body: 'Payment failed due to insufficient funds for LKR 2,000.00.',
          receivedAt: baseTime,
          exactFingerprint: 'fp_failed',
        ),
      );

      final SmsSyncCycleResult result = await processor.processPendingQueue(
        engineKind: SmsEngineKind.main,
        ownerToken: 'main_defer_1',
      );

      expect(result.incomingClaimed, 6);
      expect(result.deferredCount, 2);
      expect(result.incomingSkipped, 4);
      expect(result.pendingSaved, 0);
      expect(result.autoRecorded, 0);
      expect(await pendingRepo.getPendingTransactions(), isEmpty);
      expect(await txRepo.getTransactions(), isEmpty);
      expect(
        (await accountRepo.getAccountById('acc_boc'))!.balanceMinor,
        1000000,
      );

      final List<DeferredSmsInterpretation> stored = await deferredRepo
          .getRecords();
      expect(stored, hasLength(1));
      expect(stored.single.bankFormat, isNull);
      expect(stored.single.isUnclassified, isTrue);
      expect(stored.single.senderTrustStatus, 'unknown');
      expect(stored.single.deferralReason, 'unconfigured_or_unknown_sender');
      expect(
        (await notificationSource.getQueueDiagnostics()).queuedIncomingCount,
        0,
      );
    });

    test('does not acknowledge native queue item when Drift deferral persistence fails', () async {
      deferredRepo.failEnqueue = true;
      final SmsSyncProcessor processor = SmsSyncProcessor(
        notificationSource: notificationSource,
        settingsRepository: settingsRepo,
        mappingRepository: mappingRepo,
        pendingSmsRepository: pendingRepo,
        transactionRepository: txRepo,
        accountRepository: accountRepo,
        deferredSmsRepository: deferredRepo,
        clock: () => baseTime,
      );

      notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'k_defer_fail',
          packageName: 'com.google.android.apps.messaging',
          sender: 'SEYLAN',
          body:
              'Your Account 036012815850120 was debited by LKR 9,500.00 DEBIT - '
              'IB CEFTS on 31/01/2024 01:37:45 PM. Thank you. SEYLAN SMS ALERT',
          receivedAt: baseTime,
          exactFingerprint: 'fp_defer_fail',
        ),
      );

      final SmsSyncCycleResult failed = await processor.processPendingQueue(
        engineKind: SmsEngineKind.main,
        ownerToken: 'main_fail_defer',
      );
      expect(failed.failedCount, 1);
      expect(failed.deferredCount, 0);
      expect(
        (await notificationSource.getQueueDiagnostics()).queuedIncomingCount,
        1,
      );

      // Recover Drift insert and re-drain: row now persists cleanly and native
      // queue acknowledges.
      deferredRepo.failEnqueue = false;
      final SmsSyncCycleResult recovered = await processor.processPendingQueue(
        engineKind: SmsEngineKind.main,
        ownerToken: 'main_recover_defer',
      );
      expect(recovered.failedCount, 0);
      expect(recovered.deferredCount, 1);
      expect(
        (await notificationSource.getQueueDiagnostics()).queuedIncomingCount,
        0,
      );
      expect(await deferredRepo.getRecords(), hasLength(1));
    });

    test('deferred processor recovers interrupted processing locks, respects backoff, resolves via active template with provenance, and expires stale records', () async {
      DateTime fakeNow = baseTime;

      // 1. Simulate crashed worker leaving a record stuck in 'processing'.
      final DeferredSmsInterpretation interrupted = DeferredSmsInterpretation(
        id: 'def_interrupted',
        idempotencyFingerprint: 'fp_interrupted_1',
        originalSender: 'BOC',
        normalizedSender: 'BOC',
        originalBody: 'BOC New Alert: Paid LKR 1,800.00 from A/C XXXXXXXXXX906 at Cafe Ceylon.',
        normalizedBody: 'BOC New Alert: Paid LKR 1,800.00 from A/C XXXXXXXXXX906 at Cafe Ceylon.',
        notificationReceivedAt: fakeNow,
        bankFormat: SmsBankFormat.bankOfCeylon.name,
        senderTrustStatus: 'legacy_unverified',
        processingStatus: DeferredSmsProcessingStatus.processing,
        deferralReason: 'unrecognized_trusted_bank_template',
        processingToken: 'crashed_worker',
        processingStartedAt: fakeNow.subtract(const Duration(minutes: 5)),
        createdAt: fakeNow.subtract(const Duration(minutes: 6)),
        updatedAt: fakeNow.subtract(const Duration(minutes: 5)),
        expiresAt: fakeNow.add(const Duration(days: 30)),
      );
      await deferredRepo.enqueueIfAbsent(interrupted);

      // 2. Expired deferred record that should be cleaned up automatically.
      await deferredRepo.enqueueIfAbsent(
        DeferredSmsInterpretation(
          id: 'def_expired',
          idempotencyFingerprint: 'fp_expired_1',
          originalSender: 'UNKNOWN',
          normalizedSender: 'UNKNOWN',
          originalBody: 'Debited LKR 500.00 from account 1234',
          normalizedBody: 'Debited LKR 500.00 from account 1234',
          notificationReceivedAt: fakeNow.subtract(const Duration(days: 40)),
          senderTrustStatus: 'unknown',
          processingStatus: DeferredSmsProcessingStatus.deferred,
          deferralReason: 'unconfigured_or_unknown_sender',
          createdAt: fakeNow.subtract(const Duration(days: 40)),
          updatedAt: fakeNow.subtract(const Duration(days: 40)),
          expiresAt: fakeNow.subtract(const Duration(days: 1)),
        ),
      );

      // Without an active template, interrupted row is reclaimed, re-evaluated,
      // and moved back to 'deferred' with nextRetryAt (+5m) rather than stuck.
      final DeferredSmsProcessor processorNoTemplate = DeferredSmsProcessor(
        deferredRepository: deferredRepo,
        settingsRepository: settingsRepo,
        mappingRepository: mappingRepo,
        pendingSmsRepository: pendingRepo,
        transactionRepository: txRepo,
        accountRepository: accountRepo,
        notificationSource: notificationSource,
        clock: () => fakeNow,
      );

      final DeferredSmsDrainResult firstDrain = await processorNoTemplate
          .drainEligible(processingToken: 'worker_1');
      expect(firstDrain.claimedCount, 1);
      expect(firstDrain.redeferredCount, 1);
      expect(firstDrain.cleanedUpCount, 1);

      final DeferredSmsInterpretation afterFirst = (await deferredRepo.getById(
        'def_interrupted',
      ))!;
      expect(afterFirst.processingStatus, DeferredSmsProcessingStatus.deferred);
      expect(afterFirst.retryCount, 1);
      expect(afterFirst.nextRetryAt, fakeNow.add(const Duration(minutes: 5)));
      expect(afterFirst.processingToken, isNull);

      final DeferredSmsInterpretation expiredRow = (await deferredRepo.getById(
        'def_expired',
      ))!;
      expect(
        expiredRow.processingStatus,
        DeferredSmsProcessingStatus.discarded,
      );
      expect(expiredRow.originalBody, isNull);

      // Calling again before nextRetryAt does not claim prematurely.
      final DeferredSmsDrainResult tooEarly = await processorNoTemplate
          .drainEligible(processingToken: 'worker_early');
      expect(tooEarly.claimedCount, 0);

      // Activate a local template and advance clock past nextRetryAt.
      fakeNow = fakeNow.add(const Duration(minutes: 6));
      await templateRepo.insertIfAbsent(
        LearnedSmsTemplate(
          id: 'tpl_boc_cafe_v2',
          templateFingerprint: SmsFingerprint.templateFingerprint(
            bankFormat: SmsBankFormat.bankOfCeylon.name,
            structuralPreview: 'BOC New Alert: Paid LKR <AMOUNT>',
          ),
          bankFormat: SmsBankFormat.bankOfCeylon.name,
          extractionSpecJson: '{"version":2}',
          structuralPreview: 'BOC New Alert: Paid LKR <AMOUNT>',
          templateVersion: 2,
          templateGroupId: 'grp_boc_new_alert',
          lifecycleStatus: LearnedTemplateLifecycleStatus.active,
          approvedAt: fakeNow,
          createdAt: fakeNow,
          updatedAt: fakeNow,
        ),
      );

      final DeferredSmsProcessor processorWithTemplate = DeferredSmsProcessor(
        deferredRepository: deferredRepo,
        settingsRepository: settingsRepo,
        mappingRepository: mappingRepo,
        pendingSmsRepository: pendingRepo,
        transactionRepository: txRepo,
        accountRepository: accountRepo,
        notificationSource: notificationSource,
        parser: const SmsTransactionParser(
          formatDetector: BankFormatDetector(
            allowLegacyUnverifiedSenders: true,
          ),
        ),
        localTemplateMatcher: RepositoryLocalSmsTemplateMatcher(
          templateRepository: templateRepo,
          allowLegacyUnverifiedSenders: true,
          extractor:
              ({
                required LearnedSmsTemplate template,
                required IncomingSmsNotification notification,
                required PreprocessedSms preprocessed,
                required SmsBankFormat trustedBankFormat,
              }) => ParsedSmsTransaction(
                id: 'tpl_parsed',
                transactionType: SmsTransactionType.debit,
                amount: 1800.0,
                amountMinor: 180000,
                currency: 'LKR',
                bankName: trustedBankFormat.bankName,
                bankFormat: trustedBankFormat,
                accountReference: 'XXXXXXXXXX906',
                description: 'Cafe Ceylon',
                occurredAt: DateTime(2026, 12, 10, 14, 0),
                rawSms: notification.body,
                confidence: 0.94,
              ),
        ),
        clock: () => fakeNow,
      );

      final DeferredSmsDrainResult resolvedDrain = await processorWithTemplate
          .drainEligible(processingToken: 'worker_2');
      expect(resolvedDrain.claimedCount, 1);
      expect(resolvedDrain.resolvedPendingCount, 1);

      final DeferredSmsInterpretation resolvedRow = (await deferredRepo.getById(
        'def_interrupted',
      ))!;
      expect(
        resolvedRow.processingStatus,
        DeferredSmsProcessingStatus.resolved,
      );
      expect(resolvedRow.originalBody, isNull);

      final List<PendingSmsTransaction> pending = await pendingRepo
          .getPendingTransactions();
      expect(pending, hasLength(1));
      expect(pending.single.parsingSource, SmsParsingSource.learnedTemplate);
      expect(pending.single.templateId, 'tpl_boc_cafe_v2');
      expect(pending.single.templateVersion, 2);
      expect(pending.single.notificationReceivedAt, baseTime);
      expect(pending.single.occurredAt, DateTime(2026, 12, 10, 14, 0));
    });
  });
}
