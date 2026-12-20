import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dhare_sms_backend/dhare_sms_backend.dart';
import 'package:test/test.dart';

class _ControlledTransport implements NaraRouterTransport {
  int callCount = 0;
  Future<RawHttpResponse> Function(int callIndex)? onCall;

  @override
  Future<RawHttpResponse> postJson({
    required Uri uri,
    required Map<String, String> headers,
    required Map<String, Object?> body,
    required Duration timeout,
  }) async {
    callCount += 1;
    final int current = callCount;
    if (onCall != null) {
      return onCall!(current);
    }
    return RawHttpResponse(
      statusCode: 200,
      body: jsonEncode(<String, Object?>{
        'choices': <Map<String, Object?>>[
          <String, Object?>{
            'message': <String, Object?>{
              'content': jsonEncode(<String, Object?>{
                'transaction_type': 'debit',
                'amount': 750.0,
                'currency': 'LKR',
                'account_reference': '<ACCOUNT_REF>',
                'description': 'Corner Mart',
                'available_balance': 9250.0,
                'transaction_date': '2026-12-11',
                'transaction_time': '10:30',
                'extraction_confidence': 0.91,
                'missing_fields': <String>[],
                'ambiguity_notes': null,
              }),
            },
          },
        ],
        'usage': <String, int>{
          'prompt_tokens': 50,
          'completion_tokens': 30,
          'total_tokens': 80,
        },
      }),
    );
  }
}

Map<String, Object?> _interpretBody({
  String idempotencyKey = 'idem_persist_001',
  String redactedBody = 'BOC Alert: Debited LKR 750.00 on A/C <ACCOUNT_REF> at Corner Mart on 2026-12-11 10:30',
}) {
  return <String, Object?>{
    'idempotency_key': idempotencyKey,
    'redacted_body': redactedBody,
    'sanitized_sender': 'BOC',
    'trusted_bank_format': 'bankOfCeylon',
    'notification_timestamp_iso': '2026-12-11T10:35:00Z',
    'expected_currency_hint': 'LKR',
  };
}

Future<({int statusCode, Map<String, Object?> json, String rawBody})> _sendReq({
  required String method,
  required int port,
  required String path,
  String? bearerToken,
  Map<String, Object?>? body,
  Map<String, String>? extraHeaders,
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
    extraHeaders?.forEach(req.headers.set);
    if (body != null) {
      req.add(utf8.encode(jsonEncode(body)));
    }
    final HttpClientResponse res = await req.close();
    final String raw = await utf8.decoder.bind(res).join();
    return (
      statusCode: res.statusCode,
      json: jsonDecode(raw) as Map<String, Object?>,
      rawBody: raw,
    );
  } finally {
    client.close(force: true);
  }
}

