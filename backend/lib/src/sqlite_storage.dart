import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import 'config.dart';
import 'models.dart';
import 'server.dart';

/// Sanitized persistence error raised without exposing raw SQL statements,
/// credentials, or SMS contents.
class SqliteStorageException implements Exception {
  /// Creates a [SqliteStorageException].
  const SqliteStorageException({
    required this.code,
    required this.message,
    this.httpStatus = 503,
  });

  final String code;
  final String message;
  final int httpStatus;

  @override
  String toString() => 'SqliteStorageException($code: $message)';
}

/// Dedicated backend SQLite database manager isolated from Flutter's Drift DB.
class SqliteBackendDatabase {
  SqliteBackendDatabase._({
    required Database db,
    required this.canonicalPath,
    required this.busyTimeout,
  }) : _db = db;

  static const int currentSchemaVersion = 1;
  static final Map<String, Completer<void>> _initLocks =
      <String, Completer<void>>{};

  final Database _db;
  final String canonicalPath;
  final Duration busyTimeout;
  bool _isClosed = false;

  /// Whether this database handle is currently open and usable.
  bool get isOpen => !_isClosed;

  /// Opens (or creates) the backend SQLite database at [dbPath] safely,
  /// serializing concurrent initialization on the same canonical path.
  static Future<SqliteBackendDatabase> open({
    required String dbPath,
    Duration busyTimeout = const Duration(milliseconds: 5000),
    bool enableWal = true,
  }) async {
    final String validated = BackendConfig.validateDatabasePath(dbPath);
    if (busyTimeout <= Duration.zero ||
        busyTimeout > const Duration(minutes: 1)) {
      throw const SqliteStorageException(
        code: 'storage_init_failed',
        message: 'SQLite busy timeout configuration is out of bounds.',
      );
    }

    final String canonical = p.normalize(p.absolute(validated));

    // Serialize concurrent opens on the same path within this isolate to
    // eliminate schema/WAL initialization races.
    while (true) {
      final Completer<void>? existing = _initLocks[canonical];
      if (existing == null) {
        break;
      }
      try {
        await existing.future;
      } catch (_) {
        // Proceed after prior failed initialization settles.
      }
    }

    final Completer<void> lock = Completer<void>();
    _initLocks[canonical] = lock;
    try {
      return _openSync(
        canonicalPath: canonical,
        busyTimeout: busyTimeout,
        enableWal: enableWal,
      );
    } finally {
      if (!lock.isCompleted) {
        lock.complete();
      }
      if (identical(_initLocks[canonical], lock)) {
        _initLocks.remove(canonical);
      }
    }
  }

  static SqliteBackendDatabase _openSync({
    required String canonicalPath,
    required Duration busyTimeout,
    required bool enableWal,
  }) {
    if (Directory(canonicalPath).existsSync()) {
      throw const SqliteStorageException(
        code: 'storage_init_failed',
        message: 'Configured SQLite path points to an existing directory.',
      );
    }

    final String parentDir = p.dirname(canonicalPath);
    if (File(parentDir).existsSync()) {
      throw const SqliteStorageException(
        code: 'storage_init_failed',
        message: 'Configured SQLite parent path is an existing file.',
      );
    }

    try {
      Directory(parentDir).createSync(recursive: true);
    } on FileSystemException {
      throw const SqliteStorageException(
        code: 'storage_init_failed',
        message: 'Failed to create SQLite database directory.',
      );
    }

    Database? db;
    try {
      db = sqlite3.open(canonicalPath);
      final int busyMs = busyTimeout.inMilliseconds.clamp(100, 60000);
      db.execute('PRAGMA foreign_keys = ON;');
      db.execute('PRAGMA busy_timeout = $busyMs;');
      if (enableWal) {
        db.execute('PRAGMA journal_mode = WAL;');
      }
      db.execute('PRAGMA synchronous = FULL;');

      final ResultSet check = db.select('PRAGMA quick_check(1);');
      if (check.isEmpty || check.first.values.first != 'ok') {
        throw const SqliteStorageException(
          code: 'storage_corrupt',
          message: 'SQLite integrity check failed during startup.',
        );
      }

      _initializeSchema(db);
      final SqliteBackendDatabase wrapped = SqliteBackendDatabase._(
        db: db,
        canonicalPath: canonicalPath,
        busyTimeout: busyTimeout,
      );
      db = null;
      return wrapped;
    } on SqliteStorageException {
      rethrow;
    } on SqliteException catch (e) {
      final int code = e.extendedResultCode & 0xff;
      throw SqliteStorageException(
        code: code == 5
            ? 'storage_busy'
            : (code == 11 || code == 26
                  ? 'storage_corrupt'
                  : 'storage_init_failed'),
        message: 'Failed to initialize backend SQLite persistence store.',
      );
    } catch (_) {
      throw const SqliteStorageException(
        code: 'storage_init_failed',
        message: 'Failed to initialize backend SQLite persistence store.',
      );
    } finally {
      if (db != null) {
        try {
          db.close();
        } catch (_) {
          // Best-effort cleanup on failed open.
        }
      }
    }
  }

