import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:finance_app/data/database/app_database.dart';
import 'package:finance_app/data/repositories/account_repository.dart';
import 'package:finance_app/data/repositories/deferred_sms_repository.dart';
import 'package:finance_app/data/repositories/pending_sms_repository.dart';
import 'package:finance_app/data/repositories/sms_account_mapping_repository.dart';
import 'package:finance_app/data/repositories/sms_sync_settings_repository.dart';
import 'package:finance_app/data/repositories/transaction_repository.dart';
import 'package:finance_app/domain/models/account.dart';
import 'package:finance_app/domain/models/currency.dart';
import 'package:finance_app/domain/models/deferred_sms_interpretation.dart';
import 'package:finance_app/domain/models/sms_account_mapping.dart';
import 'package:finance_app/domain/models/sms_sync_settings.dart';
import 'package:finance_app/sms_parser/domain/models/incoming_sms_notification.dart';
import 'package:finance_app/sms_parser/domain/models/sms_bank_format.dart';
import 'package:finance_app/sms_parser/domain/services/bank_format_detector.dart';
import 'package:finance_app/sms_parser/domain/services/deferred_sms_processor.dart';
import 'package:finance_app/sms_parser/domain/services/llm_sms_api_client.dart';
import 'package:finance_app/sms_parser/domain/services/llm_sms_interpreter.dart';
import 'package:finance_app/sms_parser/domain/services/sms_deferral_evaluator.dart';
import 'package:finance_app/sms_parser/domain/services/sms_notification_source.dart';
import 'package:finance_app/sms_parser/domain/services/sms_preprocessor.dart';
import 'package:finance_app/sms_parser/domain/services/sms_sync_processor.dart';
import 'package:finance_app/sms_parser/domain/services/sms_transaction_parser.dart';
import 'package:finance_app/sms_parser/domain/services/trusted_bank_sender_registry.dart';

import '../sms_parser/test_trusted_sender_registry.dart';

class _ScriptedLlmApiClient implements LlmSmsApiClient {
  _ScriptedLlmApiClient({required this.handler});

  LlmApiResult Function(String idempotencyKey) handler;
  int callCount = 0;

  @override
  bool get isAvailable => true;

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
    return handler(idempotencyKey);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final DateTime baseTime = DateTime(2026, 12, 20, 10, 0);

  DeferredSmsInterpretation buildDeferred({
    required String id,
    String body = 'Sensitive BOC Debit LKR 4,500.00 A/C **8842 at Cargills',
    String sender = SyntheticTestSenders.boc,
    String? bankFormat = 'bankOfCeylon',
    String senderTrustStatus = 'verified',
    DeferredSmsProcessingStatus status = DeferredSmsProcessingStatus.queued,
    String deferralReason = 'unrecognized_trusted_bank_template',
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? resolvedAt,
    DateTime? nextRetryAt,
    DateTime? expiresAt,
    String? processingToken,
    DateTime? processingStartedAt,
    int retryCount = 0,
    String? lastError,
    bool keepOriginalBody = true,
    bool keepNormalizedBody = true,
  }) {
    final DateTime created = createdAt ?? baseTime;
    return DeferredSmsInterpretation(
      id: id,
      idempotencyFingerprint: 'fp_$id',
      originalSender: sender,
      normalizedSender: sender,
      originalBody: keepOriginalBody ? body : null,
      normalizedBody: keepNormalizedBody ? body : '',
      notificationReceivedAt: created,
      bankFormat: bankFormat,
      senderTrustStatus: senderTrustStatus,
      processingStatus: status,
      deferralReason: deferralReason,
      retryCount: retryCount,
      nextRetryAt: nextRetryAt,
      processingToken: processingToken,
      processingStartedAt: processingStartedAt,
      lastError: lastError,
      createdAt: created,
      updatedAt: updatedAt ?? created,
      resolvedAt: resolvedAt,
      expiresAt: expiresAt ?? created.add(const Duration(days: 30)),
    );
  }

