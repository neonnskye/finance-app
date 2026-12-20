import 'sms_bank_format.dart';

/// Client-side runtime configuration pointing ONLY to Dhare's own backend
/// proxy — never directly to NaraRouter and never holding a NaraRouter API key.
class LlmBackendConfig {
  /// Creates an [LlmBackendConfig].
  const LlmBackendConfig({
    this.backendBaseUrl = _envBackendBaseUrl,
    this.clientBearerToken = _envBackendClientToken,
    this.connectionTimeout = const Duration(seconds: 5),
    this.requestTimeout = const Duration(seconds: 15),
    this.maxInputChars = 600,
    this.maxResponseBytes = 32768,
    this.enabled = true,
    this.isProduction = _envIsReleaseMode,
    this.allowInsecureLanHttp = _envAllowLanHttp,
  });

  static const String _envBackendBaseUrl = String.fromEnvironment(
    'DHARE_SMS_BACKEND_URL',
  );
  static const String _envBackendClientToken = String.fromEnvironment(
    'DHARE_SMS_BACKEND_TOKEN',
  );
  static const bool _envIsReleaseMode = bool.fromEnvironment('dart.vm.product');
  static const bool _envAllowLanHttp = bool.fromEnvironment(
    'DHARE_ALLOW_LAN_HTTP',
  );

  /// Recommended local loopback URL when using `adb reverse tcp:8080 tcp:8080`.
  static const String defaultAdbReverseBaseUrl = 'http://127.0.0.1:8080';

  /// Recommended local development URL for Android Emulator accessing host
  /// loopback (`127.0.0.1:8080`) via `10.0.2.2` in debug builds only.
  static const String defaultAndroidEmulatorBaseUrl = 'http://10.0.2.2:8080';

  /// Base URL of Dhare's backend service (for example `https://api.dhare.app`,
  /// or `http://127.0.0.1:8080` over ADB reverse in local debug builds).
  final String backendBaseUrl;

  /// Optional client-to-backend app bearer token (NOT an LLM provider key).
  ///
  /// Note: Static tokens embedded via `--dart-define` provide local
  /// development/abuse friction only and are not a production security boundary.
  final String clientBearerToken;

  /// TCP connection timeout enforced before sending requests to the backend.
  final Duration connectionTimeout;

  /// Overall request/response timeout enforced by Flutter HTTP calls.
  final Duration requestTimeout;

  /// Maximum SMS body characters submitted after PII redaction.
  final int maxInputChars;

  /// Maximum accepted backend JSON response size in bytes.
  final int maxResponseBytes;

  /// Whether cloud LLM fallback is enabled when configured.
  final bool enabled;

  /// Whether release/production transport restrictions (`https://` only) apply.
  final bool isProduction;

  /// Explicit development-only opt-in for non-loopback `http://` LAN testing.
  final bool allowInsecureLanHttp;

  /// Returns `true` for loopback hosts (and Android emulator host alias `10.0.2.2`).
  static bool isLoopbackHost(String host) {
    final String normalized = host.trim().toLowerCase();
    return normalized == '127.0.0.1' ||
        normalized == 'localhost' ||
        normalized == '::1' ||
        normalized == '10.0.2.2';
  }

  /// Whether a safe, policy-compliant backend endpoint is configured and enabled.
  bool get isConfigured {
    if (!enabled) {
      return false;
    }
    final Uri? parsed = Uri.tryParse(backendBaseUrl.trim());
    if (parsed == null || parsed.host.isEmpty) {
      return false;
    }
    if (parsed.scheme == 'https') {
      return true;
    }
    if (parsed.scheme == 'http') {
      if (isProduction) {
        return false;
      }
      return isLoopbackHost(parsed.host) || allowInsecureLanHttp;
    }
    return false;
  }
}

/// Non-sensitive operational health snapshot returned by `GET /health`.
class BackendHealthStatus {
  /// Creates a [BackendHealthStatus].
  const BackendHealthStatus({
    required this.status,
    required this.environment,
    required this.authRequired,
    required this.credentialsConfigured,
    required this.storageReady,
    this.model,
  });

  final String status;
  final String environment;
  final bool authRequired;
  final bool credentialsConfigured;
  final bool storageReady;
  final String? model;

  bool get isHealthy => status == 'ok' && storageReady;