  static void _initializeSchema(Database db) {
    db.execute('BEGIN IMMEDIATE;');
    try {
      db.execute('''
        CREATE TABLE IF NOT EXISTS idempotency_records (
          idempotency_key TEXT NOT NULL PRIMARY KEY,
          request_fingerprint TEXT NOT NULL,
          status TEXT NOT NULL CHECK (
            status IN ('processing', 'completed', 'failed_retryable', 'uncertain')
          ),
          response_json TEXT,
          error_code TEXT,
          http_status INTEGER,
          lease_owner TEXT,
          lease_expires_at_ms INTEGER,
          created_at_ms INTEGER NOT NULL,
          updated_at_ms INTEGER NOT NULL,
          expires_at_ms INTEGER NOT NULL
        ) STRICT;
      ''');
      db.execute('''
        CREATE INDEX IF NOT EXISTS idx_idempotency_expires_at
          ON idempotency_records (expires_at_ms);
      ''');
      db.execute('''
        CREATE INDEX IF NOT EXISTS idx_idempotency_status_lease
          ON idempotency_records (status, lease_expires_at_ms);
      ''');

      db.execute('''
        CREATE TABLE IF NOT EXISTS rate_limit_hits (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          client_key TEXT NOT NULL,
          hit_at_ms INTEGER NOT NULL,
          expires_at_ms INTEGER NOT NULL
        ) STRICT;
      ''');
      db.execute('''
        CREATE INDEX IF NOT EXISTS idx_rate_limit_client_hit
          ON rate_limit_hits (client_key, hit_at_ms);
      ''');
      db.execute('''
        CREATE INDEX IF NOT EXISTS idx_rate_limit_expires_at
          ON rate_limit_hits (expires_at_ms);
      ''');

      db.execute('PRAGMA user_version = $currentSchemaVersion;');
      db.execute('COMMIT;');
    } catch (_) {
      try {
        db.execute('ROLLBACK;');
      } catch (_) {}
      rethrow;
    }
  }

  /// Executes [action] inside an atomic `BEGIN IMMEDIATE` transaction.
  T runInTransaction<T>(T Function(Database db) action) {
    if (_isClosed) {
      throw const SqliteStorageException(
        code: 'storage_unavailable',
        message: 'Backend persistence store is closed.',
      );
    }

    const int maxBusyRetries = 3;
    for (int attempt = 1; attempt <= maxBusyRetries; attempt++) {
      try {
        _db.execute('BEGIN IMMEDIATE;');
        try {
          final T result = action(_db);
          _db.execute('COMMIT;');
          return result;
        } catch (_) {
          try {
            _db.execute('ROLLBACK;');
          } catch (_) {}
          rethrow;
        }
      } on SqliteException catch (e) {
        final int baseCode = e.extendedResultCode & 0xff;
        if (baseCode == 5 && attempt < maxBusyRetries) {
          sleep(Duration(milliseconds: 15 * attempt));
          continue;
        }
        throw SqliteStorageException(
          code: baseCode == 5 ? 'storage_busy' : 'storage_error',
          message: baseCode == 5
              ? 'Backend persistence store is temporarily busy.'
              : 'Backend persistence operation failed.',
        );
      }
    }
    throw const SqliteStorageException(
      code: 'storage_busy',
      message: 'Backend persistence store is temporarily busy.',
    );
  }

