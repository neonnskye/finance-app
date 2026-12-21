import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data' show BytesBuilder;

import 'config.dart';
import 'models.dart';
import 'nararouter_gateway.dart';
import 'sqlite_storage.dart';

/// Persistence-ready interface for sliding-window rate limiting.
///
/// Phase B4.1B uses [SqliteRateLimiterStore] by default for durable persistence
/// across restarts while preserving this interface.
abstract interface class RateLimiterStore {
  /// Returns `true` if a request from [clientKey] at [now] fits within
  /// [limitPerMinute], recording the hit when allowed.
  bool allowRequest({
    required String clientKey,
    required DateTime now,
    required int limitPerMinute,
  });
}

/// Bounded in-memory sliding-window rate limiter store.
class InMemoryRateLimiterStore implements RateLimiterStore {
  /// Creates an [InMemoryRateLimiterStore].
  InMemoryRateLimiterStore({this.maxTrackedKeys = 4096}) {
    if (maxTrackedKeys <= 0) {
      throw ArgumentError.value(
        maxTrackedKeys,
        'maxTrackedKeys',
        'Must be greater than zero.',
      );
    }
  }

  final int maxTrackedKeys;
  final Map<String, List<DateTime>> _buckets = <String, List<DateTime>>{};

  @override
  bool allowRequest({
    required String clientKey,
    required DateTime now,
    required int limitPerMinute,
  }) {
    final String normalizedKey = clientKey.trim();
    if (normalizedKey.isEmpty ||
        normalizedKey.length > 128 ||
        normalizedKey.codeUnits.any((int c) => c < 32 || c == 127)) {
      throw ArgumentError.value(
        clientKey,
        'clientKey',
        'Must be a safe non-empty identifier (1..128 printable chars).',
      );
    }
    if (limitPerMinute <= 0) {
      throw ArgumentError.value(
        limitPerMinute,
        'limitPerMinute',
        'Must be greater than zero.',
      );
    }

    final DateTime utcNow = now.toUtc();
    final DateTime cutoff = utcNow.subtract(const Duration(minutes: 1));
    if (!_buckets.containsKey(normalizedKey)) {
      _pruneExpiredIfNeeded(cutoff);
    }

    final List<DateTime> hits = _buckets.putIfAbsent(
      normalizedKey,
      () => <DateTime>[],
    );
    hits.removeWhere((DateTime ts) => ts.isBefore(cutoff));
    if (hits.length >= limitPerMinute) {
      return false;
    }
    hits.add(utcNow);
    return true;
  }

  void _pruneExpiredIfNeeded(DateTime cutoff) {
    if (_buckets.length < maxTrackedKeys) {
      return;
    }
    final List<String> expiredKeys = <String>[];
    for (final MapEntry<String, List<DateTime>> entry in _buckets.entries) {
      entry.value.removeWhere((DateTime ts) => ts.isBefore(cutoff));
      if (entry.value.isEmpty) {
        expiredKeys.add(entry.key);
      }
    }
    for (final String k in expiredKeys) {
      _buckets.remove(k);
    }
    while (_buckets.length >= maxTrackedKeys) {
      String? lruKey;
      DateTime? oldestLastHit;
      for (final MapEntry<String, List<DateTime>> entry in _buckets.entries) {
        if (entry.value.isEmpty) {
          lruKey = entry.key;
          break;
        }
        final DateTime lastHit = entry.value.last;
        if (oldestLastHit == null || lastHit.isBefore(oldestLastHit)) {
          oldestLastHit = lastHit;
          lruKey = entry.key;
        }
      }
      if (lruKey == null) {
        break;
      }
      _buckets.remove(lruKey);
    }
  }
}

/// Anonymized backend observability metrics (zero SMS content or API keys).
class BackendObservabilityTracker {
  int totalRequests = 0;
  int successfulInterpretations = 0;
  int failedInterpretations = 0;
  int validationRejections = 0;
  int providerTimeouts = 0;
  int rateLimitResponses = 0;
  int promptTokens = 0;
  int completionTokens = 0;
  int totalTokens = 0;
  int _totalDurationMs = 0;
  final Map<String, int> requestsByModel = <String, int>{};

  void recordSuccess({
    required String modelIdentifier,
    required int durationMs,
    TokenUsageStats? usage,
  }) {
    successfulInterpretations += 1;
    _totalDurationMs += durationMs;
    requestsByModel[modelIdentifier] =
        (requestsByModel[modelIdentifier] ?? 0) + 1;
    if (usage != null) {
      promptTokens += usage.promptTokens;
      completionTokens += usage.completionTokens;
      totalTokens += usage.totalTokens;
    }
  }

