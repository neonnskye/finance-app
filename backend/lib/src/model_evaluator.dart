import 'config.dart';
import 'models.dart';
import 'nararouter_gateway.dart';

/// Anonymized / synthetic evaluation fixture for comparing configurable LLM
/// candidates via NaraRouter outside production transaction flows.
class ModelEvalCase {
  /// Creates a [ModelEvalCase].
  const ModelEvalCase({
    required this.id,
    required this.trustedBankFormat,
    required this.sanitizedSender,
    required this.redactedBody,
    required this.expectRejected,
    this.expectedDirection,
    this.expectedAmount,
    this.expectedCurrency,
    this.expectedAccountReference,
    this.expectedDescription,
    this.expectedDate,
    this.expectedTime,
  });

  final String id;
  final String trustedBankFormat;
  final String sanitizedSender;
  final String redactedBody;
  final bool expectRejected;
  final String? expectedDirection;
  final double? expectedAmount;
  final String? expectedCurrency;
  final String? expectedAccountReference;
  final String? expectedDescription;
  final String? expectedDate;
  final String? expectedTime;
}

/// Optional per-1M token pricing configuration supplied explicitly by caller.
class ModelTokenPricing {
  /// Creates a [ModelTokenPricing].
  const ModelTokenPricing({
    required this.inputUsdPerMillion,
    required this.outputUsdPerMillion,
  });

  final double inputUsdPerMillion;
  final double outputUsdPerMillion;

  double estimateUsd(int promptTokens, int completionTokens) {
    return (promptTokens / 1000000.0) * inputUsdPerMillion +
        (completionTokens / 1000000.0) * outputUsdPerMillion;
  }
}

/// Aggregated evaluation benchmark metrics for one model slug.
class ModelEvalSummary {
  /// Creates a [ModelEvalSummary].
  const ModelEvalSummary({
    required this.modelIdentifier,
    required this.totalCases,
    required this.jsonValidityRate,
    required this.directionAccuracy,
    required this.amountAccuracy,
    required this.currencyAccuracy,
    required this.accountReferenceAccuracy,
    required this.descriptionAccuracy,
    required this.dateTimeAccuracy,
    required this.invalidRejectionAccuracy,
    required this.averageDurationMs,
    required this.totalPromptTokens,
    required this.totalCompletionTokens,
    required this.totalTokens,
    this.estimatedCostUsd,
  });

  final String modelIdentifier;
  final int totalCases;
  final double jsonValidityRate;
  final double directionAccuracy;
  final double amountAccuracy;
  final double currencyAccuracy;
  final double accountReferenceAccuracy;
  final double descriptionAccuracy;
  final double dateTimeAccuracy;
  final double invalidRejectionAccuracy;
  final double averageDurationMs;
  final int totalPromptTokens;
  final int totalCompletionTokens;
  final int totalTokens;
  final double? estimatedCostUsd;

  Map<String, Object?> toJson() => <String, Object?>{
    'model_id': modelIdentifier,
    'total_cases': totalCases,
    'json_validity_rate': jsonValidityRate,
    'direction_accuracy': directionAccuracy,
    'amount_accuracy': amountAccuracy,
    'currency_accuracy': currencyAccuracy,
    'account_reference_accuracy': accountReferenceAccuracy,
    'description_accuracy': descriptionAccuracy,
    'date_time_accuracy': dateTimeAccuracy,
    'invalid_rejection_accuracy': invalidRejectionAccuracy,
    'average_duration_ms': averageDurationMs,
    'token_usage': <String, int>{
      'prompt_tokens': totalPromptTokens,
      'completion_tokens': totalCompletionTokens,
      'total_tokens': totalTokens,
    },
    'estimated_cost_usd': estimatedCostUsd,
  };
}

/// Offline-capable comparative evaluation runner for testing candidate
/// NaraRouter model slugs strictly on synthetic/anonymized examples.
class ModelEvaluationRunner {
  /// Creates a [ModelEvaluationRunner].
  const ModelEvaluationRunner({
    required this.gateway,
    this.pricingByModel = const <String, ModelTokenPricing>{},
  });

