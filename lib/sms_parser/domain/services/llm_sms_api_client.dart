import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data' show BytesBuilder;

import '../models/llm_sms_interpretation.dart';
import '../models/sms_bank_format.dart';

/// Machine-readable error categories returned by [LlmSmsApiClient].
enum LlmApiFailureKind {
  unconfigured,
  offline,
  timeout,
  rateLimited,
  unauthorized,
  badRequest,
  serverError,
  invalidResponse,
}

/// Outcome returned by [LlmSmsApiClient.interpretSms].
class LlmApiResult {
  const LlmApiResult._({
    this.response,
    this.failureKind,
    this.errorMessage,
    this.httpStatus,
    this.errorCode,
    this.retryAfterSeconds,
  });

  /// Creates a successful [LlmApiResult].
  const LlmApiResult.success(LlmInterpretationApiResponse response)
    : this._(response: response);

  /// Creates a failed [LlmApiResult] without throwing across sync loops.
  const LlmApiResult.failure({
    required LlmApiFailureKind failureKind,
    required String errorMessage,
    int? httpStatus,
    String? errorCode,
    int? retryAfterSeconds,
  }) : this._(
         failureKind: failureKind,
         errorMessage: errorMessage,
         httpStatus: httpStatus,
         errorCode: errorCode,
         retryAfterSeconds: retryAfterSeconds,
       );

  final LlmInterpretationApiResponse? response;
  final LlmApiFailureKind? failureKind;
  final String? errorMessage;
  final int? httpStatus;

  /// Machine-readable error code returned by the backend JSON body, when present
  /// (for example `'idempotency_uncertain'`, `'request_in_progress'`, or
  /// `'idempotency_key_conflict'`).
  final String? errorCode;
  final int? retryAfterSeconds;

  bool get isSuccess => response != null;

  /// Whether the backend reported an uncertain idempotency outcome (`HTTP 409`
  /// `idempotency_uncertain`), meaning an upstream LLM call may already have
  /// run and must not be blindly retried automatically.
  bool get isIdempotencyUncertain =>
      httpStatus == 409 && errorCode == 'idempotency_uncertain';

  /// Whether failed delivery is transient and safe for queue retry.
  bool get isRetryable =>
      failureKind == LlmApiFailureKind.offline ||
      failureKind == LlmApiFailureKind.timeout ||
      failureKind == LlmApiFailureKind.rateLimited ||
      failureKind == LlmApiFailureKind.serverError ||
      failureKind == LlmApiFailureKind.unconfigured;
}

/// Contract communicating ONLY with Dhare's own backend service (never directly
/// with NaraRouter).
abstract interface class LlmSmsApiClient {
  /// Whether cloud interpretation backend calls can be attempted.
  bool get isAvailable;

  /// Submits a PII-redacted, trusted-bank SMS to the Dhare backend API.
  Future<LlmApiResult> interpretSms({
    required String idempotencyKey,
    required String redactedBody,
    required String sanitizedSender,
    required SmsBankFormat trustedBankFormat,
    required DateTime notificationReceivedAt,
    String? expectedCurrencyHint,
    String? requestedModel,
  });
}

/// Safe default client used when no Dhare backend URL is configured.
class NoOpLlmSmsApiClient implements LlmSmsApiClient {
  /// Creates a [NoOpLlmSmsApiClient].
  const NoOpLlmSmsApiClient();

  @override
  bool get isAvailable => false;

  /// Returns an immediate `notConfigured` report without performing network I/O.
  Future<BackendHealthCheckResult> checkHealthReport({
    DateTime Function()? clock,
  }) async {
    return BackendHealthCheckResult(
      state: BackendHealthCheckState.notConfigured,
      checkedAt: (clock ?? DateTime.now)(),
    );
  }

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
    return const LlmApiResult.failure(
      failureKind: LlmApiFailureKind.unconfigured,
      errorMessage: 'Dhare LLM backend endpoint is not configured.',
    );
  }
}

/// Pure `dart:io` HTTP client communicating strictly with Dhare's backend proxy
/// (`POST /v1/sms/interpret`). Holds no LLM provider keys.
class HttpLlmSmsApiClient implements LlmSmsApiClient {
  /// Creates an [HttpLlmSmsApiClient].
  HttpLlmSmsApiClient({required this.config, this._httpClient});

  final LlmBackendConfig config;
  final HttpClient? _httpClient;