  void recordFailure({
    required GatewayErrorKind kind,
    String? modelIdentifier,
    required int durationMs,
  }) {
    failedInterpretations += 1;
    _totalDurationMs += durationMs;
    if (modelIdentifier != null && modelIdentifier.isNotEmpty) {
      requestsByModel[modelIdentifier] =
          (requestsByModel[modelIdentifier] ?? 0) + 1;
    }
    switch (kind) {
      case GatewayErrorKind.validationError:
        validationRejections += 1;
      case GatewayErrorKind.timeout:
        providerTimeouts += 1;
      case GatewayErrorKind.rateLimited:
        rateLimitResponses += 1;
      case GatewayErrorKind.missingCredentials:
      case GatewayErrorKind.invalidRequest:
      case GatewayErrorKind.networkError:
      case GatewayErrorKind.providerError:
        break;
    }
  }

  Map<String, Object?> toJson() {
    final double avgMs = totalRequests == 0
        ? 0.0
        : _totalDurationMs / totalRequests;
    return <String, Object?>{
      'total_requests': totalRequests,
      'successful_interpretations': successfulInterpretations,
      'failed_interpretations': failedInterpretations,
      'validation_rejections': validationRejections,
      'provider_timeouts': providerTimeouts,
      'rate_limit_responses': rateLimitResponses,
      'token_usage': <String, int>{
        'prompt_tokens': promptTokens,
        'completion_tokens': completionTokens,
        'total_tokens': totalTokens,
      },
      'average_duration_ms': double.parse(avgMs.toStringAsFixed(2)),
      'requests_by_model': Map<String, int>.unmodifiable(requestsByModel),
    };
  }
}

class _PayloadTooLargeException implements Exception {
  const _PayloadTooLargeException();
}

/// Minimal hardened HTTP server authenticating Dhare app clients and
/// dispatching validated interpretation requests to [NaraRouterGateway].
class DhareBackendServer {
  /// Creates a [DhareBackendServer].
  DhareBackendServer({
    required this.config,
    NaraRouterGateway? gateway,
    BackendObservabilityTracker? metrics,
    SqliteBackendDatabase? database,
    RateLimiterStore? rateLimiterStore,
    IdempotencyStore? idempotencyStore,
    void Function(String logLine)? logger,
    DateTime Function()? clock,
  }) : gateway = gateway ?? NaraRouterGateway(config: config),
       metrics = metrics ?? BackendObservabilityTracker(),
       _database = database,
       _ownsDatabase = database == null,
       _rateLimiter = rateLimiterStore,
       _idempotencyStore = idempotencyStore,
       _logger = logger ?? _defaultLogger,
       _clock = clock ?? DateTime.now,
       _instanceId =
           'srv_${DateTime.now().microsecondsSinceEpoch}_${++_instanceSeq}';

  static int _instanceSeq = 0;

  final BackendConfig config;
  final NaraRouterGateway gateway;
  final BackendObservabilityTracker metrics;
  final bool _ownsDatabase;
  final void Function(String logLine) _logger;
  final DateTime Function() _clock;
  final String _instanceId;

  SqliteBackendDatabase? _database;
  RateLimiterStore? _rateLimiter;
  IdempotencyStore? _idempotencyStore;
  Future<void>? _initFuture;
  Timer? _cleanupTimer;
  bool _isStopping = false;
  HttpServer? _server;

  static void _defaultLogger(String line) {
    stderr.writeln(line);
  }

  /// Exposes the initialized SQLite database handle when SQLite storage is active.
  SqliteBackendDatabase? get database => _database;

  /// Initializes SQLite persistence, recovers stale processing leases, and
  /// schedules non-blocking periodic cleanup before accepting traffic.
  ///
  /// Safe against concurrent calls and never falls back silently to in-memory
  /// storage if SQLite initialization fails.
  Future<void> initializeStorage() {
    final Future<void>? existing = _initFuture;
    if (existing != null) {
      return existing;
    }
    final Future<void> created = _initializeStorageOnce();
    _initFuture = created;
    return created.catchError((Object error, StackTrace stackTrace) {
      if (identical(_initFuture, created)) {
        _initFuture = null;
      }
      Error.throwWithStackTrace(error, stackTrace);
    });
  }

