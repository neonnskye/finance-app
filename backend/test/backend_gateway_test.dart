import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dhare_sms_backend/dhare_sms_backend.dart';
import 'package:test/test.dart';

class _FakeNaraRouterTransport implements NaraRouterTransport {
  final List<
    ({Uri uri, Map<String, String> headers, Map<String, Object?> body})
  >
  calls =
      <({Uri uri, Map<String, String> headers, Map<String, Object?> body})>[];
  final List<Future<RawHttpResponse> Function()> queue =
      <Future<RawHttpResponse> Function()>[];

  @override
  Future<RawHttpResponse> postJson({
    required Uri uri,
    required Map<String, String> headers,
    required Map<String, Object?> body,
    required Duration timeout,
  }) async {
    calls.add((uri: uri, headers: headers, body: body));
    if (queue.isEmpty) {
      throw StateError('No queued transport response');
    }
    return queue.removeAt(0)();
  }
}

Map<String, Object?> _validPayloadJson({
  String redactedBody = 'BOC Alert: Wallet Debit of LKR 1,250.50 on A/C <ACCOUNT_REF> at Kandy Baker on 2026-12-10 14:05',
  String idempotencyKey = 'idem_key_001',
  String? requestedModel,
}) {
  return <String, Object?>{
    'idempotency_key': idempotencyKey,
    'redacted_body': redactedBody,
    'sanitized_sender': 'BOC',
    'trusted_bank_format': 'bankOfCeylon',
    'notification_timestamp_iso': '2026-12-10T14:07:00Z',
    'expected_currency_hint': 'LKR',
    if (requestedModel != null) 'requested_model': requestedModel,
  };
}

String _openAiSuccessEnvelope(
  Map<String, Object?> extraction, {
  int promptTokens = 120,
  int completionTokens = 65,
}) {
  return jsonEncode(<String, Object?>{
    'id': 'chatcmpl_test_1',
    'choices': <Map<String, Object?>>[
      <String, Object?>{
        'index': 0,
        'message': <String, Object?>{
          'role': 'assistant',
          'content': jsonEncode(extraction),
        },
      },
    ],
    'usage': <String, int>{
      'prompt_tokens': promptTokens,
      'completion_tokens': completionTokens,
      'total_tokens': promptTokens + completionTokens,
    },
  });
}

Map<String, Object?> _validExtractionMap() => <String, Object?>{
  'transaction_type': 'debit',
  'amount': 1250.50,
  'currency': 'LKR',
  'account_reference': '<ACCOUNT_REF>',
  'description': 'Kandy Baker',
  'available_balance': 48500.00,
  'transaction_date': '2026-12-10',
  'transaction_time': '14:05',
  'extraction_confidence': 0.91,
  'missing_fields': <String>[],
  'ambiguity_notes': null,
};

Future<({int statusCode, Map<String, Object?> json})> _postLocalBackend({
  required int port,
  required Map<String, Object?> body,
  String? bearerToken,
}) async {
  final HttpClient client = HttpClient();
  try {
    final HttpClientRequest req = await client.post(
      '127.0.0.1',
      port,
      '/v1/sms/interpret',
    );
    req.headers.contentType = ContentType.json;
    if (bearerToken != null) {
      req.headers.set('Authorization', 'Bearer $bearerToken');
    }
    req.add(utf8.encode(jsonEncode(body)));
    final HttpClientResponse res = await req.close();
    final String text = await utf8.decoder.bind(res).join();
    return (
      statusCode: res.statusCode,
      json: jsonDecode(text) as Map<String, Object?>,
    );
  } finally {
    client.close(force: true);
  }
}

