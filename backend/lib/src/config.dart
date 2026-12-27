import 'dart:io';

import 'package:path/path.dart' as p;

/// Explicit operating mode separating local development conveniences from
/// locked-down production security defaults.
enum BackendEnvironment {
  development,
  production;

  static BackendEnvironment fromString(String? raw) {
    final String normalized = (raw ?? '').trim().toLowerCase();
    if (normalized.isEmpty || normalized == 'development') {
      return BackendEnvironment.development;
    }
    if (normalized == 'production') {
      return BackendEnvironment.production;
    }
    throw StateError(
      'Unsupported DHARE_BACKEND_ENV "$raw". Expected "development" or "production".',
    );
  }
}

/// Runtime configuration loaded strictly from backend environment variables.
///
/// Secrets such as [naraRouterApiKey] must never be shipped inside Flutter
/// source code, Android assets, or client binaries.
class BackendConfig {
  /// Creates a [BackendConfig].
  const BackendConfig({
    required this.naraRouterApiKey,
    this.environment = BackendEnvironment.development,
    this.naraRouterBaseUrl = defaultNaraRouterBaseUrl,
    this.defaultModel = defaultConfiguredModel,
    this.allowedModels = const <String>{},
    this.clientBearerToken,
    this.host = defaultLoopbackHost,
    this.allowLanBinding = false,
    this.port = 8080,
    this.allowedCorsOrigin,
    this.requestTimeout = const Duration(milliseconds: 15000),
    this.maxRetries = 2,
    this.maxInputChars = 600,
    this.maxRequestBytes = 8192,
    this.maxOutputTokens = 450,
    this.maxResponseBytes = 32768,
    this.rateLimitPerMinute = 30,
    this.sqliteDbPath = defaultSqliteDbPath,
    this.sqliteBusyTimeout = const Duration(milliseconds: 5000),
    this.idempotencyRetention = const Duration(hours: 24),
    this.processingLeaseDuration = const Duration(seconds: 60),
    this.rateLimitRetention = const Duration(minutes: 5),
    this.cleanupInterval = const Duration(seconds: 60),
  });

  /// Safety upper bounds that cannot be bypassed by direct construction.
  static const int maxAllowedRetries = 3;
  static const int maxAllowedOutputTokens = 1500;
  static const int maxAllowedResponseBytes = 131072;

  /// Local persistent SQLite database path (stored outside temporary dirs).
  static const String defaultSqliteDbPath = 'data/dhare_backend.sqlite';

  /// Safe loopback default preventing unintended LAN/internet exposure.
  static const String defaultLoopbackHost = '127.0.0.1';

  /// Official NaraRouter OpenAI-compatible gateway base URL.
  static const String defaultNaraRouterBaseUrl = 'https://router.bynara.id/v1';

  /// Default configurable model identifier placeholder. Verify the active slug
  /// in your NaraRouter catalogue before deploying to production.
  static const String defaultConfiguredModel = 'deepseek/deepseek-chat';

  /// Execution environment (`development` vs `production`).
  final BackendEnvironment environment;

  /// Private provider API key (`NARAROUTER_API_KEY`).
  final String naraRouterApiKey;

  /// Base URL of NaraRouter OpenAI-compatible API.
  final String naraRouterBaseUrl;

  /// Default model identifier sent to NaraRouter when no override is selected.
  final String defaultModel;

  /// Optional allowlist of models permitted by the backend.
  ///
  /// When empty, only [defaultModel] is permitted. When non-empty,
  /// [defaultModel] must be included and only models in this set can be invoked.
  final Set<String> allowedModels;

  /// Optional client authorization token checked on Flutter -> backend calls.
  final String? clientBearerToken;

  /// Bind host for the backend HTTP server (loopback by default).
  final String host;

  /// Explicit development-only opt-in required to bind to non-loopback
  /// interfaces (`0.0.0.0`, LAN IPs).
  final bool allowLanBinding;

  /// Bind port for the backend HTTP server.
  final int port;

  /// Optional explicit CORS origin; disabled (cross-origin denied) when null.
  final String? allowedCorsOrigin;