  Future<void> _initializeStorageOnce() async {
    _isStopping = false;
    config.validateSecurityInvariants();

    final bool needsSqlite = _rateLimiter == null || _idempotencyStore == null;
    try {
      if (needsSqlite && _database == null) {
        _database = await SqliteBackendDatabase.open(
          dbPath: config.sqliteDbPath,
          busyTimeout: config.sqliteBusyTimeout,
        );
      }

      if (_database != null && !_database!.isOpen) {
        throw const SqliteStorageException(
          code: 'storage_unavailable',
          message: 'Backend persistence database handle is closed.',
        );
      }

      _rateLimiter ??= SqliteRateLimiterStore(
        database: _database!,
        retention: config.rateLimitRetention,
      );
      _idempotencyStore ??= SqliteIdempotencyStore(database: _database!);

      final DateTime now = _clock();
      final int recoveredCount = _idempotencyStore!
          .recoverStaleProcessingLeases(now: now);
      _runCleanupCycle(now);

      _cleanupTimer?.cancel();
      _cleanupTimer = Timer.periodic(config.cleanupInterval, (_) {
        _runCleanupCycle(_clock());
      });

      _logOperationalEvent(
        event: 'storage_initialized',
        extra: <String, Object?>{'recovered_stale_leases': recoveredCount},
      );
    } on SqliteStorageException catch (e) {
      _logOperationalEvent(
        event: 'storage_init_failed',
        extra: <String, Object?>{'error_code': e.code},
      );
      rethrow;
    } on StateError {
      _logOperationalEvent(
        event: 'storage_init_failed',
        extra: const <String, Object?>{'error_code': 'invalid_config'},
      );
      rethrow;
    }
  }

  void _runCleanupCycle(DateTime now) {
    if (_isStopping) {
      return;
    }
    if (_database != null && !_database!.isOpen) {
      return;
    }
    try {
      _idempotencyStore?.purgeExpired(now: now);
      final RateLimiterStore? limiter = _rateLimiter;
      if (limiter is SqliteRateLimiterStore) {
        limiter.purgeExpired(now: now);
      }
    } catch (_) {
      // Never crash background cleanup timer or expose SQL errors.
    }
  }

  /// Starts listening on the validated loopback (or explicitly opted-in LAN)
  /// host and port (`port == 0` binds an ephemeral port).
  Future<int> start({String? host, int? port}) async {
    final String bindHost = config.resolveValidatedBindHost(host);
    await initializeStorage();
    final HttpServer server = await HttpServer.bind(
      bindHost,
      port ?? config.port,
    );
    _server = server;
    unawaited(
      server.forEach((HttpRequest request) async {
        await handleHttpRequest(request);
      }),
    );
    _logOperationalEvent(
      event: 'server_started',
      extra: <String, Object?>{
        'host': bindHost,
        'port': server.port,
        'environment': config.environment.name,
        'auth_required': config.requiresClientAuth,
        'credentials_configured': config.hasNaraRouterCredentials,
        'model': config.defaultModel,
      },
    );
    return server.port;
  }

  /// Stops the HTTP server, cancels cleanup timers, marks interrupted in-flight
  /// leases from this instance as `uncertain`, and closes owned SQLite handles.
  Future<void> stop() async {
    _isStopping = true;
    _cleanupTimer?.cancel();
    _cleanupTimer = null;

    await _server?.close(force: true);
    _server = null;

    int interruptedCount = 0;
    try {
      if (_database == null || _database!.isOpen) {
        interruptedCount =
            _idempotencyStore?.markInterruptedForOwner(
              leaseOwner: _instanceId,
              now: _clock(),
            ) ??
            0;
      }
    } catch (_) {
      // Best-effort lease transition on shutdown.
    }

    if (_ownsDatabase && _database != null) {
      _database!.close();
    }
    _initFuture = null;
    _logOperationalEvent(
      event: 'server_stopped',
      extra: <String, Object?>{'interrupted_leases_marked': interruptedCount},
    );
  }