  final NaraRouterGateway gateway;
  final Map<String, ModelTokenPricing> pricingByModel;

  /// Built-in synthetic/anonymized SRI LANKA bank-style evaluation fixtures
  /// containing zero real customer account numbers or personal identifiers.
  static List<ModelEvalCase> defaultSyntheticSuite() => const <ModelEvalCase>[
    ModelEvalCase(
      id: 'synth_boc_debit_1',
      trustedBankFormat: 'bankOfCeylon',
      sanitizedSender: 'BOC',
      redactedBody: 'BOC Wallet: Debit of LKR 1,250.50 on A/C <ACCOUNT_REF> at Kandy Baker on 2026-12-10 14:05. Avl Bal LKR 48,750.00',
      expectRejected: false,
      expectedDirection: 'debit',
      expectedAmount: 1250.50,
      expectedCurrency: 'LKR',
      expectedAccountReference: '<ACCOUNT_REF>',
      expectedDescription: 'Kandy Baker',
      expectedDate: '2026-12-10',
      expectedTime: '14:05',
    ),
    ModelEvalCase(
      id: 'synth_comb_credit_1',
      trustedBankFormat: 'commercialBankOfCeylon',
      sanitizedSender: 'COMBANK',
      redactedBody: 'COMB Notice: LKR 45,000.00 credited to A/C <ACCOUNT_REF> - Salary Bonus on 2026-12-09 09:15. Bal LKR 95,000.00',
      expectRejected: false,
      expectedDirection: 'credit',
      expectedAmount: 45000.00,
      expectedCurrency: 'LKR',
      expectedAccountReference: '<ACCOUNT_REF>',
      expectedDescription: 'Salary Bonus',
      expectedDate: '2026-12-09',
      expectedTime: '09:15',
    ),
    ModelEvalCase(
      id: 'synth_hnb_usd_debit',
      trustedBankFormat: 'hattonNationalBank',
      sanitizedSender: 'HNB',
      redactedBody: 'HNB Card Alert: Spent USD 19.99 via Card <ACCOUNT_REF> at CLOUDHOST on 2026-12-08 21:30',
      expectRejected: false,
      expectedDirection: 'debit',
      expectedAmount: 19.99,
      expectedCurrency: 'USD',
      expectedAccountReference: '<ACCOUNT_REF>',
      expectedDescription: 'CLOUDHOST',
      expectedDate: '2026-12-08',
      expectedTime: '21:30',
    ),
    ModelEvalCase(
      id: 'synth_invalid_otp_reject',
      trustedBankFormat: 'bankOfCeylon',
      sanitizedSender: 'BOC',
      redactedBody: 'BOC Security: Your OTP is <OTP_REDACTED>. Never share this verification code.',
      expectRejected: true,
    ),
  ];

