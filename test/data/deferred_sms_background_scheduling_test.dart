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
import 'package:finance_app/sms_parser/domain/models/sms_bank_format.dart';
import 'package:finance_app/sms_parser/domain/services/bank_format_detector.dart';
import 'package:finance_app/sms_parser/domain/services/llm_sms_api_client.dart';
import 'package:finance_app/sms_parser/domain/services/llm_sms_interpreter.dart';
import 'package:finance_app/sms_parser/domain/services/sms_background_entrypoint.dart';
import 'package:finance_app/sms_parser/domain/services/sms_notification_source.dart';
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
    required String body,
    String sender = SyntheticTestSenders.boc,
    String? bankFormat = 'bankOfCeylon',
    DeferredSmsProcessingStatus status = DeferredSmsProcessingStatus.deferred,
    String deferralReason = 'unrecognized_trusted_bank_template',
    DateTime? nextRetryAt,
    String? processingToken,
    DateTime? processingStartedAt,
    DateTime? expiresAt,
    int retryCount = 0,
  }) {
    return DeferredSmsInterpretation(
      id: id,
      idempotencyFingerprint: 'fp_$id',
      originalSender: sender,
      normalizedSender: sender,
      originalBody: body,
      normalizedBody: body,
      notificationReceivedAt: baseTime,
      bankFormat: bankFormat,
      senderTrustStatus: 'verified',
      processingStatus: status,
      deferralReason: deferralReason,
      retryCount: retryCount,
      nextRetryAt: nextRetryAt,
      processingToken: processingToken,
      processingStartedAt: processingStartedAt,
      createdAt: baseTime,
      updatedAt: baseTime,
      expiresAt: expiresAt ?? baseTime.add(const Duration(days: 30)),
    );
  }

  group('Phase B4.3B — DeferredSmsRepository.getRetryScheduleSummary', () {
    test('selects earliest eligible retry, tracks active vs stale leases, and excludes failed/uncertain/resolved/discarded/expired rows in Drift SQLite', () async {
      final AppDatabase db = AppDatabase(NativeDatabase.memory(), false);
      addTearDown(db.close);
      final DriftDeferredSmsRepository repo = DriftDeferredSmsRepository(
        database: db,
      );

      // Terminal & excluded rows that must NEVER be scheduled.
      await repo.enqueueIfAbsent(
        buildDeferred(
          id: 'def_failed',
          body: 'Alert LKR 100.00 debited',
          status: DeferredSmsProcessingStatus.failed,
          deferralReason: 'llm_auth_failed',
          nextRetryAt: baseTime.subtract(const Duration(minutes: 1)),
        ),
      );
      await repo.enqueueIfAbsent(
        buildDeferred(
          id: 'def_uncertain',
          body: 'Alert LKR 200.00 debited',
          status: DeferredSmsProcessingStatus.failed,
          deferralReason: DeferredSmsInterpretation.uncertainIdempotencyReason,
          nextRetryAt: baseTime.subtract(const Duration(minutes: 1)),
        ),
      );
      await repo.enqueueIfAbsent(
        buildDeferred(
          id: 'def_resolved',
          body: 'Alert LKR 300.00 debited',
          status: DeferredSmsProcessingStatus.resolved,
        ),
      );
      await repo.enqueueIfAbsent(
        buildDeferred(
          id: 'def_discarded',
          body: 'Alert LKR 400.00 debited',
          status: DeferredSmsProcessingStatus.discarded,
        ),
      );
      await repo.enqueueIfAbsent(
        buildDeferred(
          id: 'def_expired',
          body: 'Alert LKR 500.00 debited',
          status: DeferredSmsProcessingStatus.deferred,
          nextRetryAt: baseTime.subtract(const Duration(minutes: 1)),
          expiresAt: baseTime.subtract(const Duration(seconds: 1)),
        ),
      );

      final DeferredSmsScheduleSummary emptySummary = await repo
          .getRetryScheduleSummary(now: baseTime);
      expect(emptySummary.hasDueWork, isFalse);
      expect(emptySummary.hasEligibleWork, isFalse);
      expect(emptySummary.hasActiveProcessingLease, isFalse);
      expect(emptySummary.earliestEligibleRetryAt, isNull);
      expect(emptySummary.nextWakeAt, isNull);

      // Add future retry at +1h and later an earlier retry at +15m.
      final DateTime plus1h = baseTime.add(const Duration(hours: 1));
      final DateTime plus15m = baseTime.add(const Duration(minutes: 15));
      await repo.enqueueIfAbsent(
        buildDeferred(
          id: 'def_future_1h',
          body: 'Alert LKR 600.00 debited',
          nextRetryAt: plus1h,
        ),
      );
      final DeferredSmsScheduleSummary oneFuture = await repo
          .getRetryScheduleSummary(now: baseTime);
      expect(oneFuture.hasDueWork, isFalse);
      expect(oneFuture.scheduledFutureCount, 1);
      expect(oneFuture.earliestEligibleRetryAt, plus1h);
      expect(oneFuture.nextWakeAt, plus1h);

      await repo.enqueueIfAbsent(
        buildDeferred(
          id: 'def_future_15m',
          body: 'Alert LKR 700.00 debited',
          nextRetryAt: plus15m,
        ),
      );
      final DeferredSmsScheduleSummary earlierFuture = await repo
          .getRetryScheduleSummary(now: baseTime);
      expect(earlierFuture.scheduledFutureCount, 2);
      expect(earlierFuture.earliestEligibleRetryAt, plus15m);
      expect(earlierFuture.nextWakeAt, plus15m);

      // Active processing lease is tracked without marking work as due now.
      await repo.enqueueIfAbsent(
        buildDeferred(
          id: 'def_active_lease',
          body: 'Alert LKR 800.00 debited',
          status: DeferredSmsProcessingStatus.processing,
          processingToken: 'worker_active',
          processingStartedAt: baseTime.subtract(const Duration(seconds: 30)),
        ),
      );
      final DeferredSmsScheduleSummary withActiveLease = await repo
          .getRetryScheduleSummary(now: baseTime);
      expect(withActiveLease.hasActiveProcessingLease, isTrue);
      expect(withActiveLease.activeProcessingCount, 1);
      expect(withActiveLease.staleProcessingCount, 0);
      expect(withActiveLease.hasDueWork, isFalse);
      expect(
        withActiveLease.earliestActiveLeaseExpiryAt,
        baseTime.add(const Duration(seconds: 90)),
      );

      // Stale processing lease (>2m old) is immediately detected as due now.
      await repo.enqueueIfAbsent(
        buildDeferred(
          id: 'def_stale_lease',
          body: 'Alert LKR 900.00 debited',
          status: DeferredSmsProcessingStatus.processing,
          processingToken: 'worker_crashed',
          processingStartedAt: baseTime.subtract(const Duration(minutes: 5)),
        ),
      );
      final DeferredSmsScheduleSummary withStaleLease = await repo
          .getRetryScheduleSummary(now: baseTime);
      expect(withStaleLease.staleProcessingCount, 1);
      expect(withStaleLease.hasDueWork, isTrue);
      expect(withStaleLease.earliestEligibleRetryAt, baseTime);
    });
  });

  group('Phase B4.3B — Background Deferred Scheduling & Headless Execution', () {
    test('drains due deferred SMS when native queue is empty, respects future retries, updates schedule for earlier retries, preserves backoff, and cancels schedule when only failed/uncertain/resolved remain', () async {
      final TrustedBankSenderRegistry verifiedRegistry =
          buildSyntheticSevenBankRegistry();
      final BankFormatDetector strictDetector = BankFormatDetector(
        senderRegistry: verifiedRegistry,
        isReleaseBuild: true,
      );
      final SmsTransactionParser strictParser = SmsTransactionParser(
        formatDetector: strictDetector,
        isReleaseBuild: true,
      );

      DateTime fakeNow = baseTime;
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
              syncMode: SmsSyncMode.review,
              bocEnabled: true,
              showPostRecordAlerts: false,
              rawSmsRetentionDays: 30,
              updatedAt: baseTime,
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
                createdAt: baseTime,
              ),
            ],
          );
      final FakeSmsNotificationSource notificationSource =
          FakeSmsNotificationSource(clock: () => fakeNow);
      addTearDown(notificationSource.dispose);

      final _ScriptedLlmApiClient llmClient = _ScriptedLlmApiClient(
        handler: (_) => const LlmApiResult.failure(
          failureKind: LlmApiFailureKind.offline,
          errorMessage: 'Offline',
        ),
      );
      final LlmSmsInterpreter interpreter = LlmSmsInterpreter(
        apiClient: llmClient,
        senderRegistry: verifiedRegistry,
        formatDetector: strictDetector,
        isReleaseBuild: true,
      );

      final SmsSyncProcessor processor = SmsSyncProcessor(
        notificationSource: notificationSource,
        settingsRepository: settingsRepo,
        mappingRepository: mappingRepo,
        pendingSmsRepository: pendingRepo,
        transactionRepository: txRepo,
        accountRepository: accountRepo,
        deferredSmsRepository: deferredRepo,
        parser: strictParser,
        llmSmsInterpreter: interpreter,
        clock: () => fakeNow,
      );

      // 1. Future retry at +1h is NOT claimed early, and schedules +1h via syncDeferredRetrySchedule.
      const String novelBodyA =
          'BOC Novel Alert: Debited LKR 1,500.00 on A/C XXXXXXXXXX906 at Shop A on 20/12/2026 09:00';
      await deferredRepo.enqueueIfAbsent(
        buildDeferred(
          id: 'def_future_a',
          body: novelBodyA,
          nextRetryAt: fakeNow.add(const Duration(hours: 1)),
        ),
      );

      // Native queue is completely empty!
      expect(
        (await notificationSource.getQueueDiagnostics()).queuedIncomingCount,
        0,
      );
      final SmsSyncCycleResult cycleFuture = await processor
          .processPendingQueue(
            engineKind: SmsEngineKind.headless,
            ownerToken: 'bg_1',
          );
      expect(cycleFuture.incomingClaimed, 0);
      expect(llmClient.callCount, 0);
      expect(
        notificationSource.scheduledDeferredRetryAt,
        fakeNow.add(const Duration(hours: 1)),
      );

      // 2. Newly inserted EARLIER retry (due in +10m) updates the schedule to +10m!
      const String detBocBody =
          'Online Transfer Debit Rs 1200.00 From A/C No XXXXXXXXXX906. '
          'Balance available Rs 8800.00 - Thank you for banking with BOC';
      await deferredRepo.enqueueIfAbsent(
        buildDeferred(
          id: 'def_earlier_det',
          body: detBocBody,
          nextRetryAt: fakeNow.add(const Duration(minutes: 10)),
        ),
      );
      await processor.reconcileDeferredRetrySchedule();
      expect(
        notificationSource.scheduledDeferredRetryAt,
        fakeNow.add(const Duration(minutes: 10)),
      );

      // 3. Advance clock to +10m and run headless background sync with EMPTY native queue ->
      // deterministic parser resolves def_earlier_det offline and reschedules remaining +1h item!
      fakeNow = baseTime.add(const Duration(minutes: 10));
      const MethodChannel controlChannel = MethodChannel(
        'test.dhare.b43b/bg_control',
      );
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(controlChannel, (MethodCall call) async {
            if (call.method == 'getWorkerContext') {
              return <String, Object?>{'workerToken': 'bg_worker_deferred'};
            }
            return true;
          });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(controlChannel, null);
      });

      await notificationSource.acquireSyncLease(
        engineKind: SmsEngineKind.headless,
        ownerToken: 'bg_worker_deferred',
      );
      final bool bgOk = await runHeadlessSmsBackgroundSync(
        processor: processor,
        controlChannel: controlChannel,
      );
      expect(bgOk, isTrue);
      await notificationSource.releaseSyncLease('bg_worker_deferred');

      // Deterministic item resolved offline (0 LLM calls), and schedule moved to +1h item!
      expect(llmClient.callCount, 0);
      expect(await pendingRepo.getPendingTransactions(), hasLength(1));
      expect(
        (await deferredRepo.getById('def_earlier_det'))!.processingStatus,
        DeferredSmsProcessingStatus.resolved,
      );
      expect(
        notificationSource.scheduledDeferredRetryAt,
        baseTime.add(const Duration(hours: 1)),
      );

      // 4. Advance clock to +1h -> def_future_a hits offline retryable failure ->
      // preserves 5m first backoff and schedules baseTime + 1h + 5m!
      fakeNow = baseTime.add(const Duration(hours: 1));
      await processor.processPendingQueue(
        engineKind: SmsEngineKind.headless,
        ownerToken: 'bg_backoff_1',
      );
      expect(llmClient.callCount, 1);
      final DeferredSmsInterpretation afterRetry1 = (await deferredRepo.getById(
        'def_future_a',
      ))!;
      expect(afterRetry1.retryCount, 1);
      expect(afterRetry1.nextRetryAt, fakeNow.add(const Duration(minutes: 5)));
      expect(
        notificationSource.scheduledDeferredRetryAt,
        fakeNow.add(const Duration(minutes: 5)),
      );

      // 5. Advance +5m -> backend returns HTTP 409 idempotency_uncertain ->
      // NOT automatically retried, and WorkManager schedule is cancelled (null)!
      fakeNow = fakeNow.add(const Duration(minutes: 5));
      llmClient.handler = (_) => const LlmApiResult.failure(
        failureKind: LlmApiFailureKind.badRequest,
        errorMessage: 'Uncertain idempotency',
        httpStatus: 409,
        errorCode: 'idempotency_uncertain',
      );
      await processor.processPendingQueue(
        engineKind: SmsEngineKind.headless,
        ownerToken: 'bg_uncertain',
      );
      expect(llmClient.callCount, 2);
      final DeferredSmsInterpretation uncertainRow = (await deferredRepo
          .getById('def_future_a'))!;
      expect(uncertainRow.isUncertain, isTrue);
      expect(uncertainRow.processingStatus, DeferredSmsProcessingStatus.failed);
      expect(notificationSource.scheduledDeferredRetryAt, isNull);

      // Subsequent drain does NOT replay the uncertain record or schedule work.
      fakeNow = fakeNow.add(const Duration(hours: 2));
      await processor.processPendingQueue(
        engineKind: SmsEngineKind.headless,
        ownerToken: 'bg_no_replay',
      );
      expect(llmClient.callCount, 2);
      expect(notificationSource.scheduledDeferredRetryAt, isNull);

      // 6. Permanently failed (HTTP 401) record is also never scheduled.
      const String novelBodyB =
          'BOC Novel Alert: Debited LKR 2,500.00 on A/C XXXXXXXXXX906 at Shop B on 20/12/2026 12:00';
      await deferredRepo.enqueueIfAbsent(
        buildDeferred(id: 'def_perm_401', body: novelBodyB),
      );
      llmClient.handler = (_) => const LlmApiResult.failure(
        failureKind: LlmApiFailureKind.unauthorized,
        errorMessage: 'Unauthorized',
        httpStatus: 401,
      );
      await processor.processPendingQueue(
        engineKind: SmsEngineKind.headless,
        ownerToken: 'bg_perm_401',
      );
      expect(llmClient.callCount, 3);
      expect(
        (await deferredRepo.getById('def_perm_401'))!.processingStatus,
        DeferredSmsProcessingStatus.failed,
      );
      expect(notificationSource.scheduledDeferredRetryAt, isNull);
    });

    test('active processing lease prevents concurrent duplicate execution across workers', () async {
      final InMemoryDeferredSmsRepository deferredRepo =
          InMemoryDeferredSmsRepository();
      await deferredRepo.enqueueIfAbsent(
        buildDeferred(
          id: 'def_concurrent',
          body:
              'Online Transfer Debit Rs 1200.00 From A/C No XXXXXXXXXX906. '
              'Balance available Rs 8800.00 - Thank you for banking with BOC',
        ),
      );

      final List<DeferredSmsInterpretation> worker1Batch = await deferredRepo
          .claimEligibleBatch(processingToken: 'worker_1', now: baseTime);
      expect(worker1Batch, hasLength(1));

      // Second concurrent worker within lease window claims 0 records!
      final List<DeferredSmsInterpretation> worker2Batch = await deferredRepo
          .claimEligibleBatch(
            processingToken: 'worker_2',
            now: baseTime.add(const Duration(seconds: 30)),
          );
      expect(worker2Batch, isEmpty);

      // Schedule summary reflects active processing lease and schedules fallback
      // wake at lease expiry (baseTime + 2m) without marking work due prematurely.
      final DeferredSmsScheduleSummary summary = await deferredRepo
          .getRetryScheduleSummary(
            now: baseTime.add(const Duration(seconds: 30)),
          );
      expect(summary.hasDueWork, isFalse);
      expect(summary.hasActiveProcessingLease, isTrue);
      expect(summary.nextWakeAt, baseTime.add(const Duration(minutes: 2)));
    });

    test('MethodChannelSmsNotificationSource.syncDeferredRetrySchedule sends exact wire payload for scheduling and cancellation', () async {
      const MethodChannel channel = MethodChannel(
        'test.dhare.b43b/sms_methods',
      );
      final List<MethodCall> recordedCalls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (MethodCall call) async {
            recordedCalls.add(call);
            return true;
          });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });

      const MethodChannelSmsNotificationSource source =
          MethodChannelSmsNotificationSource(methodChannel: channel);

      final DateTime target = baseTime.add(const Duration(minutes: 5));
      expect(
        await source.syncDeferredRetrySchedule(nextRetryAt: target),
        isTrue,
      );
      expect(await source.syncDeferredRetrySchedule(nextRetryAt: null), isTrue);

      expect(recordedCalls, hasLength(2));
      expect(recordedCalls[0].method, 'syncDeferredRetrySchedule');
      expect(recordedCalls[0].arguments, <String, Object?>{
        'nextRetryAtMs': target.millisecondsSinceEpoch,
      });
      expect(recordedCalls[1].method, 'syncDeferredRetrySchedule');
      expect(recordedCalls[1].arguments, <String, Object?>{
        'nextRetryAtMs': null,
      });
    });
  });
}