  /// Handles an incoming [HttpRequest] safely without exposing stack traces.
  Future<void> handleHttpRequest(HttpRequest request) async {
    try {
      if (!_hasSafeHeaders(request.headers)) {
        await _writeJson(request.response, 400, const <String, Object?>{
          'error': 'invalid_headers',
          'message': 'Request headers violate safety limits.',
        });
        return;
      }

      final String? origin = request.headers.value('origin');
      if (origin != null && !_isOriginPermitted(origin)) {
        await _writeJson(request.response, 403, const <String, Object?>{
          'error': 'origin_forbidden',
          'message': 'Cross-origin access is disabled.',
        });
        return;
      }

      if (request.method == 'OPTIONS') {
        await _writeJson(request.response, 403, const <String, Object?>{
          'error': 'cors_preflight_disabled',
        });
        return;
      }

      if (request.uri.toString().length > 512) {
        await _writeJson(request.response, 400, const <String, Object?>{
          'error': 'invalid_path',
        });
        return;
      }

      final String rawPath = request.uri.path;
      final String requestedPath = request.requestedUri.path;
      if (!_isSafePath(rawPath) || !_isSafePath(requestedPath)) {
        await _writeJson(request.response, 400, const <String, Object?>{
          'error': 'invalid_path',
        });
        return;
      }

      if (request.method == 'GET' && rawPath == '/health') {
        if (request.uri.hasQuery && request.uri.query.isNotEmpty) {
          await _writeJson(request.response, 400, const <String, Object?>{
            'error': 'invalid_request',
            'message': 'Query parameters are not accepted on this endpoint.',
          });
          return;
        }
        final bool storageReady = _isStorageReady;
        await _writeJson(
          request.response,
          storageReady ? 200 : 503,
          <String, Object?>{
            'status': storageReady ? 'ok' : 'degraded',
            'environment': config.environment.name,
            'auth_required': config.requiresClientAuth,
            'credentials_configured': config.hasNaraRouterCredentials,
            'storage_ready': storageReady,
            'model': config.defaultModel,
          },
        );
        return;
      }

      if (!_isStorageReady) {
        await _writeJson(request.response, 503, const <String, Object?>{
          'error': 'storage_unavailable',
          'message': 'Backend persistence storage is not initialized.',
        });
        return;
      }

      if (request.method == 'GET' && rawPath == '/v1/metrics') {
        if (request.uri.hasQuery && request.uri.query.isNotEmpty) {
          await _writeJson(request.response, 400, const <String, Object?>{
            'error': 'invalid_request',
            'message': 'Query parameters are not accepted on this endpoint.',
          });
          return;
        }
        final ({bool ok, int status, String code, String message}) auth =
            _authenticateClient(request);
        if (!auth.ok) {
          if (auth.status == 401 && _isAuthFailureRateLimited(request)) {
            _logOperationalEvent(
              event: 'rate_limited',
              extra: const <String, Object?>{
                'status': 429,
                'path': '/v1/metrics',
                'error_code': 'auth_rate_limited',
              },
            );
            await _writeJson(request.response, 429, const <String, Object?>{
              'error': 'rate_limited',
              'message': 'Too many authentication failures. Try again later.',
            });
            return;
          }
          _logOperationalEvent(
            event: 'auth_rejected',
            extra: <String, Object?>{
              'status': auth.status,
              'path': '/v1/metrics',
              'error_code': auth.code,
            },
          );
          await _writeJson(request.response, auth.status, <String, Object?>{
            'error': auth.code,
            'message': auth.message,
          });
          return;
        }
        await _writeJson(request.response, 200, metrics.toJson());
        return;
      }

      if (request.method == 'POST' && rawPath == '/v1/sms/interpret') {
        await _handleInterpret(request);
        return;
      }

      await _writeJson(request.response, 404, const <String, Object?>{
        'error': 'not_found',
      });
    } on SqliteStorageException catch (e) {
      try {
        await _writeJson(request.response, e.httpStatus, <String, Object?>{
          'error': e.code,
          'message': e.message,
        });
      } catch (_) {
        // Ignore broken client socket during error response write.
      }
    } catch (_) {
      try {
        await _writeJson(request.response, 500, const <String, Object?>{
          'error': 'internal_error',
          'message': 'Unexpected server error.',
        });
      } catch (_) {
        // Ignore broken client socket during error response write.
      }
    }
  }

  bool get _isStorageReady =>
      _rateLimiter != null &&
      _idempotencyStore != null &&
      (_database == null || _database!.isOpen);

