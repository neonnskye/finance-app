import 'dart:async';
import 'dart:convert';

import 'package:finance_app/data/services/openrouter_config.dart';
import 'package:finance_app/data/services/receipt_llm_parser.dart';
import 'package:finance_app/domain/models/parsed_receipt.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

http.Response _jsonResponse(Object body, {int statusCode = 200}) {
  return http.Response(
    jsonEncode(body),
    statusCode,
    headers: const <String, String>{'content-type': 'application/json'},
  );
}

Map<String, Object?> _chatCompletionPayload({
  String? content,
  String? refusal,
  String? provider = 'DeepSeek',
  String? reasoningContent,
  String? reasoning,
  List<Map<String, Object?>>? reasoningDetails,
  String finishReason = 'stop',
}) {
  return <String, Object?>{
    'id': 'chatcmpl-test-1',
    'object': 'chat.completion',
    'created': 1760000000,
    'model': OpenRouterConfig.defaultModel,
    'provider': ?provider,
    'choices': <Map<String, Object?>>[
      <String, Object?>{
        'index': 0,
        'message': <String, Object?>{
          'role': 'assistant',
          'content': content,
          'refusal': ?refusal,
          'reasoning_content': ?reasoningContent,
          'reasoning': ?reasoning,
          'reasoning_details': ?reasoningDetails,
        },
        'finish_reason': finishReason,
      },
    ],
  };
}

OpenRouterConfig _testConfig({
  String apiKey = 'sk-or-test-key',
  int maxRetries = 0,
  Duration timeout = OpenRouterConfig.defaultTimeout,
}) {
  return OpenRouterConfig(
    apiKey: apiKey,
    maxRetries: maxRetries,
    timeout: timeout,
  );
}