  /// Per-attempt timeout for upstream NaraRouter calls.
  final Duration requestTimeout;

  /// Maximum retry count for transient 429 / 5xx / socket failures (0..3).
  final int maxRetries;

  /// Maximum redacted SMS input length accepted from Flutter clients.
  final int maxInputChars;

  /// Maximum total HTTP JSON request payload bytes accepted from clients.
  final int maxRequestBytes;

  /// Maximum output tokens requested from NaraRouter.
  final int maxOutputTokens;

  /// Maximum upstream response payload size in bytes.
  final int maxResponseBytes;

  /// Maximum requests per minute per client key before returning HTTP 429.
  final int rateLimitPerMinute;

  /// Persistent SQLite file path for backend idempotency and rate limiting.
  final String sqliteDbPath;

  /// SQLite `PRAGMA busy_timeout` waiting threshold for write locks.
  final Duration sqliteBusyTimeout;

  /// Retention lifetime for completed/uncertain idempotency records.
  final Duration idempotencyRetention;

  /// Lease duration before an interrupted in-flight request becomes stale.
  final Duration processingLeaseDuration;

  /// Retention lifetime for persisted sliding-window rate-limit hits.
  final Duration rateLimitRetention;

  /// Periodic interval for background expired-record cleanup.
  final Duration cleanupInterval;

  /// Whether a non-empty NaraRouter API key is configured.
  bool get hasNaraRouterCredentials => naraRouterApiKey.trim().isNotEmpty;

  /// Whether a non-empty client authentication token is configured.
  bool get hasClientToken =>
      clientBearerToken != null && clientBearerToken!.trim().isNotEmpty;

  /// Whether [host] refers exclusively to the local loopback interface.
  bool get isLoopbackHost => isHostLoopback(host);

  /// Whether client requests require `Authorization: Bearer <token>`.
  ///
  /// Production always requires authentication (failing closed if no token is
  /// configured), and non-loopback LAN binding also requires authentication.
  bool get requiresClientAuth =>
      hasClientToken ||
      environment == BackendEnvironment.production ||
      !isLoopbackHost;

  /// Returns whether [candidateHost] is a safe local loopback address.
  static bool isHostLoopback(String candidateHost) {
    final String normalized = candidateHost.trim().toLowerCase();
    return normalized == '127.0.0.1' ||
        normalized == 'localhost' ||
        normalized == '::1';
  }

  /// Resolves the validated host to bind on startup.
  ///
  /// Throws [StateError] if attempting to bind a non-loopback address without
  /// explicit `DHARE_ALLOW_LAN_BINDING=true` in development, if binding LAN
  /// without client authentication configured, or if upstream / CORS settings
  /// violate security invariants.
  String resolveValidatedBindHost([String? overrideHost]) {
    validateSecurityInvariants();
    final String target = (overrideHost ?? host).trim();
    if (target.isEmpty) {
      return defaultLoopbackHost;
    }
    if (!isHostLoopback(target)) {
      if (environment == BackendEnvironment.production) {
        throw StateError(
          'Production backend must bind behind local loopback/reverse proxy or verified runtime.',
        );
      }
      if (!allowLanBinding) {
        throw StateError(
          'Refusing non-loopback bind host "$target" unless DHARE_ALLOW_LAN_BINDING=true.',
        );
      }
      if (!hasClientToken) {
        throw StateError(
          'Non-loopback LAN binding requires DHARE_BACKEND_CLIENT_TOKEN to be set.',
        );
      }
    }
    return target;
  }

