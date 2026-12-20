import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dhare_sms_backend/dhare_sms_backend.dart';
import 'package:test/test.dart';

class _UnavailableTransport implements NaraRouterTransport {
  int mode = 0; // 0 = SocketException, 1 = 502, 2 = success

  @override
  Future<RawHttpResponse> postJson({
    required Uri uri,
    required Map<String, String> headers,
    required Map<String, Object?> body,
    required Duration timeout,
  }) async {
    if (mode == 0) {
      throw const SocketException('NaraRouter unreachable');
    }
    if (mode == 1) {
      return const RawHttpResponse(
        statusCode: 502,
        body: 'upstream bad gateway',
      );
    }
    return RawHttpResponse(
      statusCode: 200,
      body: jsonEncode(<String, Object?>{
        'choices': <Map<String, Object?>>[
          <String, Object?>{
            'message': <String, Object?>{
              'content': jsonEncode(<String, Object?>{
                'transaction_type': 'debit',
                'amount': 350.0,
                'currency': 'LKR',
                'account_reference': '<ACCOUNT_REF>',
                'description': 'City Pharmacy',
                'available_balance': 4650.0,
                'transaction_date': '2026-12-11',
                'transaction_time': '11:15',
                'extraction_confidence': 0.90,
                'missing_fields': <String>[],
                'ambiguity_notes': null,
              }),
            },
          },
        ],
      }),
    );
  }
}