  Future<void> _handleInterpret(HttpRequest request) async {
    if (request.uri.hasQuery && request.uri.query.isNotEmpty) {
      await _writeJson(request.response, 400, const <String, Object?>{
        'error': 'invalid_request',
        'message': 'Query parameters are not accepted on this endpoint.',
      });
      return;
    }

    final ({bool ok, int status, String code, String message}) auth =
        _authenticateClient(request);
    if (!auth.ok) {
      if (auth.status == 401 && _isAuthFailureRateLimited(request)) {
        _logOperationalEvent(
          event: 'rate_limited',
          extra: const <String, Object?>{
            'status': 429,
            'path': '/v1/sms/interpret',
            'error_code': 'auth_rate_limited',
          },
        );
        await _writeJson(request.response, 429, const <String, Object?>{
          'error': 'rate_limited',
          'message': 'Too many authentication failures. Try again later.',
        });
        return;
      }
      _logOperationalEvent(
        event: 'auth_rejected',
        extra: <String, Object?>{
          'status': auth.status,
          'path': '/v1/sms/interpret',
          'error_code': auth.code,
        },
      );
      await _writeJson(request.response, auth.status, <String, Object?>{
        'error': auth.code,
        'message': auth.message,
      });
      return;
    }

    if (!_isJsonContentType(request.headers.contentType)) {
      await _writeJson(request.response, 415, const <String, Object?>{
        'error': 'unsupported_media_type',
        'message': 'Content-Type must be application/json.',
      });
      return;
    }

    // Use verified socket remote address only; never trust spoofable headers
    // like X-Forwarded-For, X-Real-IP, or Forwarded unless an explicit trusted proxy exists.
    final String clientKey = _canonicalClientKey(
      request.connectionInfo?.remoteAddress,
    );
    if (!_rateLimiter!.allowRequest(
      clientKey: clientKey,
      now: _clock(),
      limitPerMinute: config.rateLimitPerMinute.clamp(1, 600),
    )) {
      metrics.totalRequests += 1;
      metrics.recordFailure(kind: GatewayErrorKind.rateLimited, durationMs: 0);
      _logOperationalEvent(
        event: 'rate_limited',
        extra: const <String, Object?>{
          'status': 429,
          'path': '/v1/sms/interpret',
          'error_code': 'rate_limited',
        },
      );
      await _writeJson(request.response, 429, const <String, Object?>{
        'error': 'rate_limited',
        'message': 'Too many interpretation requests. Try again later.',
      });
      return;
    }

    if (request.contentLength > config.maxRequestBytes) {
      if (request.contentLength <= config.maxRequestBytes * 8) {
        try {
          await request.drain<void>().timeout(const Duration(seconds: 2));
        } catch (_) {
          // Best-effort bounded drain so clients receive the 413 JSON cleanly.
        }
      }
      await _writeJson(request.response, 413, const <String, Object?>{
        'error': 'payload_too_large',
        'message': 'Request body exceeds maximum permitted size.',
      }, closeConnection: true);
      return;
    }

    final String rawBody;
    try {
      rawBody = await _readBoundedRequestBody(
        request,
        maxBytes: config.maxRequestBytes,
        timeout: config.requestTimeout,
      );
    } on _PayloadTooLargeException {
      await _writeJson(request.response, 413, const <String, Object?>{
        'error': 'payload_too_large',
        'message': 'Request body exceeds maximum permitted size.',
      }, closeConnection: true);
      return;
    } on TimeoutException {
      await _writeJson(request.response, 408, const <String, Object?>{
        'error': 'request_timeout',
        'message': 'Request body upload timed out.',
      });
      return;
    } catch (_) {
      await _writeJson(request.response, 400, const <String, Object?>{
        'error': 'invalid_body',
        'message': 'Request body could not be decoded as UTF-8.',
      });
      return;
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(rawBody);
    } catch (_) {
      await _writeJson(request.response, 400, const <String, Object?>{
        'error': 'invalid_json',
        'message': 'Malformed JSON payload.',
      });
      return;
    }

    final InterpretSmsRequest interpretReq;
    try {
      interpretReq = InterpretSmsRequest.fromValidatedJson(
        decoded,
        maxInputChars: config.maxInputChars,
      );
    } on FormatException catch (e) {
      metrics.totalRequests += 1;
      metrics.recordFailure(
        kind: GatewayErrorKind.invalidRequest,
        durationMs: 0,
      );
      await _writeJson(request.response, 400, <String, Object?>{
        'error': 'invalid_request',
        'message': e.message,
      });
      return;
    }

    final String resolvedModel;
    try {
      resolvedModel = config.resolveModel(interpretReq.requestedModel);
    } on FormatException catch (e) {
      metrics.totalRequests += 1;
      metrics.recordFailure(
        kind: GatewayErrorKind.invalidRequest,
        durationMs: 0,
      );
      await _writeJson(request.response, 400, <String, Object?>{
        'error': GatewayErrorKind.invalidRequest.name,
        'message': e.message,
      });
      return;
    }

    metrics.totalRequests += 1;

    final IdempotencyStore idempotencyStore = _idempotencyStore!;
    final String requestFingerprint = idempotencyStore
        .computeRequestFingerprint(interpretReq, resolvedModel: resolvedModel);
    final DateTime acquireNow = _clock();
    final IdempotencyAcquireResult acquisition = idempotencyStore
        .acquireOrLookup(
          idempotencyKey: interpretReq.idempotencyKey,
          requestFingerprint: requestFingerprint,
          leaseOwner: _instanceId,
          now: acquireNow,
          leaseDuration: config.processingLeaseDuration,
          retentionDuration: config.idempotencyRetention,
        );

    switch (acquisition.kind) {
      case IdempotencyAcquireKind.completed:
        final Map<String, Object?> stored = Map<String, Object?>.from(
          acquisition.cachedResponseJson ?? const <String, Object?>{},
        );
        final String cachedModel =
            (stored['model_id'] as String?) ?? resolvedModel;
        stored['duration_ms'] = 0;
        stored['cached'] = true;
        metrics.recordSuccess(modelIdentifier: cachedModel, durationMs: 0);
        _logSafeEvent(
          status: 200,
          model: cachedModel,
          idempotencyKey: interpretReq.idempotencyKey,
          cached: true,
          durationMs: 0,
        );
        await _writeJson(request.response, 200, stored);
        return;
      case IdempotencyAcquireKind.conflict:
        metrics.recordFailure(
          kind: GatewayErrorKind.invalidRequest,
          modelIdentifier: resolvedModel,
          durationMs: 0,
        );
        await _writeJson(request.response, 409, const <String, Object?>{
          'error': 'idempotency_key_conflict',
          'message': 'Idempotency key was already used with a different request payload.',
        });
        return;
      case IdempotencyAcquireKind.inProgress:
        metrics.recordFailure(
          kind: GatewayErrorKind.invalidRequest,
          modelIdentifier: resolvedModel,
          durationMs: 0,
        );
        await _writeJson(request.response, 409, const <String, Object?>{
          'error': 'request_in_progress',
          'message':
              'A request with this idempotency key is currently in progress.',
        });
        return;
      case IdempotencyAcquireKind.uncertain:
        metrics.recordFailure(
          kind: GatewayErrorKind.providerError,
          modelIdentifier: resolvedModel,
          durationMs: 0,
        );
        await _writeJson(request.response, 409, const <String, Object?>{
          'error': 'idempotency_uncertain',
          'message': 'Previous request with this idempotency key was interrupted before completion could be confirmed; use a new idempotency key to retry.',
        });
        return;
      case IdempotencyAcquireKind.acquired:
        break;
    }

    final Stopwatch sw = Stopwatch()..start();
    try {
      final GatewayInterpretationResult gwResult = await gateway.interpret(
        interpretReq,
      );
      sw.stop();
      final InterpretSmsResponse out = InterpretSmsResponse(
        modelIdentifier: gwResult.modelIdentifier,
        extraction: gwResult.extraction,
        durationMs: sw.elapsedMilliseconds,
        usage: gwResult.usage,
      );
      final Map<String, Object?> outJson = out.toJson();
      idempotencyStore.markCompleted(
        idempotencyKey: interpretReq.idempotencyKey,
        requestFingerprint: requestFingerprint,
        leaseOwner: _instanceId,
        responseJson: outJson,
        now: _clock(),
        retentionDuration: config.idempotencyRetention,
      );
      metrics.recordSuccess(
        modelIdentifier: gwResult.modelIdentifier,
        durationMs: sw.elapsedMilliseconds,
        usage: gwResult.usage,
      );
      _logSafeEvent(
        status: 200,
        model: gwResult.modelIdentifier,
        idempotencyKey: interpretReq.idempotencyKey,
        cached: false,
        durationMs: sw.elapsedMilliseconds,
        totalTokens: gwResult.usage?.totalTokens,
      );
      await _writeJson(request.response, 200, outJson);
    } on NaraRouterGatewayException catch (e) {
      sw.stop();
      try {
        idempotencyStore.markFailedRetryable(
          idempotencyKey: interpretReq.idempotencyKey,
          requestFingerprint: requestFingerprint,
          leaseOwner: _instanceId,
          httpStatus: e.httpStatus,
          errorCode: e.kind.name,
          now: _clock(),
          retentionDuration: config.idempotencyRetention,
        );
      } catch (_) {
        // Preserve upstream failure reporting if DB cleanup fails.
      }
      metrics.recordFailure(
        kind: e.kind,
        modelIdentifier: resolvedModel,
        durationMs: sw.elapsedMilliseconds,
      );
      _logSafeEvent(
        status: e.httpStatus,
        model: resolvedModel,
        idempotencyKey: interpretReq.idempotencyKey,
        cached: false,
        durationMs: sw.elapsedMilliseconds,
        errorKind: e.kind.name,
        providerAvailable:
            e.kind != GatewayErrorKind.missingCredentials &&
            e.kind != GatewayErrorKind.networkError &&
            e.kind != GatewayErrorKind.timeout &&
            e.kind != GatewayErrorKind.providerError,
      );
      await _writeJson(request.response, e.httpStatus, <String, Object?>{
        'error': e.kind.name,
        'message': e.message,
        if (e.retryAfterSeconds != null)
          'retry_after_seconds': e.retryAfterSeconds,
      });
    } catch (_) {
      sw.stop();
      try {
        idempotencyStore.markFailedRetryable(
          idempotencyKey: interpretReq.idempotencyKey,
          requestFingerprint: requestFingerprint,
          leaseOwner: _instanceId,
          httpStatus: 500,
          errorCode: 'internal_error',
          now: _clock(),
          retentionDuration: config.idempotencyRetention,
        );
      } catch (_) {
        // Best-effort cleanup without leaking details.
      }
      rethrow;
    }
  }

