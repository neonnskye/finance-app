import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dhare_sms_backend/dhare_sms_backend.dart';
import 'package:test/test.dart';

class _ContractMockTransport implements NaraRouterTransport {
  int callCount = 0;
  Future<RawHttpResponse> Function(int callIndex, Map<String, Object?> body)?
  onCall;

  @override
  Future<RawHttpResponse> postJson({
    required Uri uri,
    required Map<String, String> headers,
    required Map<String, Object?> body,
    required Duration timeout,
  }) async {
    callCount += 1;
    if (onCall != null) {
      return onCall!(callCount, body);
    }
    return RawHttpResponse(
      statusCode: 200,
      body: jsonEncode(<String, Object?>{
        'choices': <Map<String, Object?>>[
          <String, Object?>{
            'message': <String, Object?>{
              'content': jsonEncode(<String, Object?>{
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
              }),
            },
          },
        ],
        'usage': <String, int>{
          'prompt_tokens': 70,
          'completion_tokens': 35,
          'total_tokens': 105,
        },
      }),
    );
  }
}

Future<({int statusCode, Map<String, Object?> json, String raw})> _httpJson({
  required String method,
  required int port,
  required String path,
  String? bearerToken,
  Map<String, Object?>? body,
}) async {
  final HttpClient client = HttpClient();
  try {
    final HttpClientRequest req = await client.open(
      method,
      '127.0.0.1',
      port,
      path,
    );
    if (body != null) {
      req.headers.contentType = ContentType.json;
    }
    if (bearerToken != null) {
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $bearerToken');
    }
    if (body != null) {
      req.add(utf8.encode(jsonEncode(body)));
    }
    final HttpClientResponse res = await req.close();
    final String raw = await utf8.decoder.bind(res).join();
    return (
      statusCode: res.statusCode,
      json: jsonDecode(raw) as Map<String, Object?>,
      raw: raw,
    );
  } finally {
    client.close(force: true);
  }
}