  static BackendHealthStatus? tryFromStrictJson(Object? raw) {
    if (raw is! Map<Object?, Object?>) {
      return null;
    }
    final Object? rawStatus = raw['status'];
    final Object? rawEnv = raw['environment'];
    final Object? rawAuth = raw['auth_required'];
    final Object? rawCreds = raw['credentials_configured'];
    final Object? rawStorage = raw['storage_ready'];
    if (rawStatus is! String ||
        rawEnv is! String ||
        rawAuth is! bool ||
        rawCreds is! bool) {
      return null;
    }
    final Object? rawModel = raw['model'];
    return BackendHealthStatus(
      status: rawStatus.trim(),
      environment: rawEnv.trim(),
      authRequired: rawAuth,
      credentialsConfigured: rawCreds,
      storageReady: rawStorage is bool ? rawStorage : false,
      model: rawModel is String && rawModel.trim().isNotEmpty
          ? rawModel.trim()
          : null,
    );
  }
}

/// Operational state returned by a manual Cloud AI backend health probe.
enum BackendHealthCheckState {
  notConfigured,
  reachable,
  unavailable,
  authOrConfigProblem,
  timedOut,
}

/// Safe, non-sensitive result of probing the configured Dhare Cloud AI backend
/// (`GET /health`). Never contains API keys, bearer tokens, raw URLs, or raw
/// backend error bodies.
class BackendHealthCheckResult {
  /// Creates a [BackendHealthCheckResult].
  const BackendHealthCheckResult({
    required this.state,
    required this.checkedAt,
    this.status,
  });

  /// High-level operational state suitable for settings UI display.
  final BackendHealthCheckState state;

  /// Timestamp when this health check completed.
  final DateTime checkedAt;

  /// Optional parsed `/health` metadata snapshot when the backend responded
  /// with valid JSON.
  final BackendHealthStatus? status;

  /// Short user-facing status title.
  String get label => switch (state) {
    BackendHealthCheckState.notConfigured => 'Backend not configured',
    BackendHealthCheckState.reachable => 'Backend reachable',
    BackendHealthCheckState.unavailable => 'Backend unavailable',
    BackendHealthCheckState.authOrConfigProblem =>
      'Authentication or configuration problem',
    BackendHealthCheckState.timedOut => 'Health check timed out',
  };

  /// Safe, non-sensitive explanation suitable for ordinary users.
  String get description => switch (state) {
    BackendHealthCheckState.notConfigured =>
      'Cloud AI fallback is disabled. Dhare continues using built-in bank '
          'parsers and approved local templates.',
    BackendHealthCheckState.reachable =>
      'The Dhare Cloud AI service responded normally and storage is ready.',
    BackendHealthCheckState.unavailable =>
      'Unable to reach the Dhare Cloud AI service right now. Deferred SMS '
          'messages remain queued safely for later retry.',
    BackendHealthCheckState.authOrConfigProblem =>
      'The backend or app client reported an authentication or configuration '
          'problem. Check backend credentials and client settings.',
    BackendHealthCheckState.timedOut =>
      'The health check timed out before the backend responded. Try again '
          'when network connectivity is stable.',
  };
}

/// Structured transaction extraction returned by the Dhare backend from
/// NaraRouter.
class LlmExtractionPayload {
  /// Creates an [LlmExtractionPayload].
  const LlmExtractionPayload({
    required this.transactionType,
    this.amount,
    this.currency,
    this.accountReference,
    this.description,
    this.availableBalance,
    this.transactionDate,
    this.transactionTime,
    required this.extractionConfidence,
    this.missingFields = const <String>[],
    this.ambiguityNotes,
  });

  final String transactionType;
  final double? amount;
  final String? currency;
  final String? accountReference;
  final String? description;
  final double? availableBalance;
  final String? transactionDate;
  final String? transactionTime;
  final double extractionConfidence;
  final List<String> missingFields;
  final String? ambiguityNotes;

  static const Set<String> allowedKeys = <String>{
    'transaction_type',
    'amount',
    'currency',
    'account_reference',
    'description',
    'available_balance',
    'transaction_date',
    'transaction_time',
    'extraction_confidence',
    'missing_fields',
    'ambiguity_notes',
  };