  ({bool ok, int status, String code, String message}) _authenticateClient(
    HttpRequest request,
  ) {
    if (!config.requiresClientAuth) {
      return (ok: true, status: 200, code: '', message: '');
    }

    if (!config.hasClientToken) {
      return (
        ok: false,
        status: 503,
        code: 'auth_not_configured',
        message: 'Client authentication token is required in this mode.',
      );
    }

    final List<String>? authHeaders =
        request.headers[HttpHeaders.authorizationHeader];
    if (authHeaders == null || authHeaders.length != 1) {
      return (
        ok: false,
        status: 401,
        code: 'unauthorized',
        message: 'Missing or invalid bearer authentication.',
      );
    }
    final String auth = authHeaders.single;
    if (auth.length > 512) {
      return (
        ok: false,
        status: 401,
        code: 'unauthorized',
        message: 'Missing or invalid bearer authentication.',
      );
    }
    const String prefix = 'Bearer ';
    if (!auth.startsWith(prefix)) {
      return (
        ok: false,
        status: 401,
        code: 'unauthorized',
        message: 'Missing or invalid bearer authentication.',
      );
    }

    final String supplied = auth.substring(prefix.length).trim();
    final String expected = config.clientBearerToken!.trim();
    if (!_constantTimeEquals(supplied, expected)) {
      return (
        ok: false,
        status: 401,
        code: 'unauthorized',
        message: 'Missing or invalid bearer authentication.',
      );
    }
    return (ok: true, status: 200, code: '', message: '');
  }