  /// Runs a read-only inspection query (intended for diagnostics/tests).
  ResultSet selectReadOnly(String sql, [List<Object?> parameters = const []]) {
    if (_isClosed) {
      throw const SqliteStorageException(
        code: 'storage_unavailable',
        message: 'Backend persistence store is closed.',
      );
    }
    try {
      return _db.select(sql, parameters);
    } on SqliteException {
      throw const SqliteStorageException(
        code: 'storage_error',
        message: 'Backend persistence query failed.',
      );
    }
  }

  /// Closes the underlying SQLite connection gracefully after checkpointing WAL.
  void close() {
    if (_isClosed) {
      return;
    }
    _isClosed = true;
    try {
      _db.execute('PRAGMA wal_checkpoint(TRUNCATE);');
    } catch (_) {
      // Best-effort WAL checkpoint before close.
    }
    _db.close();
  }
}

/// Outcome of acquiring or looking up an idempotency record.
enum IdempotencyAcquireKind {
  acquired,
  completed,
  conflict,
  inProgress,
  uncertain,
}

/// Result returned by [IdempotencyStore.acquireOrLookup].
class IdempotencyAcquireResult {
  /// Creates an [IdempotencyAcquireResult].
  const IdempotencyAcquireResult({required this.kind, this.cachedResponseJson});

  final IdempotencyAcquireKind kind;
  final Map<String, Object?>? cachedResponseJson;
}

/// Abstraction for persistent idempotency coordination across restarts.
abstract interface class IdempotencyStore {
  /// Computes a privacy-preserving SHA-256 request fingerprint without storing
  /// raw SMS text or secrets.
  String computeRequestFingerprint(
    InterpretSmsRequest request, {
    required String resolvedModel,
  });

  /// Atomically looks up [idempotencyKey] or acquires a processing lease.
  IdempotencyAcquireResult acquireOrLookup({
    required String idempotencyKey,
    required String requestFingerprint,
    required String leaseOwner,
    required DateTime now,
    required Duration leaseDuration,
    required Duration retentionDuration,
  });

  /// Marks an active processing lease as completed with sanitized [responseJson].
  void markCompleted({
    required String idempotencyKey,
    required String requestFingerprint,
    required String leaseOwner,
    required Map<String, Object?> responseJson,
    required DateTime now,
    required Duration retentionDuration,
  });

  /// Marks an active processing lease as definitively failed so a client may
  /// safely retry later without storing sensitive details.
  void markFailedRetryable({
    required String idempotencyKey,
    required String requestFingerprint,
    required String leaseOwner,
    required int httpStatus,
    required String errorCode,
    required DateTime now,
    required Duration retentionDuration,
  });

  /// Transitions interrupted processing records for [leaseOwner] during
  /// graceful shutdown into the explicit `uncertain` recovery state.
  int markInterruptedForOwner({
    required String leaseOwner,
    required DateTime now,
  });

  /// Transitions expired processing leases into the explicit `uncertain`
  /// recovery state on startup.
  int recoverStaleProcessingLeases({required DateTime now});

  /// Deletes expired idempotency records and returns the count removed.
  int purgeExpired({required DateTime now});
}

/// SQLite-backed transactional implementation of [IdempotencyStore].
class SqliteIdempotencyStore implements IdempotencyStore {
  /// Creates a [SqliteIdempotencyStore].
  const SqliteIdempotencyStore({required this.database});

  final SqliteBackendDatabase database;