void main() {
  const String samplePreprocessedText = 'r01 | KEELLS SUPER | TOTAL 1250.00';
  const String sampleReceiptJson = '''
{
  "description_row": "r01",
  "description": "Grocery items",
  "merchant_row": "r01",
  "merchant": "Keells Super",
  "currency_row": null,
  "currency": null,
  "amount_row": "r01",
  "amount": "1250.00",
  "timestamp_row": null,
  "timestamp": null,
  "notes": "Rice 5kg 1250.00",
  "flags": ["amount_uncertain"]
}
''';

  group('DisabledReceiptLlmParser', () {
    test('returns missingApiKey failure', () async {
      const DisabledReceiptLlmParser parser = DisabledReceiptLlmParser();

      final ParsedReceiptResult result = await parser.parseReceipt(
        samplePreprocessedText,
      );

      expect(result.isSuccess, isFalse);
      expect(result.failureKind, ParsedReceiptFailureKind.missingApiKey);
      expect(result.receipt, isNull);
    });
  });

  group('OpenRouterReceiptParser', () {
    test(
      'sends expected URL, headers, and OpenRouter request payload',
      () async {
        http.Request? capturedRequest;
        final MockClient mockClient = MockClient((http.Request request) async {
          capturedRequest = request;
          return _jsonResponse(
            _chatCompletionPayload(content: sampleReceiptJson),
          );
        });

        final OpenRouterReceiptParser parser = OpenRouterReceiptParser(
          _testConfig(),
          httpClient: mockClient,
        );
        addTearDown(parser.close);

        final ParsedReceiptResult result = await parser.parseReceipt(
          samplePreprocessedText,
        );

        expect(result.isSuccess, isTrue);
        expect(capturedRequest, isNotNull);

        final http.Request request = capturedRequest!;
        expect(
          request.url.toString(),
          'https://openrouter.ai/api/v1/chat/completions',
        );
        expect(request.method, 'POST');
        expect(request.headers['Authorization'], 'Bearer sk-or-test-key');
        expect(
          request.headers.keys.map((String k) => k.toLowerCase()),
          isNot(contains('http-referer')),
        );
        expect(
          request.headers.keys.map((String k) => k.toLowerCase()),
          isNot(contains('x-openrouter-title')),
        );

        final Map<String, Object?> body =
            jsonDecode(request.body) as Map<String, Object?>;
        expect(body['model'], OpenRouterConfig.defaultModel);
        expect(body['temperature'], 1.0);
        expect(body['top_p'], 1.0);
        expect(body['max_completion_tokens'], 16384);

        final List<Object?> messages = body['messages']! as List<Object?>;
        expect(messages, hasLength(2));
        expect(messages[0], <String, Object?>{
          'role': 'system',
          'content': receiptExtractionSystemPrompt,
        });
        expect(messages[1], <String, Object?>{
          'role': 'user',
          'content': samplePreprocessedText,
        });

        final Map<String, Object?> responseFormat =
            body['response_format']! as Map<String, Object?>;
        expect(responseFormat['type'], 'json_schema');
        final Map<String, Object?> jsonSchema =
            responseFormat['json_schema']! as Map<String, Object?>;
        expect(jsonSchema['name'], 'parsed_receipt');
        expect(jsonSchema['strict'], isTrue);
        expect(jsonSchema['schema'], ParsedReceipt.jsonSchema);

        expect(body['provider'], <String, Object?>{'require_parameters': true});
        expect(body['reasoning'], <String, Object?>{
          'enabled': true,
          'effort': 'low',
        });
      },
    );

    test('logs system prompt via debugPrint before calling the LLM', () async {
      final List<String> loggedMessages = <String>[];
      int logCountAtRequest = -1;
      final DebugPrintCallback originalDebugPrint = debugPrint;
      debugPrint = (String? message, {int? wrapWidth}) {
        if (message != null) {
          loggedMessages.add(message);
        }
      };

      try {
        final MockClient mockClient = MockClient((http.Request request) async {
          logCountAtRequest = loggedMessages.length;
          return _jsonResponse(
            _chatCompletionPayload(content: sampleReceiptJson),
          );
        });
        final OpenRouterReceiptParser parser = OpenRouterReceiptParser(
          _testConfig(),
          httpClient: mockClient,
        );
        addTearDown(parser.close);

        final ParsedReceiptResult result = await parser.parseReceipt(
          samplePreprocessedText,
        );

        expect(result.isSuccess, isTrue);
        expect(logCountAtRequest, 3);
        expect(loggedMessages, <String>[
          '--- LLM System Prompt ---',
          receiptExtractionSystemPrompt,
          '--- End LLM System Prompt ---',
        ]);
      } finally {
        debugPrint = originalDebugPrint;
      }
    });

    test('parses valid JSON response into success with provider', () async {
      final MockClient mockClient = MockClient(
        (http.Request request) async => _jsonResponse(
          _chatCompletionPayload(
            content: sampleReceiptJson,
            provider: 'DeepSeek',
          ),
        ),
      );
      final OpenRouterReceiptParser parser = OpenRouterReceiptParser(
        _testConfig(),
        httpClient: mockClient,
      );
      addTearDown(parser.close);

      final ParsedReceiptResult result = await parser.parseReceipt(
        samplePreprocessedText,
      );

      expect(result.isSuccess, isTrue);
      expect(result.failureKind, isNull);
      expect(result.provider, 'DeepSeek');
      expect(result.rawContent, sampleReceiptJson);
      expect(result.receipt, isNotNull);
      expect(result.receipt!.descriptionRow, 'r01');
      expect(result.receipt!.description, 'Grocery items');
      expect(result.receipt!.merchantRow, 'r01');
      expect(result.receipt!.merchant, 'Keells Super');
      expect(result.receipt!.currencyRow, isNull);
      expect(result.receipt!.currency, isNull);
      expect(result.receipt!.amountRow, 'r01');
      expect(result.receipt!.amount, '1250.00');
      expect(result.receipt!.timestampRow, isNull);
      expect(result.receipt!.timestamp, isNull);
      expect(result.receipt!.notes, 'Rice 5kg 1250.00');
      expect(result.receipt!.flags, <String>['amount_uncertain']);
    });

    test('parses markdown code-fenced JSON response cleanly', () async {
      final String fencedContent = '```json\n$sampleReceiptJson```';
      final MockClient mockClient = MockClient(
        (http.Request request) async => _jsonResponse(
          _chatCompletionPayload(content: fencedContent, provider: 'Atlas'),
        ),
      );
      final OpenRouterReceiptParser parser = OpenRouterReceiptParser(
        _testConfig(),
        httpClient: mockClient,
      );
      addTearDown(parser.close);

      final ParsedReceiptResult result = await parser.parseReceipt(
        samplePreprocessedText,
      );

      expect(result.isSuccess, isTrue);
      expect(result.provider, 'Atlas');
      expect(result.receipt!.description, 'Grocery items');
      expect(result.receipt!.merchantRow, 'r01');
      expect(result.receipt!.merchant, 'Keells Super');
      expect(result.receipt!.amount, '1250.00');
      expect(result.receipt!.notes, 'Rice 5kg 1250.00');
      expect(result.receipt!.flags, <String>['amount_uncertain']);
    });

    test(
      'returns missingApiKey without calling HTTP client when apiKey is blank',
      () async {
        int callCount = 0;
        final MockClient mockClient = MockClient((http.Request request) async {
          callCount++;
          return _jsonResponse(
            _chatCompletionPayload(content: sampleReceiptJson),
          );
        });
        final OpenRouterReceiptParser parser = OpenRouterReceiptParser(
          _testConfig(apiKey: '   '),
          httpClient: mockClient,
        );
        addTearDown(parser.close);

        final ParsedReceiptResult result = await parser.parseReceipt(
          samplePreprocessedText,
        );

        expect(result.isSuccess, isFalse);
        expect(result.failureKind, ParsedReceiptFailureKind.missingApiKey);
        expect(callCount, 0);
      },
    );

    test(
      'returns emptyInput without calling HTTP client when text is blank',
      () async {
        int callCount = 0;
        final MockClient mockClient = MockClient((http.Request request) async {
          callCount++;
          return _jsonResponse(
            _chatCompletionPayload(content: sampleReceiptJson),
          );
        });
        final OpenRouterReceiptParser parser = OpenRouterReceiptParser(
          _testConfig(),
          httpClient: mockClient,
        );
        addTearDown(parser.close);

        final ParsedReceiptResult result = await parser.parseReceipt(' \n\t  ');

        expect(result.isSuccess, isFalse);
        expect(result.failureKind, ParsedReceiptFailureKind.emptyInput);
        expect(callCount, 0);
      },
    );

    test('returns refusal when message contains refusal', () async {
      final MockClient mockClient = MockClient(
        (http.Request request) async => _jsonResponse(
          _chatCompletionPayload(
            content: null,
            refusal: 'I cannot extract data from this image.',
            provider: 'DeepSeek',
          ),
        ),
      );
      final OpenRouterReceiptParser parser = OpenRouterReceiptParser(
        _testConfig(),
        httpClient: mockClient,
      );
      addTearDown(parser.close);

      final ParsedReceiptResult result = await parser.parseReceipt(
        samplePreprocessedText,
      );

      expect(result.isSuccess, isFalse);
      expect(result.failureKind, ParsedReceiptFailureKind.refusal);
      expect(result.errorMessage, 'I cannot extract data from this image.');
      expect(result.provider, 'DeepSeek');
    });

    test('returns emptyResponse for null and blank content', () async {
      for (final String? content in <String?>[null, '', '   \n\t  ']) {
        final MockClient mockClient = MockClient(
          (http.Request request) async => _jsonResponse(
            _chatCompletionPayload(content: content, provider: 'DeepSeek'),
          ),
        );
        final OpenRouterReceiptParser parser = OpenRouterReceiptParser(
          _testConfig(),
          httpClient: mockClient,
        );

        final ParsedReceiptResult result = await parser.parseReceipt(
          samplePreprocessedText,
        );
        parser.close();

        expect(result.isSuccess, isFalse);
        expect(result.failureKind, ParsedReceiptFailureKind.emptyResponse);
        expect(result.rawContent, content);
        expect(result.provider, 'DeepSeek');
      }
    });

    test(
      'returns invalidResponse and preserves rawContent for malformed JSON',
      () async {
        const String malformedContent = '{"description": "unterminated';
        final MockClient mockClient = MockClient(
          (http.Request request) async => _jsonResponse(
            _chatCompletionPayload(
              content: malformedContent,
              provider: 'DeepSeek',
            ),
          ),
        );
        final OpenRouterReceiptParser parser = OpenRouterReceiptParser(
          _testConfig(),
          httpClient: mockClient,
        );
        addTearDown(parser.close);

        final ParsedReceiptResult result = await parser.parseReceipt(
          samplePreprocessedText,
        );

        expect(result.isSuccess, isFalse);
        expect(result.failureKind, ParsedReceiptFailureKind.invalidResponse);
        expect(result.rawContent, malformedContent);
        expect(result.provider, 'DeepSeek');
      },
    );

    test('reports truncation when finish_reason is length for null, blank, and '
        'truncated JSON content', () async {
      final List<({String? content, ParsedReceiptFailureKind expectedKind})>
      cases = <({String? content, ParsedReceiptFailureKind expectedKind})>[
        (content: null, expectedKind: .emptyResponse),
        (content: '   \n\t  ', expectedKind: .emptyResponse),
        (
          content: '{"description": "Grocery items", "merchant": "Keel',
          expectedKind: .invalidResponse,
        ),
      ];

      for (final testCase in cases) {
        final MockClient mockClient = MockClient(
          (http.Request request) async => _jsonResponse(
            _chatCompletionPayload(
              content: testCase.content,
              finishReason: 'length',
              provider: 'DeepSeek',
              reasoning: 'Spent token budget verifying line items.',
            ),
          ),
        );
        final OpenRouterReceiptParser parser = OpenRouterReceiptParser(
          _testConfig(),
          httpClient: mockClient,
        );

        final ParsedReceiptResult result = await parser.parseReceipt(
          samplePreprocessedText,
        );
        parser.close();

        expect(result.isSuccess, isFalse);
        expect(result.failureKind, testCase.expectedKind);
        expect(result.rawContent, testCase.content);
        expect(result.provider, 'DeepSeek');
        expect(result.reasoning, 'Spent token budget verifying line items.');
        expect(result.errorMessage, contains('finish_reason: length'));
        expect(result.errorMessage, contains('reasoning/output token budget'));
      }
    });

    group('reasoning extraction', () {
      test('captures reasoning_content on success', () async {
        final MockClient mockClient = MockClient(
          (http.Request request) async => _jsonResponse(
            _chatCompletionPayload(
              content: sampleReceiptJson,
              reasoningContent: 'Checking total on row r01.',
            ),
          ),
        );
        final OpenRouterReceiptParser parser = OpenRouterReceiptParser(
          _testConfig(),
          httpClient: mockClient,
        );
        addTearDown(parser.close);

        final ParsedReceiptResult result = await parser.parseReceipt(
          samplePreprocessedText,
        );

        expect(result.isSuccess, isTrue);
        expect(result.reasoning, 'Checking total on row r01.');
      });

      test(
        'captures reasoning field on success when reasoning_content absent',
        () async {
          final MockClient mockClient = MockClient(
            (http.Request request) async => _jsonResponse(
              _chatCompletionPayload(
                content: sampleReceiptJson,
                reasoning: 'Identified merchant Keells Super.',
              ),
            ),
          );
          final OpenRouterReceiptParser parser = OpenRouterReceiptParser(
            _testConfig(),
            httpClient: mockClient,
          );
          addTearDown(parser.close);

          final ParsedReceiptResult result = await parser.parseReceipt(
            samplePreprocessedText,
          );

          expect(result.isSuccess, isTrue);
          expect(result.reasoning, 'Identified merchant Keells Super.');
        },
      );

      test('falls back to reasoning_details text and summary', () async {
        final MockClient mockClient = MockClient(
          (http.Request request) async => _jsonResponse(
            _chatCompletionPayload(
              content: sampleReceiptJson,
              reasoningDetails: <Map<String, Object?>>[
                <String, Object?>{
                  'type': 'reasoning.summary',
                  'summary': 'Parsed header.',
                },
                <String, Object?>{
                  'type': 'reasoning.text',
                  'text': 'Verified amount 1250.00.',
                },
                <String, Object?>{
                  'type': 'reasoning.encrypted',
                  'data': 'base64data',
                },
              ],
            ),
          ),
        );
        final OpenRouterReceiptParser parser = OpenRouterReceiptParser(
          _testConfig(),
          httpClient: mockClient,
        );
        addTearDown(parser.close);

        final ParsedReceiptResult result = await parser.parseReceipt(
          samplePreprocessedText,
        );

        expect(result.isSuccess, isTrue);
        expect(result.reasoning, 'Parsed header.\nVerified amount 1250.00.');
      });

      test(
        'preserves reasoning on refusal, emptyResponse, and invalidResponse',
        () async {
          final List<
            ({
              String? content,
              String? refusal,
              ParsedReceiptFailureKind expectedKind,
            })
          >
          cases =
              <
                ({
                  String? content,
                  String? refusal,
                  ParsedReceiptFailureKind expectedKind,
                })
              >[
                (
                  content: null,
                  refusal: 'Cannot extract.',
                  expectedKind: .refusal,
                ),
                (content: '', refusal: null, expectedKind: .emptyResponse),
                (
                  content: '{invalid json',
                  refusal: null,
                  expectedKind: .invalidResponse,
                ),
              ];

          for (final testCase in cases) {
            final MockClient mockClient = MockClient(
              (http.Request request) async => _jsonResponse(
                _chatCompletionPayload(
                  content: testCase.content,
                  refusal: testCase.refusal,
                  reasoning: 'Partial reasoning before stop.',
                ),
              ),
            );
            final OpenRouterReceiptParser parser = OpenRouterReceiptParser(
              _testConfig(),
              httpClient: mockClient,
            );

            final ParsedReceiptResult result = await parser.parseReceipt(
              samplePreprocessedText,
            );
            parser.close();

            expect(result.isSuccess, isFalse);
            expect(result.failureKind, testCase.expectedKind);
            expect(result.reasoning, 'Partial reasoning before stop.');
          }
        },
      );

      test('returns null reasoning when absent or whitespace-only', () async {
        for (final String? reasoning in <String?>[null, '   \n\t  ']) {
          final MockClient mockClient = MockClient(
            (http.Request request) async => _jsonResponse(
              _chatCompletionPayload(
                content: sampleReceiptJson,
                reasoning: reasoning,
              ),
            ),
          );
          final OpenRouterReceiptParser parser = OpenRouterReceiptParser(
            _testConfig(),
            httpClient: mockClient,
          );

          final ParsedReceiptResult result = await parser.parseReceipt(
            samplePreprocessedText,
          );
          parser.close();

          expect(result.isSuccess, isTrue);
          expect(result.reasoning, isNull);
        }
      });
    });

    group('error mapping', () {
      Future<ParsedReceiptResult> parseWithStatus(int statusCode) async {
        final MockClient mockClient = MockClient(
          (http.Request request) async => _jsonResponse(<String, Object?>{
            'error': <String, Object?>{'message': 'HTTP $statusCode failure'},
          }, statusCode: statusCode),
        );
        final OpenRouterReceiptParser parser = OpenRouterReceiptParser(
          _testConfig(maxRetries: 0),
          httpClient: mockClient,
        );
        try {
          return await parser.parseReceipt(samplePreprocessedText);
        } finally {
          parser.close();
        }
      }

      test('maps HTTP 401 to authentication', () async {
        final ParsedReceiptResult result = await parseWithStatus(401);

        expect(result.isSuccess, isFalse);
        expect(result.failureKind, ParsedReceiptFailureKind.authentication);
        expect(result.statusCode, 401);
      });

      test('maps HTTP 402 to insufficientCredits', () async {
        final ParsedReceiptResult result = await parseWithStatus(402);

        expect(result.isSuccess, isFalse);
        expect(
          result.failureKind,
          ParsedReceiptFailureKind.insufficientCredits,
        );
        expect(result.statusCode, 402);
      });

      test('maps HTTP 429 to rateLimited', () async {
        final ParsedReceiptResult result = await parseWithStatus(429);

        expect(result.isSuccess, isFalse);
        expect(result.failureKind, ParsedReceiptFailureKind.rateLimited);
        expect(result.statusCode, 429);
      });

      test('maps HTTP 500 to apiError', () async {
        final ParsedReceiptResult result = await parseWithStatus(500);

        expect(result.isSuccess, isFalse);
        expect(result.failureKind, ParsedReceiptFailureKind.apiError);
        expect(result.statusCode, 500);
      });

      test('maps thrown TimeoutException to timeout', () async {
        final MockClient mockClient = MockClient((http.Request request) async {
          throw TimeoutException('Socket timed out');
        });
        final OpenRouterReceiptParser parser = OpenRouterReceiptParser(
          _testConfig(maxRetries: 0),
          httpClient: mockClient,
        );
        addTearDown(parser.close);

        final ParsedReceiptResult result = await parser.parseReceipt(
          samplePreprocessedText,
        );

        expect(result.isSuccess, isFalse);
        expect(result.failureKind, ParsedReceiptFailureKind.timeout);
        expect(result.errorMessage, 'Socket timed out');
      });

      test('maps request exceeding config timeout to timeout', () async {
        final Completer<http.Response> neverCompletes =
            Completer<http.Response>();
        final MockClient mockClient = MockClient(
          (http.Request request) => neverCompletes.future,
        );
        final OpenRouterReceiptParser parser = OpenRouterReceiptParser(
          _testConfig(maxRetries: 0, timeout: const Duration(milliseconds: 20)),
          httpClient: mockClient,
        );
        addTearDown(parser.close);

        final ParsedReceiptResult result = await parser.parseReceipt(
          samplePreprocessedText,
        );

        expect(result.isSuccess, isFalse);
        expect(result.failureKind, ParsedReceiptFailureKind.timeout);
      });

      test('maps http.ClientException to connection', () async {
        final MockClient mockClient = MockClient((http.Request request) async {
          throw http.ClientException('Network unreachable');
        });
        final OpenRouterReceiptParser parser = OpenRouterReceiptParser(
          _testConfig(maxRetries: 0),
          httpClient: mockClient,
        );
        addTearDown(parser.close);

        final ParsedReceiptResult result = await parser.parseReceipt(
          samplePreprocessedText,
        );

        expect(result.isSuccess, isFalse);
        expect(result.failureKind, ParsedReceiptFailureKind.connection);
        expect(result.errorMessage, 'Network unreachable');
      });
    });
  });
}
