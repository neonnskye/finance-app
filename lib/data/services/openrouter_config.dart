/// Configuration for connecting to OpenRouter's OpenAI-compatible API.
///
/// Use [OpenRouterConfig.fromEnvironment] to load the API key passed via
/// `--dart-define-from-file=openrouter.env.json` or
/// `--dart-define=OPENROUTER_API_KEY=...`.
class OpenRouterConfig {
  /// Creates an immutable [OpenRouterConfig].
  const OpenRouterConfig({
    required this.apiKey,
    this.baseUrl = defaultBaseUrl,
    this.model = defaultModel,
    this.timeout = defaultTimeout,
    this.connectTimeout = defaultConnectTimeout,
    this.maxRetries = defaultMaxRetries,
  });

  /// Creates a configuration from compile-time environment defines using the
  /// default OpenRouter endpoint, model, timeouts, and retry count.
  factory OpenRouterConfig.fromEnvironment() {
    return const OpenRouterConfig(
      apiKey: String.fromEnvironment('OPENROUTER_API_KEY'),
    );
  }

  /// Default OpenRouter API base URL.
  static const String defaultBaseUrl = 'https://openrouter.ai/api/v1';

  /// Default model identifier used for requests.
  static const String defaultModel = 'deepseek/deepseek-v4.1-flash-1017';

  /// Default overall request timeout.
  static const Duration defaultTimeout = Duration(seconds: 60);

  /// Default connection timeout.
  static const Duration defaultConnectTimeout = Duration(seconds: 15);

  /// Default number of automatic retries for transient failures.
  static const int defaultMaxRetries = 2;

  /// OpenRouter API key.
  final String apiKey;

  /// Base URL for the OpenRouter API.
  final String baseUrl;

  /// Model identifier to target for requests.
  final String model;

  /// Overall timeout for each API request.
  final Duration timeout;

  /// Connection timeout when establishing a request.
  final Duration connectTimeout;

  /// Maximum number of automatic retries on transient errors.
  final int maxRetries;

  /// Whether a non-blank API key has been configured.
  bool get isConfigured => apiKey.trim().isNotEmpty;
}