  @override
  String computeRequestFingerprint(
    InterpretSmsRequest request, {
    required String resolvedModel,
  }) {
    final String canonicalPayload = jsonEncode(<String, Object?>{
      'redacted_body': request.redactedBody,
      'sanitized_sender': request.sanitizedSender,
      'trusted_bank_format': request.trustedBankFormat,
      'notification_timestamp_iso': request.notificationTimestampIso,
      'expected_currency_hint': request.expectedCurrencyHint ?? '',
      'resolved_model': resolvedModel,
    });
    return sha256.convert(utf8.encode(canonicalPayload)).toString();
  }

  @override
  IdempotencyAcquireResult acquireOrLookup({
    required String idempotencyKey,
    required String requestFingerprint,
    required String leaseOwner,
    required DateTime now,
    required Duration leaseDuration,
    required Duration retentionDuration,
  }) {
    final int nowMs = now.toUtc().millisecondsSinceEpoch;
    final int leaseExpiresMs = nowMs + leaseDuration.inMilliseconds;
    final int expiresAtMs = nowMs + retentionDuration.inMilliseconds;

    return database.runInTransaction((Database db) {
      final ResultSet rows = db.select(
        '''
        SELECT request_fingerprint, status, response_json, lease_owner,
               lease_expires_at_ms, expires_at_ms
        FROM idempotency_records
        WHERE idempotency_key = ?
        ''',
        <Object?>[idempotencyKey],
      );

      if (rows.isNotEmpty) {
        final Row row = rows.first;
        final int rowExpiresMs = row['expires_at_ms']! as int;
        if (rowExpiresMs <= nowMs) {
          db.execute(
            'DELETE FROM idempotency_records WHERE idempotency_key = ?',
            <Object?>[idempotencyKey],
          );
        } else {
          final String storedFingerprint =
              row['request_fingerprint']! as String;
          if (storedFingerprint != requestFingerprint) {
            return const IdempotencyAcquireResult(
              kind: IdempotencyAcquireKind.conflict,
            );
          }

          final String status = row['status']! as String;
          if (status == 'completed') {
            final String? rawJson = row['response_json'] as String?;
            if (rawJson == null || rawJson.isEmpty) {
              return const IdempotencyAcquireResult(
                kind: IdempotencyAcquireKind.uncertain,
              );
            }
            final Object? decoded = jsonDecode(rawJson);
            if (decoded is! Map<Object?, Object?>) {
              return const IdempotencyAcquireResult(
                kind: IdempotencyAcquireKind.uncertain,
              );
            }
            return IdempotencyAcquireResult(
              kind: IdempotencyAcquireKind.completed,
              cachedResponseJson: Map<String, Object?>.from(decoded),
            );
          }

          if (status == 'uncertain') {
            return const IdempotencyAcquireResult(
              kind: IdempotencyAcquireKind.uncertain,
            );
          }

          if (status == 'processing') {
            final int leaseExp = (row['lease_expires_at_ms'] as int?) ?? 0;
            if (leaseExp > nowMs) {
              return const IdempotencyAcquireResult(
                kind: IdempotencyAcquireKind.inProgress,
              );
            }
            // Stale lease from an interrupted request: never automatically
            // replay an uncertain upstream LLM request.
            db.execute(
              '''
              UPDATE idempotency_records
              SET status = 'uncertain',
                  error_code = 'stale_processing_lease',
                  lease_owner = NULL,
                  lease_expires_at_ms = NULL,
                  updated_at_ms = ?
              WHERE idempotency_key = ?
              ''',
              <Object?>[nowMs, idempotencyKey],
            );
            return const IdempotencyAcquireResult(
              kind: IdempotencyAcquireKind.uncertain,
            );
          }

          if (status == 'failed_retryable') {
            db.execute(
              '''
              UPDATE idempotency_records
              SET status = 'processing',
                  response_json = NULL,
                  error_code = NULL,
                  http_status = NULL,
                  lease_owner = ?,
                  lease_expires_at_ms = ?,
                  updated_at_ms = ?,
                  expires_at_ms = ?
              WHERE idempotency_key = ?
              ''',
              <Object?>[
                leaseOwner,
                leaseExpiresMs,
                nowMs,
                expiresAtMs,
                idempotencyKey,
              ],
            );
            return const IdempotencyAcquireResult(
              kind: IdempotencyAcquireKind.acquired,
            );
          }
        }
      }

      db.execute(
        '''
        INSERT INTO idempotency_records (
          idempotency_key,
          request_fingerprint,
          status,
          response_json,
          error_code,
          http_status,
          lease_owner,
          lease_expires_at_ms,
          created_at_ms,
          updated_at_ms,
          expires_at_ms
        ) VALUES (?, ?, 'processing', NULL, NULL, NULL, ?, ?, ?, ?, ?)
        ''',
        <Object?>[
          idempotencyKey,
          requestFingerprint,
          leaseOwner,
          leaseExpiresMs,
          nowMs,
          nowMs,
          expiresAtMs,
        ],
      );
      return const IdempotencyAcquireResult(
        kind: IdempotencyAcquireKind.acquired,
      );
    });
  }