  for (final bool useDrift in <bool>[true, false]) {
    final String repoLabel = useDrift ? 'Drift SQLite' : 'InMemory';

    group('Phase B4.3C — DeferredSmsRepository retention ($repoLabel)', () {
      Future<DeferredSmsRepository> createRepo() async {
        if (useDrift) {
          final AppDatabase db = AppDatabase(NativeDatabase.memory(), false);
          addTearDown(db.close);
          return DriftDeferredSmsRepository(database: db);
        }
        return InMemoryDeferredSmsRepository();
      }

      test('1. resolved records clear both originalBody and normalizedBody while preserving metadata', () async {
        final DeferredSmsRepository repo = await createRepo();
        await repo.enqueueIfAbsent(buildDeferred(id: 'def_resolved'));

        final List<DeferredSmsInterpretation> claimed = await repo
            .claimEligibleBatch(processingToken: 'tok_1', now: baseTime);
        expect(claimed, hasLength(1));

        final DateTime resolvedAt = baseTime.add(const Duration(minutes: 2));
        final bool updated = await repo.markResolved(
          id: 'def_resolved',
          processingToken: 'tok_1',
          resolvedAt: resolvedAt,
        );
        expect(updated, isTrue);

        final DeferredSmsInterpretation? stored = await repo.getById(
          'def_resolved',
        );
        expect(stored, isNotNull);
        expect(stored!.processingStatus, DeferredSmsProcessingStatus.resolved);
        expect(stored.originalBody, isNull);
        expect(stored.normalizedBody, isEmpty);
        expect(stored.hasScrubbedContent, isTrue);
        // Operational metadata preserved.
        expect(stored.bankFormat, 'bankOfCeylon');
        expect(stored.senderTrustStatus, 'verified');
        expect(stored.deferralReason, 'unrecognized_trusted_bank_template');
        expect(stored.createdAt, baseTime);
        expect(stored.resolvedAt, resolvedAt);
        expect(stored.processingToken, isNull);
        expect(stored.nextRetryAt, isNull);
      });

      test('2. discarded records clear both originalBody and normalizedBody while preserving metadata', () async {
        final DeferredSmsRepository repo = await createRepo();
        await repo.enqueueIfAbsent(buildDeferred(id: 'def_discarded'));

        await repo.claimEligibleBatch(processingToken: 'tok_2', now: baseTime);
        final DateTime resolvedAt = baseTime.add(const Duration(minutes: 3));
        final bool updated = await repo.markDiscarded(
          id: 'def_discarded',
          processingToken: 'tok_2',
          resolvedAt: resolvedAt,
          reason: 'duplicate_or_unparsable',
        );
        expect(updated, isTrue);

        final DeferredSmsInterpretation? stored = await repo.getById(
          'def_discarded',
        );
        expect(stored, isNotNull);
        expect(stored!.processingStatus, DeferredSmsProcessingStatus.discarded);
        expect(stored.originalBody, isNull);
        expect(stored.normalizedBody, isEmpty);
        expect(stored.hasScrubbedContent, isTrue);
        expect(stored.deferralReason, 'duplicate_or_unparsable');
        expect(stored.bankFormat, 'bankOfCeylon');
        expect(stored.senderTrustStatus, 'verified');
        expect(stored.resolvedAt, resolvedAt);
      });

      test('3. expired records clear both originalBody and normalizedBody on cleanup', () async {
        final DeferredSmsRepository repo = await createRepo();
        await repo.enqueueIfAbsent(
          buildDeferred(
            id: 'def_expired',
            expiresAt: baseTime.add(const Duration(days: 3)),
          ),
        );

        final DateTime afterExpiry = baseTime.add(
          const Duration(days: 3, minutes: 1),
        );
        final int affected = await repo.cleanupExpiredAndResolved(
          now: afterExpiry,
          rawSmsRetention: const Duration(days: 30),
        );
        expect(affected, greaterThanOrEqualTo(1));

        final DeferredSmsInterpretation? stored = await repo.getById(
          'def_expired',
        );
        expect(stored, isNotNull);
        expect(stored!.processingStatus, DeferredSmsProcessingStatus.discarded);
        expect(stored.deferralReason, 'expired');
        expect(stored.originalBody, isNull);
        expect(stored.normalizedBody, isEmpty);
        expect(stored.hasScrubbedContent, isTrue);
        expect(stored.resolvedAt, afterExpiry);
        expect(stored.nextRetryAt, isNull);
      });

      test('4. permanent failed records scrub both bodies immediately, retain diagnostics, then purge after metadata retention', () async {
        final DeferredSmsRepository repo = await createRepo();
        await repo.enqueueIfAbsent(buildDeferred(id: 'def_perm_fail'));

        await repo.claimEligibleBatch(
          processingToken: 'tok_fail',
          now: baseTime,
        );
        final DateTime failedAt = baseTime.add(const Duration(minutes: 5));
        final bool updated = await repo.markFailed(
          id: 'def_perm_fail',
          processingToken: 'tok_fail',
          updatedAt: failedAt,
          error: 'HTTP 401 unauthorized',
          deferralReason: 'llm_auth_failed',
        );
        expect(updated, isTrue);

        final DeferredSmsInterpretation? stored = await repo.getById(
          'def_perm_fail',
        );
        expect(stored, isNotNull);
        expect(stored!.processingStatus, DeferredSmsProcessingStatus.failed);
        expect(stored.originalBody, isNull);
        expect(stored.normalizedBody, isEmpty);
        expect(stored.hasScrubbedContent, isTrue);
        expect(stored.deferralReason, 'llm_auth_failed');
        expect(stored.lastError, 'HTTP 401 unauthorized');
        expect(stored.retryCount, 1);
        expect(stored.resolvedAt, failedAt);

        // Retained within 7-day metadata retention window (when rawSmsRetention is 30d).
        await repo.cleanupExpiredAndResolved(
          now: failedAt.add(const Duration(days: 6)),
          rawSmsRetention: const Duration(days: 30),
        );
        expect(await repo.getById('def_perm_fail'), isNotNull);

        // Purged once metadata retention (7d) elapses.
        await repo.cleanupExpiredAndResolved(
          now: failedAt.add(const Duration(days: 7, minutes: 1)),
          rawSmsRetention: const Duration(days: 30),
        );
        expect(await repo.getById('def_perm_fail'), isNull);
      });

      test('5. uncertain idempotency records are never retried, scrub content after rawSmsRetention, and purge after metadata retention', () async {
        final DeferredSmsRepository repo = await createRepo();
        await repo.enqueueIfAbsent(
          buildDeferred(
            id: 'def_uncertain',
            expiresAt: baseTime.add(const Duration(days: 30)),
          ),
        );

        await repo.claimEligibleBatch(
          processingToken: 'tok_uncertain',
          now: baseTime,
        );
        final DateTime failedAt = baseTime.add(const Duration(minutes: 1));
        await repo.markFailed(
          id: 'def_uncertain',
          processingToken: 'tok_uncertain',
          updatedAt: failedAt,
          error: 'HTTP 409 idempotency uncertain',
          deferralReason: DeferredSmsInterpretation.uncertainIdempotencyReason,
        );

        // Never eligible for automatic retry or background scheduling.
        expect(
          await repo.claimEligibleBatch(
            processingToken: 'tok_retry',
            now: failedAt.add(const Duration(hours: 1)),
          ),
          isEmpty,
        );
        final DeferredSmsScheduleSummary schedule = await repo
            .getRetryScheduleSummary(
              now: failedAt.add(const Duration(hours: 1)),
            );
        expect(schedule.hasEligibleWork, isFalse);

        // Within configured 5-day retention: diagnostic content kept for inspection.
        await repo.cleanupExpiredAndResolved(
          now: baseTime.add(const Duration(days: 4)),
          rawSmsRetention: const Duration(days: 5),
        );
        final DeferredSmsInterpretation? withinWindow = await repo.getById(
          'def_uncertain',
        );
        expect(withinWindow, isNotNull);
        expect(withinWindow!.originalBody, isNotNull);
        expect(withinWindow.normalizedBody, isNotEmpty);

        // Past configured 5-day retention: BOTH originalBody and normalizedBody scrubbed,
        // while non-sensitive audit metadata remains until metadata retention expires.
        final DateTime scrubTime = baseTime.add(
          const Duration(days: 5, minutes: 1),
        );
        await repo.cleanupExpiredAndResolved(
          now: scrubTime,
          rawSmsRetention: const Duration(days: 5),
        );
        final DeferredSmsInterpretation? scrubbed = await repo.getById(
          'def_uncertain',
        );
        expect(scrubbed, isNotNull);
        expect(scrubbed!.processingStatus, DeferredSmsProcessingStatus.failed);
        expect(
          scrubbed.deferralReason,
          DeferredSmsInterpretation.uncertainIdempotencyReason,
        );
        expect(scrubbed.originalBody, isNull);
        expect(scrubbed.normalizedBody, isEmpty);
        expect(scrubbed.hasScrubbedContent, isTrue);
        expect(scrubbed.resolvedAt, scrubTime);

        // Once effectiveMetadataRetention (min(7d, 5d) = 5d) elapses after scrubTime,
        // the scrubbed metadata row is purged.
        await repo.cleanupExpiredAndResolved(
          now: scrubTime.add(const Duration(days: 5, minutes: 1)),
          rawSmsRetention: const Duration(days: 5),
        );
        expect(await repo.getById('def_uncertain'), isNull);
      });

      test('6. active processing records under a valid lease are protected; stale leases expire safely', () async {
        final DeferredSmsRepository repo = await createRepo();

        final DateTime checkNow = baseTime.add(const Duration(days: 10));
        // Active valid lease (started 30s ago < 2m stale threshold) even though expiresAt passed!
        await repo.enqueueIfAbsent(
          buildDeferred(
            id: 'def_active_lease',
            status: DeferredSmsProcessingStatus.processing,
            processingToken: 'tok_live',
            processingStartedAt: checkNow.subtract(const Duration(seconds: 30)),
            expiresAt: baseTime.add(const Duration(days: 5)),
          ),
        );
        // Stale lease (started 5m ago >= 2m stale threshold) past expiresAt.
        await repo.enqueueIfAbsent(
          buildDeferred(
            id: 'def_stale_lease',
            status: DeferredSmsProcessingStatus.processing,
            processingToken: 'tok_dead',
            processingStartedAt: checkNow.subtract(const Duration(minutes: 5)),
            expiresAt: baseTime.add(const Duration(days: 5)),
          ),
        );

        await repo.cleanupExpiredAndResolved(
          now: checkNow,
          rawSmsRetention: const Duration(days: 30),
          staleLeaseDuration: const Duration(minutes: 2),
        );

        final DeferredSmsInterpretation? active = await repo.getById(
          'def_active_lease',
        );
        expect(active, isNotNull);
        expect(
          active!.processingStatus,
          DeferredSmsProcessingStatus.processing,
        );
        expect(active.processingToken, 'tok_live');
        expect(active.originalBody, isNotNull);
        expect(active.normalizedBody, isNotEmpty);

        final DeferredSmsInterpretation? stale = await repo.getById(
          'def_stale_lease',
        );
        expect(stale, isNotNull);
        expect(stale!.processingStatus, DeferredSmsProcessingStatus.discarded);
        expect(stale.deferralReason, 'expired');
        expect(stale.originalBody, isNull);
        expect(stale.normalizedBody, isEmpty);
        expect(stale.processingToken, isNull);
      });

      test('7. legacy terminal rows with leftover normalizedBody are defensively scrubbed', () async {
        final DeferredSmsRepository repo = await createRepo();
        await repo.enqueueIfAbsent(
          buildDeferred(
            id: 'def_legacy_resolved',
            status: DeferredSmsProcessingStatus.resolved,
            keepOriginalBody: false,
            keepNormalizedBody: true,
            resolvedAt: baseTime,
          ),
        );
        await repo.enqueueIfAbsent(
          buildDeferred(
            id: 'def_legacy_failed',
            status: DeferredSmsProcessingStatus.failed,
            deferralReason: 'llm_validation_rejected',
            keepOriginalBody: true,
            keepNormalizedBody: true,
            resolvedAt: baseTime,
          ),
        );

        final int affected = await repo.cleanupExpiredAndResolved(
          now: baseTime.add(const Duration(hours: 1)),
          rawSmsRetention: const Duration(days: 30),
        );
        expect(affected, 2);

        final DeferredSmsInterpretation? resolved = await repo.getById(
          'def_legacy_resolved',
        );
        expect(resolved!.originalBody, isNull);
        expect(resolved.normalizedBody, isEmpty);

        final DeferredSmsInterpretation? failed = await repo.getById(
          'def_legacy_failed',
        );
        expect(failed!.originalBody, isNull);
        expect(failed.normalizedBody, isEmpty);
      });

      test('8. configured rawSmsRetentionDays == 0 scrubs and purges terminal/uncertain rows immediately without deleting active leases', () async {
        final DeferredSmsRepository repo = await createRepo();
        await repo.enqueueIfAbsent(
          buildDeferred(
            id: 'def_zero_uncertain',
            status: DeferredSmsProcessingStatus.failed,
            deferralReason:
                DeferredSmsInterpretation.uncertainIdempotencyReason,
          ),
        );
        await repo.enqueueIfAbsent(
          buildDeferred(
            id: 'def_zero_active',
            status: DeferredSmsProcessingStatus.processing,
            processingToken: 'tok_live',
            processingStartedAt: baseTime.add(const Duration(seconds: 30)),
          ),
        );

        await repo.cleanupExpiredAndResolved(
          now: baseTime.add(const Duration(minutes: 1)),
          rawSmsRetention: Duration.zero,
        );

        expect(await repo.getById('def_zero_uncertain'), isNull);
        final DeferredSmsInterpretation? active = await repo.getById(
          'def_zero_active',
        );
        expect(active, isNotNull);
        expect(
          active!.processingStatus,
          DeferredSmsProcessingStatus.processing,
        );
      });
    });
  }