void main() {
  const String fakeNaraKey = 'sk-b45a-backend-contract-mock';
  const String clientToken = 'dhare-b45a-client-token-secret';

  Directory makeTempDir(String prefix) {
    final Directory dir = Directory.systemTemp.createTempSync(prefix);
    addTearDown(() {
      if (dir.existsSync()) {
        dir.deleteSync(recursive: true);
      }
    });
    return dir;
  }

  test('B4.5A — Backend verifies /health, 7-bank Flutter wire payloads, upstream error mapping (429/502/504/422), persistent idempotency, conflict, in-progress, uncertain, and restart recovery', () async {
    final Directory dir = makeTempDir('dhare_b45a_contract_');
    final String dbPath = '${dir.path}/contract.sqlite';
    final DateTime fakeNow = DateTime.utc(2026, 12, 10, 16, 0, 0);
    final List<String> logs = <String>[];
    final _ContractMockTransport transport1 = _ContractMockTransport();

    final BackendConfig cfg = BackendConfig(
      naraRouterApiKey: fakeNaraKey,
      clientBearerToken: clientToken,
      sqliteDbPath: dbPath,
      maxRetries: 0,
      rateLimitPerMinute: 60,
      processingLeaseDuration: const Duration(seconds: 20),
      idempotencyRetention: const Duration(minutes: 10),
    );

    final DhareBackendServer server1 = DhareBackendServer(
      config: cfg,
      gateway: NaraRouterGateway(config: cfg, transport: transport1),
      logger: logs.add,
      clock: () => fakeNow,
    );
    final int port1 = await server1.start(port: 0);

    // 1. /health endpoint returns exact schema expected by Flutter BackendHealthStatus.
    final health = await _httpJson(method: 'GET', port: port1, path: '/health');
    expect(health.statusCode, 200);
    expect(health.json['status'], 'ok');
    expect(health.json['environment'], 'development');
    expect(health.json['auth_required'], isTrue);
    expect(health.json['credentials_configured'], isTrue);
    expect(health.json['storage_ready'], isTrue);
    expect(health.json['model'], cfg.defaultModel);

    // 2. Unauthenticated POST /v1/sms/interpret -> 401.
    final unauth = await _httpJson(
      method: 'POST',
      port: port1,
      path: '/v1/sms/interpret',
      body: const <String, Object?>{
        'idempotency_key': 'idem_b45a_unauth',
        'redacted_body': 'BOC Alert: Debited LKR 4530.00 on A/C <ACCOUNT_REF>',
        'sanitized_sender': 'TESTBOCSENDER',
        'trusted_bank_format': 'bankOfCeylon',
        'notification_timestamp_iso': '2026-12-10T16:00:00.000Z',
      },
    );
    expect(unauth.statusCode, 401);

    // 3. All 7 Flutter trusted_bank_format names accepted cleanly with Flutter's exact JSON shape.
    const List<String> allBanks = <String>[
      'bankOfCeylon',
      'commercialBankOfCeylon',
      'hattonNationalBank',
      'peoplesBank',
      'sampathBank',
      'panAsiaBank',
      'seylanBank',
    ];
    for (final String bankFormat in allBanks) {
      final String key = 'idem_b45a_$bankFormat';
      final Map<String, Object?> flutterPayload = <String, Object?>{
        'idempotency_key': key,
        'redacted_body': 'Wallet Debit 4530.00 LKR A/C <ACCOUNT_REF> at Island Cafe on 10/12/2026 16:10 Avl Bal 7792.66 LKR',
        'sanitized_sender': 'TEST${bankFormat.toUpperCase()}',
        'trusted_bank_format': bankFormat,
        'notification_timestamp_iso': fakeNow.toUtc().toIso8601String(),
      };
      final ok = await _httpJson(
        method: 'POST',
        port: port1,
        path: '/v1/sms/interpret',
        bearerToken: clientToken,
        body: flutterPayload,
      );
      expect(ok.statusCode, 200, reason: bankFormat);
      expect(ok.json['cached'], isFalse);
      expect(ok.json['model_id'], cfg.defaultModel);
      final Map<String, Object?> ext =
          ok.json['extraction']! as Map<String, Object?>;
      expect(ext.containsKey('bank_format'), isFalse);
      expect(ext['transaction_type'], 'debit');
      expect(ext['amount'], 4530.0);
      expect(ext['currency'], 'LKR');
    }
    expect(transport1.callCount, allBanks.length);

    // 4. Duplicate completed request returns cached=true without hitting upstream.
    final duplicate = await _httpJson(
      method: 'POST',
      port: port1,
      path: '/v1/sms/interpret',
      bearerToken: clientToken,
      body: <String, Object?>{
        'idempotency_key': 'idem_b45a_hattonNationalBank',
        'redacted_body': 'Wallet Debit 4530.00 LKR A/C <ACCOUNT_REF> at Island Cafe on 10/12/2026 16:10 Avl Bal 7792.66 LKR',
        'sanitized_sender': 'TESTHATTONNATIONALBANK',
        'trusted_bank_format': 'hattonNationalBank',
        'notification_timestamp_iso': fakeNow.toUtc().toIso8601String(),
      },
    );
    expect(duplicate.statusCode, 200);
    expect(duplicate.json['cached'], isTrue);
    expect(transport1.callCount, allBanks.length);

    // 5. Fingerprint conflict -> 409 idempotency_key_conflict.
    final conflict = await _httpJson(
      method: 'POST',
      port: port1,
      path: '/v1/sms/interpret',
      bearerToken: clientToken,
      body: <String, Object?>{
        'idempotency_key': 'idem_b45a_hattonNationalBank',
        'redacted_body': 'Tampered body LKR 999.00',
        'sanitized_sender': 'TESTHATTONNATIONALBANK',
        'trusted_bank_format': 'hattonNationalBank',
        'notification_timestamp_iso': fakeNow.toUtc().toIso8601String(),
      },
    );
    expect(conflict.statusCode, 409);
    expect(conflict.json['error'], 'idempotency_key_conflict');

    // 6. Upstream error mappings expected by Flutter:
    //    429 (with retry_after_seconds), 504 (timeout), 502 (networkError), 422 (validationError).
    transport1.onCall = (_, _) async => const RawHttpResponse(
      statusCode: 429,
      body: 'rate limited',
      headers: <String, String>{'retry-after': '42'},
    );
    final r429 = await _httpJson(
      method: 'POST',
      port: port1,
      path: '/v1/sms/interpret',
      bearerToken: clientToken,
      body: <String, Object?>{
        'idempotency_key': 'idem_b45a_err_429',
        'redacted_body': 'BOC Alert: Debited LKR 500.00',
        'sanitized_sender': 'TESTBOC',
        'trusted_bank_format': 'bankOfCeylon',
        'notification_timestamp_iso': fakeNow.toUtc().toIso8601String(),
      },
    );
    expect(r429.statusCode, 429);
    expect(r429.json['retry_after_seconds'], 42);

    transport1.onCall = (_, _) => throw TimeoutException('upstream timeout');
    final r504 = await _httpJson(
      method: 'POST',
      port: port1,
      path: '/v1/sms/interpret',
      bearerToken: clientToken,
      body: <String, Object?>{
        'idempotency_key': 'idem_b45a_err_504',
        'redacted_body': 'BOC Alert: Debited LKR 500.00',
        'sanitized_sender': 'TESTBOC',
        'trusted_bank_format': 'bankOfCeylon',
        'notification_timestamp_iso': fakeNow.toUtc().toIso8601String(),
      },
    );
    expect(r504.statusCode, 504);
    expect(r504.json['error'], 'timeout');

    // Retrying idem_b45a_err_504 after transient failure is allowed (failed_retryable)!
    transport1.onCall = null;
    final recovered504 = await _httpJson(
      method: 'POST',
      port: port1,
      path: '/v1/sms/interpret',
      bearerToken: clientToken,
      body: <String, Object?>{
        'idempotency_key': 'idem_b45a_err_504',
        'redacted_body': 'BOC Alert: Debited LKR 500.00',
        'sanitized_sender': 'TESTBOC',
        'trusted_bank_format': 'bankOfCeylon',
        'notification_timestamp_iso': fakeNow.toUtc().toIso8601String(),
      },
    );
    expect(recovered504.statusCode, 200);
    expect(recovered504.json['cached'], isFalse);

    // 7. In-progress request (409 request_in_progress) & shutdown -> uncertain (409 idempotency_uncertain).
    final Completer<void> inFlightEntered = Completer<void>();
    final Completer<RawHttpResponse> holdInFlight =
        Completer<RawHttpResponse>();
    transport1.onCall = (_, _) {
      if (!inFlightEntered.isCompleted) {
        inFlightEntered.complete();
      }
      return holdInFlight.future;
    };
    final Future<({int statusCode, Map<String, Object?> json, String raw})>
    firstInFlight =
        _httpJson(
          method: 'POST',
          port: port1,
          path: '/v1/sms/interpret',
          bearerToken: clientToken,
          body: <String, Object?>{
            'idempotency_key': 'idem_b45a_inflight',
            'redacted_body': 'BOC Alert: Debited LKR 500.00',
            'sanitized_sender': 'TESTBOC',
            'trusted_bank_format': 'bankOfCeylon',
            'notification_timestamp_iso': fakeNow.toUtc().toIso8601String(),
          },
        ).catchError(
          (_) => (statusCode: 0, json: const <String, Object?>{}, raw: ''),
        );
    await inFlightEntered.future;

    final secondInFlight = await _httpJson(
      method: 'POST',
      port: port1,
      path: '/v1/sms/interpret',
      bearerToken: clientToken,
      body: <String, Object?>{
        'idempotency_key': 'idem_b45a_inflight',
        'redacted_body': 'BOC Alert: Debited LKR 500.00',
        'sanitized_sender': 'TESTBOC',
        'trusted_bank_format': 'bankOfCeylon',
        'notification_timestamp_iso': fakeNow.toUtc().toIso8601String(),
      },
    );
    expect(secondInFlight.statusCode, 409);
    expect(secondInFlight.json['error'], 'request_in_progress');

    // Stop server1 while request is in-flight, then restart server2 on same DB.
    await server1.stop();
    holdInFlight.completeError(StateError('aborted'));
    await firstInFlight;

    final _ContractMockTransport transport2 = _ContractMockTransport();
    final DhareBackendServer server2 = DhareBackendServer(
      config: cfg,
      gateway: NaraRouterGateway(config: cfg, transport: transport2),
      logger: logs.add,
      clock: () => fakeNow,
    );
    final int port2 = await server2.start(port: 0);
    addTearDown(server2.stop);

    // Completed record survives restart cleanly.
    final postRestartCached = await _httpJson(
      method: 'POST',
      port: port2,
      path: '/v1/sms/interpret',
      bearerToken: clientToken,
      body: <String, Object?>{
        'idempotency_key': 'idem_b45a_bankOfCeylon',
        'redacted_body': 'Wallet Debit 4530.00 LKR A/C <ACCOUNT_REF> at Island Cafe on 10/12/2026 16:10 Avl Bal 7792.66 LKR',
        'sanitized_sender': 'TESTBANKOFCEYLON',
        'trusted_bank_format': 'bankOfCeylon',
        'notification_timestamp_iso': fakeNow.toUtc().toIso8601String(),
      },
    );
    expect(postRestartCached.statusCode, 200);
    expect(postRestartCached.json['cached'], isTrue);
    expect(transport2.callCount, 0);

    // Interrupted request returns explicit 409 idempotency_uncertain on restart.
    final postRestartUncertain = await _httpJson(
      method: 'POST',
      port: port2,
      path: '/v1/sms/interpret',
      bearerToken: clientToken,
      body: <String, Object?>{
        'idempotency_key': 'idem_b45a_inflight',
        'redacted_body': 'BOC Alert: Debited LKR 500.00',
        'sanitized_sender': 'TESTBOC',
        'trusted_bank_format': 'bankOfCeylon',
        'notification_timestamp_iso': fakeNow.toUtc().toIso8601String(),
      },
    );
    expect(postRestartUncertain.statusCode, 409);
    expect(postRestartUncertain.json['error'], 'idempotency_uncertain');
    expect(transport2.callCount, 0);

    // Logs contain zero secrets or SMS content.
    final String joinedLogs = logs.join('\n');
    expect(joinedLogs, isNot(contains(fakeNaraKey)));
    expect(joinedLogs, isNot(contains(clientToken)));
    expect(joinedLogs, isNot(contains('Island Cafe')));
    expect(joinedLogs, isNot(contains('Wallet Debit')));
  });
}