void main() {
  group('BackendConfig', () {
    test('reads environment configuration cleanly without hardcoded keys', () {
      final BackendConfig emptyCfg = BackendConfig.fromEnvironment(
        const <String, String>{},
      );
      expect(emptyCfg.hasNaraRouterCredentials, isFalse);
      expect(emptyCfg.naraRouterBaseUrl, 'https://router.bynara.id/v1');

      final BackendConfig cfg = BackendConfig.fromEnvironment(
        const <String, String>{
          'NARAROUTER_API_KEY': 'sk-test-secret',
          'NARAROUTER_MODEL': 'anthropic/claude-haiku-4-5',
          'NARAROUTER_ALLOWED_MODELS':
              'deepseek/deepseek-chat,anthropic/claude-haiku-4-5',
          'NARAROUTER_MAX_RETRIES': '3',
          'NARAROUTER_MAX_INPUT_CHARS': '500',
        },
      );
      expect(cfg.hasNaraRouterCredentials, isTrue);
      expect(cfg.resolveModel(null), 'anthropic/claude-haiku-4-5');
      expect(
        cfg.resolveModel('deepseek/deepseek-chat'),
        'deepseek/deepseek-chat',
      );
      expect(
        () => cfg.resolveModel('unlisted/model'),
        throwsA(isA<FormatException>()),
      );
    });
  });

  group('NaraRouterGateway', () {
    test(
      'sends valid OpenAI-compatible Bearer request and parses token usage',
      () async {
        final _FakeNaraRouterTransport transport = _FakeNaraRouterTransport();
        transport.queue.add(
          () async => RawHttpResponse(
            statusCode: 200,
            body: _openAiSuccessEnvelope(_validExtractionMap()),
          ),
        );

        final NaraRouterGateway gateway = NaraRouterGateway(
          config: const BackendConfig(
            naraRouterApiKey: 'sk-test-secret-only',
            defaultModel: 'deepseek/deepseek-chat',
            maxRetries: 1,
          ),
          transport: transport,
          sleepFn: (_) async {},
        );

        final InterpretSmsRequest req = InterpretSmsRequest.fromValidatedJson(
          _validPayloadJson(),
          maxInputChars: 600,
        );
        final GatewayInterpretationResult result = await gateway.interpret(req);

        expect(result.modelIdentifier, 'deepseek/deepseek-chat');
        expect(result.extraction.transactionType, 'debit');
        expect(result.extraction.amount, 1250.50);
        expect(result.extraction.currency, 'LKR');
        expect(result.usage?.totalTokens, 185);
        expect(transport.calls, hasLength(1));
        expect(
          transport.calls.single.uri.toString(),
          'https://router.bynara.id/v1/chat/completions',
        );
        expect(
          transport.calls.single.headers['Authorization'],
          'Bearer sk-test-secret-only',
        );
        expect(
          transport.calls.single.body['response_format'],
          const <String, String>{'type': 'json_object'},
        );
      },
    );

    test('fails cleanly with 503 when NARAROUTER_API_KEY is missing', () async {
      final _FakeNaraRouterTransport transport = _FakeNaraRouterTransport();
      final NaraRouterGateway gateway = NaraRouterGateway(
        config: const BackendConfig(naraRouterApiKey: ''),
        transport: transport,
      );

      final InterpretSmsRequest req = InterpretSmsRequest.fromValidatedJson(
        _validPayloadJson(),
        maxInputChars: 600,
      );

      await expectLater(
        () => gateway.interpret(req),
        throwsA(
          isA<NaraRouterGatewayException>().having(
            (NaraRouterGatewayException e) => e.kind,
            'kind',
            GatewayErrorKind.missingCredentials,
          ),
        ),
      );
      expect(transport.calls, isEmpty);
    });

    test(
      'enforces bounded retries on timeouts, network failures, 429, and 5xx',
      () async {
        final _FakeNaraRouterTransport transport = _FakeNaraRouterTransport();
        for (int i = 0; i < 3; i++) {
          transport.queue.add(() => throw TimeoutException('timed out'));
        }
        final NaraRouterGateway timeoutGw = NaraRouterGateway(
          config: const BackendConfig(naraRouterApiKey: 'sk-t', maxRetries: 2),
          transport: transport,
          sleepFn: (_) async {},
        );
        final InterpretSmsRequest req = InterpretSmsRequest.fromValidatedJson(
          _validPayloadJson(),
          maxInputChars: 600,
        );
        await expectLater(
          () => timeoutGw.interpret(req),
          throwsA(
            isA<NaraRouterGatewayException>().having(
              (NaraRouterGatewayException e) => e.kind,
              'kind',
              GatewayErrorKind.timeout,
            ),
          ),
        );
        expect(transport.calls, hasLength(3));

        // Rate limit 429 bounded retry
        transport.calls.clear();
        transport.queue.addAll([
          () async => const RawHttpResponse(
            statusCode: 429,
            body: 'slow down',
            headers: <String, String>{'retry-after': '1'},
          ),
          () async => const RawHttpResponse(
            statusCode: 429,
            body: 'still limited',
            headers: <String, String>{'retry-after': '2'},
          ),
        ]);
        final NaraRouterGateway rateGw = NaraRouterGateway(
          config: const BackendConfig(naraRouterApiKey: 'sk-t', maxRetries: 1),
          transport: transport,
          sleepFn: (_) async {},
        );
        await expectLater(
          () => rateGw.interpret(req),
          throwsA(
            isA<NaraRouterGatewayException>().having(
              (NaraRouterGatewayException e) => e.kind,
              'kind',
              GatewayErrorKind.rateLimited,
            ),
          ),
        );
        expect(transport.calls, hasLength(2));

        // SocketException network failure bounded retry
        transport.calls.clear();
        transport.queue.addAll([
          () => throw const SocketException('unreachable'),
          () => throw const SocketException('unreachable'),
        ]);
        await expectLater(
          () => rateGw.interpret(req),
          throwsA(
            isA<NaraRouterGatewayException>().having(
              (NaraRouterGatewayException e) => e.kind,
              'kind',
              GatewayErrorKind.networkError,
            ),
          ),
        );
        expect(transport.calls, hasLength(2));

        // Upstream 500 server error -> bounded recovery on retry
        transport.calls.clear();
        transport.queue.addAll([
          () async => const RawHttpResponse(statusCode: 503, body: 'busy'),
          () async => RawHttpResponse(
            statusCode: 200,
            body: _openAiSuccessEnvelope(_validExtractionMap()),
          ),
        ]);
        final GatewayInterpretationResult recovered = await rateGw.interpret(
          req,
        );
        expect(recovered.attempts, 2);
        expect(transport.calls, hasLength(2));
      },
    );

    test('rejects malformed JSON, oversized payloads, invalid schemas, bad dates, and prohibited keys', () async {
      final _FakeNaraRouterTransport transport = _FakeNaraRouterTransport();
      final NaraRouterGateway gateway = NaraRouterGateway(
        config: const BackendConfig(
          naraRouterApiKey: 'sk-t',
          maxRetries: 0,
          maxResponseBytes: 512,
        ),
        transport: transport,
      );
      final InterpretSmsRequest req = InterpretSmsRequest.fromValidatedJson(
        _validPayloadJson(),
        maxInputChars: 600,
      );

      // 1. Malformed provider JSON
      transport.queue.add(
        () async => const RawHttpResponse(statusCode: 200, body: '{not-json'),
      );
      await expectLater(
        () => gateway.interpret(req),
        throwsA(isA<NaraRouterGatewayException>()),
      );

      // 2. Excessive payload size
      transport.queue.add(
        () async => RawHttpResponse(
          statusCode: 200,
          body: _openAiSuccessEnvelope(<String, Object?>{
            ..._validExtractionMap(),
            'description': 'A' * 600,
          }),
        ),
      );
      await expectLater(
        () => gateway.interpret(req),
        throwsA(isA<NaraRouterGatewayException>()),
      );

      // 3. Prohibited extra key (`bank_format`, `auto_sync`, `regex`)
      for (final Map<String, Object?> badMap in <Map<String, Object?>>[
        <String, Object?>{..._validExtractionMap(), 'bank_format': 'hnb'},
        <String, Object?>{..._validExtractionMap(), 'auto_sync': true},
        <String, Object?>{
          ..._validExtractionMap(),
          'transaction_date': '2026-02-31',
        },
        <String, Object?>{
          ..._validExtractionMap(),
          'transaction_time': '25:99',
        },
        <String, Object?>{..._validExtractionMap(), 'amount': -50.0},
        <String, Object?>{..._validExtractionMap(), 'currency': 'BTC'},
        <String, Object?>{
          ..._validExtractionMap(),
          'transaction_type': 'transfer',
        },
        <String, Object?>{..._validExtractionMap(), 'amount': '1250.50'},
      ]) {
        transport.queue.add(
          () async => RawHttpResponse(
            statusCode: 200,
            body: _openAiSuccessEnvelope(badMap),
          ),
        );
        await expectLater(
          () => gateway.interpret(req),
          throwsA(
            isA<NaraRouterGatewayException>().having(
              (NaraRouterGatewayException e) => e.kind,
              'kind',
              GatewayErrorKind.validationError,
            ),
          ),
        );
      }
    });
  });

  group('DhareBackendServer', () {
    test('enforces client auth, rate limiting, idempotency cache, and secret/PII-free logs', () async {
      final _FakeNaraRouterTransport transport = _FakeNaraRouterTransport();
      transport.queue.add(
        () async => RawHttpResponse(
          statusCode: 200,
          body: _openAiSuccessEnvelope(_validExtractionMap()),
        ),
      );
      final Directory tempDir = Directory.systemTemp.createTempSync(
        'dhare_gw_test_',
      );
      final List<String> logs = <String>[];
      final BackendConfig cfg = BackendConfig(
        naraRouterApiKey: 'sk-ultra-secret-value',
        clientBearerToken: 'dhare-app-client-tok',
        rateLimitPerMinute: 3,
        sqliteDbPath: '${tempDir.path}/gw.sqlite',
      );
      final DhareBackendServer server = DhareBackendServer(
        config: cfg,
        gateway: NaraRouterGateway(config: cfg, transport: transport),
        logger: logs.add,
      );
      final int port = await server.start(port: 0);
      addTearDown(() async {
        await server.stop();
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      });

      // 1. Missing/invalid client token returns 401.
      final unauth = await _postLocalBackend(
        port: port,
        body: _validPayloadJson(),
      );
      expect(unauth.statusCode, 401);

      // 2. First authorized request calls NaraRouter once.
      final first = await _postLocalBackend(
        port: port,
        body: _validPayloadJson(idempotencyKey: 'idem_cache_1'),
        bearerToken: 'dhare-app-client-tok',
      );
      expect(first.statusCode, 200);
      expect(first.json['cached'], isFalse);
      expect(transport.calls, hasLength(1));

      // 3. Second request with same idempotency_key hits cache without hitting NaraRouter!
      final second = await _postLocalBackend(
        port: port,
        body: _validPayloadJson(idempotencyKey: 'idem_cache_1'),
        bearerToken: 'dhare-app-client-tok',
      );
      expect(second.statusCode, 200);
      expect(second.json['cached'], isTrue);
      expect(transport.calls, hasLength(1));

      // 4. Sliding window rate limit kicks in at request #4 in same minute.
      await _postLocalBackend(
        port: port,
        body: _validPayloadJson(idempotencyKey: 'idem_cache_2'),
        bearerToken: 'dhare-app-client-tok',
      );
      final fourth = await _postLocalBackend(
        port: port,
        body: _validPayloadJson(idempotencyKey: 'idem_cache_3'),
        bearerToken: 'dhare-app-client-tok',
      );
      expect(fourth.statusCode, 429);

      // 5. Logs must NEVER leak raw/redacted SMS content or NaraRouter credentials.
      final String joinedLogs = logs.join('\n');
      expect(joinedLogs, isNot(contains('Kandy Baker')));
      expect(joinedLogs, isNot(contains('BOC Alert')));
      expect(joinedLogs, isNot(contains('sk-ultra-secret-value')));
    });
  });

  group('ModelEvaluationRunner', () {
    test('compares 3 configurable models across accuracy, invalid rejection, tokens, and cost using mocked responses', () async {
      final _FakeNaraRouterTransport transport = _FakeNaraRouterTransport();
      final BackendConfig cfg = const BackendConfig(
        naraRouterApiKey: 'sk-eval-mock',
        defaultModel: 'model-a',
        allowedModels: <String>{'model-a', 'model-b', 'model-c'},
      );
      final List<ModelEvalCase> cases =
          ModelEvaluationRunner.defaultSyntheticSuite();

      // Queue 4 responses for each of 3 models (12 total).
      for (final String _ in const ['model-a', 'model-b', 'model-c']) {
        transport.queue.addAll([
          () async => RawHttpResponse(
            statusCode: 200,
            body: _openAiSuccessEnvelope(<String, Object?>{
              'transaction_type': 'debit',
              'amount': 1250.50,
              'currency': 'LKR',
              'account_reference': '<ACCOUNT_REF>',
              'description': 'Kandy Baker',
              'available_balance': 48750.00,
              'transaction_date': '2026-12-10',
              'transaction_time': '14:05',
              'extraction_confidence': 0.92,
              'missing_fields': <String>[],
              'ambiguity_notes': null,
            }),
          ),
          () async => RawHttpResponse(
            statusCode: 200,
            body: _openAiSuccessEnvelope(<String, Object?>{
              'transaction_type': 'credit',
              'amount': 45000.00,
              'currency': 'LKR',
              'account_reference': '<ACCOUNT_REF>',
              'description': 'Salary Bonus',
              'available_balance': 95000.00,
              'transaction_date': '2026-12-09',
              'transaction_time': '09:15',
              'extraction_confidence': 0.94,
              'missing_fields': <String>[],
              'ambiguity_notes': null,
            }),
          ),
          () async => RawHttpResponse(
            statusCode: 200,
            body: _openAiSuccessEnvelope(<String, Object?>{
              'transaction_type': 'debit',
              'amount': 19.99,
              'currency': 'USD',
              'account_reference': '<ACCOUNT_REF>',
              'description': 'CLOUDHOST',
              'available_balance': null,
              'transaction_date': '2026-12-08',
              'transaction_time': '21:30',
              'extraction_confidence': 0.90,
              'missing_fields': <String>[],
              'ambiguity_notes': null,
            }),
          ),
          () async => RawHttpResponse(
            statusCode: 200,
            body: _openAiSuccessEnvelope(<String, Object?>{
              'transaction_type': 'unknown',
              'amount': null,
              'currency': null,
              'account_reference': null,
              'description': null,
              'available_balance': null,
              'transaction_date': null,
              'transaction_time': null,
              'extraction_confidence': 0.1,
              'missing_fields': <String>['amount', 'currency'],
              'ambiguity_notes': 'OTP notification',
            }),
          ),
        ]);
      }

      final ModelEvaluationRunner runner = ModelEvaluationRunner(
        gateway: NaraRouterGateway(config: cfg, transport: transport),
        pricingByModel: const <String, ModelTokenPricing>{
          'model-a': ModelTokenPricing(
            inputUsdPerMillion: 0.25,
            outputUsdPerMillion: 0.50,
          ),
        },
      );

      final List<ModelEvalSummary> summaries = await runner.evaluateModels(
        modelIdentifiers: const ['model-a', 'model-b', 'model-c'],
        cases: cases,
      );
      expect(summaries, hasLength(3));
      expect(summaries.first.directionAccuracy, 1.0);
      expect(summaries.first.amountAccuracy, 1.0);
      expect(summaries.first.currencyAccuracy, 1.0);
      expect(summaries.first.accountReferenceAccuracy, 1.0);
      expect(summaries.first.descriptionAccuracy, 1.0);
      expect(summaries.first.dateTimeAccuracy, 1.0);
      expect(summaries.first.invalidRejectionAccuracy, 1.0);
      expect(summaries.first.jsonValidityRate, 1.0);
      expect(summaries.first.totalTokens, 740);
      expect(summaries.first.estimatedCostUsd, greaterThan(0));
      expect(summaries[1].estimatedCostUsd, isNull);
    });
  });
}