  /// Validates model allowlist, CORS origin, upstream base URL, and storage
  /// security invariants.
  void validateSecurityInvariants() {
    _validateModelConfiguration();

    final String? cors = allowedCorsOrigin?.trim();
    if (cors != null && cors.isNotEmpty) {
      final Uri? corsUri = Uri.tryParse(cors);
      if (cors == '*' ||
          corsUri == null ||
          (corsUri.scheme != 'https' && corsUri.scheme != 'http') ||
          corsUri.host.isEmpty ||
          (corsUri.path.isNotEmpty && corsUri.path != '/') ||
          corsUri.hasQuery ||
          corsUri.hasFragment) {
        throw StateError(
          'DHARE_ALLOWED_ORIGIN must be a single exact http(s) origin without wildcards or paths.',
        );
      }
    }

    final Uri? upstream = Uri.tryParse(naraRouterBaseUrl.trim());
    if (upstream == null || upstream.host.isEmpty) {
      throw StateError('NARAROUTER_BASE_URL must be a valid URL.');
    }
    final bool isHttps = upstream.scheme == 'https';
    final bool isLoopbackHttp =
        upstream.scheme == 'http' && isHostLoopback(upstream.host);
    if (!isHttps &&
        !(environment == BackendEnvironment.development && isLoopbackHttp)) {
      throw StateError(
        'NARAROUTER_BASE_URL must use HTTPS (loopback HTTP allowed in development only).',
      );
    }

    validateDatabasePath(sqliteDbPath);
    if (sqliteBusyTimeout <= Duration.zero ||
        sqliteBusyTimeout > const Duration(minutes: 1)) {
      throw StateError(
        'DHARE_SQLITE_BUSY_TIMEOUT_MS must be between 1 and 60000 ms.',
      );
    }
    if (idempotencyRetention <= Duration.zero) {
      throw StateError('DHARE_IDEMPOTENCY_TTL_SECONDS must be positive.');
    }
    if (processingLeaseDuration <= Duration.zero) {
      throw StateError('DHARE_PROCESSING_LEASE_SECONDS must be positive.');
    }
    if (rateLimitRetention < const Duration(minutes: 1)) {
      throw StateError(
        'DHARE_RATE_LIMIT_RETENTION_SECONDS must be at least 60 seconds.',
      );
    }
    if (cleanupInterval <= Duration.zero) {
      throw StateError('DHARE_CLEANUP_INTERVAL_SECONDS must be positive.');
    }
  }