  /// Constant-time string comparison over UTF-8 code units so comparison timing
  /// does not vary on early character mismatches.
  static bool _constantTimeEquals(String a, String b) {
    final List<int> bytesA = utf8.encode(a);
    final List<int> bytesB = utf8.encode(b);
    final int maxLen = bytesA.length > bytesB.length
        ? bytesA.length
        : bytesB.length;
    int diff = bytesA.length ^ bytesB.length;
    for (int i = 0; i < maxLen; i++) {
      final int byteA = i < bytesA.length ? bytesA[i] : 0;
      final int byteB = i < bytesB.length ? bytesB[i] : 0;
      diff |= byteA ^ byteB;
    }
    return diff == 0;
  }

  bool _isOriginPermitted(String origin) {
    final String? allowed = config.allowedCorsOrigin?.trim();
    if (allowed == null || allowed.isEmpty || allowed == '*') {
      return false;
    }
    return origin.trim() == allowed;
  }

  static bool _hasSafeHeaders(HttpHeaders headers) {
    int headerCount = 0;
    bool unsafe = false;
    headers.forEach((String name, List<String> values) {
      if (unsafe) return;
      headerCount += 1;
      if (headerCount > 64 || name.length > 128) {
        unsafe = true;
        return;
      }
      final String lowerName = name.toLowerCase();
      if ((lowerName == HttpHeaders.authorizationHeader ||
              lowerName == HttpHeaders.contentTypeHeader) &&
          values.length > 1) {
        unsafe = true;
        return;
      }
      for (final String value in values) {
        if (value.length > 4096) {
          unsafe = true;
          return;
        }
        for (final int code in value.codeUnits) {
          if (code == 127 || (code < 32 && code != 9)) {
            unsafe = true;
            return;
          }
        }
      }
    });
    return !unsafe;
  }

