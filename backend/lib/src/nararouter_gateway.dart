import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data' show BytesBuilder;

import 'config.dart';
import 'llm_contract_validator.dart';
import 'models.dart';

/// Raw HTTP transport response returned by [NaraRouterTransport].
class RawHttpResponse {
  /// Creates a [RawHttpResponse].
  const RawHttpResponse({
    required this.statusCode,
    required this.body,
    this.headers = const <String, String>{},
  });

  final int statusCode;
  final String body;
  final Map<String, String> headers;
}

/// Abstract HTTP POST client used to keep NaraRouter networking mockable.
abstract interface class NaraRouterTransport {
  /// Sends JSON payload [body] to [uri] with [headers] and [timeout].
  Future<RawHttpResponse> postJson({
    required Uri uri,
    required Map<String, String> headers,
    required Map<String, Object?> body,
    required Duration timeout,
  });
}

/// Default `dart:io` [HttpClient]-backed [NaraRouterTransport].
class DartIoNaraRouterTransport implements NaraRouterTransport {
  /// Creates a [DartIoNaraRouterTransport].
  DartIoNaraRouterTransport({
    HttpClient? httpClient,
    this.maxResponseBytes = BackendConfig.maxAllowedResponseBytes,
  }) : _httpClient = httpClient ?? HttpClient();

  final HttpClient _httpClient;
  final int maxResponseBytes;

  @override
  Future<RawHttpResponse> postJson({
    required Uri uri,
    required Map<String, String> headers,
    required Map<String, Object?> body,
    required Duration timeout,
  }) async {
    _httpClient.connectionTimeout = timeout;
    final HttpClientRequest request = await _httpClient
        .postUrl(uri)
        .timeout(timeout);
    headers.forEach(request.headers.set);
    request.headers.contentType = ContentType.json;
    request.add(utf8.encode(jsonEncode(body)));

    final HttpClientResponse response = await request.close().timeout(timeout);
    final int capBytes = maxResponseBytes.clamp(
      64,
      BackendConfig.maxAllowedResponseBytes,
    );
    final BytesBuilder builder = BytesBuilder(copy: false);
    await (() async {
      await for (final List<int> chunk in response) {
        if (builder.length + chunk.length > capBytes) {
          throw const FormatException(
            'Upstream LLM response exceeded maximum byte limit.',
          );
        }
        builder.add(chunk);
      }
    })().timeout(timeout);
    final String responseBody = utf8.decode(builder.takeBytes());
    final Map<String, String> flatHeaders = <String, String>{};
    response.headers.forEach((String name, List<String> values) {
      if (values.isNotEmpty) {
        flatHeaders[name.toLowerCase()] = values.first;
      }
    });
    return RawHttpResponse(
      statusCode: response.statusCode,
      body: responseBody,
      headers: flatHeaders,
    );
  }
}

/// Error categories surfaced cleanly by [NaraRouterGateway] without leaking
/// credentials or raw SMS text.
enum GatewayErrorKind {
  missingCredentials,
  invalidRequest,
  timeout,
  rateLimited,
  networkError,
  providerError,
  validationError,
}

/// Typed exception raised by [NaraRouterGateway].
class NaraRouterGatewayException implements Exception {
  /// Creates a [NaraRouterGatewayException].
  const NaraRouterGatewayException({
    required this.kind,
    required this.message,
    this.httpStatus = 502,
    this.retryAfterSeconds,
  });

  final GatewayErrorKind kind;
  final String message;
  final int httpStatus;
  final int? retryAfterSeconds;

  @override
  String toString() => 'NaraRouterGatewayException($kind: $message)';
}

/// Output produced by [NaraRouterGateway.interpret].
class GatewayInterpretationResult {
  /// Creates a [GatewayInterpretationResult].
  const GatewayInterpretationResult({
    required this.modelIdentifier,
    required this.extraction,
    this.usage,
    this.attempts = 1,
  });