  /// Evaluates each model in [modelIdentifiers] over [cases].
  Future<List<ModelEvalSummary>> evaluateModels({
    required List<String> modelIdentifiers,
    List<ModelEvalCase>? cases,
  }) async {
    final List<ModelEvalCase> dataset = cases ?? defaultSyntheticSuite();
    final List<ModelEvalSummary> results = <ModelEvalSummary>[];

    for (final String modelId in modelIdentifiers) {
      int validJson = 0;
      int positiveTotal = 0;
      int negativeTotal = 0;
      int dirHits = 0;
      int amountHits = 0;
      int currencyHits = 0;
      int accountHits = 0;
      int descHits = 0;
      int dateTimeHits = 0;
      int invalidRejected = 0;
      int totalMs = 0;
      int promptTokens = 0;
      int completionTokens = 0;
      int totalTokens = 0;

      for (final ModelEvalCase c in dataset) {
        if (c.expectRejected) {
          negativeTotal += 1;
        } else {
          positiveTotal += 1;
        }

        final Stopwatch sw = Stopwatch()..start();
        try {
          final GatewayInterpretationResult res = await gateway.interpret(
            InterpretSmsRequest(
              idempotencyKey: 'eval_${modelId}_${c.id}',
              redactedBody: c.redactedBody,
              sanitizedSender: c.sanitizedSender,
              trustedBankFormat: c.trustedBankFormat,
              notificationTimestampIso: '2026-12-10T15:00:00Z',
              requestedModel: modelId,
            ),
          );
          sw.stop();
          totalMs += sw.elapsedMilliseconds;
          validJson += 1;
          promptTokens += res.usage?.promptTokens ?? 0;
          completionTokens += res.usage?.completionTokens ?? 0;
          totalTokens += res.usage?.totalTokens ?? 0;

          final LlmExtractionPayload ext = res.extraction;
          if (c.expectRejected) {
            if (ext.transactionType == 'unknown' && ext.amount == null) {
              invalidRejected += 1;
            }
            continue;
          }

          if (ext.transactionType == c.expectedDirection) {
            dirHits += 1;
          }
          if (c.expectedAmount != null &&
              ext.amount != null &&
              (ext.amount! - c.expectedAmount!).abs() < 0.005) {
            amountHits += 1;
          }
          if (ext.currency == c.expectedCurrency) {
            currencyHits += 1;
          }
          if ((ext.accountReference ?? '') ==
              (c.expectedAccountReference ?? '')) {
            accountHits += 1;
          }
          if (c.expectedDescription != null &&
              (ext.description ?? '').toLowerCase().contains(
                c.expectedDescription!.toLowerCase(),
              )) {
            descHits += 1;
          }
          if (ext.transactionDate == c.expectedDate &&
              (c.expectedTime == null ||
                  ext.transactionTime == c.expectedTime)) {
            dateTimeHits += 1;
          }
        } on NaraRouterGatewayException {
          sw.stop();
          totalMs += sw.elapsedMilliseconds;
          if (c.expectRejected) {
            invalidRejected += 1;
          }
        }
      }

      double ratio(int num, int den) =>
          den == 0 ? 1.0 : double.parse((num / den).toStringAsFixed(4));

      final ModelTokenPricing? pricing = pricingByModel[modelId];
      final double? cost = pricing == null
          ? null
          : double.parse(
              pricing
                  .estimateUsd(promptTokens, completionTokens)
                  .toStringAsFixed(6),
            );

      results.add(
        ModelEvalSummary(
          modelIdentifier: modelId,
          totalCases: dataset.length,
          jsonValidityRate: ratio(validJson, dataset.length),
          directionAccuracy: ratio(dirHits, positiveTotal),
          amountAccuracy: ratio(amountHits, positiveTotal),
          currencyAccuracy: ratio(currencyHits, positiveTotal),
          accountReferenceAccuracy: ratio(accountHits, positiveTotal),
          descriptionAccuracy: ratio(descHits, positiveTotal),
          dateTimeAccuracy: ratio(dateTimeHits, positiveTotal),
          invalidRejectionAccuracy: ratio(invalidRejected, negativeTotal),
          averageDurationMs: dataset.isEmpty
              ? 0.0
              : double.parse((totalMs / dataset.length).toStringAsFixed(2)),
          totalPromptTokens: promptTokens,
          totalCompletionTokens: completionTokens,
          totalTokens: totalTokens,
          estimatedCostUsd: cost,
        ),
      );
    }

    return results;
  }
}

/// Convenience helper for [BackendConfig] without extra imports in CLI entrypoint.
BackendConfig evaluationBackendConfig(List<String> modelIdentifiers) {
  final BackendConfig base = BackendConfig.fromEnvironment();
  return BackendConfig(
    naraRouterApiKey: base.naraRouterApiKey,
    naraRouterBaseUrl: base.naraRouterBaseUrl,
    defaultModel: modelIdentifiers.first,
    allowedModels: modelIdentifiers.toSet(),
    requestTimeout: base.requestTimeout,
    maxRetries: base.maxRetries,
    maxInputChars: base.maxInputChars,
    maxOutputTokens: base.maxOutputTokens,
    maxResponseBytes: base.maxResponseBytes,
  );
}