  @override
  void markCompleted({
    required String idempotencyKey,
    required String requestFingerprint,
    required String leaseOwner,
    required Map<String, Object?> responseJson,
    required DateTime now,
    required Duration retentionDuration,
  }) {
    final int nowMs = now.toUtc().millisecondsSinceEpoch;
    final int expiresAtMs = nowMs + retentionDuration.inMilliseconds;
    final String encoded = jsonEncode(responseJson);

    database.runInTransaction((Database db) {
      db.execute(
        '''
        UPDATE idempotency_records
        SET status = 'completed',
            response_json = ?,
            error_code = NULL,
            http_status = 200,
            lease_owner = NULL,
            lease_expires_at_ms = NULL,
            updated_at_ms = ?,
            expires_at_ms = ?
        WHERE idempotency_key = ?
          AND request_fingerprint = ?
          AND status = 'processing'
          AND lease_owner = ?
        ''',
        <Object?>[
          encoded,
          nowMs,
          expiresAtMs,
          idempotencyKey,
          requestFingerprint,
          leaseOwner,
        ],
      );
    });
  }

  @override
  void markFailedRetryable({
    required String idempotencyKey,
    required String requestFingerprint,
    required String leaseOwner,
    required int httpStatus,
    required String errorCode,
    required DateTime now,
    required Duration retentionDuration,
  }) {
    final int nowMs = now.toUtc().millisecondsSinceEpoch;
    final int expiresAtMs = nowMs + retentionDuration.inMilliseconds;

    database.runInTransaction((Database db) {
      db.execute(
        '''
        UPDATE idempotency_records
        SET status = 'failed_retryable',
            response_json = NULL,
            error_code = ?,
            http_status = ?,
            lease_owner = NULL,
            lease_expires_at_ms = NULL,
            updated_at_ms = ?,
            expires_at_ms = ?
        WHERE idempotency_key = ?
          AND request_fingerprint = ?
          AND status = 'processing'
          AND lease_owner = ?
        ''',
        <Object?>[
          errorCode,
          httpStatus,
          nowMs,
          expiresAtMs,
          idempotencyKey,
          requestFingerprint,
          leaseOwner,
        ],
      );
    });
  }

  @override
  int markInterruptedForOwner({
    required String leaseOwner,
    required DateTime now,
  }) {
    final int nowMs = now.toUtc().millisecondsSinceEpoch;
    return database.runInTransaction((Database db) {
      db.execute(
        '''
        UPDATE idempotency_records
        SET status = 'uncertain',
            error_code = 'interrupted_on_shutdown',
            lease_owner = NULL,
            lease_expires_at_ms = NULL,
            updated_at_ms = ?
        WHERE status = 'processing'
          AND lease_owner = ?
        ''',
        <Object?>[nowMs, leaseOwner],
      );
      return db.updatedRows;
    });
  }

  @override
  int recoverStaleProcessingLeases({required DateTime now}) {
    final int nowMs = now.toUtc().millisecondsSinceEpoch;
    return database.runInTransaction((Database db) {
      db.execute(
        '''
        UPDATE idempotency_records
        SET status = 'uncertain',
            error_code = 'stale_processing_lease',
            lease_owner = NULL,
            lease_expires_at_ms = NULL,
            updated_at_ms = ?
        WHERE status = 'processing'
          AND (lease_expires_at_ms IS NULL OR lease_expires_at_ms <= ?)
        ''',
        <Object?>[nowMs, nowMs],
      );
      return db.updatedRows;
    });
  }