  /// Parses an [LlmExtractionPayload] strictly rejecting unknown/prohibited keys
  /// or invalid field types.
  factory LlmExtractionPayload.fromStrictJson(Object? raw) {
    if (raw is! Map<Object?, Object?>) {
      throw const FormatException('extraction payload must be a JSON object.');
    }
    for (final Object? key in raw.keys) {
      if (key is! String || !allowedKeys.contains(key)) {
        throw FormatException(
          'Unexpected or prohibited extraction field "$key".',
        );
      }
    }
    for (final String req in allowedKeys) {
      if (!raw.containsKey(req)) {
        throw FormatException('Missing required extraction field "$req".');
      }
    }

    final Object? rawType = raw['transaction_type'];
    if (rawType is! String) {
      throw const FormatException('transaction_type must be a string.');
    }
    final Object? rawAmount = raw['amount'];
    if (rawAmount != null && rawAmount is! num) {
      throw const FormatException('amount must be numeric or null.');
    }
    final Object? rawCurrency = raw['currency'];
    if (rawCurrency != null && rawCurrency is! String) {
      throw const FormatException('currency must be a string or null.');
    }
    final Object? rawAccountRef = raw['account_reference'];
    if (rawAccountRef != null && rawAccountRef is! String) {
      throw const FormatException(
        'account_reference must be a string or null.',
      );
    }
    final Object? rawDescription = raw['description'];
    if (rawDescription != null && rawDescription is! String) {
      throw const FormatException('description must be a string or null.');
    }
    final Object? rawBalance = raw['available_balance'];
    if (rawBalance != null && rawBalance is! num) {
      throw const FormatException('available_balance must be numeric or null.');
    }
    final Object? rawDate = raw['transaction_date'];
    if (rawDate != null && rawDate is! String) {
      throw const FormatException('transaction_date must be a string or null.');
    }
    final Object? rawTime = raw['transaction_time'];
    if (rawTime != null && rawTime is! String) {
      throw const FormatException('transaction_time must be a string or null.');
    }
    final Object? rawConf = raw['extraction_confidence'];
    if (rawConf is! num || rawConf.isNaN || rawConf.isInfinite) {
      throw const FormatException('extraction_confidence must be finite num.');
    }
    final Object? rawMissing = raw['missing_fields'];
    if (rawMissing is! List<Object?> ||
        rawMissing.any((Object? item) => item is! String)) {
      throw const FormatException('missing_fields must be a string list.');
    }
    final Object? rawAmbiguity = raw['ambiguity_notes'];
    if (rawAmbiguity != null && rawAmbiguity is! String) {
      throw const FormatException('ambiguity_notes must be a string or null.');
    }

    return LlmExtractionPayload(
      transactionType: rawType.trim().toLowerCase(),
      amount: (rawAmount as num?)?.toDouble(),
      currency: (rawCurrency as String?)?.trim().toUpperCase(),
      accountReference: (rawAccountRef as String?)?.trim(),
      description: (rawDescription as String?)?.trim(),
      availableBalance: (rawBalance as num?)?.toDouble(),
      transactionDate: (rawDate as String?)?.trim(),
      transactionTime: (rawTime as String?)?.trim(),
      extractionConfidence: rawConf.toDouble(),
      missingFields: List<String>.unmodifiable(
        rawMissing.cast<String>().map((String s) => s.trim()),
      ),
      ambiguityNotes: (rawAmbiguity as String?)?.trim(),
    );
  }
}

/// Token metrics reported by backend/provider when available.
class LlmTokenUsage {
  /// Creates an [LlmTokenUsage].
  const LlmTokenUsage({
    this.promptTokens = 0,
    this.completionTokens = 0,
    this.totalTokens = 0,
  });

  final int promptTokens;
  final int completionTokens;
  final int totalTokens;

  static LlmTokenUsage? tryFromJson(Object? raw) {
    if (raw is! Map<Object?, Object?>) {
      return null;
    }
    final int? p = (raw['prompt_tokens'] as num?)?.toInt();
    final int? c = (raw['completion_tokens'] as num?)?.toInt();
    final int? t = (raw['total_tokens'] as num?)?.toInt();
    if (p == null && c == null && t == null) {
      return null;
    }
    final int safeP = (p ?? 0).clamp(0, 1000000);
    final int safeC = (c ?? 0).clamp(0, 1000000);
    return LlmTokenUsage(
      promptTokens: safeP,
      completionTokens: safeC,
      totalTokens: (t ?? (safeP + safeC)).clamp(0, 2000000),
    );
  }
}

/// Full parsed backend interpretation payload including model provenance & metrics.
class LlmInterpretationApiResponse {
  /// Creates an [LlmInterpretationApiResponse].
  const LlmInterpretationApiResponse({
    required this.modelIdentifier,
    required this.extraction,
    required this.durationMs,
    this.usage,
    this.cached = false,
  });

  final String modelIdentifier;
  final LlmExtractionPayload extraction;
  final int durationMs;
  final LlmTokenUsage? usage;
  final bool cached;