  bool _isAuthFailureRateLimited(HttpRequest request) {
    final String clientKey = _canonicalClientKey(
      request.connectionInfo?.remoteAddress,
    );
    final int authLimit = (config.rateLimitPerMinute * 2).clamp(10, 1200);
    return !_rateLimiter!.allowRequest(
      clientKey: 'auth_fail:$clientKey',
      now: _clock(),
      limitPerMinute: authLimit,
    );
  }

  static String _canonicalClientKey(InternetAddress? address) {
    if (address == null) {
      return 'unknown';
    }
    final String raw = address.address.trim().toLowerCase();
    if (raw.startsWith('::ffff:')) {
      return raw.substring('::ffff:'.length);
    }
    return raw.isEmpty ? 'unknown' : raw;
  }

  static bool _isSafePath(String path) {
    if (path.isEmpty || path.length > 256) {
      return false;
    }
    final String decoded;
    try {
      decoded = Uri.decodeFull(path);
    } on ArgumentError {
      return false;
    }
    for (final String candidate in <String>[path, decoded]) {
      final String lower = candidate.toLowerCase();
      if (lower.contains('..') ||
          lower.contains('%00') ||
          lower.contains('%2e') ||
          lower.contains('%2f') ||
          lower.contains('%5c') ||
          candidate.contains('\\') ||
          candidate.contains('//') ||
          candidate.codeUnits.any((int c) => c < 32 || c == 127)) {
        return false;
      }
    }
    return true;
  }

  static bool _isJsonContentType(ContentType? ct) {
    if (ct == null) {
      return false;
    }
    return ct.mimeType.toLowerCase() == 'application/json';
  }

  static Future<String> _readBoundedRequestBody(
    HttpRequest request, {
    required int maxBytes,
    required Duration timeout,
  }) async {
    final BytesBuilder builder = BytesBuilder(copy: false);
    int seenBytes = 0;
    bool exceeded = false;
    final int hardAbortBytes = maxBytes * 8;

    await (() async {
      await for (final List<int> chunk in request) {
        seenBytes += chunk.length;
        if (seenBytes > hardAbortBytes) {
          throw const _PayloadTooLargeException();
        }
        if (seenBytes > maxBytes) {
          exceeded = true;
        } else if (!exceeded) {
          builder.add(chunk);
        }
      }
    })().timeout(timeout);
    if (exceeded) {
      throw const _PayloadTooLargeException();
    }
    return utf8.decode(builder.takeBytes());
  }

  /// Emits operational lifecycle/security telemetry strictly without secrets or SMS data.
  void _logOperationalEvent({
    required String event,
    Map<String, Object?> extra = const <String, Object?>{},
  }) {
    final Map<String, Object?> payload = <String, Object?>{
      'ts': _clock().toUtc().toIso8601String(),
      'event': event,
      ...extra,
    };
    _logger(jsonEncode(payload));
  }

  /// Emits operational telemetry strictly without SMS text, sender strings, or secrets.
  void _logSafeEvent({
    required int status,
    required String model,
    required String idempotencyKey,
    required bool cached,
    required int durationMs,
    int? totalTokens,
    String? errorKind,
    bool providerAvailable = true,
  }) {
    final Map<String, Object?> event = <String, Object?>{
      'ts': _clock().toUtc().toIso8601String(),
      'event': 'sms_interpret',
      'status': status,
      'model': model,
      'idempotency_key_prefix': idempotencyKey.length > 8
          ? idempotencyKey.substring(0, 8)
          : idempotencyKey,
      'cached': cached,
      'duration_ms': durationMs,
      'provider_available': providerAvailable,
      if (totalTokens != null) 'total_tokens': totalTokens,
      if (errorKind != null) 'error_kind': errorKind,
    };
    _logger(jsonEncode(event));
  }

  Future<void> _writeJson(
    HttpResponse response,
    int statusCode,
    Map<String, Object?> body, {
    bool closeConnection = false,
  }) async {
    response.statusCode = statusCode;
    response.headers.contentType = ContentType.json;
    response.headers.set('X-Content-Type-Options', 'nosniff');
    response.headers.set('Cache-Control', 'no-store');
    response.headers.set('X-Frame-Options', 'DENY');
    if (closeConnection) {
      response.headers.set(HttpHeaders.connectionHeader, 'close');
    }
    final String? allowedOrigin = config.allowedCorsOrigin?.trim();
    if (allowedOrigin != null &&
        allowedOrigin.isNotEmpty &&
        allowedOrigin != '*') {
      response.headers.set('Access-Control-Allow-Origin', allowedOrigin);
      response.headers.set('Vary', 'Origin');
    }
    response.write(jsonEncode(body));
    await response.flush();
    await response.close();
  }
}