  /// Validates [rawPath] as a safe filesystem SQLite path (rejecting empty,
  /// `:memory:`, `file:` URIs, control characters, directory paths, and `..` traversal).
  static String validateDatabasePath(String rawPath) {
    final String trimmed = rawPath.trim();
    if (trimmed.isEmpty) {
      throw StateError('DHARE_BACKEND_DB_PATH must not be empty.');
    }
    if (trimmed == ':memory:' || trimmed.toLowerCase().startsWith('file:')) {
      throw StateError(
        'DHARE_BACKEND_DB_PATH must be a persistent filesystem path.',
      );
    }
    if (trimmed.codeUnits.any((int c) => c < 32 || c == 127)) {
      throw StateError(
        'DHARE_BACKEND_DB_PATH contains invalid control characters.',
      );
    }
    if (trimmed.endsWith('/') || trimmed.endsWith(r'\')) {
      throw StateError(
        'DHARE_BACKEND_DB_PATH must point to a file rather than a directory.',
      );
    }
    final List<String> segments = p.split(trimmed);
    if (segments.any((String s) => s == '..')) {
      throw StateError(
        'DHARE_BACKEND_DB_PATH must not contain parent traversal ("..") segments.',
      );
    }
    return p.normalize(trimmed);
  }

  /// Resolves effective model identifier, honoring [allowedModels] policy.
  ///
  /// When [allowedModels] is empty, only [defaultModel] is permitted.
  /// When [allowedModels] is non-empty, [defaultModel] must belong to
  /// [allowedModels] and any requested model must belong to [allowedModels].
  String resolveModel(String? requestedModel) {
    final String normalizedDefault = defaultModel.trim();
    if (normalizedDefault.isEmpty ||
        _hasDisallowedControlChars(normalizedDefault)) {
      throw const FormatException(
        'Backend default model configuration is invalid.',
      );
    }

    final Set<String> normalizedAllowed = _normalizedAllowedModels();
    if (allowedModels.any(_hasDisallowedControlChars) ||
        (allowedModels.isNotEmpty && normalizedAllowed.isEmpty)) {
      throw const FormatException(
        'Backend model allowlist configuration is invalid.',
      );
    }
    if (normalizedAllowed.isNotEmpty &&
        !normalizedAllowed.contains(normalizedDefault)) {
      throw const FormatException(
        'Backend default model is not permitted by the configured allowlist.',
      );
    }

    final String candidate = (requestedModel ?? '').trim();
    if (candidate.isEmpty) {
      return normalizedDefault;
    }

    if (normalizedAllowed.isEmpty) {
      if (candidate != normalizedDefault) {
        throw const FormatException(
          'Requested model is not permitted; only the configured default model is allowed.',
        );
      }
      return normalizedDefault;
    }

    if (!normalizedAllowed.contains(candidate)) {
      throw const FormatException(
        'Requested model is not in the backend allowlist.',
      );
    }
    return candidate;
  }

  void _validateModelConfiguration() {
    final String normalizedDefault = defaultModel.trim();
    if (normalizedDefault.isEmpty ||
        _hasDisallowedControlChars(normalizedDefault)) {
      throw StateError(
        'NARAROUTER_MODEL must be a non-empty valid model identifier.',
      );
    }
    if (allowedModels.any(_hasDisallowedControlChars)) {
      throw StateError(
        'NARAROUTER_ALLOWED_MODELS contains invalid control characters.',
      );
    }
    final Set<String> normalizedAllowed = _normalizedAllowedModels();
    if (allowedModels.isNotEmpty && normalizedAllowed.isEmpty) {
      throw StateError(
        'NARAROUTER_ALLOWED_MODELS must not contain only blank entries.',
      );
    }
    if (normalizedAllowed.isNotEmpty &&
        !normalizedAllowed.contains(normalizedDefault)) {
      throw StateError(
        'NARAROUTER_MODEL must be included in NARAROUTER_ALLOWED_MODELS when an allowlist is configured.',
      );
    }
  }

  Set<String> _normalizedAllowedModels() {
    if (allowedModels.isEmpty) {
      return const <String>{};
    }
    final Set<String> normalized = <String>{};
    for (final String entry in allowedModels) {
      final String trimmed = entry.trim();
      if (trimmed.isNotEmpty) {
        normalized.add(trimmed);
      }
    }
    return normalized;
  }

  static bool _hasDisallowedControlChars(String value) {
    return value.codeUnits.any((int c) => c < 32 || c == 127);
  }

  /// Loads [BackendConfig] from environment map (defaults to [Platform.environment]).
  factory BackendConfig.fromEnvironment([Map<String, String>? env]) {
    final Map<String, String> source = env ?? Platform.environment;
    final BackendEnvironment environment = BackendEnvironment.fromString(
      source['DHARE_BACKEND_ENV'],
    );
    final String apiKey = (source['NARAROUTER_API_KEY'] ?? '').trim();
    final String baseUrl =
        (source['NARAROUTER_BASE_URL'] ?? defaultNaraRouterBaseUrl).trim();
    final String model = (source['NARAROUTER_MODEL'] ?? defaultConfiguredModel)
        .trim();
    final String rawAllowed = (source['NARAROUTER_ALLOWED_MODELS'] ?? '')
        .trim();
    final Set<String> allowed = rawAllowed.isEmpty
        ? const <String>{}
        : rawAllowed
              .split(',')
              .map((String s) => s.trim())
              .where((String s) => s.isNotEmpty)
              .toSet();
    final String clientToken = (source['DHARE_BACKEND_CLIENT_TOKEN'] ?? '')
        .trim();
    final String rawHost = (source['DHARE_BACKEND_HOST'] ?? defaultLoopbackHost)
        .trim();
    final bool allowLan =
        (source['DHARE_ALLOW_LAN_BINDING'] ?? '').trim().toLowerCase() ==
        'true';
    final String corsOrigin = (source['DHARE_ALLOWED_ORIGIN'] ?? '').trim();
    final int maxInputChars =
        (int.tryParse(source['NARAROUTER_MAX_INPUT_CHARS'] ?? '') ?? 600).clamp(
          64,
          2000,
        );
    final int maxRequestBytes =
        (int.tryParse(source['DHARE_MAX_REQUEST_BYTES'] ?? '') ??
                (maxInputChars * 4 + 2048))
            .clamp(1024, 32768);
    final String rawDbPath = (source['DHARE_BACKEND_DB_PATH'] ?? '').trim();
    final String sqliteDbPath = rawDbPath.isEmpty
        ? defaultSqliteDbPath
        : validateDatabasePath(rawDbPath);
    final int busyTimeoutMs = _parseBoundedInt(
      source,
      'DHARE_SQLITE_BUSY_TIMEOUT_MS',
      defaultValue: 5000,
      min: 100,
      max: 60000,
    );
    final int idempotencyTtlSeconds = _parseBoundedInt(
      source,
      'DHARE_IDEMPOTENCY_TTL_SECONDS',
      defaultValue: 86400,
      min: 60,
      max: 2592000,
    );
    final int processingLeaseSeconds = _parseBoundedInt(
      source,
      'DHARE_PROCESSING_LEASE_SECONDS',
      defaultValue: 60,
      min: 5,
      max: 600,
    );
    final int rateLimitRetentionSeconds = _parseBoundedInt(
      source,
      'DHARE_RATE_LIMIT_RETENTION_SECONDS',
      defaultValue: 300,
      min: 60,
      max: 86400,
    );
    final int cleanupIntervalSeconds = _parseBoundedInt(
      source,
      'DHARE_CLEANUP_INTERVAL_SECONDS',
      defaultValue: 60,
      min: 5,
      max: 3600,
    );

    final BackendConfig config = BackendConfig(
      environment: environment,
      naraRouterApiKey: apiKey,
      naraRouterBaseUrl: baseUrl.isEmpty ? defaultNaraRouterBaseUrl : baseUrl,
      defaultModel: model.isEmpty ? defaultConfiguredModel : model,
      allowedModels: allowed,
      clientBearerToken: clientToken.isEmpty ? null : clientToken,
      host: rawHost.isEmpty ? defaultLoopbackHost : rawHost,
      allowLanBinding: allowLan,
      port: (int.tryParse(source['DHARE_BACKEND_PORT'] ?? '') ?? 8080).clamp(
        0,
        65535,
      ),
      allowedCorsOrigin: corsOrigin.isEmpty ? null : corsOrigin,
      requestTimeout: Duration(
        milliseconds:
            (int.tryParse(source['NARAROUTER_TIMEOUT_MS'] ?? '') ?? 15000)
                .clamp(1000, 60000),
      ),
      maxRetries: (int.tryParse(source['NARAROUTER_MAX_RETRIES'] ?? '') ?? 2)
          .clamp(0, 3),
      maxInputChars: maxInputChars,
      maxRequestBytes: maxRequestBytes,
      maxOutputTokens:
          (int.tryParse(source['NARAROUTER_MAX_OUTPUT_TOKENS'] ?? '') ?? 450)
              .clamp(100, 1500),
      maxResponseBytes:
          (int.tryParse(source['NARAROUTER_MAX_RESPONSE_BYTES'] ?? '') ?? 32768)
              .clamp(1024, 131072),
      rateLimitPerMinute:
          (int.tryParse(source['DHARE_RATE_LIMIT_PER_MIN'] ?? '') ?? 30).clamp(
            1,
            600,
          ),
      sqliteDbPath: sqliteDbPath,
      sqliteBusyTimeout: Duration(milliseconds: busyTimeoutMs),
      idempotencyRetention: Duration(seconds: idempotencyTtlSeconds),
      processingLeaseDuration: Duration(seconds: processingLeaseSeconds),
      rateLimitRetention: Duration(seconds: rateLimitRetentionSeconds),
      cleanupInterval: Duration(seconds: cleanupIntervalSeconds),
    );
    config.validateSecurityInvariants();
    return config;
  }

  static int _parseBoundedInt(
    Map<String, String> source,
    String key, {
    required int defaultValue,
    required int min,
    required int max,
  }) {
    final String raw = (source[key] ?? '').trim();
    if (raw.isEmpty) {
      return defaultValue;
    }
    final int? parsed = int.tryParse(raw);
    if (parsed == null || parsed < min || parsed > max) {
      throw StateError(
        'Invalid $key "$raw". Expected integer between $min and $max.',
      );
    }
    return parsed;
  }
}
