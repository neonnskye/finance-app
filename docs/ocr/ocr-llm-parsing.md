# LLM Receipt Parsing (`receipt_llm_parser.dart`)

The LLM parsing stage converts the row-ordered OCR text returned by `printOcrResult` (see [ocr-preprocessing.md](ocr-preprocessing.md)) into a structured `ParsedReceipt` via OpenRouter's OpenAI-compatible chat completions API.

## Where It Fits in the Pipeline

1. `ReceiptScanView` runs `printOcrResult(recognizedText)`, which logs the raw OCR output and returns the string from `preprocessRecognizedText(recognizedText)`.
2. When `parseReceipt` is provided and `preprocessedText.trim().isNotEmpty`, `ReceiptScanView` awaits `parseReceipt(preprocessedText)`.
3. `lib/main.dart` wires `DashboardView.receiptParser` to `_receiptLlmParser.parseReceipt`, which `DashboardView` forwards to `ReceiptScanView`.
4. `ReceiptScanView` logs the result via `debugPrint`, shows a `SnackBar` on failure, and pops back to `DashboardView`.

Persisting parsed receipts or pre-filling `AddExpenseSheet` is **not** implemented yet.

## Package & Configuration

- **Package**: [`openai_dart`](https://pub.dev/packages/openai_dart) (`^14.0.0` in `pubspec.yaml`).
- **Config model**: `OpenRouterConfig` in `lib/data/services/openrouter_config.dart`.
  - `OpenRouterConfig.fromEnvironment()` reads `const String.fromEnvironment('OPENROUTER_API_KEY')`.
  - Supply the key locally with `openrouter.env.json` (gitignored in `.gitignore`) via:

    ```bash
    flutter run --dart-define-from-file=openrouter.env.json
    ```

    Or pass a single define directly with `--dart-define=OPENROUTER_API_KEY=...`.
  - Defaults:
    - `defaultBaseUrl`: `'https://openrouter.ai/api/v1'`
    - `defaultModel`: `'deepseek/deepseek-v4.1-flash-1017'`
    - `defaultTimeout`: `Duration(seconds: 60)`
    - `defaultConnectTimeout`: `Duration(seconds: 15)`
    - `defaultMaxRetries`: `2`
  - `isConfigured` returns `apiKey.trim().isNotEmpty`.
- **Fallback when unconfigured**: In `lib/main.dart`, `_MyAppState.initState` selects `OpenRouterReceiptParser(openRouterConfig)` when `openRouterConfig.isConfigured` is `true`, and `const DisabledReceiptLlmParser()` otherwise. `DisabledReceiptLlmParser.parseReceipt` immediately returns a `ParsedReceiptFailureKind.missingApiKey` failure without making network calls. `_MyAppState.dispose` calls `_receiptLlmParser.close()`.
- **Testing seam**: `OpenRouterReceiptParser` accepts an optional `http.Client? httpClient` (caller retains ownership; `close()` does not close it) and an optional `systemPrompt` defaulting to `receiptExtractionSystemPrompt`.

## Request Setup

Before sending a request, `OpenRouterReceiptParser.parseReceipt` rejects blank API keys (`missingApiKey`) and empty/whitespace OCR text (`emptyInput`). For valid input, it builds an `OpenAIClient` with `ApiKeyProvider(config.apiKey)`, `baseUrl`, `timeout`, `connectTimeout`, and `RetryPolicy(maxRetries: config.maxRetries)`, then sends a `ChatCompletionCreateRequest`:

| Field | Value |
| --- | --- |
| `baseUrl` | `https://openrouter.ai/api/v1` (`OpenRouterConfig.defaultBaseUrl`) |
| `model` | `deepseek/deepseek-v4.1-flash-1017` (`OpenRouterConfig.defaultModel`) |
| `messages` | `[.system(_systemPrompt), .user(preprocessedText)]` |
| `temperature` | `1.0` |
| `topP` | `1.0` |
| `maxCompletionTokens` | `16384` |
| `responseFormat` | `ResponseFormat.jsonSchema(name: 'parsed_receipt', strict: true, schema: ParsedReceipt.jsonSchema)` |
| `openRouterProvider` | `const OpenRouterProviderPreferences(requireParameters: true)` |
| `openRouterReasoning` | `const OpenRouterReasoning(enabled: true, effort: 'low')` |

No `HTTP-Referer` or `X-OpenRouter-Title` headers are sent.

## Strict JSON Schema Enforcement

`ParsedReceipt.jsonSchema` (`lib/domain/models/parsed_receipt.dart`) enforces OpenAI/OpenRouter structured outputs with:

- `type: 'object'`
- `additionalProperties: false`
- All 12 keys in `required`, `properties`, and `ParsedReceipt.toJson()` in exact order:
  1. `description_row` (`string | null`)
  2. `description` (`string`, never null)
  3. `merchant_row` (`string | null`)
  4. `merchant` (`string | null`)
  5. `currency_row` (`string | null`)
  6. `currency` (`string | null`)
  7. `amount_row` (`string | null`)
  8. `amount` (`string | null`)
  9. `timestamp_row` (`string | null`)
  10. `timestamp` (`string | null`)
  11. `notes` (`string | null`)
  12. `flags` (`array` of `string` with enum `['amount_uncertain', 'currency_assumed', 'date_ambiguous', 'partial_document']`)

`ParsedReceipt.fromRawJson` trims optional markdown code fences (```` ```json ... ``` ```` or ```` ``` ... ``` ````), decodes JSON, verifies the root value is a `Map<String, Object?>`, and delegates to `ParsedReceipt.fromJson`. `flags` is wrapped in `List<String>.unmodifiable` and accepts plain strings during decoding so unexpected provider values do not break parsing; known values are listed in `ParsedReceipt.knownFlags`.

### Keeping Prompt, Model, and Schema in Sync

Flutter does not read markdown files from disk at runtime, so the prompt is embedded verbatim as the `const String receiptExtractionSystemPrompt` in `lib/data/services/receipt_llm_parser.dart`. Whenever changing fields, flags, key ordering, or extraction rules, update all three locations together:

1. `docs/ocr/receipt_extraction_prompt.md` — canonical prompt reference.
2. `receiptExtractionSystemPrompt` in `lib/data/services/receipt_llm_parser.dart` — runtime system prompt sent to the model.
3. `ParsedReceipt` in `lib/domain/models/parsed_receipt.dart` — fields, `knownFlags`, `jsonSchema`, `fromJson`, and `toJson`.

## Error Handling & Truncation

`parseReceipt` never throws for expected runtime failures; it returns a `ParsedReceiptResult` classified by `ParsedReceiptFailureKind`:

| `ParsedReceiptFailureKind` | Trigger / Mapping |
| --- | --- |
| `missingApiKey` | `DisabledReceiptLlmParser`, or `!config.isConfigured`. |
| `emptyInput` | `preprocessedText.trim().isEmpty`. |
| `authentication` | `AuthenticationException` (HTTP `401`). Stores `statusCode`. |
| `insufficientCredits` | `ApiException` with `statusCode == 402`. Stores `statusCode`. |
| `rateLimited` | `RateLimitException` (HTTP `429`). Stores `statusCode` and `retryAfter`. |
| `timeout` | `RequestTimeoutException` or raw `dart:async` `TimeoutException`. |
| `connection` | `ConnectionException` or raw `http.ClientException`. |
| `refusal` | `response.hasRefusal` is `true`. Preserves `provider` and `reasoning`. |
| `emptyResponse` | `response.text` is `null` or whitespace-only. Preserves `rawContent`, `provider`, and `reasoning`. |
| `invalidResponse` | `FormatException` from `ParsedReceipt.fromRawJson`. Preserves `rawContent`, `provider`, and `reasoning`. |
| `apiError` | Any other `ApiException` (stores `statusCode`) or `OpenAIException`. |
| `unknown` | Catch-all for unexpected non-API errors. |

Raw `TimeoutException` and `http.ClientException` catches ensure failures raised directly by the underlying `http.Client` (bypassing `openai_dart`'s wrapper exceptions) still map cleanly to `timeout` and `connection`.

### Truncation Handling (`finish_reason: length`)

If `response.firstChoice?.finishReason == FinishReason.length`:

- On **null or blank content**, returns `emptyResponse` with a message noting the reasoning/output token budget was exhausted before any output was produced.
- On **`FormatException` during JSON decoding**, returns `invalidResponse` with a message noting the token budget was exhausted before valid JSON completed (appending the `FormatException` message).

Both paths preserve `rawContent`, `provider`, and `reasoning` on the returned `ParsedReceiptResult` for debugging.

### `ReceiptScanView` User Feedback

On failure, `ReceiptScanView._failureSnackBarMessage` displays a `SnackBar` before popping:

- `missingApiKey` -> `'Receipt saved. OpenRouter API key is not configured.'`
- `authentication` -> `'Receipt saved, but receipt parsing authentication failed.'`
- `insufficientCredits` -> `'Receipt saved, but OpenRouter credits are insufficient.'`
- `rateLimited` -> `'Receipt saved, but receipt parsing is rate limited.'`
- `timeout` -> `'Receipt saved, but receipt parsing timed out.'`
- `connection` -> `'Receipt saved, but could not connect to parse receipt.'`
- All other kinds -> `'Receipt saved, but failed to parse receipt.'`

## Terminal Debug Logging

1. **System prompt** — logged by `OpenRouterReceiptParser.parseReceipt` immediately before calling `_client.chat.completions.create(...)`:

   ```text
   --- LLM System Prompt ---
   <_systemPrompt>
   --- End LLM System Prompt ---
   ```

2. **Reasoning extraction** — `_extractReasoning(ChatCompletion response)` checks `response.firstChoice?.message` (`AssistantMessage`) in priority order, returning `null` if all are absent or whitespace-only:
   1. `message.reasoningContent`
   2. `message.reasoning`
   3. `message.reasoningDetails` — joins non-blank `detail.text` entries (falling back per entry to `detail.summary`) with `'\n'`.

3. **Result output** — logged by `ReceiptScanView._logParsedReceiptResult`:

   ```text
   === Parsed Receipt Result ===
   Provider: <result.provider>        # only when non-null
   --- Reasoning ---                  # only when non-null and non-blank
   <result.reasoning>
   -----------------
   <2-space indented JSON from result.receipt!.toJson()>
   # or on failure:
   Parse failed (kind: <kind>[, statusCode: <code>]): <message>
   =============================
   ```

## Optional: OpenRouter Response Healing

If a model or upstream provider occasionally returns slightly malformed JSON despite `strict: true`, OpenRouter offers an optional account-level **Response Healing** plugin configurable at [openrouter.ai/settings/plugins](https://openrouter.ai/settings/plugins). It is not configured in app code.

## Tests

- `test/data/services/receipt_llm_parser_test.dart` (23 unit tests) — covers `DisabledReceiptLlmParser`, config/input guards, exact request URL/headers/payload (verifying no `HTTP-Referer`/`X-OpenRouter-Title`), `--- LLM System Prompt ---` logging before the HTTP call, valid and code-fenced JSON parsing, refusal/empty/invalid responses, `finish_reason: length` truncation, reasoning extraction priority and preservation across failure paths, and HTTP `401`/`402`/`429`/`500`, `TimeoutException`, config-timeout, and `http.ClientException` error mapping.
- `test/domain/models/parsed_receipt_test.dart` (10 unit tests) — covers `fromJson`/`fromRawJson`, nullables, markdown code-fence stripping, `flags`, exact 12-key ordering, validation errors, and strict `jsonSchema`.