  @override
  int purgeExpired({required DateTime now}) {
    final int nowMs = now.toUtc().millisecondsSinceEpoch;
    return database.runInTransaction((Database db) {
      db.execute(
        'DELETE FROM idempotency_records WHERE expires_at_ms <= ?',
        <Object?>[nowMs],
      );
      return db.updatedRows;
    });
  }
}

/// SQLite-backed sliding-window implementation of [RateLimiterStore].
class SqliteRateLimiterStore implements RateLimiterStore {
  /// Creates a [SqliteRateLimiterStore].
  SqliteRateLimiterStore({
    required this.database,
    this.retention = const Duration(minutes: 5),
    this.maxTrackedRows = 100000,
  }) {
    if (retention < const Duration(minutes: 1)) {
      throw ArgumentError.value(
        retention,
        'retention',
        'Must be at least 1 minute.',
      );
    }
    if (maxTrackedRows <= 0) {
      throw ArgumentError.value(
        maxTrackedRows,
        'maxTrackedRows',
        'Must be greater than zero.',
      );
    }
  }

  final SqliteBackendDatabase database;
  final Duration retention;
  final int maxTrackedRows;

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

    final int nowMs = now.toUtc().millisecondsSinceEpoch;
    final int cutoffMs = nowMs - const Duration(minutes: 1).inMilliseconds;
    final int expiresAtMs = nowMs + retention.inMilliseconds;

    return database.runInTransaction((Database db) {
      db.execute(
        'DELETE FROM rate_limit_hits WHERE client_key = ? AND hit_at_ms < ?',
        <Object?>[normalizedKey, cutoffMs],
      );

      final ResultSet countRows = db.select(
        '''
        SELECT COUNT(*) AS hit_count
        FROM rate_limit_hits
        WHERE client_key = ? AND hit_at_ms >= ?
        ''',
        <Object?>[normalizedKey, cutoffMs],
      );
      final int currentHits = countRows.first['hit_count']! as int;
      if (currentHits >= limitPerMinute) {
        return false;
      }

      // Prevent unbounded database table growth under high key cardinality.
      final ResultSet totalRows = db.select(
        'SELECT COUNT(*) AS total_count FROM rate_limit_hits',
      );
      final int totalCount = totalRows.first['total_count']! as int;
      if (totalCount >= maxTrackedRows) {
        db.execute(
          'DELETE FROM rate_limit_hits WHERE expires_at_ms <= ?',
          <Object?>[nowMs],
        );
        final ResultSet afterPurge = db.select(
          'SELECT COUNT(*) AS total_count FROM rate_limit_hits',
        );
        final int remaining = afterPurge.first['total_count']! as int;
        if (remaining >= maxTrackedRows) {
          final int excess = remaining - maxTrackedRows + 1;
          db.execute(
            '''
            DELETE FROM rate_limit_hits
            WHERE id IN (
              SELECT id FROM rate_limit_hits ORDER BY hit_at_ms ASC LIMIT ?
            )
            ''',
            <Object?>[excess],
          );
        }
      }

      db.execute(
        '''
        INSERT INTO rate_limit_hits (client_key, hit_at_ms, expires_at_ms)
        VALUES (?, ?, ?)
        ''',
        <Object?>[normalizedKey, nowMs, expiresAtMs],
      );
      return true;
    });
  }

  /// Removes expired rate-limit records and returns the count deleted.
  int purgeExpired({required DateTime now}) {
    final int nowMs = now.toUtc().millisecondsSinceEpoch;
    return database.runInTransaction((Database db) {
      db.execute(
        'DELETE FROM rate_limit_hits WHERE expires_at_ms <= ?',
        <Object?>[nowMs],
      );
      return db.updatedRows;
    });
  }
}
