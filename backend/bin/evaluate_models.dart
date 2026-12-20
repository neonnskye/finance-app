import 'dart:convert';
import 'dart:io';

import 'package:dhare_sms_backend/dhare_sms_backend.dart';

/// Development-only CLI comparing configurable NaraRouter models across
/// synthetic / anonymized bank SMS evaluation cases.
///
/// Usage:
///   NARAROUTER_API_KEY=... NARAROUTER_EVAL_MODELS="slug1,slug2,slug3" dart run bin/evaluate_models.dart
Future<void> main() async {
  final String rawModels =
      (Platform.environment['NARAROUTER_EVAL_MODELS'] ?? '').trim();
  // Shortlist placeholders corresponding to DeepSeek Flash, Claude Haiku,
  // and Claude Sonnet tiers — verify exact slugs against NaraRouter's /v1/models
  // catalogue before live benchmarking.
  final List<String> models = rawModels.isEmpty
      ? const <String>[
          'deepseek/deepseek-chat',
          'anthropic/claude-haiku-4-5',
          'anthropic/claude-sonnet-4-5',
        ]
      : rawModels
            .split(',')
            .map((String s) => s.trim())
            .where((String s) => s.isNotEmpty)
            .toList(growable: false);

  final BackendConfig cfg = evaluationBackendConfig(models);
  if (!cfg.hasNaraRouterCredentials) {
    stderr.writeln(
      'NARAROUTER_API_KEY is unset. Set NARAROUTER_API_KEY and '
      'NARAROUTER_EVAL_MODELS in environment to run live NaraRouter evaluation.',
    );
    exitCode = 2;
    return;
  }

  final NaraRouterGateway gateway = NaraRouterGateway(config: cfg);
  final ModelEvaluationRunner runner = ModelEvaluationRunner(gateway: gateway);
  final List<ModelEvalSummary> summaries = await runner.evaluateModels(
    modelIdentifiers: models,
  );
  stdout.writeln(
    const JsonEncoder.withIndent('  ')
        .convert(summaries.map((ModelEvalSummary s) => s.toJson()).toList()),
  );
}
