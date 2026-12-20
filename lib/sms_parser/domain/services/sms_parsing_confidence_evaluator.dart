import '../../../domain/models/sms_parsing_provenance.dart';
import '../models/parsed_sms_transaction.dart';

export '../../../domain/models/sms_parsing_provenance.dart'
    show SmsParsingSource;

/// Evaluates parser confidence scores consistently across parsing sources.
///
/// Preserves the exact confidence formulas and thresholds used by the seven
/// existing deterministic bank parsers while exposing a reusable contract for
/// future learned-template and cloud LLM sources.
class SmsParsingConfidenceEvaluator {
  /// Creates an [SmsParsingConfidenceEvaluator].
  const SmsParsingConfidenceEvaluator();

  /// Existing default warning threshold used by `SmsTransactionValidator`.
  static const double defaultLowConfidenceWarningThreshold = 0.75;

  /// Existing default Auto-Sync confidence threshold used by `SmsSyncSettings`.
  static const double defaultMinAutoSyncConfidence = 0.85;

  /// Preserved low-confidence score assigned to ambiguous HNB Internet alerts
  /// lacking an explicit debit/credit direction.
  static const double ambiguousDirectionConfidence = 0.45;

  /// Computes deterministic parser confidence preserving the exact legacy
  /// calculation across all seven supported bank parsers.
  ///
  /// When [transactionType] is [SmsTransactionType.unknown] (or
  /// [forceAmbiguousDirectionConfidence] is `true`), returns `0.45` so review is
  /// always required.
  double evaluateDeterministic({
    required double detectionConfidence,
    required SmsTransactionType transactionType,
    required String? accountReference,
    required DateTime? occurredAt,
    bool forceAmbiguousDirectionConfidence = false,
  }) {
    if (forceAmbiguousDirectionConfidence ||
        transactionType == SmsTransactionType.unknown) {
      return ambiguousDirectionConfidence;
    }

    // 0.50 bank detection + 0.30 core (amount + description) + 0.10 type
    // + 0.05 occurredAt + 0.05 accountReference.
    double score = (detectionConfidence * 0.50) + 0.30;
    score += 0.10;
    if (occurredAt != null) {
      score += 0.05;
    }
    if (accountReference != null) {
      score += 0.05;
    }
    return score.clamp(0.0, 1.0);
  }

  /// Computes confidence for explicit development/demo open-sender parsing,
  /// preserving its existing score formula.
  double evaluateOpenSenderDemo({
    required bool hasExplicitDescription,
    required String? accountReference,
    required bool hasSender,
  }) {
    double score = 0.65;
    if (hasSender) {
      score += 0.05;
    }
    if (hasExplicitDescription) {
      score += 0.10;
    }
    if (accountReference != null) {
      score += 0.05;
    }
    return score.clamp(0.0, 1.0);
  }

  /// Unified evaluation entrypoint across parsing sources.
  ///
  /// Future learned-template and cloud LLM policies can plug into this method
  /// without altering deterministic bank parser confidence scores.
  double evaluate({
    required SmsParsingSource source,
    required double detectionConfidence,
    required SmsTransactionType transactionType,
    required String? accountReference,
    required DateTime? occurredAt,
    bool hasExplicitDescription = true,
    bool hasSender = true,
    double? sourceRawConfidence,
    bool deterministicCrossCheckPassed = false,
  }) {
    switch (source) {
      case SmsParsingSource.deterministic:
        return evaluateDeterministic(
          detectionConfidence: detectionConfidence,
          transactionType: transactionType,
          accountReference: accountReference,
          occurredAt: occurredAt,
        );
      case SmsParsingSource.openSenderDemo:
        return evaluateOpenSenderDemo(
          hasExplicitDescription: hasExplicitDescription,
          accountReference: accountReference,
          hasSender: hasSender,
        );
      case SmsParsingSource.learnedTemplate:
      case SmsParsingSource.cloudLlm:
        if (!deterministicCrossCheckPassed ||
            transactionType == SmsTransactionType.unknown) {
          return ambiguousDirectionConfidence;
        }
        final double raw = (sourceRawConfidence ?? 0.0).clamp(0.0, 1.0);
        final double base = evaluateDeterministic(
          detectionConfidence: detectionConfidence,
          transactionType: transactionType,
          accountReference: accountReference,
          occurredAt: occurredAt,
        );
        return (base < raw ? base : raw).clamp(0.0, 1.0);
    }
  }
}