  @override
  bool get isAvailable => config.isConfigured;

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
    if (!config.isConfigured) {
      return const LlmApiResult.failure(
        failureKind: LlmApiFailureKind.unconfigured,
        errorMessage: 'Dhare LLM backend endpoint is not configured.',
      );
    }
    if (!trustedBankFormat.isKnown) {
      return const LlmApiResult.failure(
        failureKind: LlmApiFailureKind.badRequest,
        errorMessage: 'Trusted bank format is required before cloud fallback.',
      );
    }

    final String trimmedKey = idempotencyKey.trim();
    final String trimmedSender = sanitizedSender.trim();
    final String trimmedBody = redactedBody.trim();
    if (trimmedKey.isEmpty ||
        trimmedSender.isEmpty ||
        trimmedBody.isEmpty ||
        trimmedBody.length > config.maxInputChars) {
      return const LlmApiResult.failure(
        failureKind: LlmApiFailureKind.badRequest,
        errorMessage: 'Redacted SMS request is missing required fields or exceeds backend limit.',
      );
    }

    final String? trimmedCurrencyHint = expectedCurrencyHint?.trim();
    final String? trimmedModel = requestedModel?.trim();
    final Uri endpoint = _buildEndpointUri(config.backendBaseUrl);
    final Map<String, Object?> payload = <String, Object?>{
      'idempotency_key': trimmedKey,
      'redacted_body': trimmedBody,
      'sanitized_sender': trimmedSender,
      'trusted_bank_format': trustedBankFormat.name,
      'notification_timestamp_iso': notificationReceivedAt
          .toUtc()
          .toIso8601String(),
      if (trimmedCurrencyHint != null && trimmedCurrencyHint.isNotEmpty)
        'expected_currency_hint': trimmedCurrencyHint.toUpperCase(),
      if (trimmedModel != null && trimmedModel.isNotEmpty)
        'requested_model': trimmedModel,
    };

    final HttpClient client = _httpClient ?? HttpClient();
    final bool ownsClient = _httpClient == null;
    client.connectionTimeout = config.connectionTimeout;