  factory LlmInterpretationApiResponse.fromStrictJson(Object? raw) {
    if (raw is! Map<Object?, Object?>) {
      throw const FormatException('Backend response must be a JSON object.');
    }
    final Object? rawModel = raw['model_id'];
    if (rawModel is! String || rawModel.trim().isEmpty) {
      throw const FormatException('Backend response missing model_id.');
    }
    final Object? rawDuration = raw['duration_ms'];
    final int durationMs = rawDuration is num ? rawDuration.toInt() : 0;
    final bool cached = raw['cached'] is bool ? raw['cached']! as bool : false;

    return LlmInterpretationApiResponse(
      modelIdentifier: rawModel.trim(),
      extraction: LlmExtractionPayload.fromStrictJson(raw['extraction']),
      durationMs: durationMs,
      usage: LlmTokenUsage.tryFromJson(raw['usage']),
      cached: cached,
    );
  }
}

/// Anonymized client-side observability snapshot (no SMS text or credentials).
class LlmObservabilitySnapshot {
  /// Creates an [LlmObservabilitySnapshot].
  const LlmObservabilitySnapshot({
    this.totalRequests = 0,
    this.successfulInterpretations = 0,
    this.failedInterpretations = 0,
    this.validationRejections = 0,
    this.providerTimeouts = 0,
    this.rateLimitResponses = 0,
    this.offlineOrUnavailable = 0,
    this.promptTokens = 0,
    this.completionTokens = 0,
    this.totalTokens = 0,
    this.averageDurationMs = 0.0,
    this.requestsByModel = const <String, int>{},
    this.requestsByBank = const <SmsBankFormat, int>{},
  });

  final int totalRequests;
  final int successfulInterpretations;
  final int failedInterpretations;
  final int validationRejections;
  final int providerTimeouts;
  final int rateLimitResponses;
  final int offlineOrUnavailable;
  final int promptTokens;
  final int completionTokens;
  final int totalTokens;
  final double averageDurationMs;
  final Map<String, int> requestsByModel;
  final Map<SmsBankFormat, int> requestsByBank;
}

/// Mutable anonymized telemetry accumulator for LLM fallback monitoring.
class LlmTelemetryTracker {
  int _totalRequests = 0;
  int _successes = 0;
  int _failures = 0;
  int _validationRejections = 0;
  int _timeouts = 0;
  int _rateLimits = 0;
  int _offlineOrUnavailable = 0;
  int _promptTokens = 0;
  int _completionTokens = 0;
  int _totalTokens = 0;
  int _totalDurationMs = 0;
  final Map<String, int> _byModel = <String, int>{};
  final Map<SmsBankFormat, int> _byBank = <SmsBankFormat, int>{};

  void recordSuccess({
    required SmsBankFormat bankFormat,
    required String modelIdentifier,
    required int durationMs,
    LlmTokenUsage? usage,
  }) {
    _totalRequests += 1;
    _successes += 1;
    _totalDurationMs += durationMs;
    _byModel[modelIdentifier] = (_byModel[modelIdentifier] ?? 0) + 1;
    _byBank[bankFormat] = (_byBank[bankFormat] ?? 0) + 1;
    if (usage != null) {
      _promptTokens += usage.promptTokens;
      _completionTokens += usage.completionTokens;
      _totalTokens += usage.totalTokens;
    }
  }

  void recordFailure({
    required SmsBankFormat bankFormat,
    String? modelIdentifier,
    required int durationMs,
    bool validationRejected = false,
    bool timedOut = false,
    bool rateLimited = false,
    bool unavailable = false,
  }) {
    _totalRequests += 1;
    _failures += 1;
    _totalDurationMs += durationMs;
    _byBank[bankFormat] = (_byBank[bankFormat] ?? 0) + 1;
    if (modelIdentifier != null && modelIdentifier.isNotEmpty) {
      _byModel[modelIdentifier] = (_byModel[modelIdentifier] ?? 0) + 1;
    }
    if (validationRejected) _validationRejections += 1;
    if (timedOut) _timeouts += 1;
    if (rateLimited) _rateLimits += 1;
    if (unavailable) _offlineOrUnavailable += 1;
  }

  LlmObservabilitySnapshot snapshot() {
    final double avg = _totalRequests == 0
        ? 0.0
        : _totalDurationMs / _totalRequests;
    return LlmObservabilitySnapshot(
      totalRequests: _totalRequests,
      successfulInterpretations: _successes,
      failedInterpretations: _failures,
      validationRejections: _validationRejections,
      providerTimeouts: _timeouts,
      rateLimitResponses: _rateLimits,
      offlineOrUnavailable: _offlineOrUnavailable,
      promptTokens: _promptTokens,
      completionTokens: _completionTokens,
      totalTokens: _totalTokens,
      averageDurationMs: double.parse(avg.toStringAsFixed(2)),
      requestsByModel: Map<String, int>.unmodifiable(_byModel),
      requestsByBank: Map<SmsBankFormat, int>.unmodifiable(_byBank),
    );
  }
}
