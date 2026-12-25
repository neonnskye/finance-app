import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:finance_app/data/repositories/account_repository.dart';
import 'package:finance_app/data/repositories/learned_sms_template_repository.dart';
import 'package:finance_app/data/repositories/pending_sms_repository.dart';
import 'package:finance_app/data/repositories/sms_account_mapping_repository.dart';
import 'package:finance_app/data/repositories/sms_sync_settings_repository.dart';
import 'package:finance_app/data/repositories/transaction_repository.dart';
import 'package:finance_app/domain/models/account.dart';
import 'package:finance_app/domain/models/currency.dart';
import 'package:finance_app/domain/models/dashboard_transaction.dart';
import 'package:finance_app/domain/models/learned_sms_template.dart';
import 'package:finance_app/domain/models/pending_sms_transaction.dart';
import 'package:finance_app/domain/models/sms_account_mapping.dart';
import 'package:finance_app/domain/models/sms_parsing_provenance.dart';
import 'package:finance_app/domain/models/sms_sync_settings.dart';
import 'package:finance_app/domain/models/transaction_record.dart';
import 'package:finance_app/sms_parser/domain/models/incoming_sms_notification.dart';
import 'package:finance_app/sms_parser/domain/models/llm_sms_interpretation.dart';
import 'package:finance_app/sms_parser/domain/models/sms_bank_format.dart';
import 'package:finance_app/sms_parser/domain/services/bank_format_detector.dart';
import 'package:finance_app/sms_parser/domain/services/llm_sms_api_client.dart';
import 'package:finance_app/sms_parser/domain/services/llm_sms_interpreter.dart';
import 'package:finance_app/sms_parser/domain/services/local_sms_template_matcher.dart';
import 'package:finance_app/sms_parser/domain/services/reviewed_llm_template_learner.dart';
import 'package:finance_app/sms_parser/domain/services/sms_fingerprint.dart';
import 'package:finance_app/sms_parser/domain/services/sms_notification_source.dart';
import 'package:finance_app/sms_parser/domain/services/sms_sync_processor.dart';
import 'package:finance_app/sms_parser/domain/services/sms_transaction_parser.dart';
import 'package:finance_app/sms_parser/domain/services/trusted_bank_sender_registry.dart';
import 'package:finance_app/ui/features/sms_sync/view_models/sms_sync_coordinator.dart';

import 'test_trusted_sender_registry.dart';

typedef _CapturedRequest = ({
  String method,
  String path,
  String? authHeader,
  String rawBody,
  Map<String, Object?>? jsonBody,
});

/// Local mock HTTP server implementing the Dhare backend contract for
/// deterministic Flutter-to-Backend integration verification (zero live calls).
class _LocalMockDhareBackend {
  _LocalMockDhareBackend();

  static const String _defaultClientToken = 'dhare-b45a-client-token-secret';

  final String expectedBearerToken = _defaultClientToken;
  late final HttpServer _server;

  final List<_CapturedRequest> capturedRequests = <_CapturedRequest>[];
  final Map<String, ({String fingerprint, Map<String, Object?> response})>
  _completedIdempotency =
      <String, ({String fingerprint, Map<String, Object?> response})>{};

  bool healthStorageReady = true;
  bool healthCredentialsConfigured = true;
  bool healthAuthRequired = true;
  int? forceHealthStatusCode;
  Duration healthDelay = Duration.zero;

  Future<void> Function(HttpRequest req, Map<String, Object?> body)?
  customInterpretHandler;

  int get port => _server.port;
  String get baseUrl => 'http://127.0.0.1:$port';

  int get interpretHitCount => capturedRequests
      .where(
        (_CapturedRequest r) =>
            r.method == 'POST' && r.path == '/v1/sms/interpret',
      )
      .length;

  Future<void> start() async {
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server.listen(_handleRequest);
  }

  Future<void> stop() => _server.close(force: true);

  Future<void> _handleRequest(HttpRequest req) async {
    final String rawBody = await utf8.decoder.bind(req).join();
    Map<String, Object?>? decoded;
    if (rawBody.isNotEmpty) {
      try {
        final Object? obj = jsonDecode(rawBody);
        if (obj is Map<Object?, Object?>) {
          decoded = Map<String, Object?>.from(obj);
        }
      } catch (_) {
        decoded = null;
      }
    }

    capturedRequests.add((
      method: req.method,
      path: req.uri.path,
      authHeader: req.headers.value(HttpHeaders.authorizationHeader),
      rawBody: rawBody,
      jsonBody: decoded,
    ));

    if (req.method == 'GET' && req.uri.path == '/health') {
      if (healthDelay > Duration.zero) {
        await Future<void>.delayed(healthDelay);
      }
      if (forceHealthStatusCode != null) {
        req.response.statusCode = forceHealthStatusCode!;
        req.response.headers.contentType = ContentType.json;
        req.response.write(
          jsonEncode(<String, Object?>{'error': 'health_probe_error'}),
        );
        await req.response.close();
        return;
      }
      req.response.statusCode = healthStorageReady ? 200 : 503;
      req.response.headers.contentType = ContentType.json;
      req.response.write(
        jsonEncode(<String, Object?>{
          'status': healthStorageReady ? 'ok' : 'degraded',
          'environment': 'development',
          'auth_required': healthAuthRequired,
          'credentials_configured': healthCredentialsConfigured,
          'storage_ready': healthStorageReady,
          'model': 'deepseek/deepseek-chat',
        }),
      );
      await req.response.close();
      return;
    }

    if (req.method == 'POST' && req.uri.path == '/v1/sms/interpret') {
      final String? auth = req.headers.value(HttpHeaders.authorizationHeader);
      if (auth != 'Bearer $expectedBearerToken') {
        await _writeJson(req.response, 401, const <String, Object?>{
          'error': 'unauthorized',
          'message': 'Missing or invalid bearer authentication.',
        });
        return;
      }
      if (decoded == null) {
        await _writeJson(req.response, 400, const <String, Object?>{
          'error': 'invalid_json',
          'message': 'Malformed JSON payload.',
        });
        return;
      }
      if (customInterpretHandler != null) {
        await customInterpretHandler!(req, decoded);
        return;
      }

      final String key = decoded['idempotency_key']! as String;
      final String fingerprint = jsonEncode(<String, Object?>{
        'redacted_body': decoded['redacted_body'],
        'sanitized_sender': decoded['sanitized_sender'],
        'trusted_bank_format': decoded['trusted_bank_format'],
        'notification_timestamp_iso': decoded['notification_timestamp_iso'],
      });
      final existing = _completedIdempotency[key];
      if (existing != null) {
        if (existing.fingerprint != fingerprint) {
          await _writeJson(req.response, 409, const <String, Object?>{
            'error': 'idempotency_key_conflict',
            'message': 'Idempotency key was already used with a different request payload.',
          });
          return;
        }
        final Map<String, Object?> cached = Map<String, Object?>.from(
          existing.response,
        );
        cached['cached'] = true;
        cached['duration_ms'] = 0;
        await _writeJson(req.response, 200, cached);
        return;
      }

      final Map<String, Object?> responsePayload = <String, Object?>{
        'model_id': 'deepseek/deepseek-chat',
        'duration_ms': 45,
        'cached': false,
        'usage': <String, int>{
          'prompt_tokens': 95,
          'completion_tokens': 48,
          'total_tokens': 143,
        },
        'extraction': <String, Object?>{
          'transaction_type': 'debit',
          'amount': 3250.00,
          'currency': 'LKR',
          'account_reference': '<ACCOUNT_REF>',
          'description': 'Ceylon Roasters',
          'available_balance': 96750.00,
          'transaction_date': '2026-12-10',
          'transaction_time': '15:20',
          'extraction_confidence': 0.96,
          'missing_fields': <String>[],
          'ambiguity_notes': null,
        },
      };
      _completedIdempotency[key] = (
        fingerprint: fingerprint,
        response: responsePayload,
      );
      await _writeJson(req.response, 200, responsePayload);
      return;
    }

    await _writeJson(req.response, 404, const <String, Object?>{
      'error': 'not_found',
    });
  }