  final String modelIdentifier;
  final LlmExtractionPayload extraction;
  final TokenUsageStats? usage;
  final int attempts;
}

/// Secure gateway encapsulating OpenAI-compatible NaraRouter calls, bounded
/// retries, timeouts, and strict structured JSON validation.
class NaraRouterGateway {
  /// Creates a [NaraRouterGateway].
  NaraRouterGateway({
    required this.config,
    NaraRouterTransport? transport,
    BackendLlmContractValidator? validator,
    Future<void> Function(Duration delay)? sleepFn,
  }) : _transport =
           transport ??
           DartIoNaraRouterTransport(
             maxResponseBytes: config.maxResponseBytes.clamp(
               64,
               BackendConfig.maxAllowedResponseBytes,
             ),
           ),
       _validator =
           validator ??
           BackendLlmContractValidator(
             maxResponseBytes: config.maxResponseBytes.clamp(
               64,
               BackendConfig.maxAllowedResponseBytes,
             ),
           ),
       _sleepFn = sleepFn ?? Future<void>.delayed;

  final BackendConfig config;
  final NaraRouterTransport _transport;
  final BackendLlmContractValidator _validator;
  final Future<void> Function(Duration delay) _sleepFn;

  static const String _systemPrompt = '''
You extract structured bank transaction fields from a PII-redacted bank SMS.
Rules:
1. Respond with ONE valid JSON object ONLY matching the exact schema below.
2. NEVER invent values. If a field is not explicitly present in the SMS, return null and include its name in missing_fields.
3. NEVER infer or return bank identity, account matching, approvals, Auto-Sync flags, executable code, regexes, or extra keys.
4. NEVER substitute today's date when transaction_date is absent in the SMS.
5. Output schema keys (exact names, all required):
{
  "transaction_type": "debit" | "credit" | "unknown",
  "amount": number | null,
  "currency": "LKR" | "USD" | "EUR" | "GBP" | null,
  "account_reference": string | null,
  "description": string | null,
  "available_balance": number | null,
  "transaction_date": "YYYY-MM-DD" | null,
  "transaction_time": "HH:mm" | "HH:mm:ss" | null,
  "extraction_confidence": number (0.0 to 1.0),
  "missing_fields": string[],
  "ambiguity_notes": string | null
}
''';