    try {
      final HttpClientRequest request = await client
          .postUrl(endpoint)
          .timeout(config.connectionTimeout);
      request.headers.contentType = ContentType.json;
      final String token = config.clientBearerToken.trim();
      if (token.isNotEmpty) {
        request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      }
      request.add(utf8.encode(jsonEncode(payload)));

      final ({int statusCode, String? retryAfterHeader, String text}) result =
          await (() async {
            final HttpClientResponse response = await request.close();
            final List<int> rawBytes = await _readBoundedBytes(
              response,
              maxBytes: config.maxResponseBytes,
            );
            return (
              statusCode: response.statusCode,
              retryAfterHeader: response.headers.value('retry-after'),
              text: utf8.decode(rawBytes),
            );
          })().timeout(config.requestTimeout);

      final String text = result.text;
      if (result.statusCode == 200) {
        final Object? decoded = jsonDecode(text);
        final LlmInterpretationApiResponse parsed =
            LlmInterpretationApiResponse.fromStrictJson(decoded);
        return LlmApiResult.success(parsed);
      }

      if (result.statusCode == 429) {
        final int? retryAfter =
            int.tryParse(result.retryAfterHeader ?? '') ??
            _tryExtractRetryAfterSeconds(text);
        return LlmApiResult.failure(
          failureKind: LlmApiFailureKind.rateLimited,
          errorMessage: 'Backend LLM quota or rate limit exceeded.',
          httpStatus: 429,
          errorCode: _tryExtractErrorCode(text),
          retryAfterSeconds: retryAfter,
        );
      }

      if (result.statusCode == 401 || result.statusCode == 403) {
        return LlmApiResult.failure(
          failureKind: LlmApiFailureKind.unauthorized,
          errorMessage: 'Backend authentication failed.',
          httpStatus: result.statusCode,
          errorCode: _tryExtractErrorCode(text),
        );
      }

      if (result.statusCode == 408) {
        return LlmApiResult.failure(
          failureKind: LlmApiFailureKind.timeout,
          errorMessage: 'Backend request timed out.',
          httpStatus: 408,
          errorCode: _tryExtractErrorCode(text),
        );
      }

      if (result.statusCode == 409) {
        final String? errorCode = _tryExtractErrorCode(text);
        final bool isTransientInProgress = errorCode == 'request_in_progress';
        final bool isUncertain = errorCode == 'idempotency_uncertain';
        return LlmApiResult.failure(
          failureKind: isTransientInProgress
              ? LlmApiFailureKind.serverError
              : LlmApiFailureKind.badRequest,
          errorMessage: isTransientInProgress
              ? 'Backend interpretation request is already in progress.'
              : isUncertain
              ? 'Backend reported uncertain idempotency state; automatic retry disabled.'
              : 'Backend rejected conflicting idempotency key.',
          httpStatus: 409,
          errorCode: errorCode,
        );
      }

      if (result.statusCode >= 400 && result.statusCode < 500) {
        return LlmApiResult.failure(
          failureKind: LlmApiFailureKind.badRequest,
          errorMessage: 'Backend rejected interpretation request.',
          httpStatus: result.statusCode,
          errorCode: _tryExtractErrorCode(text),
        );
      }

      if (result.statusCode == 502 ||
          result.statusCode == 503 ||
          result.statusCode == 504) {
        return LlmApiResult.failure(
          failureKind: result.statusCode == 504
              ? LlmApiFailureKind.timeout
              : LlmApiFailureKind.serverError,
          errorMessage:
              'Backend LLM service unavailable (${result.statusCode}).',
          httpStatus: result.statusCode,
          errorCode: _tryExtractErrorCode(text),
        );
      }

      return LlmApiResult.failure(
        failureKind: LlmApiFailureKind.serverError,
        errorMessage: 'Backend returned status ${result.statusCode}.',
        httpStatus: result.statusCode,
        errorCode: _tryExtractErrorCode(text),
      );
    } on TimeoutException {
      return const LlmApiResult.failure(
        failureKind: LlmApiFailureKind.timeout,
        errorMessage: 'Dhare backend request timed out.',
      );
    } on SocketException {
      return const LlmApiResult.failure(
        failureKind: LlmApiFailureKind.offline,
        errorMessage: 'Network unavailable while contacting Dhare backend.',
      );
    } on HttpException {
      return const LlmApiResult.failure(
        failureKind: LlmApiFailureKind.offline,
        errorMessage: 'HTTP transport failure contacting Dhare backend.',
      );
    } on FormatException catch (e) {
      return LlmApiResult.failure(
        failureKind: LlmApiFailureKind.invalidResponse,
        errorMessage: 'Malformed backend response: ${e.message}',
      );
    } catch (_) {
      return const LlmApiResult.failure(
        failureKind: LlmApiFailureKind.serverError,
        errorMessage: 'Unexpected error calling Dhare backend.',
      );
    } finally {
      if (ownsClient) {
        client.close(force: true);
      }
    }
  }

  /// Safely probes `GET /health` on the configured backend without sending
  /// credentials or SMS data. Returns `null` if unconfigured or unreachable.
  Future<BackendHealthStatus?> checkHealth() async {
    final BackendHealthCheckResult report = await checkHealthReport();
    return report.status;
  }

  /// Safely probes `GET /health` on the configured backend without sending
  /// SMS data or exposing credentials/raw error strings, classifying the
  /// operational result into [BackendHealthCheckState].
  Future<BackendHealthCheckResult> checkHealthReport({
    DateTime Function()? clock,
  }) async {
    final DateTime Function() nowFn = clock ?? DateTime.now;
    if (!config.isConfigured) {
      return BackendHealthCheckResult(
        state: BackendHealthCheckState.notConfigured,
        checkedAt: nowFn(),
      );
    }
    final Uri endpoint = _buildHealthUri(config.backendBaseUrl);
    final HttpClient client = _httpClient ?? HttpClient();
    final bool ownsClient = _httpClient == null;
    client.connectionTimeout = config.connectionTimeout;

    try {
      final HttpClientRequest request = await client
          .getUrl(endpoint)
          .timeout(config.connectionTimeout);
      final ({int statusCode, String text}) responseData = await (() async {
        final HttpClientResponse response = await request.close();
        final List<int> rawBytes = await _readBoundedBytes(
          response,
          maxBytes: 4096,
        );
        return (statusCode: response.statusCode, text: utf8.decode(rawBytes));
      })().timeout(config.requestTimeout);

      final DateTime checkedAt = nowFn();
      if (responseData.statusCode == 401 || responseData.statusCode == 403) {
        return BackendHealthCheckResult(
          state: BackendHealthCheckState.authOrConfigProblem,
          checkedAt: checkedAt,
        );
      }
      if (responseData.statusCode == 408 || responseData.statusCode == 504) {
        return BackendHealthCheckResult(
          state: BackendHealthCheckState.timedOut,
          checkedAt: checkedAt,
        );
      }
      if (responseData.statusCode != 200 && responseData.statusCode != 503) {
        return BackendHealthCheckResult(
          state: BackendHealthCheckState.unavailable,
          checkedAt: checkedAt,
        );
      }

      final Object? decoded = jsonDecode(responseData.text);
      final BackendHealthStatus? status = BackendHealthStatus.tryFromStrictJson(
        decoded,
      );
      if (status == null) {
        return BackendHealthCheckResult(
          state: BackendHealthCheckState.unavailable,
          checkedAt: checkedAt,
        );
      }

      if (!status.credentialsConfigured ||
          (status.authRequired && config.clientBearerToken.trim().isEmpty)) {
        return BackendHealthCheckResult(
          state: BackendHealthCheckState.authOrConfigProblem,
          checkedAt: checkedAt,
          status: status,
        );
      }
      if (responseData.statusCode == 200 && status.isHealthy) {
        return BackendHealthCheckResult(
          state: BackendHealthCheckState.reachable,
          checkedAt: checkedAt,
          status: status,
        );
      }
      return BackendHealthCheckResult(
        state: BackendHealthCheckState.unavailable,
        checkedAt: checkedAt,
        status: status,
      );
    } on TimeoutException {
      return BackendHealthCheckResult(
        state: BackendHealthCheckState.timedOut,
        checkedAt: nowFn(),
      );
    } catch (_) {
      return BackendHealthCheckResult(
        state: BackendHealthCheckState.unavailable,
        checkedAt: nowFn(),
      );
    } finally {
      if (ownsClient) {
        client.close(force: true);
      }
    }
  }

  static Uri _buildEndpointUri(String baseUrl) {
    final String trimmed = baseUrl.trim();
    final String normalized = trimmed.endsWith('/')
        ? trimmed.substring(0, trimmed.length - 1)
        : trimmed;
    if (normalized.endsWith('/v1/sms/interpret')) {
      return Uri.parse(normalized);
    }
    return Uri.parse('$normalized/v1/sms/interpret');
  }

  static Uri _buildHealthUri(String baseUrl) {
    final String trimmed = baseUrl.trim();
    final String normalized = trimmed.endsWith('/')
        ? trimmed.substring(0, trimmed.length - 1)
        : trimmed;
    if (normalized.endsWith('/v1/sms/interpret')) {
      return Uri.parse(
        '${normalized.substring(0, normalized.length - '/v1/sms/interpret'.length)}/health',
      );
    }
    return Uri.parse('$normalized/health');
  }

  static String? _tryExtractErrorCode(String rawBody) {
    try {
      final Object? decoded = jsonDecode(rawBody);
      if (decoded is Map<Object?, Object?> && decoded['error'] is String) {
        return (decoded['error']! as String).trim();
      }
    } catch (_) {
      // Ignore malformed error body.
    }
    return null;
  }

  static int? _tryExtractRetryAfterSeconds(String rawBody) {
    try {
      final Object? decoded = jsonDecode(rawBody);
      if (decoded is Map<Object?, Object?>) {
        final Object? raw = decoded['retry_after_seconds'];
        if (raw is int && raw > 0) {
          return raw;
        }
        if (raw is num && raw > 0) {
          return raw.toInt();
        }
      }
    } catch (_) {
      // Ignore malformed error body.
    }
    return null;
  }

  static Future<List<int>> _readBoundedBytes(
    Stream<List<int>> stream, {
    required int maxBytes,
  }) async {
    final BytesBuilder builder = BytesBuilder(copy: false);
    await for (final List<int> chunk in stream) {
      if (builder.length + chunk.length > maxBytes) {
        throw const FormatException('Response size exceeded byte limit.');
      }
      builder.add(chunk);
    }
    return builder.takeBytes();
  }
}

/// Helper that dispatches manual health probes for any [LlmSmsApiClient]
/// instance while preserving [NoOpLlmSmsApiClient] behaviour and avoiding
/// breaking custom test doubles.
abstract final class LlmBackendHealthChecker {
  /// Runs a non-sensitive manual health check against [client].
  static Future<BackendHealthCheckResult> check(
    LlmSmsApiClient? client, {
    DateTime Function()? clock,
  }) async {
    final DateTime Function() nowFn = clock ?? DateTime.now;
    if (client == null ||
        client is NoOpLlmSmsApiClient ||
        !client.isAvailable) {
      return BackendHealthCheckResult(
        state: BackendHealthCheckState.notConfigured,
        checkedAt: nowFn(),
      );
    }
    if (client is HttpLlmSmsApiClient) {
      return client.checkHealthReport(clock: nowFn);
    }
    return BackendHealthCheckResult(
      state: BackendHealthCheckState.reachable,
      checkedAt: nowFn(),
    );
  }
}