  static Future<void> _writeJson(
    HttpResponse res,
    int statusCode,
    Map<String, Object?> payload,
  ) async {
    res.statusCode = statusCode;
    res.headers.contentType = ContentType.json;
    res.write(jsonEncode(payload));
    await res.close();
  }
}

void main() {
  final DateTime fixedNow = DateTime(2026, 12, 10, 15, 30);
  const String clientToken = _LocalMockDhareBackend._defaultClientToken;

  ({
    InMemoryAccountRepository accountRepo,
    InMemoryPendingSmsRepository pendingRepo,
    InMemoryTransactionRepository txRepo,
    InMemoryLearnedSmsTemplateRepository templateRepo,
    InMemorySmsSyncSettingsRepository settingsRepo,
    InMemorySmsAccountMappingRepository mappingRepo,
    FakeSmsNotificationSource notificationSource,
    LlmSmsInterpreter interpreter,
    SmsSyncCoordinator coordinator,
  })
  buildIntegrationHarness({
    required LlmSmsApiClient apiClient,
    required DateTime Function() clock,
    SmsSyncMode syncMode = SmsSyncMode.autoSync,
    double minAutoSyncConfidence = 0.70,
    bool isReleaseBuild = true,
  }) {
    final TrustedBankSenderRegistry registry = buildSyntheticSevenBankRegistry(
      includeLegacyBocAlias: true,
    );
    final BankFormatDetector detector = BankFormatDetector(
      mode: BankFormatDetectionMode.strictProduction,
      senderRegistry: registry,
      allowLegacyUnverifiedSenders: false,
      isReleaseBuild: isReleaseBuild,
    );
    final InMemoryAccountRepository accountRepo = InMemoryAccountRepository(
      initialAccounts: const <Account>[
        Account(
          id: 'acc_boc_9906',
          name: 'BOC Savings',
          subtitle: 'Savings •••• 9906',
          color: Color(0xFFF59E0B),
          balanceMinor: 10000000,
          currency: Currency.lkr,
        ),
        Account(
          id: 'acc_hnb_9498',
          name: 'HNB Card',
          subtitle: 'Card •••• 9498',
          color: Color(0xFF3B82F6),
          balanceMinor: 5000000,
          currency: Currency.lkr,
        ),
      ],
    );
    final InMemoryPendingSmsRepository pendingRepo =
        InMemoryPendingSmsRepository();
    final InMemoryTransactionRepository txRepo = InMemoryTransactionRepository(
      accountRepository: accountRepo,
      pendingSmsRepository: pendingRepo,
    );
    final InMemoryLearnedSmsTemplateRepository templateRepo =
        InMemoryLearnedSmsTemplateRepository();
    final InMemorySmsSyncSettingsRepository settingsRepo =
        InMemorySmsSyncSettingsRepository(
          initialSettings: SmsSyncSettings(
            isEnabled: true,
            syncMode: syncMode,
            minAutoSyncConfidence: minAutoSyncConfidence,
            bocEnabled: true,
            showPostRecordAlerts: false,
            rawSmsRetentionDays: 7,
            updatedAt: clock(),
          ),
        );
    final InMemorySmsAccountMappingRepository mappingRepo =
        InMemorySmsAccountMappingRepository(
          initial: <SmsAccountMapping>[
            SmsAccountMapping(
              id: 'map_boc_9906',
              bankFormat: SmsBankFormat.bankOfCeylon.name,
              accountReferenceNormalized: 'XX9906',
              accountId: 'acc_boc_9906',
              allowAutoSync: true,
              createdAt: clock(),
            ),
            SmsAccountMapping(
              id: 'map_boc_full_acct',
              bankFormat: SmsBankFormat.bankOfCeylon.name,
              accountReferenceNormalized: '001122334455',
              accountId: 'acc_boc_9906',
              allowAutoSync: true,
              createdAt: clock(),
            ),
            SmsAccountMapping(
              id: 'map_hnb_9498',
              bankFormat: SmsBankFormat.hattonNationalBank.name,
              accountReferenceNormalized: '1980***9498',
              accountId: 'acc_hnb_9498',
              allowAutoSync: true,
              createdAt: clock(),
            ),
          ],
        );
    final FakeSmsNotificationSource notificationSource =
        FakeSmsNotificationSource(clock: clock, enforceRetryBackoff: true);

    final LlmSmsInterpreter interpreter = LlmSmsInterpreter(
      apiClient: apiClient,
      senderRegistry: registry,
      formatDetector: detector,
      isReleaseBuild: isReleaseBuild,
    );
    final SmsTransactionParser strictParser = SmsTransactionParser(
      formatDetector: detector,
      isReleaseBuild: isReleaseBuild,
    );
    final RepositoryLocalSmsTemplateMatcher localMatcher =
        RepositoryLocalSmsTemplateMatcher(
          templateRepository: templateRepo,
          isReleaseBuild: isReleaseBuild,
          clock: clock,
        );
    final SmsSyncProcessor syncProcessor = SmsSyncProcessor(
      notificationSource: notificationSource,
      settingsRepository: settingsRepo,
      mappingRepository: mappingRepo,
      pendingSmsRepository: pendingRepo,
      transactionRepository: txRepo,
      accountRepository: accountRepo,
      localTemplateMatcher: localMatcher,
      learnedTemplateRepository: templateRepo,
      llmSmsInterpreter: interpreter,
      parser: strictParser,
      clock: clock,
    );
    final ReviewedLlmTemplateLearner learner = ReviewedLlmTemplateLearner(
      templateRepository: templateRepo,
      senderRegistry: registry,
      formatDetector: detector,
      clock: clock,
    );
    final SmsSyncCoordinator coordinator = SmsSyncCoordinator(
      notificationSource: notificationSource,
      settingsRepository: settingsRepo,
      mappingRepository: mappingRepo,
      pendingSmsRepository: pendingRepo,
      transactionRepository: txRepo,
      accountRepository: accountRepo,
      localTemplateMatcher: localMatcher,
      learnedTemplateRepository: templateRepo,
      llmSmsInterpreter: interpreter,
      llmApiClient: apiClient,
      reviewedTemplateLearner: learner,
      processor: syncProcessor,
      clock: clock,
    );

    return (
      accountRepo: accountRepo,
      pendingRepo: pendingRepo,
      txRepo: txRepo,
      templateRepo: templateRepo,
      settingsRepo: settingsRepo,
      mappingRepo: mappingRepo,
      notificationSource: notificationSource,
      interpreter: interpreter,
      coordinator: coordinator,
    );
  }

  group('B4.5A — Flutter-to-Backend End-to-End Integration', () {
    test('Scenarios 1-6, 13, 15, 16: connects to healthy backend, sends sanitized synthetic SMS, verifies trusted bank & metadata, recovers local account ref, blocks Auto-Sync, supports Manual Review First, and leaks zero secrets/raw SMS', () async {
      final _LocalMockDhareBackend backend = _LocalMockDhareBackend();
      await backend.start();
      addTearDown(backend.stop);

      DateTime fakeNow = fixedNow;
      final HttpLlmSmsApiClient apiClient = HttpLlmSmsApiClient(
        config: LlmBackendConfig(
          backendBaseUrl: backend.baseUrl,
          clientBearerToken: clientToken,
          isProduction: false,
        ),
      );
      final harness = buildIntegrationHarness(
        apiClient: apiClient,
        clock: () => fakeNow,
        syncMode: SmsSyncMode.autoSync,
        minAutoSyncConfidence: 0.70,
      );
      addTearDown(harness.notificationSource.dispose);
      addTearDown(harness.coordinator.dispose);

      // Capture any print/debugPrint output across the integration run.
      final List<String> capturedLogs = <String>[];
      final DebugPrintCallback originalDebugPrint = debugPrint;
      debugPrint = (String? message, {int? wrapWidth}) {
        if (message != null) {
          capturedLogs.add(message);
        }
      };
      addTearDown(() => debugPrint = originalDebugPrint);

      await runZoned(
        () async {
          // Scenario 1: Health check succeeds cleanly on healthy backend.
          final BackendHealthCheckResult health = await harness.coordinator
              .checkBackendHealth();
          expect(health.state, BackendHealthCheckState.reachable);
          expect(health.status, isNotNull);
          expect(health.status!.isHealthy, isTrue);
          expect(health.status!.storageReady, isTrue);
          expect(health.status!.credentialsConfigured, isTrue);

          // Scenario 2, 3, 4, 5, 6: Synthetic trusted BOC SMS with sensitive PII
          // (card PAN, full account digits, phone, email).
          const String sensitiveSms =
              'BOC QR Notice: Paid LKR 3,250.00 from A/C 001122334455 at Ceylon Roasters '
              '(card 4111-2222-3333-4444, tel 077-555-1234, mail user@example.com) '
              'on 10/12/2026 15:20 Avl Bal LKR 96,750.00';

          harness.notificationSource.enqueueIncomingForSync(
            IncomingSmsNotification(
              notificationKey: 'nk_b45a_e2e_1',
              packageName: 'com.google.android.apps.messaging',
              sender: SyntheticTestSenders.boc,
              body: sensitiveSms,
              receivedAt: fakeNow,
            ),
          );

          final SmsSyncCycleResult cycle = (await harness.coordinator
              .syncPendingQueue())!;
          expect(cycle.pendingSaved, 1);
          // Scenario 15: Cloud LLM NEVER enters Auto-Sync even when syncMode == autoSync!
          expect(cycle.autoRecorded, 0);
          expect(await harness.txRepo.getTransactions(), isEmpty);

          // Verify exact HTTP wire payload sent to backend.
          final _CapturedRequest interpretReq = backend.capturedRequests
              .firstWhere(
                (_CapturedRequest r) =>
                    r.method == 'POST' && r.path == '/v1/sms/interpret',
              );
          expect(interpretReq.authHeader, 'Bearer $clientToken');
          final Map<String, Object?> wireJson = interpretReq.jsonBody!;
          expect(wireJson['trusted_bank_format'], 'bankOfCeylon');
          expect(wireJson['sanitized_sender'], 'TESTBOCSENDER');
          expect(
            wireJson['notification_timestamp_iso'],
            fakeNow.toUtc().toIso8601String(),
          );
          expect((wireJson['idempotency_key']! as String).length, 64);

          final String wireBody = wireJson['redacted_body']! as String;
          expect(wireBody, isNot(contains('001122334455')));
          expect(wireBody, isNot(contains('4111-2222-3333-4444')));
          expect(wireBody, isNot(contains('077-555-1234')));
          expect(wireBody, isNot(contains('user@example.com')));
          expect(wireBody, contains('<ACCOUNT_REF>'));
          expect(wireBody, contains('<PHONE_REDACTED>'));
          expect(wireBody, contains('<EMAIL_REDACTED>'));
          expect(wireBody, contains('LKR 3,250.00'));

          // Scenario 6: Account reference recovered ONLY locally from unredacted SMS.
          final List<PendingSmsTransaction> pending = await harness.pendingRepo
              .getPendingTransactions(status: PendingSmsStatus.pending);
          expect(pending, hasLength(1));
          final PendingSmsTransaction item = pending.single;
          expect(item.parsingSource, SmsParsingSource.cloudLlm);
          expect(item.bankFormat, SmsBankFormat.bankOfCeylon.name);
          expect(item.accountReference, '001122334455');
          expect(item.matchedAccountId, 'acc_boc_9906');
          expect(item.amountMinor, 325000);
          expect(item.availableBalanceMinor, 9675000);
          expect(item.confidence, lessThanOrEqualTo(0.84));
          expect(
            harness.notificationSource.shownConfirmationCanAcceptFlags.last,
            isFalse,
          );

          // Native quick-accept MUST stay blocked for Cloud LLM items.
          harness.notificationSource.enqueueNativeActionForSync(
            NativePendingAction(
              pendingTxId: item.id,
              actionType: NativeSmsActionType.accept,
              notificationId: 9001,
              createdAt: fakeNow,
            ),
          );
          await harness.coordinator.syncPendingQueue();
          expect(
            (await harness.pendingRepo.getById(item.id))!.status,
            PendingSmsStatus.pending,
          );
          expect(await harness.txRepo.getTransactions(), isEmpty);

          // Scenario 16: Manual Review First succeeds cleanly.
          final Account bocAcc = (await harness.accountRepo.getAccountById(
            'acc_boc_9906',
          ))!;
          final bool confirmed = await harness.coordinator
              .confirmPendingTransaction(
                pending: item,
                account: bocAcc,
                transactionType: TransactionDirection.debit,
                amountMinor: item.amountMinor,
                description: item.description,
                category: TransactionCategory.bills,
                occurredAt: item.occurredAt,
              );
          expect(confirmed, isTrue);

          final List<TransactionRecord> txns = await harness.txRepo
              .getTransactions();
          expect(txns, hasLength(1));
          expect(txns.single.source, TransactionSource.smsReview);
          expect(txns.single.parsingSource, SmsParsingSource.cloudLlm);
          expect(txns.single.accountId, 'acc_boc_9906');
          expect(
            (await harness.accountRepo.getAccountById('acc_boc_9906'))!
                .balanceMinor,
            10000000 - 325000,
          );
          final List<LearnedSmsTemplate> templates = await harness.templateRepo
              .getTemplates();
          expect(templates, hasLength(1));
          expect(
            templates.single.lifecycleStatus,
            LearnedTemplateLifecycleStatus.candidate,
          );

          // Scenario 3 (multi-bank) & monetary suffix check (4530.00 LKR without comma):
          // Verify HNB synthetic verified sender sends trusted_bank_format == 'hattonNationalBank'.
          backend.customInterpretHandler =
              (HttpRequest req, Map<String, Object?> body) async {
                await _LocalMockDhareBackend._writeJson(
                  req.response,
                  200,
                  <String, Object?>{
                    'model_id': 'deepseek/deepseek-chat',
                    'duration_ms': 31,
                    'cached': false,
                    'extraction': <String, Object?>{
                      'transaction_type': 'debit',
                      'amount': 4530.00,
                      'currency': 'LKR',
                      'account_reference': '<ACCOUNT_REF>',
                      'description': 'Island Cafe',
                      'available_balance': 7792.66,
                      'transaction_date': '2026-12-10',
                      'transaction_time': '16:10',
                      'extraction_confidence': 0.91,
                      'missing_fields': <String>[],
                      'ambiguity_notes': null,
                    },
                  },
                );
              };
          harness.notificationSource.enqueueIncomingForSync(
            IncomingSmsNotification(
              notificationKey: 'nk_b45a_hnb_suffix',
              packageName: 'com.google.android.apps.messaging',
              sender: SyntheticTestSenders.hnb,
              body: 'HNB Wallet Notice: Paid 4530.00 LKR from A/C 1980***9498 at Island Cafe on 10/12/2026 16:10 Avl Bal 7792.66 LKR',
              receivedAt: fakeNow.add(const Duration(minutes: 2)),
            ),
          );
          final SmsSyncCycleResult hnbCycle = (await harness.coordinator
              .syncPendingQueue())!;
          expect(hnbCycle.pendingSaved, 1);
          expect(hnbCycle.autoRecorded, 0);
          final _CapturedRequest hnbWire = backend.capturedRequests.last;
          expect(
            hnbWire.jsonBody!['trusted_bank_format'],
            'hattonNationalBank',
          );
          expect(hnbWire.jsonBody!['sanitized_sender'], 'TESTHNBSENDER');
          expect(
            hnbWire.jsonBody!['redacted_body'],
            isNot(contains('1980***9498')),
          );
          final List<PendingSmsTransaction> allPending = await harness
              .pendingRepo
              .getPendingTransactions(status: PendingSmsStatus.pending);
          expect(allPending.single.accountReference, '1980***9498');
          expect(allPending.single.matchedAccountId, 'acc_hnb_9498');
        },
        zoneSpecification: ZoneSpecification(
          print: (Zone self, ZoneDelegate parent, Zone zone, String line) {
            capturedLogs.add(line);
          },
        ),
      );

      // Scenario 13: No raw SMS or credentials appear in logs, telemetry, or health results.
      final String allLogs = capturedLogs.join('\n');
      expect(allLogs, isNot(contains(clientToken)));
      expect(allLogs, isNot(contains('001122334455')));
      expect(allLogs, isNot(contains('4111-2222-3333-4444')));
      expect(allLogs, isNot(contains('Ceylon Roasters')));
      final LlmObservabilitySnapshot telemetry = harness.interpreter.telemetry
          .snapshot();
      expect(telemetry.successfulInterpretations, 2);
      expect(telemetry.requestsByBank[SmsBankFormat.bankOfCeylon], 1);
      expect(telemetry.requestsByBank[SmsBankFormat.hattonNationalBank], 1);
    });

    test('Scenarios 5, 6, 11, 14 & Security: blocks untrusted/legacy/conflicting senders, OTPs, logins, non-monetary messages, malformed JSON, prohibited keys, and fabricated values over real HTTP', () async {
      final _LocalMockDhareBackend backend = _LocalMockDhareBackend();
      await backend.start();
      addTearDown(backend.stop);

      DateTime fakeNow = fixedNow;
      final HttpLlmSmsApiClient apiClient = HttpLlmSmsApiClient(
        config: LlmBackendConfig(
          backendBaseUrl: backend.baseUrl,
          clientBearerToken: clientToken,
          isProduction: false,
        ),
      );
      final harness = buildIntegrationHarness(
        apiClient: apiClient,
        clock: () => fakeNow,
        isReleaseBuild: true,
      );
      addTearDown(harness.notificationSource.dispose);
      addTearDown(harness.coordinator.dispose);

      // Scenario 14 & Section 3: None of these may reach the HTTP backend.
      final List<IncomingSmsNotification>
      blockedInputs = <IncomingSmsNotification>[
        IncomingSmsNotification(
          notificationKey: 'nk_untrusted',
          packageName: 'pkg',
          sender: '+94771234567',
          body: 'BOC Alert: Paid LKR 1,200.00 from A/C XX9906 at Shop A on 10/12/2026',
          receivedAt: fakeNow,
        ),
        IncomingSmsNotification(
          notificationKey: 'nk_legacy_blocked',
          packageName: 'pkg',
          sender: SyntheticTestSenders.bocLegacy,
          body: 'BOC Alert: Paid LKR 1,200.00 from A/C XX9906 at Shop B on 10/12/2026',
          receivedAt: fakeNow,
        ),
        IncomingSmsNotification(
          notificationKey: 'nk_conflict',
          packageName: 'pkg',
          sender: SyntheticTestSenders.boc,
          body: 'HNB SMS ALERT: PURCHASE, Amount : 4530.00 LKR, Date : 16.11.26, Time : 20:33',
          receivedAt: fakeNow,
        ),
        IncomingSmsNotification(
          notificationKey: 'nk_otp',
          packageName: 'pkg',
          sender: SyntheticTestSenders.boc,
          body: 'BOC: Your OTP is 492811 for LKR 2,500.00 purchase. Do not share.',
          receivedAt: fakeNow,
        ),
        IncomingSmsNotification(
          notificationKey: 'nk_login',
          packageName: 'pkg',
          sender: SyntheticTestSenders.boc,
          body: 'Security login alert for BOC Digital on 10/12/2026 LKR 0.00',
          receivedAt: fakeNow,
        ),
        IncomingSmsNotification(
          notificationKey: 'nk_non_monetary',
          packageName: 'pkg',
          sender: SyntheticTestSenders.boc,
          body:
              'BOC Alert: Account 001122334455 verification call +94771234567.',
          receivedAt: fakeNow,
        ),
      ];
      for (final IncomingSmsNotification n in blockedInputs) {
        harness.notificationSource.enqueueIncomingForSync(n);
      }
      final SmsSyncCycleResult blockedCycle = (await harness.coordinator
          .syncPendingQueue())!;
      expect(blockedCycle.incomingSkipped, 4);
      expect(blockedCycle.incomingRejected, 2);
      expect(backend.interpretHitCount, 0);
      expect(await harness.pendingRepo.getPendingTransactions(), isEmpty);
      expect(
        (await harness.notificationSource.getQueueDiagnostics())
            .queuedIncomingCount,
        0,
      );

      // Scenario 11 & 5 & 6: Malformed JSON, invalid contract payloads, and
      // deterministic corroboration rejections over real HTTP are skipped safely.
      final List<({String id, void Function(HttpResponse res) responder})>
      invalidServerCases =
          <({String id, void Function(HttpResponse res) responder})>[
            (
              id: 'malformed_json',
              responder: (HttpResponse res) {
                res.statusCode = 200;
                res.write('{not-valid-json');
              },
            ),
            (
              id: 'missing_model_id',
              responder: (HttpResponse res) {
                res.statusCode = 200;
                res.write(
                  jsonEncode(<String, Object?>{
                    'duration_ms': 10,
                    'extraction': <String, Object?>{
                      'transaction_type': 'debit',
                      'amount': 1100.00,
                      'currency': 'LKR',
                      'account_reference': '<ACCOUNT_REF>',
                      'description': 'Tea Shop',
                      'available_balance': null,
                      'transaction_date': '2026-12-10',
                      'transaction_time': null,
                      'extraction_confidence': 0.9,
                      'missing_fields': <String>[],
                      'ambiguity_notes': null,
                    },
                  }),
                );
              },
            ),
            (
              id: 'prohibited_bank_format_override',
              responder: (HttpResponse res) {
                res.statusCode = 200;
                res.write(
                  jsonEncode(<String, Object?>{
                    'model_id': 'deepseek/deepseek-chat',
                    'duration_ms': 10,
                    'extraction': <String, Object?>{
                      'transaction_type': 'debit',
                      'amount': 1100.00,
                      'currency': 'LKR',
                      'account_reference': '<ACCOUNT_REF>',
                      'description': 'Tea Shop',
                      'available_balance': null,
                      'transaction_date': '2026-12-10',
                      'transaction_time': null,
                      'extraction_confidence': 0.9,
                      'missing_fields': <String>[],
                      'ambiguity_notes': null,
                      'bank_format': 'hattonNationalBank',
                    },
                  }),
                );
              },
            ),
            (
              id: 'fabricated_amount',
              responder: (HttpResponse res) {
                res.statusCode = 200;
                res.write(
                  jsonEncode(<String, Object?>{
                    'model_id': 'deepseek/deepseek-chat',
                    'duration_ms': 10,
                    'extraction': <String, Object?>{
                      'transaction_type': 'debit',
                      'amount': 99999.00,
                      'currency': 'LKR',
                      'account_reference': '<ACCOUNT_REF>',
                      'description': 'Tea Shop',
                      'available_balance': null,
                      'transaction_date': '2026-12-10',
                      'transaction_time': null,
                      'extraction_confidence': 0.9,
                      'missing_fields': <String>[],
                      'ambiguity_notes': null,
                    },
                  }),
                );
              },
            ),
            (
              id: 'fabricated_account_ref',
              responder: (HttpResponse res) {
                res.statusCode = 200;
                res.write(
                  jsonEncode(<String, Object?>{
                    'model_id': 'deepseek/deepseek-chat',
                    'duration_ms': 10,
                    'extraction': <String, Object?>{
                      'transaction_type': 'debit',
                      'amount': 1100.00,
                      'currency': 'LKR',
                      'account_reference': 'XX8888',
                      'description': 'Tea Shop',
                      'available_balance': null,
                      'transaction_date': '2026-12-10',
                      'transaction_time': null,
                      'extraction_confidence': 0.9,
                      'missing_fields': <String>[],
                      'ambiguity_notes': null,
                    },
                  }),
                );
              },
            ),
            (
              id: 'impossible_calendar_date',
              responder: (HttpResponse res) {
                res.statusCode = 200;
                res.write(
                  jsonEncode(<String, Object?>{
                    'model_id': 'deepseek/deepseek-chat',
                    'duration_ms': 10,
                    'extraction': <String, Object?>{
                      'transaction_type': 'debit',
                      'amount': 1100.00,
                      'currency': 'LKR',
                      'account_reference': '<ACCOUNT_REF>',
                      'description': 'Tea Shop',
                      'available_balance': null,
                      'transaction_date': '2026-02-31',
                      'transaction_time': null,
                      'extraction_confidence': 0.9,
                      'missing_fields': <String>[],
                      'ambiguity_notes': null,
                    },
                  }),
                );
              },
            ),
          ];

      for (int i = 0; i < invalidServerCases.length; i++) {
        final testCase = invalidServerCases[i];
        backend.customInterpretHandler = (HttpRequest req, _) async {
          testCase.responder(req.response);
          await req.response.close();
        };
        harness.notificationSource.enqueueIncomingForSync(
          IncomingSmsNotification(
            notificationKey: 'nk_inv_${testCase.id}',
            packageName: 'com.google.android.apps.messaging',
            sender: SyntheticTestSenders.boc,
            body: 'BOC QR Notice: Paid LKR 1,100.00 from A/C XX9906 at Tea Shop on 10/12/2026',
            receivedAt: fakeNow.add(Duration(seconds: i + 1)),
          ),
        );
        final SmsSyncCycleResult cycle = (await harness.coordinator
            .syncPendingQueue())!;
        expect(cycle.incomingRejected, 1, reason: testCase.id);
        expect(cycle.pendingSaved, 0, reason: testCase.id);
      }

      expect(await harness.pendingRepo.getPendingTransactions(), isEmpty);
      expect(await harness.txRepo.getTransactions(), isEmpty);
      expect(
        (await harness.notificationSource.getQueueDiagnostics())
            .totalPendingCount,
        0,
      );
    });

    test('Scenarios 7, 8, 9, 10, 12, 18: handles 401/403, offline, timeout, 408/409/429/502/503/504, and idempotency reuse end-to-end over real HTTP', () async {
      final _LocalMockDhareBackend backend = _LocalMockDhareBackend();
      await backend.start();
      addTearDown(backend.stop);

      DateTime fakeNow = fixedNow;
      final HttpLlmSmsApiClient apiClient = HttpLlmSmsApiClient(
        config: LlmBackendConfig(
          backendBaseUrl: backend.baseUrl,
          clientBearerToken: clientToken,
          connectionTimeout: const Duration(seconds: 3),
          requestTimeout: const Duration(milliseconds: 150),
          isProduction: false,
        ),
      );
      final harness = buildIntegrationHarness(
        apiClient: apiClient,
        clock: () => fakeNow,
      );
      addTearDown(harness.notificationSource.dispose);
      addTearDown(harness.coordinator.dispose);

      // 1. Health failure states: missing credentials, storage unavailable, timeout.
      backend.healthCredentialsConfigured = false;
      expect(
        (await harness.coordinator.checkBackendHealth()).state,
        BackendHealthCheckState.authOrConfigProblem,
      );
      backend.healthCredentialsConfigured = true;
      backend.healthStorageReady = false;
      expect(
        (await harness.coordinator.checkBackendHealth()).state,
        BackendHealthCheckState.unavailable,
      );
      backend.healthStorageReady = true;
      backend.healthDelay = const Duration(milliseconds: 280);
      expect(
        (await harness.coordinator.checkBackendHealth()).state,
        BackendHealthCheckState.timedOut,
      );
      backend.healthDelay = Duration.zero;

      // 2. Permanent auth failures: 401 and 403 over HTTP -> skipped without retry loops, zero token leak.
      for (final int authStatus in const <int>[401, 403]) {
        final HttpLlmSmsApiClient badTokenClient = HttpLlmSmsApiClient(
          config: LlmBackendConfig(
            backendBaseUrl: backend.baseUrl,
            clientBearerToken: 'wrong-secret-$authStatus',
            isProduction: false,
          ),
        );
        if (authStatus == 403) {
          backend.customInterpretHandler = (HttpRequest req, _) async {
            await _LocalMockDhareBackend._writeJson(
              req.response,
              403,
              const <String, Object?>{'error': 'origin_forbidden'},
            );
          };
        }
        final authHarness = buildIntegrationHarness(
          apiClient: authStatus == 401 ? badTokenClient : apiClient,
          clock: () => fakeNow,
        );
        addTearDown(authHarness.notificationSource.dispose);
        addTearDown(authHarness.coordinator.dispose);

        authHarness.notificationSource.enqueueIncomingForSync(
          IncomingSmsNotification(
            notificationKey: 'nk_auth_$authStatus',
            packageName: 'com.google.android.apps.messaging',
            sender: SyntheticTestSenders.boc,
            body: 'BOC QR Notice: Paid LKR 800.00 from A/C XX9906 at Cafe Auth on 10/12/2026',
            receivedAt: fakeNow,
          ),
        );
        final SmsSyncCycleResult authCycle = (await authHarness.coordinator
            .syncPendingQueue())!;
        expect(authCycle.incomingRejected, 1);
        expect(authCycle.pendingSaved, 0);
        expect(
          (await authHarness.notificationSource.getQueueDiagnostics())
              .queuedIncomingCount,
          0,
        );
      }
      backend.customInterpretHandler = null;

      // 3. Transient failures (408, 429) remain queued under native backoff and retry
      //    with the exact same deterministic idempotency_key -> eventual 200 success!
      const String retryBody =
          'BOC QR Notice: Paid LKR 3,250.00 from A/C XX9906 at Ceylon Roasters on 10/12/2026 15:20 Avl Bal LKR 96,750.00';
      final String expectedRetryKey = SmsFingerprint.messageContentFingerprint(
        normalizedSender: 'TESTBOCSENDER',
        normalizedSingleLineBody: retryBody,
      );
      harness.notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_http_retry_flow',
          packageName: 'com.google.android.apps.messaging',
          sender: SyntheticTestSenders.boc,
          body: retryBody,
          receivedAt: fakeNow,
        ),
      );

      final List<({int status, Map<String, Object?> body, Duration wait})>
      multiStepRetries = [
        (
          status: 408,
          body: const <String, Object?>{'error': 'request_timeout'},
          wait: const Duration(seconds: 11),
        ),
        (
          status: 429,
          body: const <String, Object?>{
            'error': 'rate_limited',
            'retry_after_seconds': 40,
          },
          wait: const Duration(seconds: 61),
        ),
      ];

      for (int i = 0; i < multiStepRetries.length; i++) {
        final step = multiStepRetries[i];
        backend.customInterpretHandler = (HttpRequest req, _) async {
          await _LocalMockDhareBackend._writeJson(
            req.response,
            step.status,
            step.body,
          );
        };
        await harness.coordinator.syncPendingQueue();
        expect(
          (await harness.notificationSource.getQueueDiagnostics())
              .queuedIncomingCount,
          1,
          reason: 'step $i',
        );
        expect(
          backend.capturedRequests.last.jsonBody!['idempotency_key'],
          expectedRetryKey,
        );
        fakeNow = fakeNow.add(step.wait);
      }

      // Attempt 3 succeeds with 200 -> same idempotency_key resolves cleanly into Review First!
      backend.customInterpretHandler = null;
      final SmsSyncCycleResult resolvedCycle = (await harness.coordinator
          .syncPendingQueue())!;
      expect(resolvedCycle.pendingSaved, 1);
      expect(resolvedCycle.autoRecorded, 0);
      expect(
        backend.capturedRequests.last.jsonBody!['idempotency_key'],
        expectedRetryKey,
      );
      expect(
        (await harness.notificationSource.getQueueDiagnostics())
            .queuedIncomingCount,
        0,
      );

      // Additional retryable statuses (409 request_in_progress, 502, 503, 504, client timeout)
      // leave queued incoming items safely for retry rather than dropping them.
      final List<
        ({String id, int? status, Map<String, Object?>? body, Duration delay})
      >
      additionalTransientCases = [
        (
          id: '409_in_progress',
          status: 409,
          body: const <String, Object?>{'error': 'request_in_progress'},
          delay: Duration.zero,
        ),
        (
          id: '502_provider',
          status: 502,
          body: const <String, Object?>{'error': 'providerError'},
          delay: Duration.zero,
        ),
        (
          id: '503_creds',
          status: 503,
          body: const <String, Object?>{'error': 'missingCredentials'},
          delay: Duration.zero,
        ),
        (
          id: '504_timeout',
          status: 504,
          body: const <String, Object?>{'error': 'timeout'},
          delay: Duration.zero,
        ),
        (
          id: 'client_timeout',
          status: null,
          body: null,
          delay: const Duration(milliseconds: 280),
        ),
      ];
      for (int i = 0; i < additionalTransientCases.length; i++) {
        final step = additionalTransientCases[i];
        backend.customInterpretHandler = (HttpRequest req, _) async {
          if (step.delay > Duration.zero) {
            await Future<void>.delayed(step.delay);
          }
          if (step.status != null) {
            await _LocalMockDhareBackend._writeJson(
              req.response,
              step.status!,
              step.body!,
            );
          } else {
            req.response.statusCode = 200;
            await req.response.close();
          }
        };
        harness.notificationSource.enqueueIncomingForSync(
          IncomingSmsNotification(
            notificationKey: 'nk_transient_${step.id}',
            packageName: 'com.google.android.apps.messaging',
            sender: SyntheticTestSenders.boc,
            body:
                'BOC QR Notice: Paid LKR ${100 + i}.00 from A/C XX9906 at Mart $i on 10/12/2026',
            receivedAt: fakeNow.add(Duration(seconds: i + 1)),
          ),
        );
        await harness.coordinator.syncPendingQueue();
        expect(
          (await harness.notificationSource.getQueueDiagnostics())
              .queuedIncomingCount,
          i + 1,
          reason: step.id,
        );
      }

      // Scenario 12: Direct duplicate interpretSms call hits cached: true cleanly,
      // and conflicting payload with same idempotencyKey fails with 409 conflict.
      backend.customInterpretHandler = null;
      final LlmApiResult dupCached = await apiClient.interpretSms(
        idempotencyKey: expectedRetryKey,
        redactedBody: retryBody.replaceAll('XX9906', '<ACCOUNT_REF>'),
        sanitizedSender: 'TESTBOCSENDER',
        trustedBankFormat: SmsBankFormat.bankOfCeylon,
        notificationReceivedAt: fixedNow,
      );
      expect(dupCached.isSuccess, isTrue);
      expect(dupCached.response!.cached, isTrue);

      final LlmApiResult conflictRes = await apiClient.interpretSms(
        idempotencyKey: expectedRetryKey,
        redactedBody: 'BOC Alert: Different payload LKR 999.00',
        sanitizedSender: 'TESTBOCSENDER',
        trustedBankFormat: SmsBankFormat.bankOfCeylon,
        notificationReceivedAt: fixedNow,
      );
      expect(conflictRes.isSuccess, isFalse);
      expect(conflictRes.httpStatus, 409);
      expect(conflictRes.errorCode, 'idempotency_key_conflict');
      expect(conflictRes.isRetryable, isFalse);

      // Scenario 8: Connection refused / backend stopped -> offline retryable failure
      // leaves newly queued SMS safely queued rather than dropped.
      await backend.stop();
      expect(
        (await harness.coordinator.checkBackendHealth()).state,
        BackendHealthCheckState.unavailable,
      );
      final int queuedBeforeOffline =
          (await harness.notificationSource.getQueueDiagnostics())
              .queuedIncomingCount;
      harness.notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_conn_refused',
          packageName: 'com.google.android.apps.messaging',
          sender: SyntheticTestSenders.boc,
          body: 'BOC QR Notice: Paid LKR 450.00 from A/C XX9906 at Mart on 10/12/2026',
          receivedAt: fakeNow,
        ),
      );
      await harness.coordinator.syncPendingQueue();
      expect(
        (await harness.notificationSource.getQueueDiagnostics())
            .queuedIncomingCount,
        queuedBeforeOffline + 1,
      );
    });

    test('Scenario 17: NoOp backend configuration and release-mode HTTP block produce zero network requests', () async {
      final _LocalMockDhareBackend backend = _LocalMockDhareBackend();
      await backend.start();
      addTearDown(backend.stop);

      DateTime fakeNow = fixedNow;

      // 1. NoOpLlmSmsApiClient produces zero requests and notConfigured health.
      const NoOpLlmSmsApiClient noOpClient = NoOpLlmSmsApiClient();
      expect(noOpClient.isAvailable, isFalse);
      expect(
        (await noOpClient.checkHealthReport(clock: () => fakeNow)).state,
        BackendHealthCheckState.notConfigured,
      );

      final harness = buildIntegrationHarness(
        apiClient: noOpClient,
        clock: () => fakeNow,
      );
      addTearDown(harness.notificationSource.dispose);
      addTearDown(harness.coordinator.dispose);

      expect(
        (await harness.coordinator.checkBackendHealth()).state,
        BackendHealthCheckState.notConfigured,
      );

      harness.notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_noop_1',
          packageName: 'pkg',
          sender: SyntheticTestSenders.boc,
          body: 'BOC QR Notice: Paid LKR 1,900.00 from A/C XX9906 at NoOp Cafe on 10/12/2026',
          receivedAt: fakeNow,
        ),
      );
      final SmsSyncCycleResult cycle = (await harness.coordinator
          .syncPendingQueue())!;
      expect(cycle.incomingRejected, 1);
      expect(cycle.pendingSaved, 0);
      expect(backend.capturedRequests, isEmpty);

      // 2. Release-mode config with http:// URL refuses to configure or send traffic.
      final HttpLlmSmsApiClient releaseHttpClient = HttpLlmSmsApiClient(
        config: LlmBackendConfig(
          backendBaseUrl: backend.baseUrl,
          clientBearerToken: clientToken,
          isProduction: true,
        ),
      );
      expect(releaseHttpClient.isAvailable, isFalse);
      expect(
        (await releaseHttpClient.checkHealthReport(clock: () => fakeNow)).state,
        BackendHealthCheckState.notConfigured,
      );
      final LlmApiResult unconfiguredResult = await releaseHttpClient
          .interpretSms(
            idempotencyKey: 'idem_noop_release_http',
            redactedBody: 'BOC Alert: Debited LKR 500.00',
            sanitizedSender: 'TESTBOCSENDER',
            trustedBankFormat: SmsBankFormat.bankOfCeylon,
            notificationReceivedAt: fakeNow,
          );
      expect(unconfiguredResult.failureKind, LlmApiFailureKind.unconfigured);
      expect(backend.capturedRequests, isEmpty);

      // 3. Whitespace-only optional fields are omitted rather than failing backend validation,
      //    and empty sanitizedSender fails locally before network I/O.
      final HttpLlmSmsApiClient validClient = HttpLlmSmsApiClient(
        config: LlmBackendConfig(
          backendBaseUrl: backend.baseUrl,
          clientBearerToken: clientToken,
          isProduction: false,
        ),
      );
      final LlmApiResult emptySenderRes = await validClient.interpretSms(
        idempotencyKey: 'idem_empty_sender',
        redactedBody: 'BOC Alert: Debited LKR 500.00',
        sanitizedSender: '   ',
        trustedBankFormat: SmsBankFormat.bankOfCeylon,
        notificationReceivedAt: fakeNow,
      );
      expect(emptySenderRes.failureKind, LlmApiFailureKind.badRequest);
      expect(backend.capturedRequests, isEmpty);

      final LlmApiResult trimmedOptionalRes = await validClient.interpretSms(
        idempotencyKey: 'idem_trimmed_opts',
        redactedBody: 'BOC QR Notice: Paid LKR 3,250.00 from A/C <ACCOUNT_REF> at Ceylon Roasters on 10/12/2026 15:20',
        sanitizedSender: 'TESTBOCSENDER',
        trustedBankFormat: SmsBankFormat.bankOfCeylon,
        notificationReceivedAt: fakeNow,
        expectedCurrencyHint: '   ',
        requestedModel: '   ',
      );
      expect(trimmedOptionalRes.isSuccess, isTrue);
      final Map<String, Object?> lastWire =
          backend.capturedRequests.last.jsonBody!;
      expect(lastWire.containsKey('expected_currency_hint'), isFalse);
      expect(lastWire.containsKey('requested_model'), isFalse);

      // 4. LlmSmsInterpreter aligns senderRegistry and formatDetector when only one is supplied.
      final TrustedBankSenderRegistry customRegistry =
          buildSyntheticSevenBankRegistry();
      final LlmSmsInterpreter detectorOnlyInterpreter = LlmSmsInterpreter(
        apiClient: validClient,
        formatDetector: BankFormatDetector(
          senderRegistry: customRegistry,
          isReleaseBuild: true,
        ),
        isReleaseBuild: true,
      );
      final LlmSmsInterpreter registryOnlyInterpreter = LlmSmsInterpreter(
        apiClient: validClient,
        senderRegistry: customRegistry,
        isReleaseBuild: true,
      );
      // Conflicting BOC body under HNB sender must be blocked by BOTH aligned interpreters!
      final IncomingSmsNotification conflictingHnbNotif =
          IncomingSmsNotification(
            notificationKey: 'nk_align_conflict',
            packageName: 'pkg',
            sender: SyntheticTestSenders.hnb,
            body: 'Online Transfer Debit Rs 2700.00 From A/C No XXXXXXXXXX906. Thank you for banking with BOC',
            receivedAt: fakeNow,
          );
      final int hitsBeforeAlign = backend.interpretHitCount;
      expect(
        (await detectorOnlyInterpreter.interpretNotification(
          notification: conflictingHnbNotif,
        )).status,
        LlmInterpretationStatus.ineligibleOrUntrusted,
      );
      expect(
        (await registryOnlyInterpreter.interpretNotification(
          notification: conflictingHnbNotif,
        )).status,
        LlmInterpretationStatus.ineligibleOrUntrusted,
      );
      expect(backend.interpretHitCount, hitsBeforeAlign);
    });
  });
}