Future<({int statusCode, Map<String, Object?> json, String raw})> _httpCall({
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
  const String secretNaraKey = 'sk-local-deploy-secret-112233';
  const String clientToken = 'dhare-local-dev-token-445566';

  Directory makeTempDir(String prefix) {
    final Directory dir = Directory.systemTemp.createTempSync(prefix);
    addTearDown(() {
      if (dir.existsSync()) {
        dir.deleteSync(recursive: true);
      }
    });
    return dir;
  }

  group('Phase B4.1C — Local Deployment, Health & Safe Diagnostics', () {
    test('reports storage_ready on /health, logs lifecycle safely, and closes SQLite cleanly on shutdown', () async {
      final Directory dir = makeTempDir('dhare_b41c_health_');
      final String dbPath = '${dir.path}/local_deploy.sqlite';
      final List<String> logs = <String>[];
      final _UnavailableTransport transport = _UnavailableTransport()..mode = 2;

      final BackendConfig cfg = BackendConfig(
        naraRouterApiKey: secretNaraKey,
        clientBearerToken: clientToken,
        sqliteDbPath: dbPath,
        rateLimitPerMinute: 10,
      );
      final DhareBackendServer server = DhareBackendServer(
        config: cfg,
        gateway: NaraRouterGateway(config: cfg, transport: transport),
        logger: logs.add,
      );

      // Before start(), /health reports 503 degraded if hit directly.
      final HttpServer probeRaw = await HttpServer.bind('127.0.0.1', 0);
      addTearDown(() => probeRaw.close(force: true));
      unawaited(probeRaw.forEach(server.handleHttpRequest));
      final preStartHealth = await _httpCall(
        method: 'GET',
        port: probeRaw.port,
        path: '/health',
      );
      expect(preStartHealth.statusCode, 503);
      expect(preStartHealth.json['status'], 'degraded');
      expect(preStartHealth.json['storage_ready'], isFalse);

      // Start server -> initializes SQLite, binds loopback, emits safe lifecycle logs.
      final int port = await server.start(port: 0);
      final health = await _httpCall(
        method: 'GET',
        port: port,
        path: '/health',
      );
      expect(health.statusCode, 200);
      expect(health.json['status'], 'ok');
      expect(health.json['storage_ready'], isTrue);
      expect(health.json['auth_required'], isTrue);
      expect(health.json['credentials_configured'], isTrue);
      expect(health.raw, isNot(contains(secretNaraKey)));
      expect(health.raw, isNot(contains(clientToken)));
      expect(health.raw, isNot(contains(dbPath)));

      // Unauthorized access logs auth_rejected without leaking token.
      final unauth = await _httpCall(
        method: 'GET',
        port: port,
        path: '/v1/metrics',
        bearerToken: 'bad-client-token-999',
      );
      expect(unauth.statusCode, 401);

      // Authorized interpretation logs safe telemetry without SMS/OTP/account/key.
      final ok = await _httpCall(
        method: 'POST',
        port: port,
        path: '/v1/sms/interpret',
        bearerToken: clientToken,
        body: const <String, Object?>{
          'idempotency_key': 'idem_b41c_001',
          'redacted_body': 'BOC Alert: Debited LKR 350.00 on A/C <ACCOUNT_REF> at City Pharmacy on 2026-12-11 11:15 OTP <OTP_REDACTED>',
          'sanitized_sender': 'BOC',
          'trusted_bank_format': 'bankOfCeylon',
          'notification_timestamp_iso': '2026-12-11T11:20:00Z',
        },
      );
      expect(ok.statusCode, 200);

      await server.stop();
      expect(server.database!.isOpen, isFalse);

      final String allLogs = logs.join('\n');
      expect(allLogs, contains('"event":"storage_initialized"'));
      expect(allLogs, contains('"event":"server_started"'));
      expect(allLogs, contains('"event":"auth_rejected"'));
      expect(allLogs, contains('"event":"sms_interpret"'));
      expect(allLogs, contains('"event":"server_stopped"'));
      expect(allLogs, isNot(contains(secretNaraKey)));
      expect(allLogs, isNot(contains(clientToken)));
      expect(allLogs, isNot(contains('bad-client-token-999')));
      expect(allLogs, isNot(contains('City Pharmacy')));
      expect(allLogs, isNot(contains('BOC Alert')));
    });

    test('handles unavailable NaraRouter safely without leaking secrets and preserves idempotency/rate limiting', () async {
      final Directory dir = makeTempDir('dhare_b41c_unavail_');
      final String dbPath = '${dir.path}/unavail.sqlite';
      final List<String> logs = <String>[];
      final _UnavailableTransport transport = _UnavailableTransport()..mode = 0;

      // 1. Missing NARAROUTER_API_KEY -> /health shows credentials_configured=false, interpret returns 503.
      final BackendConfig noKeyCfg = BackendConfig(
        naraRouterApiKey: '',
        clientBearerToken: clientToken,
        sqliteDbPath: '${dir.path}/nokey.sqlite',
      );
      final DhareBackendServer noKeyServer = DhareBackendServer(
        config: noKeyCfg,
        gateway: NaraRouterGateway(config: noKeyCfg, transport: transport),
        logger: logs.add,
      );
      final int noKeyPort = await noKeyServer.start(port: 0);
      addTearDown(noKeyServer.stop);

      final noKeyHealth = await _httpCall(
        method: 'GET',
        port: noKeyPort,
        path: '/health',
      );
      expect(noKeyHealth.statusCode, 200);
      expect(noKeyHealth.json['credentials_configured'], isFalse);

      final noKeyInterpret = await _httpCall(
        method: 'POST',
        port: noKeyPort,
        path: '/v1/sms/interpret',
        bearerToken: clientToken,
        body: const <String, Object?>{
          'idempotency_key': 'idem_nokey_001',
          'redacted_body': 'BOC Alert: Debited LKR 350.00 on A/C <ACCOUNT_REF>',
          'sanitized_sender': 'BOC',
          'trusted_bank_format': 'bankOfCeylon',
          'notification_timestamp_iso': '2026-12-11T11:20:00Z',
        },
      );
      expect(noKeyInterpret.statusCode, 503);
      expect(noKeyInterpret.json['error'], 'missingCredentials');

      // 2. Network-unreachable NaraRouter -> 502; subsequent retry succeeds when NaraRouter recovers, then idempotency caches.
      final BackendConfig cfg = BackendConfig(
        naraRouterApiKey: secretNaraKey,
        clientBearerToken: clientToken,
        sqliteDbPath: dbPath,
        maxRetries: 0,
        rateLimitPerMinute: 3,
      );
      final DhareBackendServer server = DhareBackendServer(
        config: cfg,
        gateway: NaraRouterGateway(config: cfg, transport: transport),
        logger: logs.add,
      );
      final int port = await server.start(port: 0);
      addTearDown(server.stop);

      final netErr = await _httpCall(
        method: 'POST',
        port: port,
        path: '/v1/sms/interpret',
        bearerToken: clientToken,
        body: const <String, Object?>{
          'idempotency_key': 'idem_recover_1',
          'redacted_body': 'BOC Alert: Debited LKR 350.00 on A/C <ACCOUNT_REF>',
          'sanitized_sender': 'BOC',
          'trusted_bank_format': 'bankOfCeylon',
          'notification_timestamp_iso': '2026-12-11T11:20:00Z',
        },
      );
      expect(netErr.statusCode, 502);
      expect(netErr.json['error'], 'networkError');
      expect(logs.join('\n'), contains('"provider_available":false'));

      // Provider recovers -> retry with same idempotency_key succeeds, then 3rd call hits cache, 4th hits 429.
      transport.mode = 2;
      final recovered = await _httpCall(
        method: 'POST',
        port: port,
        path: '/v1/sms/interpret',
        bearerToken: clientToken,
        body: const <String, Object?>{
          'idempotency_key': 'idem_recover_1',
          'redacted_body': 'BOC Alert: Debited LKR 350.00 on A/C <ACCOUNT_REF>',
          'sanitized_sender': 'BOC',
          'trusted_bank_format': 'bankOfCeylon',
          'notification_timestamp_iso': '2026-12-11T11:20:00Z',
        },
      );
      expect(recovered.statusCode, 200);
      expect(recovered.json['cached'], isFalse);

      final cachedHit = await _httpCall(
        method: 'POST',
        port: port,
        path: '/v1/sms/interpret',
        bearerToken: clientToken,
        body: const <String, Object?>{
          'idempotency_key': 'idem_recover_1',
          'redacted_body': 'BOC Alert: Debited LKR 350.00 on A/C <ACCOUNT_REF>',
          'sanitized_sender': 'BOC',
          'trusted_bank_format': 'bankOfCeylon',
          'notification_timestamp_iso': '2026-12-11T11:20:00Z',
        },
      );
      expect(cachedHit.statusCode, 200);
      expect(cachedHit.json['cached'], isTrue);

      final rateLimited = await _httpCall(
        method: 'POST',
        port: port,
        path: '/v1/sms/interpret',
        bearerToken: clientToken,
        body: const <String, Object?>{
          'idempotency_key': 'idem_recover_2',
          'redacted_body': 'BOC Alert: Debited LKR 350.00 on A/C <ACCOUNT_REF>',
          'sanitized_sender': 'BOC',
          'trusted_bank_format': 'bankOfCeylon',
          'notification_timestamp_iso': '2026-12-11T11:20:00Z',
        },
      );
      expect(rateLimited.statusCode, 429);
    });
  });
}