  /// Interprets a validated, redacted [request] via NaraRouter.
  Future<GatewayInterpretationResult> interpret(
    InterpretSmsRequest request,
  ) async {
    if (!config.hasNaraRouterCredentials) {
      throw const NaraRouterGatewayException(
        kind: GatewayErrorKind.missingCredentials,
        message: 'NaraRouter API credentials are not configured on backend.',
        httpStatus: 503,
      );
    }

    final String model;
    try {
      model = config.resolveModel(request.requestedModel);
    } on FormatException catch (e) {
      throw NaraRouterGatewayException(
        kind: GatewayErrorKind.invalidRequest,
        message: e.message,
        httpStatus: 400,
      );
    }

    final int effectiveMaxOutputTokens = config.maxOutputTokens.clamp(
      1,
      BackendConfig.maxAllowedOutputTokens,
    );
    final int effectiveMaxResponseBytes = config.maxResponseBytes.clamp(
      64,
      BackendConfig.maxAllowedResponseBytes,
    );
    final int effectiveMaxRetries = config.maxRetries.clamp(
      0,
      BackendConfig.maxAllowedRetries,
    );

    final Uri endpoint = _buildChatCompletionsUri(config.naraRouterBaseUrl);
    final Map<String, Object?> payload = <String, Object?>{
      'model': model,
      'temperature': 0,
      'max_tokens': effectiveMaxOutputTokens,
      'response_format': const <String, String>{'type': 'json_object'},
      'messages': <Map<String, String>>[
        const <String, String>{'role': 'system', 'content': _systemPrompt},
        <String, String>{'role': 'user', 'content': _buildUserMessage(request)},
      ],
    };

    final Map<String, String> headers = <String, String>{
      'Authorization': 'Bearer ${config.naraRouterApiKey}',
      'Content-Type': 'application/json',
    };

    final int maxAttempts = effectiveMaxRetries + 1;
    for (int attempt = 1; attempt <= maxAttempts; attempt++) {
      RawHttpResponse response;
      try {
        response = await _transport
            .postJson(
              uri: endpoint,
              headers: headers,
              body: payload,
              timeout: config.requestTimeout,
            )
            .timeout(config.requestTimeout);
      } on TimeoutException {
        if (attempt < maxAttempts) {
          await _sleepFn(_backoffForAttempt(attempt));
          continue;
        }
        throw const NaraRouterGatewayException(
          kind: GatewayErrorKind.timeout,
          message: 'Upstream LLM gateway timed out.',
          httpStatus: 504,
        );
      } on SocketException {
        if (attempt < maxAttempts) {
          await _sleepFn(_backoffForAttempt(attempt));
          continue;
        }
        throw const NaraRouterGatewayException(
          kind: GatewayErrorKind.networkError,
          message: 'Upstream LLM gateway network unreachable.',
          httpStatus: 502,
        );
      } on FormatException {
        throw const NaraRouterGatewayException(
          kind: GatewayErrorKind.validationError,
          message: 'Upstream LLM response was malformed or exceeded maximum byte limit.',
          httpStatus: 502,
        );
      } catch (e) {
        if (e is NaraRouterGatewayException) {
          rethrow;
        }
        throw const NaraRouterGatewayException(
          kind: GatewayErrorKind.networkError,
          message: 'Upstream LLM transport error.',
          httpStatus: 502,
        );
      }

      if (response.statusCode == 429) {
        final int? rawRetryAfter = int.tryParse(
          response.headers['retry-after'] ?? '',
        );
        final int? retryAfter = rawRetryAfter != null && rawRetryAfter > 0
            ? rawRetryAfter.clamp(1, 300)
            : null;
        if (attempt < maxAttempts) {
          final int boundedSeconds = (retryAfter ?? attempt).clamp(1, 5);
          await _sleepFn(Duration(seconds: boundedSeconds));
          continue;
        }
        throw NaraRouterGatewayException(
          kind: GatewayErrorKind.rateLimited,
          message: 'Upstream LLM rate limit exceeded.',
          httpStatus: 429,
          retryAfterSeconds: retryAfter,
        );
      }

      if (response.statusCode >= 500 && response.statusCode < 600) {
        if (attempt < maxAttempts) {
          await _sleepFn(_backoffForAttempt(attempt));
          continue;
        }
        throw NaraRouterGatewayException(
          kind: GatewayErrorKind.providerError,
          message: 'Upstream LLM returned server error ${response.statusCode}.',
          httpStatus: 502,
        );
      }

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw NaraRouterGatewayException(
          kind: GatewayErrorKind.providerError,
          message: 'Upstream LLM rejected request (${response.statusCode}).',
          httpStatus: response.statusCode == 401 || response.statusCode == 403
              ? 502
              : 400,
        );
      }

      if (utf8.encode(response.body).length > effectiveMaxResponseBytes) {
        throw const NaraRouterGatewayException(
          kind: GatewayErrorKind.validationError,
          message: 'Upstream LLM response exceeded maximum byte limit.',
          httpStatus: 502,
        );
      }

      final ({String content, TokenUsageStats? usage}) parsedEnvelope =
          _extractOpenAiChoiceContent(response.body);
      if (parsedEnvelope.usage != null &&
          parsedEnvelope.usage!.completionTokens > effectiveMaxOutputTokens) {
        throw const NaraRouterGatewayException(
          kind: GatewayErrorKind.validationError,
          message: 'Upstream LLM response exceeded maximum output token limit.',
          httpStatus: 502,
        );
      }
      try {
        final LlmExtractionPayload validated = _validator.validateRawContent(
          parsedEnvelope.content,
        );
        return GatewayInterpretationResult(
          modelIdentifier: model,
          extraction: validated,
          usage: parsedEnvelope.usage,
          attempts: attempt,
        );
      } on FormatException catch (e) {
        throw NaraRouterGatewayException(
          kind: GatewayErrorKind.validationError,
          message:
              'LLM output failed schema validation: ${_sanitizeErrorMessage(e.message, apiKey: config.naraRouterApiKey)}',
          httpStatus: 422,
        );
      }
    }