  group('Phase B4.3C — Configured & default retention integration', () {
    test('SmsDeferralEvaluator respects configured rawSmsRetentionDays and falls back to 30-day default', () {
      const SmsDeferralEvaluator evaluator = SmsDeferralEvaluator();
      const SmsPreprocessor preprocessor = SmsPreprocessor();
      final TrustedBankSenderRegistry registry =
          buildSyntheticSevenBankRegistry();
      final BankFormatDetector detector = BankFormatDetector(
        senderRegistry: registry,
        isReleaseBuild: true,
      );

      final IncomingSmsNotification notification = IncomingSmsNotification(
        sender: SyntheticTestSenders.boc,
        body: 'BOC Alert: LKR 12,340.00 debited from account ending 8842.',
        receivedAt: baseTime,
        notificationKey: 'nk_eval',
        packageName: 'com.google.android.apps.messaging',
      );
      final PreprocessedSms preprocessed = preprocessor.preprocess(
        sender: notification.sender,
        body: notification.body,
      );
      final TrustedBankSenderMatchResult senderMatch = registry.resolveSender(
        preprocessed.rawSender,
      );
      final BankFormatDetectionResult detection = detector.detect(
        sender: preprocessed.rawSender,
        message: preprocessed.normalizedBody,
      );

      // Absent setting -> default 30 days.
      final SmsDeferralDecision defaultDecision = evaluator.evaluate(
        notification: notification,
        preprocessed: preprocessed,
        senderMatch: senderMatch,
        detection: detection,
        isNonTransactionMessage: false,
        now: baseTime,
      );
      expect(defaultDecision.shouldDefer, isTrue);
      expect(
        defaultDecision.record!.expiresAt,
        baseTime.add(const Duration(days: 30)),
      );

      // Configured 5 days -> expiresAt is +5 days.
      final SmsDeferralDecision fiveDayDecision = evaluator.evaluate(
        notification: notification,
        preprocessed: preprocessed,
        senderMatch: senderMatch,
        detection: detection,
        isNonTransactionMessage: false,
        rawSmsRetentionDays: 5,
        now: baseTime,
      );
      expect(fiveDayDecision.shouldDefer, isTrue);
      expect(
        fiveDayDecision.record!.expiresAt,
        baseTime.add(const Duration(days: 5)),
      );

      // Configured 0 days -> bounded 24h window for pending retries (terminal scrubs immediately).
      final SmsDeferralDecision zeroDayDecision = evaluator.evaluate(
        notification: notification,
        preprocessed: preprocessed,
        senderMatch: senderMatch,
        detection: detection,
        isNonTransactionMessage: false,
        rawSmsRetentionDays: 0,
        now: baseTime,
      );
      expect(zeroDayDecision.shouldDefer, isTrue);
      expect(
        zeroDayDecision.record!.expiresAt,
        baseTime.add(const Duration(hours: 24)),
      );
    });

    test('DeferredSmsProcessor respects configured rawSmsRetentionDays (and defaults when absent) even when sync is disabled', () async {
      DateTime fakeNow = baseTime;
      final InMemoryDeferredSmsRepository deferredRepo =
          InMemoryDeferredSmsRepository();
      final InMemorySmsSyncSettingsRepository settingsRepo =
          InMemorySmsSyncSettingsRepository();
      final InMemoryPendingSmsRepository pendingRepo =
          InMemoryPendingSmsRepository();
      final InMemorySmsAccountMappingRepository mappingRepo =
          InMemorySmsAccountMappingRepository();
      final InMemoryAccountRepository accountRepo = InMemoryAccountRepository();
      final InMemoryTransactionRepository txRepo =
          InMemoryTransactionRepository(
            accountRepository: accountRepo,
            pendingSmsRepository: pendingRepo,
          );
      final FakeSmsNotificationSource source = FakeSmsNotificationSource(
        clock: () => fakeNow,
      );
      addTearDown(source.dispose);

      final _ScriptedLlmApiClient llmClient = _ScriptedLlmApiClient(
        handler: (_) => const LlmApiResult.failure(
          failureKind: LlmApiFailureKind.serverError,
          httpStatus: 409,
          errorCode: 'idempotency_uncertain',
          errorMessage: 'HTTP 409 uncertain',
        ),
      );
      final TrustedBankSenderRegistry registry =
          buildSyntheticSevenBankRegistry();
      final BankFormatDetector strictDetector = BankFormatDetector(
        senderRegistry: registry,
        isReleaseBuild: true,
      );
      final DeferredSmsProcessor processor = DeferredSmsProcessor(
        deferredRepository: deferredRepo,
        pendingSmsRepository: pendingRepo,
        mappingRepository: mappingRepo,
        accountRepository: accountRepo,
        transactionRepository: txRepo,
        settingsRepository: settingsRepo,
        notificationSource: source,
        parser: SmsTransactionParser(
          formatDetector: strictDetector,
          isReleaseBuild: true,
        ),
        llmSmsInterpreter: LlmSmsInterpreter(
          apiClient: llmClient,
          senderRegistry: registry,
          formatDetector: strictDetector,
          isReleaseBuild: true,
        ),
        clock: () => fakeNow,
      );

      // Seed an uncertain record created at baseTime.
      await deferredRepo.enqueueIfAbsent(
        buildDeferred(
          id: 'def_proc_uncertain',
          status: DeferredSmsProcessingStatus.failed,
          deferralReason: DeferredSmsInterpretation.uncertainIdempotencyReason,
        ),
      );

      // With default settings (30d), record content is still kept at day 10 and never calls LLM.
      fakeNow = baseTime.add(const Duration(days: 10));
      await processor.drainEligible(processingToken: 'tok_default');
      expect(llmClient.callCount, 0);
      final DeferredSmsInterpretation? atDay10Default = await deferredRepo
          .getById('def_proc_uncertain');
      expect(atDay10Default!.originalBody, isNotNull);

      // User reduces rawSmsRetentionDays to 3 days and disables sync.
      await settingsRepo.saveSettings(
        SmsSyncSettings(
          isEnabled: false,
          rawSmsRetentionDays: 3,
          updatedAt: fakeNow,
        ),
      );
      await processor.drainEligible(processingToken: 'tok_short');
      expect(llmClient.callCount, 0);
      final DeferredSmsInterpretation? afterReduction = await deferredRepo
          .getById('def_proc_uncertain');
      expect(afterReduction, isNotNull);
      expect(afterReduction!.originalBody, isNull);
      expect(afterReduction.normalizedBody, isEmpty);
      expect(afterReduction.hasScrubbedContent, isTrue);
    });

    test('SmsSyncProcessor passes configured rawSmsRetentionDays to deferral and caps native failed-queue TTL at 7 days', () async {
      final InMemoryDeferredSmsRepository deferredRepo =
          InMemoryDeferredSmsRepository();
      final InMemorySmsSyncSettingsRepository settingsRepo =
          InMemorySmsSyncSettingsRepository();
      final InMemoryPendingSmsRepository pendingRepo =
          InMemoryPendingSmsRepository();
      final InMemoryAccountRepository accountRepo = InMemoryAccountRepository(
        initialAccounts: const <Account>[
          Account(
            id: 'acc_boc',
            name: 'BOC Main',
            color: Color(0xFFF59E0B),
            balanceMinor: 100000,
            currency: Currency.lkr,
          ),
        ],
      );
      final InMemorySmsAccountMappingRepository mappingRepo =
          InMemorySmsAccountMappingRepository(
            initial: <SmsAccountMapping>[
              SmsAccountMapping(
                id: 'map_boc',
                bankFormat: SmsBankFormat.bankOfCeylon.name,
                accountReferenceNormalized: 'XXXXXXXXXX842',
                accountId: 'acc_boc',
                allowAutoSync: false,
                createdAt: baseTime,
              ),
            ],
          );
      final InMemoryTransactionRepository txRepo =
          InMemoryTransactionRepository(
            accountRepository: accountRepo,
            pendingSmsRepository: pendingRepo,
          );
      final FakeSmsNotificationSource source = FakeSmsNotificationSource(
        clock: () => baseTime,
      );
      addTearDown(source.dispose);
      final TrustedBankSenderRegistry registry =
          buildSyntheticSevenBankRegistry();
      final BankFormatDetector strictDetector = BankFormatDetector(
        senderRegistry: registry,
        isReleaseBuild: true,
      );

      final SmsSyncProcessor processor = SmsSyncProcessor(
        notificationSource: source,
        parser: SmsTransactionParser(
          formatDetector: strictDetector,
          isReleaseBuild: true,
        ),
        pendingSmsRepository: pendingRepo,
        mappingRepository: mappingRepo,
        accountRepository: accountRepo,
        transactionRepository: txRepo,
        settingsRepository: settingsRepo,
        deferredSmsRepository: deferredRepo,
        clock: () => baseTime,
      );

      // 1. Default 30d rawSmsRetentionDays -> native failed queue TTL capped at 7 days.
      await settingsRepo.saveSettings(
        SmsSyncSettings(
          isEnabled: true,
          bocEnabled: true,
          rawSmsRetentionDays: 30,
          updatedAt: baseTime,
        ),
      );
      await processor.processPendingQueue(
        engineKind: SmsEngineKind.main,
        ownerToken: 'tok_sync_1',
      );
      expect(source.cleanupExpiredFailedQueueCalls, 1);
      expect(source.lastCleanupFailedTtl, const Duration(days: 7));

      // 2. Shorter configured 3d rawSmsRetentionDays -> native failed queue TTL uses 3 days,
      // and newly deferred SMS uses 3-day expiry.
      await settingsRepo.saveSettings(
        SmsSyncSettings(
          isEnabled: true,
          bocEnabled: true,
          rawSmsRetentionDays: 3,
          updatedAt: baseTime,
        ),
      );
      source.enqueueIncomingForSync(
        IncomingSmsNotification(
          sender: SyntheticTestSenders.boc,
          body: 'BOC Novel Alert: LKR 9,850.00 debited from account ending 8842 at Test Shop.',
          receivedAt: baseTime,
          notificationKey: 'nk_short_ttl',
          packageName: 'com.google.android.apps.messaging',
        ),
      );
      await processor.processPendingQueue(
        engineKind: SmsEngineKind.main,
        ownerToken: 'tok_sync_2',
      );
      expect(source.cleanupExpiredFailedQueueCalls, 2);
      expect(source.lastCleanupFailedTtl, const Duration(days: 3));

      final List<DeferredSmsInterpretation> deferred = await deferredRepo
          .getRecords();
      expect(deferred, hasLength(1));
      expect(deferred.single.expiresAt, baseTime.add(const Duration(days: 3)));
    });

    test('MethodChannelSmsNotificationSource.cleanupExpiredFailedQueueItems forwards failedTtlMs wire contract', () async {
      const MethodChannel channel = MethodChannel(
        'com.example.finance_app/sms_notifications_methods',
      );
      final List<MethodCall> calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (MethodCall call) async {
            calls.add(call);
            return 3;
          });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });

      final MethodChannelSmsNotificationSource source =
          MethodChannelSmsNotificationSource();

      final int deletedWithTtl = await source.cleanupExpiredFailedQueueItems(
        failedTtl: const Duration(days: 4),
      );
      expect(deletedWithTtl, 3);
      expect(calls.last.method, 'cleanupExpiredFailedQueueItems');
      expect(
        (calls.last.arguments as Map<Object?, Object?>)['failedTtlMs'],
        const Duration(days: 4).inMilliseconds,
      );

      final int deletedDefault = await source.cleanupExpiredFailedQueueItems();
      expect(deletedDefault, 3);
      expect(calls.last.method, 'cleanupExpiredFailedQueueItems');
      expect(calls.last.arguments as Map<Object?, Object?>, isEmpty);
    });
  });
}