void main() {
  const String secretNaraKey = 'sk-persist-secret-key-445566';
  const String clientToken = 'dhare-persist-client-tok-778899';

  Directory makeTempDir(String prefix) {
    final Directory dir = Directory.systemTemp.createTempSync(prefix);
    addTearDown(() {
      if (dir.existsSync()) {
        dir.deleteSync(recursive: true);
      }
    });
    return dir;
  }

  group('Phase B4.1B — SQLite Initialization & Configuration', () {
    test(
      'creates nested directories, tables, indexes, and reopens cleanly',
      () async {
        final Directory dir = makeTempDir('dhare_b41b_init_');
        final String dbPath = '${dir.path}/nested/state/backend.sqlite';

        final SqliteBackendDatabase db1 = await SqliteBackendDatabase.open(
          dbPath: dbPath,
          busyTimeout: const Duration(milliseconds: 2500),
        );
        expect(File(dbPath).existsSync(), isTrue);
        expect(db1.isOpen, isTrue);

        final tables = db1.selectReadOnly(
          "SELECT name FROM sqlite_master WHERE type = 'table' ORDER BY name",
        );
        final List<String> tableNames = tables
            .map((row) => row['name']! as String)
            .toList();
        expect(
          tableNames,
          containsAll(<String>['idempotency_records', 'rate_limit_hits']),
        );

        final indexes = db1.selectReadOnly(
          "SELECT name FROM sqlite_master WHERE type = 'index' AND name NOT LIKE 'sqlite_%'",
        );
        final List<String> indexNames = indexes
            .map((row) => row['name']! as String)
            .toList();
        expect(
          indexNames,
          containsAll(<String>[
            'idx_idempotency_expires_at',
            'idx_idempotency_status_lease',
            'idx_rate_limit_client_hit',
            'idx_rate_limit_expires_at',
          ]),
        );

        final fkStatus = db1.selectReadOnly('PRAGMA foreign_keys;');
        expect(fkStatus.first.values.first, 1);

        db1.close();
        expect(db1.isOpen, isFalse);

        // Reopen existing database concurrently and verify safe serialization.
        final List<SqliteBackendDatabase> reopened = await Future.wait(
          <Future<SqliteBackendDatabase>>[
            SqliteBackendDatabase.open(dbPath: dbPath),
            SqliteBackendDatabase.open(dbPath: dbPath),
          ],
        );
        for (final SqliteBackendDatabase handle in reopened) {
          expect(handle.isOpen, isTrue);
          handle.close();
        }
      },
    );

    test('validates SQLite configuration and rejects invalid paths or corrupt DB files', () async {
      final Directory dir = makeTempDir('dhare_b41b_cfg_');

      // Default path is outside system temp directories.
      final BackendConfig defaultCfg = BackendConfig.fromEnvironment(
        const <String, String>{},
      );
      expect(defaultCfg.sqliteDbPath, BackendConfig.defaultSqliteDbPath);
      expect(
        defaultCfg.sqliteDbPath.startsWith(Directory.systemTemp.path),
        isFalse,
      );

      // Invalid paths fail closed.
      for (final String badPath in <String>[
        ':memory:',
        'file:memdb1?mode=memory',
        '../escape.sqlite',
        '${dir.path}/',
        'bad\x00path.sqlite',
      ]) {
        expect(
          () => BackendConfig.fromEnvironment(<String, String>{
            'DHARE_BACKEND_DB_PATH': badPath,
          }),
          throwsA(isA<StateError>()),
        );
      }

      // Invalid numeric/bounds persistence configs fail closed.
      for (final Map<String, String> badEnv in <Map<String, String>>[
        const <String, String>{'DHARE_SQLITE_BUSY_TIMEOUT_MS': 'abc'},
        const <String, String>{'DHARE_SQLITE_BUSY_TIMEOUT_MS': '0'},
        const <String, String>{'DHARE_IDEMPOTENCY_TTL_SECONDS': '10'},
        const <String, String>{'DHARE_PROCESSING_LEASE_SECONDS': '0'},
        const <String, String>{'DHARE_RATE_LIMIT_RETENTION_SECONDS': '15'},
        const <String, String>{'DHARE_CLEANUP_INTERVAL_SECONDS': '-5'},
      ]) {
        expect(
          () => BackendConfig.fromEnvironment(badEnv),
          throwsA(isA<StateError>()),
        );
      }

      // Path pointing to an existing directory fails server startup cleanly without in-memory fallback.
      final BackendConfig dirDbCfg = BackendConfig(
        naraRouterApiKey: secretNaraKey,
        clientBearerToken: clientToken,
        sqliteDbPath: dir.path,
      );
      final DhareBackendServer failingServer = DhareBackendServer(
        config: dirDbCfg,
        gateway: NaraRouterGateway(
          config: dirDbCfg,
          transport: _ControlledTransport(),
        ),
        logger: (_) {},
      );
      await expectLater(
        () => failingServer.start(port: 0),
        throwsA(isA<SqliteStorageException>()),
      );

      // Corrupted SQLite file fails integrity check on startup.
      final String corruptPath = '${dir.path}/corrupt.sqlite';
      File(corruptPath).writeAsStringSync('not-a-valid-sqlite-database-header');
      await expectLater(
        () => SqliteBackendDatabase.open(dbPath: corruptPath),
        throwsA(isA<SqliteStorageException>()),
      );
    });
  });

  group('Phase B4.1B — Persistent Idempotency & Recovery', () {
    test('persists completed responses across restarts, rejects fingerprint conflicts, handles concurrency, expires, and recovers stale/interrupted leases safely', () async {
      final Directory dir = makeTempDir('dhare_b41b_idem_');
      final String dbPath = '${dir.path}/idem.sqlite';
      DateTime fakeNow = DateTime.utc(2026, 12, 11, 12, 0, 0);

      final _ControlledTransport transport1 = _ControlledTransport();
      final BackendConfig cfg = BackendConfig(
        naraRouterApiKey: secretNaraKey,
        clientBearerToken: clientToken,
        sqliteDbPath: dbPath,
        rateLimitPerMinute: 100,
        idempotencyRetention: const Duration(seconds: 120),
        processingLeaseDuration: const Duration(seconds: 20),
        cleanupInterval: const Duration(seconds: 60),
      );

      final DhareBackendServer server1 = DhareBackendServer(
        config: cfg,
        gateway: NaraRouterGateway(config: cfg, transport: transport1),
        logger: (_) {},
        clock: () => fakeNow,
      );
      final int port1 = await server1.start(port: 0);

      // 1. Successful request persists and returns cached=false.
      final r1 = await _sendReq(
        method: 'POST',
        port: port1,
        path: '/v1/sms/interpret',
        bearerToken: clientToken,
        body: _interpretBody(idempotencyKey: 'idem_persist_a'),
      );
      expect(r1.statusCode, 200);
      expect(r1.json['cached'], isFalse);
      expect(transport1.callCount, 1);

      // 2. Duplicate request returns cached=true without hitting upstream.
      final r2 = await _sendReq(
        method: 'POST',
        port: port1,
        path: '/v1/sms/interpret',
        bearerToken: clientToken,
        body: _interpretBody(idempotencyKey: 'idem_persist_a'),
      );
      expect(r2.statusCode, 200);
      expect(r2.json['cached'], isTrue);
      expect(transport1.callCount, 1);

      // 3. Reusing same idempotency_key with different payload fingerprint returns 409 conflict.
      final conflict = await _sendReq(
        method: 'POST',
        port: port1,
        path: '/v1/sms/interpret',
        bearerToken: clientToken,
        body: _interpretBody(
          idempotencyKey: 'idem_persist_a',
          redactedBody: 'BOC Alert: Debited LKR 999.00 on A/C <ACCOUNT_REF> at Other Store on 2026-12-11 10:30',
        ),
      );
      expect(conflict.statusCode, 409);
      expect(conflict.json['error'], 'idempotency_key_conflict');
      expect(transport1.callCount, 1);

      // 4. Concurrent identical requests: second gets 409 request_in_progress; only 1 upstream call occurs.
      final Completer<void> enteredUpstream = Completer<void>();
      final Completer<RawHttpResponse> releaseUpstream =
          Completer<RawHttpResponse>();
      transport1.onCall = (_) {
        if (!enteredUpstream.isCompleted) {
          enteredUpstream.complete();
        }
        return releaseUpstream.future;
      };
      final Future<
        ({int statusCode, Map<String, Object?> json, String rawBody})
      >
      concurrentFirst = _sendReq(
        method: 'POST',
        port: port1,
        path: '/v1/sms/interpret',
        bearerToken: clientToken,
        body: _interpretBody(idempotencyKey: 'idem_concurrent_1'),
      );
      await enteredUpstream.future;

      final concurrentSecond = await _sendReq(
        method: 'POST',
        port: port1,
        path: '/v1/sms/interpret',
        bearerToken: clientToken,
        body: _interpretBody(idempotencyKey: 'idem_concurrent_1'),
      );
      expect(concurrentSecond.statusCode, 409);
      expect(concurrentSecond.json['error'], 'request_in_progress');
      expect(transport1.callCount, 2); // 1 from earlier + 1 in-flight

      releaseUpstream.complete(
        RawHttpResponse(
          statusCode: 200,
          body: jsonEncode(<String, Object?>{
            'choices': <Map<String, Object?>>[
              <String, Object?>{
                'message': <String, Object?>{
                  'content': jsonEncode(<String, Object?>{
                    'transaction_type': 'debit',
                    'amount': 750.0,
                    'currency': 'LKR',
                    'account_reference': '<ACCOUNT_REF>',
                    'description': 'Corner Mart',
                    'available_balance': 9250.0,
                    'transaction_date': '2026-12-11',
                    'transaction_time': '10:30',
                    'extraction_confidence': 0.91,
                    'missing_fields': <String>[],
                    'ambiguity_notes': null,
                  }),
                },
              },
            ],
          }),
        ),
      );
      final firstDone = await concurrentFirst;
      expect(firstDone.statusCode, 200);
      transport1.onCall = null;

      // 5. Interrupted request on shutdown/restart transitions to 'uncertain' and does NOT auto-replay.
      final Completer<void> interruptEntered = Completer<void>();
      final Completer<RawHttpResponse> neverFinishesBeforeStop =
          Completer<RawHttpResponse>();
      transport1.onCall = (_) {
        if (!interruptEntered.isCompleted) {
          interruptEntered.complete();
        }
        return neverFinishesBeforeStop.future;
      };
      final Future<
        ({int statusCode, Map<String, Object?> json, String rawBody})
      >
      interruptedFuture =
          _sendReq(
            method: 'POST',
            port: port1,
            path: '/v1/sms/interpret',
            bearerToken: clientToken,
            body: _interpretBody(idempotencyKey: 'idem_interrupt_1'),
          ).catchError(
            (_) =>
                (statusCode: 0, json: const <String, Object?>{}, rawBody: ''),
          );
      await interruptEntered.future;

      await server1.stop();
      neverFinishesBeforeStop.completeError(StateError('aborted'));
      await interruptedFuture;

      // Start server2 on the SAME database after restart.
      final _ControlledTransport transport2 = _ControlledTransport();
      final DhareBackendServer server2 = DhareBackendServer(
        config: cfg,
        gateway: NaraRouterGateway(config: cfg, transport: transport2),
        logger: (_) {},
        clock: () => fakeNow,
      );
      final int port2 = await server2.start(port: 0);
      addTearDown(server2.stop);

      // 5a. Completed record from server1 survives restart on server2!
      final afterRestartHit = await _sendReq(
        method: 'POST',
        port: port2,
        path: '/v1/sms/interpret',
        bearerToken: clientToken,
        body: _interpretBody(idempotencyKey: 'idem_persist_a'),
      );
      expect(afterRestartHit.statusCode, 200);
      expect(afterRestartHit.json['cached'], isTrue);
      expect(transport2.callCount, 0);

      // 5b. Interrupted request returns explicit uncertain state without replaying upstream!
      final afterInterrupt = await _sendReq(
        method: 'POST',
        port: port2,
        path: '/v1/sms/interpret',
        bearerToken: clientToken,
        body: _interpretBody(idempotencyKey: 'idem_interrupt_1'),
      );
      expect(afterInterrupt.statusCode, 409);
      expect(afterInterrupt.json['error'], 'idempotency_uncertain');
      expect(transport2.callCount, 0);

      // 6. Stale processing lease (e.g. abrupt crash without stop) transitions to uncertain cleanly.
      final SqliteBackendDatabase dbHandle = server2.database!;
      final SqliteIdempotencyStore directStore = SqliteIdempotencyStore(
        database: dbHandle,
      );
      final InterpretSmsRequest parsedStaleReq =
          InterpretSmsRequest.fromValidatedJson(
            _interpretBody(idempotencyKey: 'idem_stale_crash'),
            maxInputChars: 600,
          );
      final String staleFingerprint = directStore.computeRequestFingerprint(
        parsedStaleReq,
        resolvedModel: cfg.defaultModel,
      );
      directStore.acquireOrLookup(
        idempotencyKey: 'idem_stale_crash',
        requestFingerprint: staleFingerprint,
        leaseOwner: 'crashed_pid_99',
        now: fakeNow,
        leaseDuration: const Duration(seconds: 20),
        retentionDuration: const Duration(seconds: 120),
      );
      // Advance clock past processingLeaseDuration (20s), still within retention (120s).
      fakeNow = fakeNow.add(const Duration(seconds: 25));
      final staleRes = await _sendReq(
        method: 'POST',
        port: port2,
        path: '/v1/sms/interpret',
        bearerToken: clientToken,
        body: _interpretBody(idempotencyKey: 'idem_stale_crash'),
      );
      expect(staleRes.statusCode, 409);
      expect(staleRes.json['error'], 'idempotency_uncertain');
      expect(transport2.callCount, 0);

      // 7. Expired record cleanup purges expired records and permits fresh execution after TTL.
      fakeNow = fakeNow.add(const Duration(seconds: 200));
      final int purged = directStore.purgeExpired(now: fakeNow);
      expect(purged, greaterThanOrEqualTo(2));

      final freshAfterExpiry = await _sendReq(
        method: 'POST',
        port: port2,
        path: '/v1/sms/interpret',
        bearerToken: clientToken,
        body: _interpretBody(idempotencyKey: 'idem_persist_a'),
      );
      expect(freshAfterExpiry.statusCode, 200);
      expect(freshAfterExpiry.json['cached'], isFalse);
      expect(transport2.callCount, 1);
    });
  });

  group('Phase B4.1B — Persistent Rate Limiting & Security Guarantees', () {
    test('enforces rate limits across concurrent shared-DB instances, across restarts, across windows, and throttles auth failures', () async {
      final Directory dir = makeTempDir('dhare_b41b_rl_');
      final String dbPath = '${dir.path}/rl.sqlite';
      DateTime fakeNow = DateTime.utc(2026, 12, 11, 14, 0, 0);

      final BackendConfig cfg = BackendConfig(
        naraRouterApiKey: secretNaraKey,
        clientBearerToken: clientToken,
        sqliteDbPath: dbPath,
        rateLimitPerMinute: 3,
        rateLimitRetention: const Duration(minutes: 2),
      );

      final _ControlledTransport tA = _ControlledTransport();
      final _ControlledTransport tB = _ControlledTransport();
      final DhareBackendServer serverA = DhareBackendServer(
        config: cfg,
        gateway: NaraRouterGateway(config: cfg, transport: tA),
        logger: (_) {},
        clock: () => fakeNow,
      );
      final DhareBackendServer serverB = DhareBackendServer(
        config: cfg,
        gateway: NaraRouterGateway(config: cfg, transport: tB),
        logger: (_) {},
        clock: () => fakeNow,
      );

      final int portA = await serverA.start(port: 0);
      final int portB = await serverB.start(port: 0);

      // 1. Two hits on serverA + one on serverB = 3 allowed; 4th hit on serverB gets 429!
      expect(
        (await _sendReq(
          method: 'POST',
          port: portA,
          path: '/v1/sms/interpret',
          bearerToken: clientToken,
          body: _interpretBody(idempotencyKey: 'idem_multi_1'),
        )).statusCode,
        200,
      );
      expect(
        (await _sendReq(
          method: 'POST',
          port: portA,
          path: '/v1/sms/interpret',
          bearerToken: clientToken,
          body: _interpretBody(idempotencyKey: 'idem_multi_2'),
        )).statusCode,
        200,
      );
      expect(
        (await _sendReq(
          method: 'POST',
          port: portB,
          path: '/v1/sms/interpret',
          bearerToken: clientToken,
          body: _interpretBody(idempotencyKey: 'idem_multi_3'),
        )).statusCode,
        200,
      );

      // Spoofed X-Forwarded-For must NOT bypass shared DB rate limit!
      final blocked = await _sendReq(
        method: 'POST',
        port: portB,
        path: '/v1/sms/interpret',
        bearerToken: clientToken,
        extraHeaders: const <String, String>{'x-forwarded-for': '203.0.113.55'},
        body: _interpretBody(idempotencyKey: 'idem_multi_4'),
      );
      expect(blocked.statusCode, 429);

      // 2. Restart persistence: stop A & B, start serverC, limit still enforced in same minute.
      await serverA.stop();
      await serverB.stop();

      final DhareBackendServer serverC = DhareBackendServer(
        config: cfg,
        gateway: NaraRouterGateway(
          config: cfg,
          transport: _ControlledTransport(),
        ),
        logger: (_) {},
        clock: () => fakeNow,
      );
      final int portC = await serverC.start(port: 0);
      addTearDown(serverC.stop);

      final stillBlockedAfterRestart = await _sendReq(
        method: 'POST',
        port: portC,
        path: '/v1/sms/interpret',
        bearerToken: clientToken,
        body: _interpretBody(idempotencyKey: 'idem_multi_5'),
      );
      expect(stillBlockedAfterRestart.statusCode, 429);

      // 3. Advance clock past 1-minute window -> allowed again, and concurrent burst is capped.
      fakeNow = fakeNow.add(const Duration(seconds: 65));
      final concurrentBurst = await Future.wait(
        List<
          Future<({int statusCode, Map<String, Object?> json, String rawBody})>
        >.generate(
          5,
          (int i) => _sendReq(
            method: 'POST',
            port: portC,
            path: '/v1/sms/interpret',
            bearerToken: clientToken,
            body: _interpretBody(idempotencyKey: 'idem_burst_$i'),
          ),
        ),
      );
      final int allowedBurst = concurrentBurst
          .where((r) => r.statusCode == 200)
          .length;
      final int rateLimitedBurst = concurrentBurst
          .where((r) => r.statusCode == 429)
          .length;
      expect(allowedBurst, 3);
      expect(rateLimitedBurst, 2);

      // 4. Auth-failure throttling kicks in cleanly after repeated bad tokens (limit = max(3*2, 10) = 10).
      for (int i = 0; i < 10; i++) {
        final badAuth = await _sendReq(
          method: 'GET',
          port: portC,
          path: '/v1/metrics',
          bearerToken: 'wrong-token-$i',
        );
        expect(badAuth.statusCode, 401);
      }
      final authThrottled = await _sendReq(
        method: 'GET',
        port: portC,
        path: '/v1/metrics',
        bearerToken: 'wrong-token-final',
      );
      expect(authThrottled.statusCode, 429);

      // 5. Direct SqliteRateLimiterStore invalid keys & expired record cleanup.
      final SqliteRateLimiterStore rlStore = SqliteRateLimiterStore(
        database: serverC.database!,
        retention: const Duration(minutes: 2),
      );
      expect(
        () => rlStore.allowRequest(
          clientKey: '',
          now: fakeNow,
          limitPerMinute: 5,
        ),
        throwsArgumentError,
      );
      expect(
        () => rlStore.allowRequest(
          clientKey: 'bad\nkey',
          now: fakeNow,
          limitPerMinute: 5,
        ),
        throwsArgumentError,
      );
      expect(
        () => rlStore.allowRequest(
          clientKey: '127.0.0.1',
          now: fakeNow,
          limitPerMinute: 0,
        ),
        throwsArgumentError,
      );

      fakeNow = fakeNow.add(const Duration(minutes: 5));
      expect(rlStore.purgeExpired(now: fakeNow), greaterThan(0));
    });

    test('never persists API keys, bearer tokens, or raw SMS bodies in SQLite or exposes SQL in errors', () async {
      final Directory dir = makeTempDir('dhare_b41b_sec_');
      final String dbPath = '${dir.path}/sec.sqlite';
      final BackendConfig cfg = BackendConfig(
        naraRouterApiKey: secretNaraKey,
        clientBearerToken: clientToken,
        sqliteDbPath: dbPath,
      );
      final DhareBackendServer server = DhareBackendServer(
        config: cfg,
        gateway: NaraRouterGateway(
          config: cfg,
          transport: _ControlledTransport(),
        ),
        logger: (_) {},
      );
      final int port = await server.start(port: 0);

      const String sensitiveSmsMarker =
          'BOC Secret Raw Body LKR 750.00 A/C 991122334455';
      final ok = await _sendReq(
        method: 'POST',
        port: port,
        path: '/v1/sms/interpret',
        bearerToken: clientToken,
        body: _interpretBody(
          idempotencyKey: 'idem_secret_check_1',
          redactedBody: sensitiveSmsMarker,
        ),
      );
      expect(ok.statusCode, 200);

      // Verify SQLite rows hold no API key, no bearer token, and no raw SMS body.
      final SqliteBackendDatabase db = server.database!;
      final idemRows = db.selectReadOnly('SELECT * FROM idempotency_records');
      final rateRows = db.selectReadOnly('SELECT * FROM rate_limit_hits');
      final String dumpedRows = jsonEncode(<String, Object?>{
        'idempotency': idemRows
            .map((r) => Map<String, Object?>.from(r))
            .toList(),
        'rate_limits': rateRows
            .map((r) => Map<String, Object?>.from(r))
            .toList(),
      });
      expect(dumpedRows, isNot(contains(secretNaraKey)));
      expect(dumpedRows, isNot(contains(clientToken)));
      expect(dumpedRows, isNot(contains('BOC Secret Raw Body')));
      expect(dumpedRows, isNot(contains('991122334455')));

      // Verify conflict error response reveals no SQL, table names, paths, or secrets.
      final conflict = await _sendReq(
        method: 'POST',
        port: port,
        path: '/v1/sms/interpret',
        bearerToken: clientToken,
        body: _interpretBody(
          idempotencyKey: 'idem_secret_check_1',
          redactedBody: 'Different payload',
        ),
      );
      expect(conflict.statusCode, 409);
      expect(conflict.rawBody, isNot(contains('SELECT')));
      expect(conflict.rawBody, isNot(contains('idempotency_records')));
      expect(conflict.rawBody, isNot(contains(dbPath)));
      expect(conflict.rawBody, isNot(contains(secretNaraKey)));

      await server.stop();

      // Raw SQLite file bytes also contain no API key, bearer token, or raw SMS text.
      final String rawDbText = utf8.decode(
        File(dbPath).readAsBytesSync(),
        allowMalformed: true,
      );
      expect(rawDbText, isNot(contains(secretNaraKey)));
      expect(rawDbText, isNot(contains(clientToken)));
      expect(rawDbText, isNot(contains('BOC Secret Raw Body')));
      expect(rawDbText, isNot(contains('991122334455')));
    });
  });
}