    throw const NaraRouterGatewayException(
      kind: GatewayErrorKind.providerError,
      message: 'Exhausted upstream retry attempts.',
      httpStatus: 502,
    );
  }

  /// Strips any bearer tokens, configured API key, or secret-looking
  /// substrings before surfacing diagnostics outside the gateway.
  static String _sanitizeErrorMessage(String raw, {String? apiKey}) {
    String sanitized = raw;
    final String trimmedKey = (apiKey ?? '').trim();
    if (trimmedKey.isNotEmpty) {
      sanitized = sanitized.replaceAll(trimmedKey, '[REDACTED]');
    }
    return sanitized
        .replaceAll(
          RegExp(r'Bearer\s+\S+|sk-[A-Za-z0-9_-]{6,}', caseSensitive: false),
          '[REDACTED]',
        )
        .replaceAll(RegExp(r'[\r\n]+'), ' ');
  }

  static Uri _buildChatCompletionsUri(String baseUrl) {
    final String normalized = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;
    return Uri.parse('$normalized/chat/completions');
  }

  static String _buildUserMessage(InterpretSmsRequest request) {
    final String currencyHint = request.expectedCurrencyHint ?? 'unspecified';
    return 'Extract transaction fields from the redacted bank SMS below.\n'
        'Preferred currency hint (verify strictly against SMS): $currencyHint\n'
        'SMS:\n${request.redactedBody}';
  }

  static ({String content, TokenUsageStats? usage}) _extractOpenAiChoiceContent(
    String rawBody,
  ) {
    final Object? decoded;
    try {
      decoded = jsonDecode(rawBody);
    } catch (_) {
      throw const NaraRouterGatewayException(
        kind: GatewayErrorKind.validationError,
        message: 'Upstream provider returned malformed JSON.',
        httpStatus: 502,
      );
    }

    if (decoded is! Map<Object?, Object?>) {
      throw const NaraRouterGatewayException(
        kind: GatewayErrorKind.validationError,
        message: 'Upstream provider response must be a JSON object.',
        httpStatus: 502,
      );
    }

    final Object? choices = decoded['choices'];
    if (choices is! List<Object?> || choices.isEmpty) {
      throw const NaraRouterGatewayException(
        kind: GatewayErrorKind.validationError,
        message: 'Upstream provider response contained no completion choices.',
        httpStatus: 502,
      );
    }
    final Object? first = choices.first;
    if (first is! Map<Object?, Object?>) {
      throw const NaraRouterGatewayException(
        kind: GatewayErrorKind.validationError,
        message: 'Upstream completion choice is malformed.',
        httpStatus: 502,
      );
    }
    final Object? message = first['message'];
    final Object? rawContent = message is Map<Object?, Object?>
        ? message['content']
        : null;
    if (rawContent is! String || rawContent.trim().isEmpty) {
      throw const NaraRouterGatewayException(
        kind: GatewayErrorKind.validationError,
        message: 'Upstream completion message content is empty or missing.',
        httpStatus: 422,
      );
    }

    return (
      content: rawContent,
      usage: TokenUsageStats.tryFromJson(decoded['usage']),
    );
  }

  static Duration _backoffForAttempt(int attempt) {
    return Duration(milliseconds: 250 * attempt);
  }
}
