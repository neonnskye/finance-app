import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:finance_app/data/database/app_database.dart';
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
import 'package:finance_app/sms_parser/domain/models/learned_template_spec.dart';
import 'package:finance_app/sms_parser/domain/models/llm_sms_interpretation.dart';
import 'package:finance_app/sms_parser/domain/models/parsed_sms_transaction.dart';
import 'package:finance_app/sms_parser/domain/models/sms_bank_format.dart';
import 'package:finance_app/sms_parser/domain/services/bank_format_detector.dart';
import 'package:finance_app/sms_parser/domain/services/deferred_sms_processor.dart';
import 'package:finance_app/sms_parser/domain/services/llm_sms_api_client.dart';
import 'package:finance_app/sms_parser/domain/services/llm_sms_interpreter.dart';
import 'package:finance_app/sms_parser/domain/services/llm_sms_response_validator.dart';
import 'package:finance_app/sms_parser/domain/services/local_sms_template_matcher.dart';
import 'package:finance_app/sms_parser/domain/services/reviewed_llm_template_learner.dart';
import 'package:finance_app/sms_parser/domain/services/sms_account_matcher.dart';
import 'package:finance_app/sms_parser/domain/services/sms_auto_sync_eligibility_evaluator.dart';
import 'package:finance_app/sms_parser/domain/services/sms_candidate_template_generator.dart';
import 'package:finance_app/sms_parser/domain/services/sms_notification_source.dart';
import 'package:finance_app/sms_parser/domain/services/sms_preprocessor.dart';
import 'package:finance_app/sms_parser/domain/services/sms_sync_processor.dart';
import 'package:finance_app/sms_parser/domain/services/sms_template_lifecycle_service.dart';
import 'package:finance_app/sms_parser/domain/services/sms_template_validator.dart';
import 'package:finance_app/sms_parser/domain/services/sms_transaction_parser.dart';
import 'package:finance_app/sms_parser/domain/services/sms_transaction_validator.dart';
import 'package:finance_app/sms_parser/domain/services/trusted_bank_sender_registry.dart';
import 'package:finance_app/ui/features/sms_sync/view_models/sms_sync_coordinator.dart';

import 'test_trusted_sender_registry.dart';

class _RecordingMockLlmClient implements LlmSmsApiClient {
  _RecordingMockLlmClient() : isAvailable = true;

  @override
  final bool isAvailable;

  final List<
    ({
      String idempotencyKey,
      String redactedBody,
      String sanitizedSender,
      SmsBankFormat trustedBankFormat,
    })
  >
  requests =
      <
        ({
          String idempotencyKey,
          String redactedBody,
          String sanitizedSender,
          SmsBankFormat trustedBankFormat,
        })
      >[];

  LlmApiResult Function(String redactedBody)? handler;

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
    requests.add((
      idempotencyKey: idempotencyKey,
      redactedBody: redactedBody,
      sanitizedSender: sanitizedSender,
      trustedBankFormat: trustedBankFormat,
    ));
    if (handler != null) {
      return handler!(redactedBody);
    }
    return const LlmApiResult.failure(
      failureKind: LlmApiFailureKind.serverError,
      errorMessage: 'No handler configured',
    );
  }
}

void main() {
  final DateTime fixedNow = DateTime(2026, 12, 10, 16, 0);

  group('Phase B4 — Privacy & Credential Safety', () {
    test('masks account, card PAN, phone, email, OTP, and blocks cloud submission if money is lost', () {
      const SmsPreprocessor preprocessor = SmsPreprocessor();

      const String sensitive =
          'BOC Pay: Card 4111-2222-3333-4444 A/C 001122334455 paid LKR 2,500.00 to Cafe at 077-555-1234 (user@example.com) OTP is 884422 on 10/12/2026';
      final CloudSanitizationResult result = preprocessor.prepareForCloud(
        sensitive,
      );
      expect(result.canSendToCloud, isTrue);
      expect(result.redactedBody, isNot(contains('4111-2222-3333-4444')));
      expect(result.redactedBody, isNot(contains('001122334455')));
      expect(result.redactedBody, isNot(contains('077-555-1234')));
      expect(result.redactedBody, isNot(contains('user@example.com')));
      expect(result.redactedBody, isNot(contains('884422')));
      expect(result.redactedBody, contains('LKR 2,500.00'));
      expect(result.redactedBody, contains('<ACCOUNT_REF>'));
      expect(result.redactedBody, contains('<PHONE_REDACTED>'));
      expect(result.redactedBody, contains('<EMAIL_REDACTED>'));
      expect(result.redactedBody, contains('<OTP_REDACTED>'));

      // If SMS has no monetary context after redaction, cloud submission is blocked.
      final CloudSanitizationResult nonMonetary = preprocessor.prepareForCloud(
        'BOC Alert: Contact +94771234567 for A/C 001122334455 verification.',
      );
      expect(nonMonetary.canSendToCloud, isFalse);
      expect(nonMonetary.blockedReason, 'redaction_removed_monetary_context');
    });

    test('Flutter client source and Android resources contain no NaraRouter API keys or direct NaraRouter URLs', () {
      final List<Directory> dirs = <Directory>[
        Directory('lib'),
        Directory('android/app/src'),
      ];
      for (final Directory dir in dirs) {
        if (!dir.existsSync()) continue;
        for (final FileSystemEntity entity in dir.listSync(recursive: true)) {
          if (entity is! File) continue;
          final String lower = entity.path.toLowerCase();
          if (!(lower.endsWith('.dart') ||
              lower.endsWith('.kt') ||
              lower.endsWith('.xml') ||
              lower.endsWith('.gradle') ||
              lower.endsWith('.kts') ||
              lower.endsWith('.json'))) {
            continue;
          }
          final String contents = entity.readAsStringSync();
          expect(
            contents,
            isNot(contains('NARAROUTER_API_KEY')),
            reason: entity.path,
          );
          expect(
            contents,
            isNot(contains('router.bynara.id')),
            reason: entity.path,
          );
          expect(contents, isNot(contains('sk-nry-')), reason: entity.path);
        }
      }
    });
  });

  group('Phase B4 — Trusted Sender & Deterministic Validator', () {
    const LlmSmsResponseValidator responseValidator = LlmSmsResponseValidator();
    const BankFormatDetector detector = BankFormatDetector(
      allowLegacyUnverifiedSenders: true,
    );

    LlmInterpretationApiResponse makeApiResponse(LlmExtractionPayload ext) {
      return LlmInterpretationApiResponse(
        modelIdentifier: 'deepseek/deepseek-chat',
        extraction: ext,
        durationMs: 210,
        usage: const LlmTokenUsage(
          promptTokens: 110,
          completionTokens: 55,
          totalTokens: 165,
        ),
      );
    }

    test('accepts valid debit/credit, recovers local account ref cleanly, and rejects fabricated or impossible values', () {
      const String smsBody =
          'BOC Wallet Alert: Debited LKR 1,250.50 on A/C XX9906 at Kandy Baker on 10/12/2026 14:05 Avl Bal LKR 48,750.00';
      final IncomingSmsNotification notification = IncomingSmsNotification(
        notificationKey: 'nk_val_1',
        packageName: 'com.google.android.apps.messaging',
        sender: 'BOC',
        body: smsBody,
        receivedAt: DateTime(2026, 12, 10, 14, 7),
      );
      final TrustedBankSenderMatchResult bocMatch = detector.senderRegistry
          .resolveSender('BOC');
      final BankFormatDetectionResult det = detector.detect(
        sender: 'BOC',
        message: smsBody,
      );

      // 1. Valid debit + <ACCOUNT_REF> recovers real local ref 'XX9906'.
      final LlmValidatedResult okDebit = responseValidator.validate(
        apiResponse: makeApiResponse(
          const LlmExtractionPayload(
            transactionType: 'debit',
            amount: 1250.50,
            currency: 'LKR',
            accountReference: '<ACCOUNT_REF>',
            description: 'Kandy Baker',
            availableBalance: 48750.00,
            transactionDate: '2026-12-10',
            transactionTime: '14:05',
            extractionConfidence: 0.99,
          ),
        ),
        notification: notification,
        senderMatch: bocMatch,
        detection: det,
      );
      expect(okDebit.isValid, isTrue);
      expect(okDebit.transaction!.amountMinor, 125050);
      expect(okDebit.transaction!.availableBalanceMinor, 4875000);
      expect(okDebit.transaction!.accountReference, 'XX9906');
      expect(okDebit.transaction!.parsingSource, SmsParsingSource.cloudLlm);
      expect(okDebit.transaction!.modelIdentifier, 'deepseek/deepseek-chat');
      expect(okDebit.transaction!.occurredAt, DateTime(2026, 12, 10, 14, 5));
      expect(
        okDebit.transaction!.notificationReceivedAt,
        DateTime(2026, 12, 10, 14, 7),
      );
      // Never blindly trusts LLM confidence >= 0.85
      expect(okDebit.transaction!.confidence, lessThanOrEqualTo(0.84));

      // 2. Rejects hallucinated amount not in SMS.
      expect(
        responseValidator
            .validate(
              apiResponse: makeApiResponse(
                const LlmExtractionPayload(
                  transactionType: 'debit',
                  amount: 9999.00,
                  currency: 'LKR',
                  description: 'Kandy Baker',
                  transactionDate: '2026-12-10',
                  extractionConfidence: 0.9,
                ),
              ),
              notification: notification,
              senderMatch: bocMatch,
              detection: det,
            )
            .isValid,
        isFalse,
      );

      // 3. Rejects impossible calendar date (2026-02-31) & hallucinated date (2026-05-01).
      for (final String badDate in const <String>['2026-02-31', '2026-05-01']) {
        expect(
          responseValidator
              .validate(
                apiResponse: makeApiResponse(
                  LlmExtractionPayload(
                    transactionType: 'debit',
                    amount: 1250.50,
                    currency: 'LKR',
                    description: 'Kandy Baker',
                    transactionDate: badDate,
                    extractionConfidence: 0.9,
                  ),
                ),
                notification: notification,
                senderMatch: bocMatch,
                detection: det,
              )
              .isValid,
          isFalse,
        );
      }

      // 4. Rejects opposite direction when SMS unambiguously states credit.
      const String creditSms =
          'BOC Wallet Alert: Credited LKR 5,000.00 to A/C XX9906 Salary Bonus on 10/12/2026 09:00';
      expect(
        responseValidator
            .validate(
              apiResponse: makeApiResponse(
                const LlmExtractionPayload(
                  transactionType: 'debit',
                  amount: 5000.00,
                  currency: 'LKR',
                  description: 'Salary Bonus',
                  transactionDate: '2026-12-10',
                  extractionConfidence: 0.9,
                ),
              ),
              notification: IncomingSmsNotification(
                notificationKey: 'nk_cred',
                packageName: 'com.google.android.apps.messaging',
                sender: 'BOC',
                body: creditSms,
                receivedAt: fixedNow,
              ),
              senderMatch: bocMatch,
              detection: detector.detect(sender: 'BOC', message: creditSms),
            )
            .isValid,
        isFalse,
      );

      // 5. Missing date in SMS preserves occurredAt == null without substituting current date.
      const String datelessSms =
          'BOC Wallet Alert: Credited LKR 5,000.00 to A/C XX9906 Salary Bonus';
      final LlmValidatedResult noDateResult = responseValidator.validate(
        apiResponse: makeApiResponse(
          const LlmExtractionPayload(
            transactionType: 'credit',
            amount: 5000.00,
            currency: 'LKR',
            description: 'Salary Bonus',
            transactionDate: null,
            extractionConfidence: 0.85,
            missingFields: <String>['transaction_date'],
          ),
        ),
        notification: IncomingSmsNotification(
          notificationKey: 'nk_nodate',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body: datelessSms,
          receivedAt: fixedNow,
        ),
        senderMatch: bocMatch,
        detection: detector.detect(sender: 'BOC', message: datelessSms),
      );
      expect(noDateResult.isValid, isTrue);
      expect(noDateResult.transaction!.occurredAt, isNull);
    });

    test('blocks untrusted, ambiguous, conflicting senders, OTPs, logins, and promos from ever hitting backend', () async {
      final _RecordingMockLlmClient mockClient = _RecordingMockLlmClient();
      final LlmSmsInterpreter interpreter = LlmSmsInterpreter(
        apiClient: mockClient,
      );

      DeferredSmsInterpretation makeDeferred({
        required String sender,
        required String body,
        String? bankFormat,
      }) {
        return DeferredSmsInterpretation(
          id: 'def_sec_${sender.hashCode}',
          idempotencyFingerprint: 'fp_${sender.hashCode}_${body.hashCode}',
          originalSender: sender,
          normalizedSender: sender.toUpperCase(),
          originalBody: body,
          normalizedBody: body,
          notificationReceivedAt: fixedNow,
          bankFormat: bankFormat,
          senderTrustStatus: 'unknown',
          deferralReason: 'test',
          createdAt: fixedNow,
          updatedAt: fixedNow,
          expiresAt: fixedNow.add(const Duration(days: 30)),
        );
      }

      // Unknown sender -> blocked cleanly before API call.
      final LlmInterpretationOutcome unknownOut = await interpreter
          .interpretDeferred(
            deferred: makeDeferred(
              sender: '+94771234567',
              body: 'BOC Alert: Debit LKR 1,200.00 at Shop on 10/12/2026',
            ),
            notification: IncomingSmsNotification(
              notificationKey: 'nk_u',
              packageName: 'pkg',
              sender: '+94771234567',
              body: 'BOC Alert: Debit LKR 1,200.00 at Shop on 10/12/2026',
              receivedAt: fixedNow,
            ),
          );
      expect(unknownOut.status, LlmInterpretationStatus.ineligibleOrUntrusted);

      // Sender/body conflict (BOC sender with HNB body) -> blocked cleanly before API call.
      final LlmInterpretationOutcome conflictOut = await interpreter
          .interpretDeferred(
            deferred: makeDeferred(
              sender: 'BOC',
              body: 'HNB SMS ALERT: PURCHASE, Amount : 4530.00 LKR, Date : 16.11.26, Time : 20:33',
              bankFormat: 'bankOfCeylon',
            ),
            notification: IncomingSmsNotification(
              notificationKey: 'nk_c',
              packageName: 'pkg',
              sender: 'BOC',
              body: 'HNB SMS ALERT: PURCHASE, Amount : 4530.00 LKR, Date : 16.11.26, Time : 20:33',
              receivedAt: fixedNow,
            ),
          );
      expect(conflictOut.status, LlmInterpretationStatus.ineligibleOrUntrusted);

      // OTP / login / promo -> blocked cleanly before API call.
      for (final String nonTxn in const <String>[
        'BOC: Your OTP is 123456 for transaction LKR 1,200.00',
        'You have logged in to BOC Digital on 10/12/2026.',
        'Special Promo! Enjoy 20% discount LKR 500 today. Unsubscribe.',
      ]) {
        final LlmInterpretationOutcome nonTxnOut = await interpreter
            .interpretDeferred(
              deferred: makeDeferred(
                sender: 'BOC',
                body: nonTxn,
                bankFormat: 'bankOfCeylon',
              ),
              notification: IncomingSmsNotification(
                notificationKey: 'nk_nt_${nonTxn.hashCode}',
                packageName: 'pkg',
                sender: 'BOC',
                body: nonTxn,
                receivedAt: fixedNow,
              ),
            );
        expect(nonTxnOut.status, LlmInterpretationStatus.ineligibleOrUntrusted);
      }

      expect(mockClient.requests, isEmpty);
    });
  });

  group('Phase B4 — HttpLlmSmsApiClient Integration', () {
    test('communicates with backend endpoint, handles 429, 503, malformed JSON, oversized body, and unreachable port safely', () async {
      int mode = 0;
      String? seenAuthHeader;
      Map<String, Object?>? seenJson;

      final HttpServer localServer = await HttpServer.bind(
        InternetAddress.loopbackIPv4,
        0,
      );
      addTearDown(() => localServer.close(force: true));

      localServer.listen((HttpRequest req) async {
        seenAuthHeader = req.headers.value(HttpHeaders.authorizationHeader);
        final String bodyText = await utf8.decoder.bind(req).join();
        seenJson = jsonDecode(bodyText) as Map<String, Object?>;

        if (mode == 0) {
          req.response.statusCode = 200;
          req.response.headers.contentType = ContentType.json;
          req.response.write(
            jsonEncode(<String, Object?>{
              'model_id': 'claude-haiku-mock',
              'duration_ms': 42,
              'cached': false,
              'usage': <String, int>{
                'prompt_tokens': 80,
                'completion_tokens': 40,
                'total_tokens': 120,
              },
              'extraction': <String, Object?>{
                'transaction_type': 'debit',
                'amount': 2500.0,
                'currency': 'LKR',
                'account_reference': '<ACCOUNT_REF>',
                'description': 'Coffee House',
                'available_balance': null,
                'transaction_date': '2026-12-10',
                'transaction_time': '15:00',
                'extraction_confidence': 0.9,
                'missing_fields': <String>[],
                'ambiguity_notes': null,
              },
            }),
          );
        } else if (mode == 1) {
          req.response.statusCode = 429;
          req.response.headers.set('retry-after', '12');
        } else if (mode == 2) {
          req.response.statusCode = 503;
        } else if (mode == 3) {
          req.response.statusCode = 200;
          req.response.write('{bad-json');
        } else if (mode == 4) {
          req.response.statusCode = 200;
          req.response.write('x' * 40000);
        }
        await req.response.close();
      });

      final HttpLlmSmsApiClient client = HttpLlmSmsApiClient(
        config: LlmBackendConfig(
          backendBaseUrl: 'http://127.0.0.1:${localServer.port}',
          clientBearerToken: 'dhare-token-123',
          maxResponseBytes: 1024,
        ),
      );

      // Success
      final LlmApiResult ok = await client.interpretSms(
        idempotencyKey: 'idem_http_1',
        redactedBody: 'BOC Pay: Debited LKR 2,500.00 on A/C <ACCOUNT_REF> at Coffee House on 10/12/2026 15:00',
        sanitizedSender: 'BOC',
        trustedBankFormat: SmsBankFormat.bankOfCeylon,
        notificationReceivedAt: fixedNow,
      );
      expect(ok.isSuccess, isTrue);
      expect(ok.response!.modelIdentifier, 'claude-haiku-mock');
      expect(seenAuthHeader, 'Bearer dhare-token-123');
      expect(seenJson!['trusted_bank_format'], 'bankOfCeylon');

      // 429 rate limit
      mode = 1;
      final LlmApiResult rateLimited = await client.interpretSms(
        idempotencyKey: 'idem_http_2',
        redactedBody: 'BOC Pay: LKR 2,500.00',
        sanitizedSender: 'BOC',
        trustedBankFormat: SmsBankFormat.bankOfCeylon,
        notificationReceivedAt: fixedNow,
      );
      expect(rateLimited.failureKind, LlmApiFailureKind.rateLimited);
      expect(rateLimited.retryAfterSeconds, 12);
      expect(rateLimited.isRetryable, isTrue);

      // 503 server error
      mode = 2;
      final LlmApiResult srvErr = await client.interpretSms(
        idempotencyKey: 'idem_http_3',
        redactedBody: 'BOC Pay: LKR 2,500.00',
        sanitizedSender: 'BOC',
        trustedBankFormat: SmsBankFormat.bankOfCeylon,
        notificationReceivedAt: fixedNow,
      );
      expect(srvErr.failureKind, LlmApiFailureKind.serverError);
      expect(srvErr.isRetryable, isTrue);

      // Malformed JSON
      mode = 3;
      final LlmApiResult badJson = await client.interpretSms(
        idempotencyKey: 'idem_http_4',
        redactedBody: 'BOC Pay: LKR 2,500.00',
        sanitizedSender: 'BOC',
        trustedBankFormat: SmsBankFormat.bankOfCeylon,
        notificationReceivedAt: fixedNow,
      );
      expect(badJson.failureKind, LlmApiFailureKind.invalidResponse);

      // Oversized response
      mode = 4;
      final LlmApiResult tooBig = await client.interpretSms(
        idempotencyKey: 'idem_http_5',
        redactedBody: 'BOC Pay: LKR 2,500.00',
        sanitizedSender: 'BOC',
        trustedBankFormat: SmsBankFormat.bankOfCeylon,
        notificationReceivedAt: fixedNow,
      );
      expect(tooBig.failureKind, LlmApiFailureKind.invalidResponse);

      // Unreachable closed port -> offline failure without crash
      await localServer.close(force: true);
      final LlmApiResult offline = await client.interpretSms(
        idempotencyKey: 'idem_http_6',
        redactedBody: 'BOC Pay: LKR 2,500.00',
        sanitizedSender: 'BOC',
        trustedBankFormat: SmsBankFormat.bankOfCeylon,
        notificationReceivedAt: fixedNow,
      );
      expect(offline.failureKind, LlmApiFailureKind.offline);
      expect(offline.isRetryable, isTrue);
    });
  });

  group('Phase B4 — Pipeline Priority, Review First Safety & Candidate Template Integration', () {
    test('routes deferred trusted SMS via LLM into Review First (never Auto-Sync), preserves deterministic offline parsing, and creates candidate only after confirmation', () async {
      DateTime fakeNow = fixedNow;
      final InMemoryAccountRepository accountRepo = InMemoryAccountRepository(
        initialAccounts: const [
          Account(
            id: 'acc_boc',
            name: 'BOC Savings',
            subtitle: 'Savings •••• 9906',
            color: Color(0xFFF59E0B),
            balanceMinor: 10000000,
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
                id: 'map_boc_9906',
                bankFormat: SmsBankFormat.bankOfCeylon.name,
                accountReferenceNormalized: 'XX9906',
                accountId: 'acc_boc',
                allowAutoSync: true,
                createdAt: fixedNow,
              ),
              SmsAccountMapping(
                id: 'map_boc_det_906',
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

      final _RecordingMockLlmClient mockLlmClient = _RecordingMockLlmClient();
      mockLlmClient.handler = (_) => const LlmApiResult.success(
        LlmInterpretationApiResponse(
          modelIdentifier: 'deepseek/deepseek-chat',
          durationMs: 180,
          usage: LlmTokenUsage(
            promptTokens: 90,
            completionTokens: 45,
            totalTokens: 135,
          ),
          extraction: LlmExtractionPayload(
            transactionType: 'debit',
            amount: 3250.00,
            currency: 'LKR',
            accountReference: '<ACCOUNT_REF>',
            description: 'Ceylon Roasters',
            availableBalance: 96750.00,
            transactionDate: '2026-12-10',
            transactionTime: '15:20',
            extractionConfidence: 0.95,
          ),
        ),
      );

      const BankFormatDetector legacyDetector = BankFormatDetector(
        allowLegacyUnverifiedSenders: true,
      );
      final LlmSmsInterpreter interpreter = LlmSmsInterpreter(
        apiClient: mockLlmClient,
        formatDetector: legacyDetector,
        allowLegacyUnverifiedSenders: true,
      );
      final ReviewedLlmTemplateLearner templateLearner =
          ReviewedLlmTemplateLearner(
            templateRepository: templateRepo,
            formatDetector: legacyDetector,
            clock: () => fakeNow,
          );

      final SmsSyncCoordinator coordinator = SmsSyncCoordinator(
        notificationSource: notificationSource,
        settingsRepository: settingsRepo,
        mappingRepository: mappingRepo,
        pendingSmsRepository: pendingRepo,
        transactionRepository: txRepo,
        accountRepository: accountRepo,
        deferredSmsRepository: deferredRepo,
        localTemplateMatcher: RepositoryLocalSmsTemplateMatcher(
          templateRepository: templateRepo,
          allowLegacyUnverifiedSenders: true,
          clock: () => fakeNow,
        ),
        learnedTemplateRepository: templateRepo,
        llmSmsInterpreter: interpreter,
        reviewedTemplateLearner: templateLearner,
        processor: SmsSyncProcessor(
          notificationSource: notificationSource,
          settingsRepository: settingsRepo,
          mappingRepository: mappingRepo,
          pendingSmsRepository: pendingRepo,
          transactionRepository: txRepo,
          accountRepository: accountRepo,
          deferredSmsRepository: deferredRepo,
          parser: const SmsTransactionParser(formatDetector: legacyDetector),
          localTemplateMatcher: RepositoryLocalSmsTemplateMatcher(
            templateRepository: templateRepo,
            allowLegacyUnverifiedSenders: true,
            clock: () => fakeNow,
          ),
          learnedTemplateRepository: templateRepo,
          llmSmsInterpreter: interpreter,
          clock: () => fakeNow,
        ),
        clock: () => fakeNow,
      );

      // 1. Offline/online deterministic BOC SMS keeps deterministic priority (never calls LLM).
      notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_b4_det',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body: 'Online Transfer Debit Rs 500.00 From A/C No XXXXXXXXXX906. Balance available Rs 99500.00 - Thank you for banking with BOC',
          receivedAt: fakeNow,
        ),
      );
      final SmsSyncCycleResult detCycle = (await coordinator
          .syncPendingQueue())!;
      expect(detCycle.autoRecorded, 1);
      expect(mockLlmClient.requests, isEmpty);

      // 2. Novel trusted BOC SMS -> deterministic & learned miss -> deferred -> LLM interprets -> saved in Review First (NEVER Auto-Syncs!).
      const String novelBoc =
          'BOC QR Notice: Paid LKR 3,250.00 from A/C XX9906 at Ceylon Roasters on 10/12/2026 15:20 Avl Bal LKR 96,750.00';
      notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_b4_novel',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body: novelBoc,
          receivedAt: fakeNow.add(const Duration(minutes: 5)),
        ),
      );
      final SmsSyncCycleResult llmCycle = (await coordinator
          .syncPendingQueue())!;
      expect(llmCycle.deferredCount, 1);
      expect(llmCycle.pendingSaved, 1);
      expect(llmCycle.autoRecorded, 0);
      expect(mockLlmClient.requests, hasLength(1));
      expect(
        mockLlmClient.requests.single.redactedBody,
        isNot(contains('XX9906')),
      );

      final List<PendingSmsTransaction> pendingList = await pendingRepo
          .getPendingTransactions(status: PendingSmsStatus.pending);
      expect(pendingList, hasLength(1));
      final PendingSmsTransaction llmPending = pendingList.single;
      expect(llmPending.parsingSource, SmsParsingSource.cloudLlm);
      expect(llmPending.modelIdentifier, 'deepseek/deepseek-chat');
      expect(llmPending.matchedAccountId, 'acc_boc');
      expect(llmPending.occurredAt, DateTime(2026, 12, 10, 15, 20));
      expect(
        llmPending.notificationReceivedAt,
        fakeNow.add(const Duration(minutes: 5)),
      );

      // Notification emitted with canAccept == false so user must review before confirming.
      expect(notificationSource.shownConfirmationCanAcceptFlags.last, isFalse);

      // Unreviewed LLM pending transaction CANNOT generate a learned candidate.
      final ReviewedTemplateLearningResult blockedLearn = await templateLearner
          .learnFromReviewedPending(reviewedPending: llmPending);
      expect(
        blockedLearn.status,
        ReviewedTemplateLearningStatus.ineligibleNotReviewed,
      );
      expect(await templateRepo.getTemplates(), isEmpty);

      // Direct Auto-Sync evaluator also confirms cloudLlm cannot Auto-Sync even when valid.
      expect(
        const SmsAutoSyncEligibilityEvaluator()
            .evaluate(
              settings: await settingsRepo.getSettings(),
              parseSuccess: true,
              bankFormat: SmsBankFormat.bankOfCeylon,
              amountMinor: llmPending.amountMinor,
              transactionType: SmsTransactionType.debit,
              confidence: 0.99,
              validation: SmsValidationResult(),
              isPossibleDuplicate: false,
              accountMatch: const SmsAccountMatcher().match(
                bankFormat: SmsBankFormat.bankOfCeylon,
                accountReference: 'XX9906',
                transactionCurrency: 'LKR',
                accounts: await accountRepo.getAccounts(),
                mappings: await mappingRepo.getMappings(),
              ),
              parsingSource: SmsParsingSource.cloudLlm,
            )
            .rejectionReasons,
        contains(SmsAutoSyncRejectionReason.cloudLlmRequiresReview),
      );

      // 3. User reviews & confirms -> creates ledger entry with cloudLlm provenance AND creates a candidate template (not active!).
      final bool confirmed = await coordinator.confirmPendingTransaction(
        pending: llmPending,
        account: (await accountRepo.getAccountById('acc_boc'))!,
        transactionType: TransactionDirection.debit,
        amountMinor: llmPending.amountMinor,
        description: llmPending.description,
        category: TransactionCategory.bills,
        occurredAt: llmPending.occurredAt,
      );
      expect(confirmed, isTrue);

      final List<TransactionRecord> ledgerTxns = await txRepo.getTransactions();
      final TransactionRecord recordedLlm = ledgerTxns.firstWhere(
        (TransactionRecord t) => t.pendingSmsId == llmPending.id,
      );
      expect(recordedLlm.parsingSource, SmsParsingSource.cloudLlm);
      expect(recordedLlm.modelIdentifier, 'deepseek/deepseek-chat');

      final List<LearnedSmsTemplate> learnedTemplates = await templateRepo
          .getTemplates();
      expect(learnedTemplates, hasLength(1));
      expect(
        learnedTemplates.single.lifecycleStatus,
        LearnedTemplateLifecycleStatus.candidate,
      );
      expect(learnedTemplates.single.approvedAt, isNull);
      expect(
        await templateRepo.getActiveTemplatesForBank(
          SmsBankFormat.bankOfCeylon.name,
        ),
        isEmpty,
      );

      // Multi-example approval still gated by SmsTemplateValidator + explicit approval!
      final SmsTemplateLifecycleService lifecycle = SmsTemplateLifecycleService(
        templateRepository: templateRepo,
        clock: () => fakeNow,
      );
      expect(
        lifecycle.checkApprovalBlockReason(learnedTemplates.single),
        isNotNull,
      );

      // 4. Rate limit / offline failure re-defers cleanly under backoff (does not spam on repeated app resume).
      mockLlmClient.handler = (_) => const LlmApiResult.failure(
        failureKind: LlmApiFailureKind.offline,
        errorMessage: 'Offline',
      );
      notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_b4_offline',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body: 'BOC QR Notice: Paid LKR 950.00 from A/C XX9906 at Bakery X on 10/12/2026 16:00',
          receivedAt: fakeNow.add(const Duration(minutes: 10)),
        ),
      );
      await coordinator.syncPendingQueue();
      expect(mockLlmClient.requests, hasLength(2));

      // Immediate app resume 1 minute later must NOT re-submit because backoff window is 5 minutes!
      fakeNow = fakeNow.add(const Duration(minutes: 1));
      await coordinator.syncPendingQueue();
      expect(mockLlmClient.requests, hasLength(2));

      await notificationSource.dispose();
    });
  });

  group('Phase B4.1C — Flutter Local Deployment Config, Timeouts & Health Check', () {
    test('separates development loopback HTTP from production HTTPS-only configuration and preserves NoOp fallback', () {
      // Missing URL -> unconfigured & NoOp fallback.
      const LlmBackendConfig missing = LlmBackendConfig(backendBaseUrl: '');
      expect(missing.isConfigured, isFalse);

      // Development mode permits ADB reverse / loopback HTTP.
      for (final String url in const <String>[
        'http://127.0.0.1:8080',
        'http://localhost:8080',
        'http://10.0.2.2:8080',
      ]) {
        final LlmBackendConfig devLoopback = LlmBackendConfig(
          backendBaseUrl: url,
          isProduction: false,
        );
        expect(devLoopback.isConfigured, isTrue, reason: url);
      }

      // Development mode rejects non-loopback HTTP unless explicitly opted in.
      const LlmBackendConfig devLanDenied = LlmBackendConfig(
        backendBaseUrl: 'http://192.168.1.50:8080',
        isProduction: false,
      );
      expect(devLanDenied.isConfigured, isFalse);

      const LlmBackendConfig devLanOptIn = LlmBackendConfig(
        backendBaseUrl: 'http://192.168.1.50:8080',
        isProduction: false,
        allowInsecureLanHttp: true,
      );
      expect(devLanOptIn.isConfigured, isTrue);

      // Production mode rejects cleartext HTTP (even loopback) and requires HTTPS.
      const LlmBackendConfig prodHttp = LlmBackendConfig(
        backendBaseUrl: 'http://127.0.0.1:8080',
        isProduction: true,
      );
      expect(prodHttp.isConfigured, isFalse);

      const LlmBackendConfig prodHttps = LlmBackendConfig(
        backendBaseUrl: 'https://api.dhare.app',
        isProduction: true,
      );
      expect(prodHttps.isConfigured, isTrue);
    });

    test('verifies /health, enforces request timeouts, and handles 401/408/409/502 without leaking tokens', () async {
      int mode = 0;
      final HttpServer localServer = await HttpServer.bind(
        InternetAddress.loopbackIPv4,
        0,
      );
      addTearDown(() => localServer.close(force: true));

      localServer.listen((HttpRequest req) async {
        if (req.method == 'GET' && req.uri.path == '/health') {
          req.response.statusCode = 200;
          req.response.headers.contentType = ContentType.json;
          req.response.write(
            jsonEncode(<String, Object?>{
              'status': 'ok',
              'environment': 'development',
              'auth_required': true,
              'credentials_configured': true,
              'storage_ready': true,
              'model': 'deepseek/deepseek-chat',
            }),
          );
          await req.response.close();
          return;
        }

        await utf8.decoder.bind(req).join();
        if (mode == 0) {
          req.response.statusCode = 401;
          req.response.write(
            jsonEncode(<String, String>{'error': 'unauthorized'}),
          );
        } else if (mode == 1) {
          req.response.statusCode = 408;
          req.response.write(
            jsonEncode(<String, String>{'error': 'request_timeout'}),
          );
        } else if (mode == 2) {
          req.response.statusCode = 409;
          req.response.write(
            jsonEncode(<String, String>{'error': 'idempotency_uncertain'}),
          );
        } else if (mode == 3) {
          req.response.statusCode = 409;
          req.response.write(
            jsonEncode(<String, String>{'error': 'request_in_progress'}),
          );
        } else if (mode == 4) {
          req.response.statusCode = 502;
          req.response.write(
            jsonEncode(<String, String>{'error': 'networkError'}),
          );
        } else if (mode == 5) {
          await Future<void>.delayed(const Duration(milliseconds: 250));
          req.response.statusCode = 200;
        }
        await req.response.close();
      });

      const String clientToken = 'dhare-flutter-dev-token-secret';
      final HttpLlmSmsApiClient client = HttpLlmSmsApiClient(
        config: LlmBackendConfig(
          backendBaseUrl: 'http://127.0.0.1:${localServer.port}',
          clientBearerToken: clientToken,
          connectionTimeout: const Duration(milliseconds: 500),
          requestTimeout: const Duration(milliseconds: 120),
          isProduction: false,
        ),
      );

      // 1. /health probe reports healthy & storageReady.
      final BackendHealthStatus? health = await client.checkHealth();
      expect(health, isNotNull);
      expect(health!.isHealthy, isTrue);
      expect(health.storageReady, isTrue);
      expect(health.credentialsConfigured, isTrue);

      Future<LlmApiResult> callOnce(String key) => client.interpretSms(
        idempotencyKey: key,
        redactedBody: 'BOC Alert: Debited LKR 500.00 on A/C <ACCOUNT_REF>',
        sanitizedSender: 'BOC',
        trustedBankFormat: SmsBankFormat.bankOfCeylon,
        notificationReceivedAt: fixedNow,
      );

      // 2. 401 unauthorized (does not leak token in errorMessage).
      mode = 0;
      final LlmApiResult r401 = await callOnce('idem_b41c_401');
      expect(r401.failureKind, LlmApiFailureKind.unauthorized);
      expect(r401.isRetryable, isFalse);
      expect(r401.errorMessage, isNot(contains(clientToken)));

      // 3. 408 timeout.
      mode = 1;
      final LlmApiResult r408 = await callOnce('idem_b41c_408');
      expect(r408.failureKind, LlmApiFailureKind.timeout);
      expect(r408.isRetryable, isTrue);

      // 4. 409 idempotency_uncertain -> non-retryable badRequest.
      mode = 2;
      final LlmApiResult r409Uncertain = await callOnce('idem_b41c_409u');
      expect(r409Uncertain.failureKind, LlmApiFailureKind.badRequest);
      expect(r409Uncertain.isRetryable, isFalse);

      // 5. 409 request_in_progress -> retryable serverError.
      mode = 3;
      final LlmApiResult r409Prog = await callOnce('idem_b41c_409p');
      expect(r409Prog.failureKind, LlmApiFailureKind.serverError);
      expect(r409Prog.isRetryable, isTrue);

      // 6. 502 provider unavailable -> retryable serverError.
      mode = 4;
      final LlmApiResult r502 = await callOnce('idem_b41c_502');
      expect(r502.failureKind, LlmApiFailureKind.serverError);
      expect(r502.isRetryable, isTrue);

      // 7. Request timeout enforced cleanly.
      mode = 5;
      final LlmApiResult rTimeout = await callOnce('idem_b41c_timeout');
      expect(rTimeout.failureKind, LlmApiFailureKind.timeout);
      expect(rTimeout.isRetryable, isTrue);

      // 8. Unreachable server returns null for checkHealth().
      await localServer.close(force: true);
      expect(await client.checkHealth(), isNull);
    });
  });

  group('Phase B4.2C — Deferred LLM Retry Classification & Handling', () {
    DeferredSmsInterpretation buildDeferred({
      required String id,
      required String fingerprint,
      String sender = 'BOC',
      String body = 'BOC QR Notice: Paid LKR 1,450.00 from A/C XX9906 at Island Cafe on 10/12/2026 15:20',
      String? bankFormat = 'bankOfCeylon',
      String senderTrustStatus = 'legacy_unverified',
      String deferralReason = 'unrecognized_trusted_bank_template',
      DeferredSmsProcessingStatus status = DeferredSmsProcessingStatus.deferred,
      int retryCount = 0,
      String? processingToken,
      DateTime? processingStartedAt,
      required DateTime now,
    }) {
      return DeferredSmsInterpretation(
        id: id,
        idempotencyFingerprint: fingerprint,
        originalSender: sender,
        normalizedSender: sender.trim().toUpperCase(),
        originalBody: body,
        normalizedBody: body,
        notificationReceivedAt: now,
        bankFormat: bankFormat,
        senderTrustStatus: senderTrustStatus,
        processingStatus: status,
        deferralReason: deferralReason,
        retryCount: retryCount,
        processingToken: processingToken,
        processingStartedAt: processingStartedAt,
        createdAt: now,
        updatedAt: now,
        expiresAt: now.add(const Duration(days: 30)),
      );
    }

    ({
      InMemoryDeferredSmsRepository deferredRepo,
      InMemoryPendingSmsRepository pendingRepo,
      InMemoryTransactionRepository txRepo,
      DeferredSmsProcessor processor,
      _RecordingMockLlmClient mockClient,
    })
    createHarness({
      required DateTime Function() clock,
      LlmSmsApiClient? customApiClient,
      int maxRetryCount = 20,
    }) {
      final InMemoryAccountRepository accountRepo = InMemoryAccountRepository(
        initialAccounts: const [
          Account(
            id: 'acc_boc',
            name: 'BOC Savings',
            subtitle: 'Savings •••• 9906',
            color: Color(0xFFF59E0B),
            balanceMinor: 10000000,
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
              minAutoSyncConfidence: 0.85,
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
                id: 'map_boc_9906',
                bankFormat: SmsBankFormat.bankOfCeylon.name,
                accountReferenceNormalized: 'XX9906',
                accountId: 'acc_boc',
                allowAutoSync: false,
                createdAt: fixedNow,
              ),
            ],
          );
      final _RecordingMockLlmClient mockClient = _RecordingMockLlmClient();
      const BankFormatDetector legacyDetector = BankFormatDetector(
        allowLegacyUnverifiedSenders: true,
      );
      final DeferredSmsProcessor processor = DeferredSmsProcessor(
        deferredRepository: deferredRepo,
        settingsRepository: settingsRepo,
        mappingRepository: mappingRepo,
        pendingSmsRepository: pendingRepo,
        transactionRepository: txRepo,
        accountRepository: accountRepo,
        parser: const SmsTransactionParser(formatDetector: legacyDetector),
        llmSmsInterpreter: LlmSmsInterpreter(
          apiClient: customApiClient ?? mockClient,
          formatDetector: legacyDetector,
          allowLegacyUnverifiedSenders: true,
        ),
        clock: clock,
        maxRetryCount: maxRetryCount,
      );
      return (
        deferredRepo: deferredRepo,
        pendingRepo: pendingRepo,
        txRepo: txRepo,
        processor: processor,
        mockClient: mockClient,
      );
    }

    test('retries temporary failures (offline, timeout, 408, 429, 502, 409 request_in_progress) on the exact 5m/15m/1h/6h/24h backoff schedule', () async {
      DateTime fakeNow = fixedNow;
      final harness = createHarness(clock: () => fakeNow);

      final List<LlmApiResult> retryableFailures = <LlmApiResult>[
        const LlmApiResult.failure(
          failureKind: LlmApiFailureKind.offline,
          errorMessage: 'Network unavailable while contacting Dhare backend.',
        ),
        const LlmApiResult.failure(
          failureKind: LlmApiFailureKind.timeout,
          errorMessage: 'Dhare backend request timed out.',
          httpStatus: 408,
        ),
        const LlmApiResult.failure(
          failureKind: LlmApiFailureKind.rateLimited,
          errorMessage: 'Backend LLM quota or rate limit exceeded.',
          httpStatus: 429,
          retryAfterSeconds: 60,
        ),
        const LlmApiResult.failure(
          failureKind: LlmApiFailureKind.serverError,
          errorMessage: 'Backend LLM service unavailable (502).',
          httpStatus: 502,
        ),
        const LlmApiResult.failure(
          failureKind: LlmApiFailureKind.serverError,
          errorMessage:
              'Backend interpretation request is already in progress.',
          httpStatus: 409,
          errorCode: 'request_in_progress',
        ),
      ];

      final List<Duration> expectedBackoffs = <Duration>[
        const Duration(minutes: 5),
        const Duration(minutes: 15),
        const Duration(hours: 1),
        const Duration(hours: 6),
        const Duration(hours: 24),
      ];

      await harness.deferredRepo.enqueueIfAbsent(
        buildDeferred(
          id: 'def_retry_schedule',
          fingerprint: 'fp_retry_schedule_001',
          now: fakeNow,
        ),
      );

      for (int i = 0; i < retryableFailures.length; i++) {
        harness.mockClient.handler = (_) => retryableFailures[i];
        final DeferredSmsDrainResult drain = await harness.processor
            .drainEligible(processingToken: 'worker_retry_$i');

        expect(drain.claimedCount, 1);
        expect(drain.redeferredCount, 1);
        expect(drain.failedCount, 0);
        expect(drain.uncertainCount, 0);
        expect(harness.mockClient.requests, hasLength(i + 1));

        final DeferredSmsInterpretation updated = (await harness.deferredRepo
            .getById('def_retry_schedule'))!;
        expect(updated.processingStatus, DeferredSmsProcessingStatus.deferred);
        expect(updated.retryCount, i + 1);
        expect(updated.nextRetryAt, fakeNow.add(expectedBackoffs[i]));
        expect(updated.processingToken, isNull);

        // Must not claim before nextRetryAt.
        fakeNow = fakeNow.add(expectedBackoffs[i] - const Duration(seconds: 1));
        final DeferredSmsDrainResult tooEarly = await harness.processor
            .drainEligible(processingToken: 'worker_early_$i');
        expect(tooEarly.claimedCount, 0);
        expect(harness.mockClient.requests, hasLength(i + 1));

        // Advance to exact due time for next attempt.
        fakeNow = fakeNow.add(const Duration(seconds: 1));
      }

      // HTTP 429 with Retry-After > backoff floor honors provider delay (clamped <= 24h).
      await harness.deferredRepo.enqueueIfAbsent(
        buildDeferred(
          id: 'def_429_long_after',
          fingerprint: 'fp_429_long_after_001',
          body: 'BOC QR Notice: Paid LKR 2,200.00 from A/C XX9906 at Tea Leaf on 10/12/2026 16:00',
          now: fakeNow,
        ),
      );
      harness.mockClient.handler = (_) => const LlmApiResult.failure(
        failureKind: LlmApiFailureKind.rateLimited,
        errorMessage: 'Backend LLM quota or rate limit exceeded.',
        httpStatus: 429,
        retryAfterSeconds: 600,
      );
      // Drain only the new item (the first item is due right now too, so advance or check the new record).
      await harness.processor.drainEligible(processingToken: 'worker_429_ra');
      final DeferredSmsInterpretation long429 = (await harness.deferredRepo
          .getById('def_429_long_after'))!;
      expect(long429.processingStatus, DeferredSmsProcessingStatus.deferred);
      expect(long429.nextRetryAt, fakeNow.add(const Duration(seconds: 600)));
    });

    test('stops automatic retries for HTTP 401, HTTP 403, HTTP 400, 409 conflict, validation rejection, and ineligible/untrusted senders while preserving records', () async {
      DateTime fakeNow = fixedNow;
      final harness = createHarness(clock: () => fakeNow);

      // 1. HTTP 401 Unauthorized -> failed, never retried.
      await harness.deferredRepo.enqueueIfAbsent(
        buildDeferred(id: 'def_401', fingerprint: 'fp_b42c_401', now: fakeNow),
      );
      harness.mockClient.handler = (_) => const LlmApiResult.failure(
        failureKind: LlmApiFailureKind.unauthorized,
        errorMessage: 'Backend authentication failed.',
        httpStatus: 401,
        errorCode: 'unauthorized',
      );
      final DeferredSmsDrainResult r401 = await harness.processor.drainEligible(
        processingToken: 'w_401',
      );
      expect(r401.claimedCount, 1);
      expect(r401.failedCount, 1);
      expect(r401.redeferredCount, 0);
      expect(r401.uncertainCount, 0);
      final DeferredSmsInterpretation row401 = (await harness.deferredRepo
          .getById('def_401'))!;
      expect(row401.processingStatus, DeferredSmsProcessingStatus.failed);
      expect(row401.deferralReason, 'llm_auth_failed');
      expect(row401.nextRetryAt, isNull);
      expect(row401.processingToken, isNull);
      expect(row401.lastError, contains('401'));

      // 2. HTTP 403 Forbidden -> failed, never retried.
      await harness.deferredRepo.enqueueIfAbsent(
        buildDeferred(
          id: 'def_403',
          fingerprint: 'fp_b42c_403',
          body: 'BOC QR Notice: Paid LKR 1,550.00 from A/C XX9906 at Cafe 403 on 10/12/2026 15:21',
          now: fakeNow,
        ),
      );
      harness.mockClient.handler = (_) => const LlmApiResult.failure(
        failureKind: LlmApiFailureKind.unauthorized,
        errorMessage: 'Backend authentication failed.',
        httpStatus: 403,
        errorCode: 'origin_forbidden',
      );
      final DeferredSmsDrainResult r403 = await harness.processor.drainEligible(
        processingToken: 'w_403',
      );
      expect(r403.claimedCount, 1);
      expect(r403.failedCount, 1);
      expect(r403.redeferredCount, 0);
      final DeferredSmsInterpretation row403 = (await harness.deferredRepo
          .getById('def_403'))!;
      expect(row403.processingStatus, DeferredSmsProcessingStatus.failed);
      expect(row403.deferralReason, 'llm_auth_failed');
      expect(row403.nextRetryAt, isNull);

      // 3. HTTP 409 idempotency_key_conflict -> permanent non-retryable failure (distinct from uncertain).
      await harness.deferredRepo.enqueueIfAbsent(
        buildDeferred(
          id: 'def_409_conflict',
          fingerprint: 'fp_b42c_409_conflict',
          body: 'BOC QR Notice: Paid LKR 1,650.00 from A/C XX9906 at Cafe 409C on 10/12/2026 15:22',
          now: fakeNow,
        ),
      );
      harness.mockClient.handler = (_) => const LlmApiResult.failure(
        failureKind: LlmApiFailureKind.badRequest,
        errorMessage: 'Backend rejected conflicting idempotency key.',
        httpStatus: 409,
        errorCode: 'idempotency_key_conflict',
      );
      final DeferredSmsDrainResult r409Conflict = await harness.processor
          .drainEligible(processingToken: 'w_409c');
      expect(r409Conflict.failedCount, 1);
      expect(r409Conflict.uncertainCount, 0);
      final DeferredSmsInterpretation row409c = (await harness.deferredRepo
          .getById('def_409_conflict'))!;
      expect(row409c.processingStatus, DeferredSmsProcessingStatus.failed);
      expect(row409c.deferralReason, 'llm_non_retryable_failure');
      expect(row409c.isUncertain, isFalse);

      // 4. Deterministic validation rejection -> failed, never retried.
      await harness.deferredRepo.enqueueIfAbsent(
        buildDeferred(
          id: 'def_val_rej',
          fingerprint: 'fp_b42c_val_rej',
          body: 'BOC QR Notice: Paid LKR 1,750.00 from A/C XX9906 at Cafe Val on 10/12/2026 15:23',
          now: fakeNow,
        ),
      );
      harness.mockClient.handler = (_) => const LlmApiResult.success(
        LlmInterpretationApiResponse(
          modelIdentifier: 'deepseek-v4.1-flash',
          durationMs: 120,
          extraction: LlmExtractionPayload(
            transactionType: 'debit',
            amount: 99999.00, // Fabricated amount not in SMS!
            currency: 'LKR',
            description: 'Cafe Val',
            transactionDate: '2026-12-10',
            transactionTime: '15:23',
            extractionConfidence: 0.90,
          ),
        ),
      );
      final DeferredSmsDrainResult rVal = await harness.processor.drainEligible(
        processingToken: 'w_val',
      );
      expect(rVal.claimedCount, 1);
      expect(rVal.failedCount, 1);
      expect(rVal.redeferredCount, 0);
      final DeferredSmsInterpretation rowVal = (await harness.deferredRepo
          .getById('def_val_rej'))!;
      expect(rowVal.processingStatus, DeferredSmsProcessingStatus.failed);
      expect(rowVal.deferralReason, 'llm_validation_rejected');
      expect(rowVal.nextRetryAt, isNull);

      final int llmCallsBeforeUntrusted = harness.mockClient.requests.length;
      expect(llmCallsBeforeUntrusted, 4);

      // 5. Untrusted/unknown sender -> failed WITHOUT invoking LLM, never retried.
      await harness.deferredRepo.enqueueIfAbsent(
        buildDeferred(
          id: 'def_untrusted',
          fingerprint: 'fp_b42c_untrusted',
          sender: '+94771234567',
          body: 'Debited LKR 2,500.00 from account 1234567890 at Unknown Shop on 10/12/2026',
          bankFormat: null,
          senderTrustStatus: 'unknown',
          deferralReason: 'unconfigured_or_unknown_sender',
          now: fakeNow,
        ),
      );
      // 6. Conflicting sender/body -> failed WITHOUT invoking LLM, never retried.
      await harness.deferredRepo.enqueueIfAbsent(
        buildDeferred(
          id: 'def_conflict',
          fingerprint: 'fp_b42c_conflict',
          sender: 'BOC',
          body: 'Commercial Bank Alert: Paid LKR 2,600.00 from A/C XX9906 at Shop X on 10/12/2026',
          bankFormat: null,
          senderTrustStatus: 'conflicting',
          deferralReason: 'sender_body_conflict',
          now: fakeNow,
        ),
      );
      final DeferredSmsDrainResult rUntrusted = await harness.processor
          .drainEligible(processingToken: 'w_untrusted');
      expect(rUntrusted.claimedCount, 2);
      expect(rUntrusted.failedCount, 2);
      expect(rUntrusted.redeferredCount, 0);
      expect(harness.mockClient.requests, hasLength(llmCallsBeforeUntrusted));

      final DeferredSmsInterpretation rowUntrusted = (await harness.deferredRepo
          .getById('def_untrusted'))!;
      expect(rowUntrusted.processingStatus, DeferredSmsProcessingStatus.failed);
      expect(rowUntrusted.deferralReason, 'llm_ineligible_or_untrusted');
      expect(rowUntrusted.nextRetryAt, isNull);

      final DeferredSmsInterpretation rowConflict = (await harness.deferredRepo
          .getById('def_conflict'))!;
      expect(rowConflict.processingStatus, DeferredSmsProcessingStatus.failed);
      expect(rowConflict.deferralReason, 'sender_body_conflict');
      expect(rowConflict.nextRetryAt, isNull);

      // 7. Subsequent processing days later MUST NOT claim or invoke LLM again, and all records remain preserved (not deleted).
      fakeNow = fakeNow.add(const Duration(days: 3));
      final DeferredSmsDrainResult subsequent = await harness.processor
          .drainEligible(processingToken: 'w_later');
      expect(subsequent.claimedCount, 0);
      expect(harness.mockClient.requests, hasLength(llmCallsBeforeUntrusted));
      expect(await harness.deferredRepo.getRecords(), hasLength(6));
      expect(await harness.pendingRepo.getPendingTransactions(), isEmpty);
      expect(await harness.txRepo.getTransactions(), isEmpty);
    });

    test('handles HTTP 409 idempotency_uncertain separately over real HTTP without automatic retry or duplicate transactions', () async {
      int serverHits = 0;
      final HttpServer localServer = await HttpServer.bind(
        InternetAddress.loopbackIPv4,
        0,
      );
      addTearDown(() => localServer.close(force: true));

      localServer.listen((HttpRequest req) async {
        serverHits += 1;
        await utf8.decoder.bind(req).join();
        req.response.statusCode = 409;
        req.response.headers.contentType = ContentType.json;
        req.response.write(
          jsonEncode(<String, String>{
            'error': 'idempotency_uncertain',
            'message': 'Previous request was interrupted before completion could be confirmed.',
          }),
        );
        await req.response.close();
      });

      DateTime fakeNow = fixedNow;
      final HttpLlmSmsApiClient httpClient = HttpLlmSmsApiClient(
        config: LlmBackendConfig(
          backendBaseUrl: 'http://127.0.0.1:${localServer.port}',
          clientBearerToken: 'dev-token-b42c',
          isProduction: false,
        ),
      );
      final harness = createHarness(
        clock: () => fakeNow,
        customApiClient: httpClient,
      );

      await harness.deferredRepo.enqueueIfAbsent(
        buildDeferred(
          id: 'def_uncertain_409',
          fingerprint: 'fp_b42c_uncertain_409',
          now: fakeNow,
        ),
      );

      final DeferredSmsDrainResult firstDrain = await harness.processor
          .drainEligible(processingToken: 'w_uncertain_1');
      expect(serverHits, 1);
      expect(firstDrain.claimedCount, 1);
      expect(firstDrain.uncertainCount, 1);
      expect(firstDrain.failedCount, 0);
      expect(firstDrain.redeferredCount, 0);
      expect(firstDrain.resolvedPendingCount, 0);
      expect(firstDrain.resolvedAutoRecordedCount, 0);

      final DeferredSmsInterpretation stored = (await harness.deferredRepo
          .getById('def_uncertain_409'))!;
      expect(stored.processingStatus, DeferredSmsProcessingStatus.failed);
      expect(
        stored.deferralReason,
        DeferredSmsInterpretation.uncertainIdempotencyReason,
      );
      expect(stored.isUncertain, isTrue);
      expect(stored.nextRetryAt, isNull);
      expect(stored.processingToken, isNull);
      expect(stored.lastError, contains('idempotency_uncertain'));
      expect(stored.lastError, isNot(contains('dev-token-b42c')));
      expect(stored.originalBody, isNotNull);

      // Subsequent drains (even days later) MUST NOT resubmit to backend or create transactions.
      fakeNow = fakeNow.add(const Duration(days: 5));
      final DeferredSmsDrainResult secondDrain = await harness.processor
          .drainEligible(processingToken: 'w_uncertain_2');
      expect(secondDrain.claimedCount, 0);
      expect(serverHits, 1);
      expect(await harness.pendingRepo.getPendingTransactions(), isEmpty);
      expect(await harness.txRepo.getTransactions(), isEmpty);
    });

    test('preserves Drift SQLite markFailed deferralReason, processing-token ownership, and stale lease recovery', () async {
      final AppDatabase db = AppDatabase(NativeDatabase.memory(), false);
      addTearDown(db.close);
      final DriftDeferredSmsRepository driftRepo = DriftDeferredSmsRepository(
        database: db,
      );

      final DateTime t0 = fixedNow;
      await driftRepo.enqueueIfAbsent(
        buildDeferred(
          id: 'def_drift_lease',
          fingerprint: 'fp_drift_lease_001',
          status: DeferredSmsProcessingStatus.processing,
          processingToken: 'crashed_worker',
          processingStartedAt: t0.subtract(const Duration(minutes: 5)),
          now: t0,
        ),
      );

      // Claim reclaims stale lease under a new owner token.
      final List<DeferredSmsInterpretation> claimed = await driftRepo
          .claimEligibleBatch(processingToken: 'owner_a', now: t0);
      expect(claimed, hasLength(1));
      expect(claimed.single.processingToken, 'owner_a');

      // Active lease cannot be claimed by another worker.
      final List<DeferredSmsInterpretation> competing = await driftRepo
          .claimEligibleBatch(
            processingToken: 'owner_b',
            now: t0.add(const Duration(seconds: 30)),
          );
      expect(competing, isEmpty);

      // Wrong processing token cannot mutate status.
      final bool wrongTokenResult = await driftRepo.markFailed(
        id: 'def_drift_lease',
        processingToken: 'owner_b',
        updatedAt: t0,
        error: 'Unauthorized attempt',
        deferralReason: DeferredSmsInterpretation.uncertainIdempotencyReason,
      );
      expect(wrongTokenResult, isFalse);

      // Correct owner token persists failed status + uncertain deferralReason cleanly.
      final bool ownerResult = await driftRepo.markFailed(
        id: 'def_drift_lease',
        processingToken: 'owner_a',
        updatedAt: t0.add(const Duration(seconds: 40)),
        error: 'Uncertain idempotency state (HTTP 409 idempotency_uncertain)',
        deferralReason: DeferredSmsInterpretation.uncertainIdempotencyReason,
      );
      expect(ownerResult, isTrue);

      final DeferredSmsInterpretation persisted = (await driftRepo.getById(
        'def_drift_lease',
      ))!;
      expect(persisted.processingStatus, DeferredSmsProcessingStatus.failed);
      expect(persisted.isUncertain, isTrue);
      expect(persisted.nextRetryAt, isNull);
      expect(persisted.processingToken, isNull);

      // Failed/uncertain record is never re-claimed automatically.
      final List<DeferredSmsInterpretation> afterFailed = await driftRepo
          .claimEligibleBatch(
            processingToken: 'owner_c',
            now: t0.add(const Duration(days: 2)),
          );
      expect(afterFailed, isEmpty);
    });
  });

  group('Phase B4.2D — Cloud LLM Auto-Sync & Acceptance Defense-in-Depth', () {
    PendingSmsTransaction buildPending({
      required String id,
      required String fingerprint,
      required SmsParsingSource? parsingSource,
      String? templateId,
      int? templateVersion,
      int amountMinor = 250000,
      String matchedAccountId = 'acc_boc',
      AccountMatchConfidence matchConfidence =
          AccountMatchConfidence.exactMapping,
    }) {
      return PendingSmsTransaction(
        id: id,
        exactFingerprint: fingerprint,
        notificationKey: 'nk_$id',
        sender: 'BOC',
        bankFormat: SmsBankFormat.bankOfCeylon.name,
        bankName: SmsBankFormat.bankOfCeylon.bankName,
        transactionType: 'debit',
        amountMinor: amountMinor,
        currency: 'LKR',
        accountReference: 'XX9906',
        description: 'Ceylon Roasters',
        occurredAt: fixedNow,
        rawSms: 'BOC QR Notice: Paid LKR 2,500.00 from A/C XX9906 at Ceylon Roasters',
        confidence: 0.84,
        matchedAccountId: matchedAccountId,
        matchConfidence: matchConfidence,
        status: PendingSmsStatus.pending,
        parsingSource: parsingSource,
        templateId: templateId,
        templateVersion: templateVersion,
        notificationReceivedAt: fixedNow,
        createdAt: fixedNow,
      );
    }

    test('blocks native Accept for cloudLlm, missing/malformed provenance, and tampered llm: markers while preserving manual Review First confirmation', () async {
      final InMemoryAccountRepository accountRepo = InMemoryAccountRepository(
        initialAccounts: const [
          Account(
            id: 'acc_boc',
            name: 'BOC Savings',
            subtitle: 'Savings •••• 9906',
            color: Color(0xFFF59E0B),
            balanceMinor: 10000000,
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
              minAutoSyncConfidence: 0.85,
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
                id: 'map_boc_9906',
                bankFormat: SmsBankFormat.bankOfCeylon.name,
                accountReferenceNormalized: 'XX9906',
                accountId: 'acc_boc',
                allowAutoSync: true,
                createdAt: fixedNow,
              ),
            ],
          );
      final FakeSmsNotificationSource notificationSource =
          FakeSmsNotificationSource();
      addTearDown(notificationSource.dispose);

      final SmsSyncProcessor processor = SmsSyncProcessor(
        notificationSource: notificationSource,
        settingsRepository: settingsRepo,
        mappingRepository: mappingRepo,
        pendingSmsRepository: pendingRepo,
        transactionRepository: txRepo,
        accountRepository: accountRepo,
        clock: () => fixedNow,
      );
      final SmsSyncCoordinator coordinator = SmsSyncCoordinator(
        notificationSource: notificationSource,
        settingsRepository: settingsRepo,
        mappingRepository: mappingRepo,
        pendingSmsRepository: pendingRepo,
        transactionRepository: txRepo,
        accountRepository: accountRepo,
        processor: processor,
        clock: () => fixedNow,
      );
      addTearDown(coordinator.dispose);

      final PendingSmsTransaction cloudPending = buildPending(
        id: 'psms_b42d_cloud',
        fingerprint: 'fp_b42d_cloud',
        parsingSource: SmsParsingSource.cloudLlm,
        templateId: SmsParsingSource.encodeCloudLlmModelMarker(
          'deepseek-v4.1-flash',
        ),
      );
      final PendingSmsTransaction missingProvPending = buildPending(
        id: 'psms_b42d_null',
        fingerprint: 'fp_b42d_null',
        parsingSource: null,
      );
      final PendingSmsTransaction tamperedMarkerPending = buildPending(
        id: 'psms_b42d_tampered',
        fingerprint: 'fp_b42d_tampered',
        parsingSource: SmsParsingSource.learnedTemplate,
        templateId: SmsParsingSource.encodeCloudLlmModelMarker(
          'deepseek-v4.1-flash',
        ),
      );
      final PendingSmsTransaction demoPending = buildPending(
        id: 'psms_b42d_demo',
        fingerprint: 'fp_b42d_demo',
        parsingSource: SmsParsingSource.openSenderDemo,
      );

      for (final PendingSmsTransaction item in <PendingSmsTransaction>[
        cloudPending,
        missingProvPending,
        tamperedMarkerPending,
        demoPending,
      ]) {
        await pendingRepo.insertIfAbsent(item);
        notificationSource.enqueueNativeActionForSync(
          NativePendingAction(
            pendingTxId: item.id,
            actionType: NativeSmsActionType.accept,
            notificationId: 200,
            createdAt: fixedNow,
          ),
        );
      }

      await processor.processPendingQueue(
        engineKind: SmsEngineKind.main,
        ownerToken: 'owner_b42d_block',
      );

      // None of the disallowed pending items may commit via native Accept.
      expect(await txRepo.getTransactions(), isEmpty);
      expect(
        (await accountRepo.getAccountById('acc_boc'))!.balanceMinor,
        10000000,
      );
      for (final String id in const <String>[
        'psms_b42d_cloud',
        'psms_b42d_null',
        'psms_b42d_tampered',
        'psms_b42d_demo',
      ]) {
        expect(
          (await pendingRepo.getById(id))!.status,
          PendingSmsStatus.pending,
          reason: '$id must stay pending for manual review',
        );
      }

      // Central repository boundary also blocks direct smsAccept / smsAuto bypasses for cloudLlm.
      final TransactionRecord bypassAttempt = TransactionRecord(
        id: 'txn_bypass_cloud',
        accountId: 'acc_boc',
        transactionType: TransactionDirection.debit,
        amountMinor: cloudPending.amountMinor,
        currency: 'LKR',
        bankName: cloudPending.bankName,
        description: cloudPending.description,
        category: TransactionCategory.bills,
        occurredAt: fixedNow,
        source: TransactionSource.smsAuto,
        pendingSmsId: cloudPending.id,
        smsDedupKey: cloudPending.exactFingerprint,
        parsingSource: SmsParsingSource.cloudLlm,
        templateId: cloudPending.templateId,
        createdAt: fixedNow,
        updatedAt: fixedNow,
      );
      expect(
        await txRepo.commitPendingSmsTransaction(
          pendingSmsId: cloudPending.id,
          targetStatus: PendingSmsStatus.autoRecorded,
          record: bypassAttempt,
        ),
        isFalse,
      );
      expect(
        await txRepo.commitPendingSmsTransaction(
          pendingSmsId: cloudPending.id,
          targetStatus: PendingSmsStatus.accepted,
          record: bypassAttempt.copyWith(source: TransactionSource.smsAccept),
        ),
        isFalse,
      );
      expect(await txRepo.getTransactions(), isEmpty);

      // Manual Review First confirmation through SmsSyncCoordinator MUST succeed cleanly.
      final Account bocAccount = (await accountRepo.getAccountById('acc_boc'))!;
      final bool manuallyConfirmed = await coordinator
          .confirmPendingTransaction(
            pending: cloudPending,
            account: bocAccount,
            transactionType: TransactionDirection.debit,
            amountMinor: cloudPending.amountMinor,
            description: cloudPending.description,
            category: TransactionCategory.bills,
            occurredAt: cloudPending.occurredAt,
          );
      expect(manuallyConfirmed, isTrue);
      expect(
        (await pendingRepo.getById(cloudPending.id))!.status,
        PendingSmsStatus.confirmed,
      );
      final List<TransactionRecord> ledger = await txRepo.getTransactions();
      expect(ledger, hasLength(1));
      expect(ledger.single.source, TransactionSource.smsReview);
      expect(ledger.single.parsingSource, SmsParsingSource.cloudLlm);
      expect(ledger.single.modelIdentifier, 'deepseek-v4.1-flash');
      expect(
        (await accountRepo.getAccountById('acc_boc'))!.balanceMinor,
        10000000 - cloudPending.amountMinor,
      );
    });

    test('preserves native Accept for deterministic and approved local template transactions and enforces Auto-Sync & quick-accept guards', () async {
      final InMemoryAccountRepository accountRepo = InMemoryAccountRepository(
        initialAccounts: const [
          Account(
            id: 'acc_boc',
            name: 'BOC Savings',
            subtitle: 'Savings •••• 9906',
            color: Color(0xFFF59E0B),
            balanceMinor: 10000000,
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
              minAutoSyncConfidence: 0.85,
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
                id: 'map_boc_9906',
                bankFormat: SmsBankFormat.bankOfCeylon.name,
                accountReferenceNormalized: 'XX9906',
                accountId: 'acc_boc',
                allowAutoSync: true,
                createdAt: fixedNow,
              ),
            ],
          );
      final FakeSmsNotificationSource notificationSource =
          FakeSmsNotificationSource();
      addTearDown(notificationSource.dispose);

      final SmsSyncProcessor processor = SmsSyncProcessor(
        notificationSource: notificationSource,
        settingsRepository: settingsRepo,
        mappingRepository: mappingRepo,
        pendingSmsRepository: pendingRepo,
        transactionRepository: txRepo,
        accountRepository: accountRepo,
        parser: const SmsTransactionParser(
          formatDetector: BankFormatDetector(
            allowLegacyUnverifiedSenders: true,
          ),
        ),
        clock: () => fixedNow,
      );

      final PendingSmsTransaction detPending = buildPending(
        id: 'psms_b42d_det',
        fingerprint: 'fp_b42d_det',
        parsingSource: SmsParsingSource.deterministic,
        amountMinor: 100000,
      );
      final PendingSmsTransaction learnedPending = buildPending(
        id: 'psms_b42d_learned',
        fingerprint: 'fp_b42d_learned',
        parsingSource: SmsParsingSource.learnedTemplate,
        templateId: 'tpl_boc_approved_1',
        templateVersion: 1,
        amountMinor: 150000,
      );

      await pendingRepo.insertIfAbsent(detPending);
      await pendingRepo.insertIfAbsent(learnedPending);
      notificationSource.enqueueNativeActionForSync(
        NativePendingAction(
          pendingTxId: detPending.id,
          actionType: NativeSmsActionType.accept,
          notificationId: 201,
          createdAt: fixedNow,
        ),
      );
      notificationSource.enqueueNativeActionForSync(
        NativePendingAction(
          pendingTxId: learnedPending.id,
          actionType: NativeSmsActionType.accept,
          notificationId: 202,
          createdAt: fixedNow,
        ),
      );

      final SmsSyncCycleResult cycle = await processor.processPendingQueue(
        engineKind: SmsEngineKind.main,
        ownerToken: 'owner_b42d_allow',
      );
      expect(cycle.nativeActionsProcessed, 2);

      expect(
        (await pendingRepo.getById(detPending.id))!.status,
        PendingSmsStatus.accepted,
      );
      expect(
        (await pendingRepo.getById(learnedPending.id))!.status,
        PendingSmsStatus.accepted,
      );

      final List<TransactionRecord> ledger = await txRepo.getTransactions();
      expect(ledger, hasLength(2));
      expect(
        ledger.where(
          (TransactionRecord t) =>
              t.pendingSmsId == detPending.id &&
              t.source == TransactionSource.smsAccept &&
              t.parsingSource == SmsParsingSource.deterministic,
        ),
        hasLength(1),
      );
      expect(
        ledger.where(
          (TransactionRecord t) =>
              t.pendingSmsId == learnedPending.id &&
              t.source == TransactionSource.smsAccept &&
              t.parsingSource == SmsParsingSource.learnedTemplate &&
              t.templateId == 'tpl_boc_approved_1',
        ),
        hasLength(1),
      );
      expect(
        (await accountRepo.getAccountById('acc_boc'))!.balanceMinor,
        10000000 - 100000 - 150000,
      );

      // Auto-Sync evaluator also rejects tampered llm: templateId even if parsingSource claims learnedTemplate.
      final SmsAutoSyncEligibilityResult tamperedAutoEval =
          const SmsAutoSyncEligibilityEvaluator().evaluate(
            settings: (await settingsRepo.getSettings()).copyWith(
              syncMode: SmsSyncMode.autoSync,
            ),
            parseSuccess: true,
            bankFormat: SmsBankFormat.bankOfCeylon,
            amountMinor: 150000,
            transactionType: SmsTransactionType.debit,
            confidence: 0.99,
            validation: SmsValidationResult(),
            isPossibleDuplicate: false,
            accountMatch: const SmsAccountMatcher().match(
              bankFormat: SmsBankFormat.bankOfCeylon,
              accountReference: 'XX9906',
              transactionCurrency: 'LKR',
              accounts: await accountRepo.getAccounts(),
              mappings: await mappingRepo.getMappings(),
            ),
            parsingSource: SmsParsingSource.learnedTemplate,
            templateId: SmsParsingSource.encodeCloudLlmModelMarker(
              'deepseek-v4.1-flash',
            ),
            learnedTemplateValidated: true,
            learnedTemplateSuccessCount: 10,
          );
      expect(tamperedAutoEval.isEligible, isFalse);
      expect(
        tamperedAutoEval.rejectionReasons,
        contains(SmsAutoSyncRejectionReason.cloudLlmRequiresReview),
      );
    });

    test('Drift SQLite persistence blocks malformed DB parsing_source and cloud_llm rows from automatic accept/auto-sync while allowing manual review', () async {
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
      final FakeSmsNotificationSource notificationSource =
          FakeSmsNotificationSource();
      addTearDown(notificationSource.dispose);

      await accountRepo.addAccount(
        const Account(
          id: 'acc_boc_drift',
          name: 'BOC Savings',
          color: Color(0xFFF59E0B),
          balanceMinor: 5000000,
          currency: Currency.lkr,
        ),
      );
      await settingsRepo.saveSettings(
        SmsSyncSettings(
          isEnabled: true,
          syncMode: SmsSyncMode.review,
          minAutoSyncConfidence: 0.85,
          bocEnabled: true,
          showPostRecordAlerts: false,
          rawSmsRetentionDays: 30,
          updatedAt: fixedNow,
        ),
      );

      // Insert a pending row and corrupt its parsing_source column directly in SQLite.
      final PendingSmsTransaction malformedRow = buildPending(
        id: 'psms_drift_malformed',
        fingerprint: 'fp_drift_malformed',
        parsingSource: SmsParsingSource.deterministic,
        matchedAccountId: 'acc_boc_drift',
      );
      await pendingRepo.insertIfAbsent(malformedRow);
      await db.customUpdate(
        "UPDATE pending_sms_transactions SET parsing_source = 'malformed_ai_v2' WHERE id = 'psms_drift_malformed'",
      );

      // 1. Native Accept via SmsSyncProcessor fails closed.
      final SmsSyncProcessor processor = SmsSyncProcessor(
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
          pendingTxId: malformedRow.id,
          actionType: NativeSmsActionType.accept,
          notificationId: 301,
          createdAt: fixedNow,
        ),
      );
      await processor.processPendingQueue(
        engineKind: SmsEngineKind.main,
        ownerToken: 'owner_drift_malformed',
      );
      expect(
        (await pendingRepo.getById(malformedRow.id))!.status,
        PendingSmsStatus.pending,
      );
      expect(await txRepo.getTransactions(), isEmpty);

      // 2. Direct DriftTransactionRepository.commitPendingSmsTransaction with accepted/autoRecorded also fails closed.
      final TransactionRecord attempt = TransactionRecord(
        id: 'txn_drift_malformed',
        accountId: 'acc_boc_drift',
        transactionType: TransactionDirection.debit,
        amountMinor: malformedRow.amountMinor,
        currency: 'LKR',
        bankName: malformedRow.bankName,
        description: malformedRow.description,
        category: TransactionCategory.bills,
        occurredAt: fixedNow,
        source: TransactionSource.smsAccept,
        pendingSmsId: malformedRow.id,
        smsDedupKey: malformedRow.exactFingerprint,
        createdAt: fixedNow,
        updatedAt: fixedNow,
      );
      expect(
        await txRepo.commitPendingSmsTransaction(
          pendingSmsId: malformedRow.id,
          targetStatus: PendingSmsStatus.accepted,
          record: attempt,
        ),
        isFalse,
      );
      expect(
        await txRepo.commitPendingSmsTransaction(
          pendingSmsId: malformedRow.id,
          targetStatus: PendingSmsStatus.autoRecorded,
          record: attempt.copyWith(source: TransactionSource.smsAuto),
        ),
        isFalse,
      );

      // 3. Manual review confirmation (PendingSmsStatus.confirmed + TransactionSource.smsReview) still works!
      expect(
        await txRepo.commitPendingSmsTransaction(
          pendingSmsId: malformedRow.id,
          targetStatus: PendingSmsStatus.confirmed,
          record: attempt.copyWith(source: TransactionSource.smsReview),
        ),
        isTrue,
      );
      expect(
        (await pendingRepo.getById(malformedRow.id))!.status,
        PendingSmsStatus.confirmed,
      );
      expect(
        (await accountRepo.getAccountById('acc_boc_drift'))!.balanceMinor,
        5000000 - malformedRow.amountMinor,
      );
    });
  });

  group('Phase B4.3A — Multi-Example Local SMS Template Learning', () {
    PendingSmsTransaction buildConfirmedCloudPending({
      required String id,
      required String fingerprint,
      required String sender,
      required SmsBankFormat bankFormat,
      required String body,
      required int amountMinor,
      required String description,
      required DateTime occurredAt,
      String? accountReference = 'XX9906',
      int? availableBalanceMinor,
      PendingSmsStatus status = PendingSmsStatus.confirmed,
      SmsParsingSource parsingSource = SmsParsingSource.cloudLlm,
    }) {
      return PendingSmsTransaction(
        id: id,
        exactFingerprint: fingerprint,
        notificationKey: 'nk_$id',
        sender: sender,
        bankFormat: bankFormat.name,
        bankName: bankFormat.bankName,
        transactionType: 'debit',
        amountMinor: amountMinor,
        currency: 'LKR',
        accountReference: accountReference,
        availableBalanceMinor: availableBalanceMinor,
        description: description,
        occurredAt: occurredAt,
        rawSms: body,
        confidence: 0.82,
        status: status,
        parsingSource: parsingSource,
        templateId: SmsParsingSource.encodeCloudLlmModelMarker(
          'deepseek-v4.1-flash',
        ),
        notificationReceivedAt: occurredAt.add(const Duration(minutes: 1)),
        createdAt: occurredAt.add(const Duration(minutes: 1)),
      );
    }

    TransactionRecord buildManualRecord(
      PendingSmsTransaction pending, {
      TransactionSource source = TransactionSource.smsReview,
    }) {
      return TransactionRecord(
        id: 'txn_${pending.id}',
        accountId: 'acc_boc',
        transactionType: TransactionDirection.fromDbValue(
          pending.transactionType,
        ),
        amountMinor: pending.amountMinor,
        currency: pending.currency,
        bankName: pending.bankName,
        accountReference: pending.accountReference,
        availableBalanceMinor: pending.availableBalanceMinor,
        description: pending.description,
        category: TransactionCategory.bills,
        occurredAt: pending.occurredAt,
        source: source,
        pendingSmsId: pending.id,
        smsDedupKey: pending.exactFingerprint,
        parsingSource: pending.parsingSource,
        templateId: pending.templateId,
        notificationReceivedAt: pending.notificationReceivedAt,
        createdAt: pending.createdAt,
        updatedAt: pending.createdAt,
      );
    }

    test('reproduces duplicateExists audit bug fix: accumulates two independently confirmed Cloud LLM SMS, prevents duplicate counting, stays inactive until explicit approval, and parses live SMS after approval', () async {
      final TrustedBankSenderRegistry verifiedRegistry =
          buildSyntheticSevenBankRegistry();
      final BankFormatDetector strictVerifiedDetector = BankFormatDetector(
        senderRegistry: verifiedRegistry,
        isReleaseBuild: true,
      );
      final InMemoryLearnedSmsTemplateRepository templateRepo =
          InMemoryLearnedSmsTemplateRepository();
      DateTime fakeNow = fixedNow;

      final SmsTemplateLifecycleService lifecycle = SmsTemplateLifecycleService(
        templateRepository: templateRepo,
        senderRegistry: verifiedRegistry,
        validator: SmsTemplateValidator(
          senderRegistry: verifiedRegistry,
          formatDetector: strictVerifiedDetector,
          clock: () => fakeNow,
        ),
        clock: () => fakeNow,
      );
      final ReviewedLlmTemplateLearner learner = ReviewedLlmTemplateLearner(
        templateRepository: templateRepo,
        senderRegistry: verifiedRegistry,
        formatDetector: strictVerifiedDetector,
        lifecycleService: lifecycle,
        clock: () => fakeNow,
      );

      const String sms1 =
          'BOC Alert: Wallet Debit of LKR 1,250.50 on A/C XX9906 at Kandy Baker on 10/12/2026 14:05 Avl Bal LKR 50,000.00';
      const String sms2 =
          'BOC Alert: Wallet Debit of LKR 3,400.00 on A/C XX9906 at Colombo Mart on 11/12/2026 09:30 Avl Bal LKR 46,600.00';
      const String sms3 =
          'BOC Alert: Wallet Debit of LKR 2,100.00 on A/C XX9906 at Galle Cafe on 12/12/2026 11:15 Avl Bal LKR 44,500.00';

      // 1. First reviewed SMS creates a candidate with 1 verified example (approval still blocked).
      final PendingSmsTransaction p1 = buildConfirmedCloudPending(
        id: 'p_b43a_1',
        fingerprint: 'fp_b43a_1',
        sender: SyntheticTestSenders.boc,
        bankFormat: SmsBankFormat.bankOfCeylon,
        body: sms1,
        amountMinor: 125050,
        description: 'Kandy Baker',
        availableBalanceMinor: 5000000,
        occurredAt: DateTime(2026, 12, 10, 14, 5),
      );
      final ReviewedTemplateLearningResult res1 = await learner
          .learnFromReviewedPending(
            reviewedPending: p1,
            confirmedRecord: buildManualRecord(p1),
          );
      expect(res1.status, ReviewedTemplateLearningStatus.candidateCreated);
      expect(res1.template, isNotNull);
      final String candidateId = res1.template!.id;
      expect(
        res1.template!.lifecycleStatus,
        LearnedTemplateLifecycleStatus.candidate,
      );
      expect(res1.template!.approvedAt, isNull);
      final LearnedTemplateSpec spec1 = LearnedTemplateSpec.tryFromJsonString(
        res1.template!.extractionSpecJson,
      )!;
      expect(spec1.validationSummary!.positivePassedCount, 1);
      expect(spec1.validationSummary!.isValid, isFalse);
      expect(spec1.verifiedPositiveExampleFingerprints, hasLength(1));
      expect(lifecycle.checkApprovalBlockReason(res1.template!), isNotNull);
      // No raw SMS PII persisted inside extractionSpecJson.
      expect(res1.template!.extractionSpecJson, isNot(contains('Kandy Baker')));
      expect(res1.template!.extractionSpecJson, isNot(contains('XX9906')));
      expect(res1.template!.extractionSpecJson, isNot(contains('1,250.50')));

      // 2. Duplicate checks: re-submitting the SAME SMS (even with whitespace change & new fingerprint)
      // or the SAME exactFingerprint CANNOT be counted twice.
      fakeNow = fakeNow.add(const Duration(minutes: 5));
      final PendingSmsTransaction sameBodyDifferentFp =
          buildConfirmedCloudPending(
            id: 'p_b43a_1_dup_body',
            fingerprint: 'fp_b43a_1_other',
            sender: SyntheticTestSenders.boc,
            bankFormat: SmsBankFormat.bankOfCeylon,
            body: '  $sms1  ',
            amountMinor: 125050,
            description: 'Kandy Baker',
            availableBalanceMinor: 5000000,
            occurredAt: DateTime(2026, 12, 10, 14, 5),
          );
      final ReviewedTemplateLearningResult dupBodyRes = await learner
          .learnFromReviewedPending(
            reviewedPending: sameBodyDifferentFp,
            confirmedRecord: buildManualRecord(sameBodyDifferentFp),
          );
      expect(dupBodyRes.status, ReviewedTemplateLearningStatus.duplicateExists);

      final PendingSmsTransaction sameFpDifferentBody =
          buildConfirmedCloudPending(
            id: 'p_b43a_1_dup_fp',
            fingerprint: 'fp_b43a_1',
            sender: SyntheticTestSenders.boc,
            bankFormat: SmsBankFormat.bankOfCeylon,
            body: sms2,
            amountMinor: 340000,
            description: 'Colombo Mart',
            availableBalanceMinor: 4660000,
            occurredAt: DateTime(2026, 12, 11, 9, 30),
          );
      final ReviewedTemplateLearningResult dupFpRes = await learner
          .learnFromReviewedPending(
            reviewedPending: sameFpDifferentBody,
            confirmedRecord: buildManualRecord(sameFpDifferentBody),
          );
      expect(dupFpRes.status, ReviewedTemplateLearningStatus.duplicateExists);

      final LearnedSmsTemplate afterDups = (await templateRepo.getById(
        candidateId,
      ))!;
      final LearnedTemplateSpec specAfterDups =
          LearnedTemplateSpec.tryFromJsonString(afterDups.extractionSpecJson)!;
      expect(specAfterDups.validationSummary!.positivePassedCount, 1);
      expect(specAfterDups.verifiedPositiveExampleFingerprints, hasLength(1));
      expect(lifecycle.checkApprovalBlockReason(afterDups), isNotNull);

      // Direct validator also refuses to count identical SMS twice in one call.
      final TemplateValidationReport dupBatchReport = lifecycle.validator
          .validate(
            template: afterDups,
            examples: [
              TemplateValidationExample.positive(
                sender: SyntheticTestSenders.boc,
                body: sms1,
                expectedDirection: SmsTransactionType.debit,
                expectedAmountMinor: 125050,
                expectedCurrency: 'LKR',
                expectedAccountReference: 'XX9906',
                expectedDescription: 'Kandy Baker',
                expectedAvailableBalanceMinor: 5000000,
                expectedOccurredAt: DateTime(2026, 12, 10, 14, 5),
              ),
              TemplateValidationExample.positive(
                sender: SyntheticTestSenders.boc,
                body: sms1,
                expectedDirection: SmsTransactionType.debit,
                expectedAmountMinor: 125050,
                expectedCurrency: 'LKR',
                expectedAccountReference: 'XX9906',
                expectedDescription: 'Kandy Baker',
                expectedAvailableBalanceMinor: 5000000,
                expectedOccurredAt: DateTime(2026, 12, 10, 14, 5),
              ),
            ],
          );
      expect(dupBatchReport.positivePassedCount, 1);
      expect(dupBatchReport.isValid, isFalse);

      // 3. Move candidate to pendingApproval to verify accumulation preserves pendingApproval state too.
      await lifecycle.submitForApproval(candidateId);
      expect(
        (await templateRepo.getById(candidateId))!.lifecycleStatus,
        LearnedTemplateLifecycleStatus.pendingApproval,
      );

      // 4. Second independently confirmed matching SMS appends example #2 and revalidates.
      fakeNow = fakeNow.add(const Duration(hours: 2));
      final PendingSmsTransaction p2 = buildConfirmedCloudPending(
        id: 'p_b43a_2',
        fingerprint: 'fp_b43a_2',
        sender: SyntheticTestSenders.boc,
        bankFormat: SmsBankFormat.bankOfCeylon,
        body: sms2,
        amountMinor: 340000,
        description: 'Colombo Mart',
        availableBalanceMinor: 4660000,
        occurredAt: DateTime(2026, 12, 11, 9, 30),
      );
      final ReviewedTemplateLearningResult res2 = await learner
          .learnFromReviewedPending(
            reviewedPending: p2,
            confirmedRecord: buildManualRecord(p2),
          );
      expect(res2.status, ReviewedTemplateLearningStatus.candidateUpdated);
      expect(res2.template!.id, candidateId);
      expect(await templateRepo.getTemplates(), hasLength(1));

      // Still NEVER automatically active — lifecycle state preserved as pendingApproval.
      expect(
        res2.template!.lifecycleStatus,
        LearnedTemplateLifecycleStatus.pendingApproval,
      );
      expect(res2.template!.approvedAt, isNull);
      expect(
        await templateRepo.getActiveTemplatesForBank(
          SmsBankFormat.bankOfCeylon.name,
        ),
        isEmpty,
      );

      final LearnedTemplateSpec spec2 = LearnedTemplateSpec.tryFromJsonString(
        res2.template!.extractionSpecJson,
      )!;
      expect(spec2.validationSummary!.positivePassedCount, 2);
      expect(spec2.validationSummary!.failedCount, 0);
      expect(spec2.validationSummary!.isValid, isTrue);
      expect(spec2.verifiedPositiveExampleFingerprints, hasLength(2));
      expect(spec2.verifiedSourceSmsFingerprints, hasLength(2));
      expect(
        res2.template!.extractionSpecJson,
        isNot(contains('Colombo Mart')),
      );
      expect(res2.template!.extractionSpecJson, isNot(contains('3,400.00')));

      // Now eligible for explicit user approval!
      expect(lifecycle.checkApprovalBlockReason(res2.template!), isNull);

      // 5. Explicit user approval activates the candidate, enabling live local parsing.
      final TemplateLifecycleMutationResult approved = await lifecycle
          .approveAndActivate(templateId: candidateId);
      expect(approved.succeeded, isTrue);
      expect(
        approved.template!.lifecycleStatus,
        LearnedTemplateLifecycleStatus.active,
      );
      expect(approved.template!.approvedAt, isNotNull);

      final RepositoryLocalSmsTemplateMatcher matcher =
          RepositoryLocalSmsTemplateMatcher(
            templateRepository: templateRepo,
            lifecycleService: lifecycle,
          );
      final PreprocessedSms pre3 = const SmsPreprocessor().preprocess(
        sender: SyntheticTestSenders.boc,
        body: sms3,
      );
      final SmsParseResult? liveRes = await matcher.tryParse(
        notification: IncomingSmsNotification(
          notificationKey: 'nk_b43a_live_3',
          packageName: 'com.google.android.apps.messaging',
          sender: SyntheticTestSenders.boc,
          body: sms3,
          receivedAt: fakeNow,
        ),
        preprocessed: pre3,
        senderMatch: verifiedRegistry.resolveSender(SyntheticTestSenders.boc),
        detection: strictVerifiedDetector.detect(
          sender: SyntheticTestSenders.boc,
          message: pre3.normalizedBody,
        ),
      );
      expect(liveRes, isNotNull);
      expect(liveRes!.isSuccess, isTrue);
      expect(liveRes.transaction!.amountMinor, 210000);
      expect(liveRes.transaction!.description, 'Galle Cafe');
      expect(
        liveRes.transaction!.parsingSource,
        SmsParsingSource.learnedTemplate,
      );
    });

    test('rejects invalid/adversarial examples, isolates banks, protects active/suspended/retired templates, and blocks untrusted or unconfirmed items', () async {
      final TrustedBankSenderRegistry verifiedRegistry =
          buildSyntheticSevenBankRegistry(includeLegacyBocAlias: true);
      final BankFormatDetector strictReleaseDetector = BankFormatDetector(
        senderRegistry: verifiedRegistry,
        isReleaseBuild: true,
      );
      final InMemoryLearnedSmsTemplateRepository templateRepo =
          InMemoryLearnedSmsTemplateRepository();
      DateTime fakeNow = fixedNow;

      final SmsTemplateLifecycleService lifecycle = SmsTemplateLifecycleService(
        templateRepository: templateRepo,
        senderRegistry: verifiedRegistry,
        validator: SmsTemplateValidator(
          senderRegistry: verifiedRegistry,
          formatDetector: strictReleaseDetector,
          clock: () => fakeNow,
        ),
        clock: () => fakeNow,
      );
      final ReviewedLlmTemplateLearner learner = ReviewedLlmTemplateLearner(
        templateRepository: templateRepo,
        senderRegistry: verifiedRegistry,
        formatDetector: strictReleaseDetector,
        lifecycleService: lifecycle,
        clock: () => fakeNow,
      );

      const String sharedAlert1 =
          'Wallet Alert: Debit of LKR 1,500.00 on A/C XX9906 at Shop One on 10/12/2026 10:00';
      const String sharedAlert2 =
          'Wallet Alert: Debit of LKR 2,500.00 on A/C XX9906 at Shop Two on 11/12/2026 11:00';

      // 1. Unconfirmed (pending, dismissed, accepted, autoRecorded) and non-smsReview records blocked.
      for (final PendingSmsStatus badStatus in const <PendingSmsStatus>[
        PendingSmsStatus.pending,
        PendingSmsStatus.dismissed,
        PendingSmsStatus.accepted,
        PendingSmsStatus.autoRecorded,
      ]) {
        final PendingSmsTransaction pBadStatus = buildConfirmedCloudPending(
          id: 'p_bad_status_${badStatus.name}',
          fingerprint: 'fp_bad_status_${badStatus.name}',
          sender: SyntheticTestSenders.boc,
          bankFormat: SmsBankFormat.bankOfCeylon,
          body: sharedAlert1,
          amountMinor: 150000,
          description: 'Shop One',
          occurredAt: DateTime(2026, 12, 10, 10, 0),
          status: badStatus,
        );
        final ReviewedTemplateLearningResult res = await learner
            .learnFromReviewedPending(reviewedPending: pBadStatus);
        expect(
          res.status,
          ReviewedTemplateLearningStatus.ineligibleNotReviewed,
          reason: badStatus.name,
        );
      }

      final PendingSmsTransaction pAutoSource = buildConfirmedCloudPending(
        id: 'p_auto_src',
        fingerprint: 'fp_auto_src',
        sender: SyntheticTestSenders.boc,
        bankFormat: SmsBankFormat.bankOfCeylon,
        body: sharedAlert1,
        amountMinor: 150000,
        description: 'Shop One',
        occurredAt: DateTime(2026, 12, 10, 10, 0),
      );
      expect(
        (await learner.learnFromReviewedPending(
          reviewedPending: pAutoSource,
          confirmedRecord: buildManualRecord(
            pAutoSource,
            source: TransactionSource.smsAuto,
          ),
        )).status,
        ReviewedTemplateLearningStatus.ineligibleNotReviewed,
      );

      // 2. Untrusted, legacy-blocked, and conflicting senders cannot contribute.
      for (final String badSender in <String>[
        '+94771234567',
        'UNKNOWN_BANK',
        SyntheticTestSenders.bocLegacy,
      ]) {
        final PendingSmsTransaction pBadSender = buildConfirmedCloudPending(
          id: 'p_bad_sender_${badSender.hashCode}',
          fingerprint: 'fp_bad_sender_${badSender.hashCode}',
          sender: badSender,
          bankFormat: SmsBankFormat.bankOfCeylon,
          body: sharedAlert1,
          amountMinor: 150000,
          description: 'Shop One',
          occurredAt: DateTime(2026, 12, 10, 10, 0),
        );
        expect(
          (await learner.learnFromReviewedPending(
            reviewedPending: pBadSender,
            confirmedRecord: buildManualRecord(pBadSender),
          )).status,
          ReviewedTemplateLearningStatus.rejected,
          reason: badSender,
        );
      }
      expect(await templateRepo.getTemplates(), isEmpty);

      // 3. Bank isolation: BOC example #1 + COMB example #2 with identical wording MUST NOT share candidates!
      final PendingSmsTransaction bocEx1 = buildConfirmedCloudPending(
        id: 'p_iso_boc_1',
        fingerprint: 'fp_iso_boc_1',
        sender: SyntheticTestSenders.boc,
        bankFormat: SmsBankFormat.bankOfCeylon,
        body: sharedAlert1,
        amountMinor: 150000,
        description: 'Shop One',
        occurredAt: DateTime(2026, 12, 10, 10, 0),
      );
      final ReviewedTemplateLearningResult bocCreated = await learner
          .learnFromReviewedPending(
            reviewedPending: bocEx1,
            confirmedRecord: buildManualRecord(bocEx1),
          );
      expect(
        bocCreated.status,
        ReviewedTemplateLearningStatus.candidateCreated,
      );

      final PendingSmsTransaction combEx1 = buildConfirmedCloudPending(
        id: 'p_iso_comb_1',
        fingerprint: 'fp_iso_comb_1',
        sender: SyntheticTestSenders.comb,
        bankFormat: SmsBankFormat.commercialBankOfCeylon,
        body: sharedAlert2,
        amountMinor: 250000,
        description: 'Shop Two',
        occurredAt: DateTime(2026, 12, 11, 11, 0),
      );
      final ReviewedTemplateLearningResult combCreated = await learner
          .learnFromReviewedPending(
            reviewedPending: combEx1,
            confirmedRecord: buildManualRecord(combEx1),
          );
      expect(
        combCreated.status,
        ReviewedTemplateLearningStatus.candidateCreated,
      );
      expect(combCreated.template!.id, isNot(bocCreated.template!.id));
      expect(
        combCreated.template!.bankFormat,
        SmsBankFormat.commercialBankOfCeylon.name,
      );
      // Neither candidate reached 2 positive examples by borrowing from the other bank.
      expect(
        lifecycle.checkApprovalBlockReason(bocCreated.template!),
        isNotNull,
      );
      expect(
        lifecycle.checkApprovalBlockReason(combCreated.template!),
        isNotNull,
      );

      // 4. Invalid / adversarial examples cannot make a candidate approvable.
      final PendingSmsTransaction otpAttempt = buildConfirmedCloudPending(
        id: 'p_otp_attempt',
        fingerprint: 'fp_otp_attempt',
        sender: SyntheticTestSenders.boc,
        bankFormat: SmsBankFormat.bankOfCeylon,
        body: 'Your OTP is 482910 for LKR 2,500.00 payment. Do not share.',
        amountMinor: 250000,
        description: 'OTP',
        occurredAt: DateTime(2026, 12, 11, 11, 0),
      );
      expect(
        (await learner.learnFromReviewedPending(
          reviewedPending: otpAttempt,
          confirmedRecord: buildManualRecord(otpAttempt),
        )).status,
        ReviewedTemplateLearningStatus.rejected,
      );

      // Mismatched amount (user confirmed 9999.00 while SMS says 2,500.00) fails validation!
      final PendingSmsTransaction mismatchEx = buildConfirmedCloudPending(
        id: 'p_mismatch_boc',
        fingerprint: 'fp_mismatch_boc',
        sender: SyntheticTestSenders.boc,
        bankFormat: SmsBankFormat.bankOfCeylon,
        body: sharedAlert2,
        amountMinor: 999900,
        description: 'Shop Two',
        occurredAt: DateTime(2026, 12, 11, 11, 0),
      );
      final ReviewedTemplateLearningResult mismatchRes = await learner
          .learnFromReviewedPending(
            reviewedPending: mismatchEx,
            confirmedRecord: buildManualRecord(mismatchEx),
          );
      expect(mismatchRes.status, ReviewedTemplateLearningStatus.rejected);
      final LearnedSmsTemplate bocAfterMismatch = (await templateRepo.getById(
        bocCreated.template!.id,
      ))!;
      expect(lifecycle.checkApprovalBlockReason(bocAfterMismatch), isNotNull);

      // 5. Valid 2nd BOC example makes BOC approvable; approve -> active template MUST NOT be overwritten!
      final PendingSmsTransaction bocEx2 = buildConfirmedCloudPending(
        id: 'p_iso_boc_2',
        fingerprint: 'fp_iso_boc_2',
        sender: SyntheticTestSenders.boc,
        bankFormat: SmsBankFormat.bankOfCeylon,
        body: sharedAlert2,
        amountMinor: 250000,
        description: 'Shop Two',
        occurredAt: DateTime(2026, 12, 11, 11, 0),
      );
      final ReviewedTemplateLearningResult bocUpdated = await learner
          .learnFromReviewedPending(
            reviewedPending: bocEx2,
            confirmedRecord: buildManualRecord(bocEx2),
          );
      expect(
        bocUpdated.status,
        ReviewedTemplateLearningStatus.candidateUpdated,
      );
      expect(lifecycle.checkApprovalBlockReason(bocUpdated.template!), isNull);

      final TemplateLifecycleMutationResult bocApproved = await lifecycle
          .approveAndActivate(templateId: bocUpdated.template!.id);
      expect(bocApproved.succeeded, isTrue);
      final String activeSpecSnapshot =
          bocApproved.template!.extractionSpecJson;
      final DateTime activeUpdatedAtSnapshot = bocApproved.template!.updatedAt;

      fakeNow = fakeNow.add(const Duration(hours: 3));
      const String sharedAlert3 =
          'Wallet Alert: Debit of LKR 3,500.00 on A/C XX9906 at Shop Three on 12/12/2026 12:00';
      final PendingSmsTransaction bocEx3 = buildConfirmedCloudPending(
        id: 'p_iso_boc_3',
        fingerprint: 'fp_iso_boc_3',
        sender: SyntheticTestSenders.boc,
        bankFormat: SmsBankFormat.bankOfCeylon,
        body: sharedAlert3,
        amountMinor: 350000,
        description: 'Shop Three',
        occurredAt: DateTime(2026, 12, 12, 12, 0),
      );
      final ReviewedTemplateLearningResult activeUntouched = await learner
          .learnFromReviewedPending(
            reviewedPending: bocEx3,
            confirmedRecord: buildManualRecord(bocEx3),
          );
      expect(
        activeUntouched.status,
        ReviewedTemplateLearningStatus.duplicateExists,
      );
      final LearnedSmsTemplate activeAfter = (await templateRepo.getById(
        bocApproved.template!.id,
      ))!;
      expect(
        activeAfter.lifecycleStatus,
        LearnedTemplateLifecycleStatus.active,
      );
      expect(activeAfter.extractionSpecJson, activeSpecSnapshot);
      expect(activeAfter.updatedAt, activeUpdatedAtSnapshot);

      // Direct validateTemplate also refuses to overwrite active/suspended/retired templates.
      expect(
        (await lifecycle.validateTemplate(
          templateId: activeAfter.id,
          examples: const [],
        )).succeeded,
        isFalse,
      );

      // 6. Active v1 stays untouched while an explicit superseding candidate v2 accumulates examples.
      final SmsCandidateTemplateGenerator directGen =
          SmsCandidateTemplateGenerator(
            templateRepository: templateRepo,
            senderRegistry: verifiedRegistry,
            formatDetector: strictReleaseDetector,
            clock: () => fakeNow,
          );
      final CandidateGenerationResult v2Gen = await directGen.generateAndSave(
        supersedesTemplateId: activeAfter.id,
        examples: [
          CandidateSmsExample(
            sender: SyntheticTestSenders.boc,
            body: sharedAlert1,
            receivedAt: fakeNow,
            reviewedTransaction: ParsedSmsTransaction(
              id: 'rev_v2_1',
              transactionType: SmsTransactionType.debit,
              amount: 1500.0,
              amountMinor: 150000,
              currency: 'LKR',
              bankName: SmsBankFormat.bankOfCeylon.bankName,
              bankFormat: SmsBankFormat.bankOfCeylon,
              accountReference: 'XX9906',
              description: 'Shop One',
              occurredAt: DateTime(2026, 12, 10, 10, 0),
              rawSms: sharedAlert1,
              confidence: 0.9,
            ),
          ),
        ],
      );
      expect(v2Gen.status, CandidateGenerationStatus.created);
      expect(v2Gen.template!.templateVersion, 2);

      // New reviewed SMS updates candidate v2 (not active v1!), leaving active v1 intact.
      final ReviewedTemplateLearningResult v2Add = await learner
          .learnFromReviewedPending(
            reviewedPending: bocEx3,
            confirmedRecord: buildManualRecord(bocEx3),
          );
      expect(v2Add.status, ReviewedTemplateLearningStatus.candidateUpdated);
      expect(v2Add.template!.id, v2Gen.template!.id);
      final LearnedSmsTemplate activeStillIntact = (await templateRepo.getById(
        activeAfter.id,
      ))!;
      expect(
        activeStillIntact.lifecycleStatus,
        LearnedTemplateLifecycleStatus.active,
      );
      expect(activeStillIntact.extractionSpecJson, activeSpecSnapshot);

      // 7. Rejected / suspended / retired templates preserve their lifecycle restrictions.
      await lifecycle.rejectCandidate(v2Gen.template!.id);
      expect(
        (await templateRepo.getById(v2Gen.template!.id))!.lifecycleStatus,
        LearnedTemplateLifecycleStatus.retired,
      );
      await lifecycle.suspendTemplate(
        templateId: activeAfter.id,
        reason: 'Manual test suspend',
      );
      expect(
        (await templateRepo.getById(activeAfter.id))!.lifecycleStatus,
        LearnedTemplateLifecycleStatus.suspended,
      );
      // Suspended v1 cannot be mutated by validateTemplate.
      expect(
        (await lifecycle.validateTemplate(
          templateId: activeAfter.id,
          examples: const [],
        )).succeeded,
        isFalse,
      );
      // Subsequent reviewed SMS creates a fresh v3 candidate and accumulates v3 without reviving suspended v1 or retired v2!
      final PendingSmsTransaction bocV3Ex1 = buildConfirmedCloudPending(
        id: 'p_v3_1',
        fingerprint: 'fp_v3_1',
        sender: SyntheticTestSenders.boc,
        bankFormat: SmsBankFormat.bankOfCeylon,
        body: sharedAlert1,
        amountMinor: 150000,
        description: 'Shop One',
        occurredAt: DateTime(2026, 12, 10, 10, 0),
      );
      final PendingSmsTransaction bocV3Ex2 = buildConfirmedCloudPending(
        id: 'p_v3_2',
        fingerprint: 'fp_v3_2',
        sender: SyntheticTestSenders.boc,
        bankFormat: SmsBankFormat.bankOfCeylon,
        body: sharedAlert2,
        amountMinor: 250000,
        description: 'Shop Two',
        occurredAt: DateTime(2026, 12, 11, 11, 0),
      );
      final ReviewedTemplateLearningResult v3Create = await learner
          .learnFromReviewedPending(
            reviewedPending: bocV3Ex1,
            confirmedRecord: buildManualRecord(bocV3Ex1),
          );
      expect(v3Create.status, ReviewedTemplateLearningStatus.candidateCreated);
      expect(v3Create.template!.templateVersion, 3);
      final ReviewedTemplateLearningResult v3Update = await learner
          .learnFromReviewedPending(
            reviewedPending: bocV3Ex2,
            confirmedRecord: buildManualRecord(bocV3Ex2),
          );
      expect(v3Update.status, ReviewedTemplateLearningStatus.candidateUpdated);
      expect(v3Update.template!.id, v3Create.template!.id);
      expect(lifecycle.checkApprovalBlockReason(v3Update.template!), isNull);
      // Earlier suspended v1 and retired v2 remained untouched!
      expect(
        (await templateRepo.getById(activeAfter.id))!.lifecycleStatus,
        LearnedTemplateLifecycleStatus.suspended,
      );
      expect(
        (await templateRepo.getById(v2Gen.template!.id))!.lifecycleStatus,
        LearnedTemplateLifecycleStatus.retired,
      );
    });
  });
}
