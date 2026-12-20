import '../../../domain/models/currency.dart';
import '../../../domain/models/learned_sms_template.dart';
import '../models/incoming_sms_notification.dart';
import '../models/learned_template_spec.dart';
import '../models/parsed_sms_transaction.dart';
import '../models/sms_bank_format.dart';
import 'bank_format_detector.dart';
import 'sms_fingerprint.dart';
import 'sms_preprocessor.dart';
import 'sms_template_executor.dart';
import 'sms_transaction_validator.dart';
import 'trusted_bank_sender_registry.dart';

/// Single positive or negative example used by [SmsTemplateValidator].
class TemplateValidationExample {
  /// Creates a positive validation example expecting exact extracted fields.
  const TemplateValidationExample.positive({
    required this.sender,
    required this.body,
    required this.expectedDirection,
    required this.expectedAmountMinor,
    required this.expectedCurrency,
    this.expectedAccountReference,
    required this.expectedDescription,
    this.expectedAvailableBalanceMinor,
    this.expectedOccurredAt,
    this.receivedAt,
  }) : expectRejected = false;

  /// Creates a negative example that the template + sender pipeline must reject.
  const TemplateValidationExample.negative({
    required this.sender,
    required this.body,
    this.receivedAt,
  }) : expectRejected = true,
       expectedDirection = null,
       expectedAmountMinor = null,
       expectedCurrency = null,
       expectedAccountReference = null,
       expectedDescription = null,
       expectedAvailableBalanceMinor = null,
       expectedOccurredAt = null;

  /// Sender title/address.
  final String sender;

  /// Raw SMS message text.
  final String body;

  /// Optional delivery timestamp for execution checks.
  final DateTime? receivedAt;

  /// Whether the candidate must reject this message instead of parsing it.
  final bool expectRejected;

  final SmsTransactionType? expectedDirection;
  final int? expectedAmountMinor;
  final String? expectedCurrency;
  final String? expectedAccountReference;
  final String? expectedDescription;
  final int? expectedAvailableBalanceMinor;
  final DateTime? expectedOccurredAt;
}

/// Outcome of validating a single [TemplateValidationExample] or built-in
/// adversarial safety check.
class TemplateValidationCaseResult {
  /// Creates a [TemplateValidationCaseResult].
  const TemplateValidationCaseResult({
    required this.label,
    required this.passed,
    this.failureMessage,
  });

  /// Short non-PII description of the check.
  final String label;

  /// Whether the check passed.
  final bool passed;

  /// Failure explanation when [passed] is `false`.
  final String? failureMessage;
}

/// Full report produced by [SmsTemplateValidator.validate].
class TemplateValidationReport {
  /// Creates a [TemplateValidationReport].
  TemplateValidationReport({
    required this.isValid,
    required this.passedCount,
    required this.failedCount,
    required this.positivePassedCount,
    required this.totalExamples,
    required this.validatedAt,
    List<TemplateValidationCaseResult> caseResults = const [],
    List<String> warnings = const [],
    List<String> errors = const [],
    List<String> verifiedPositiveFingerprints = const [],
  }) : caseResults = List<TemplateValidationCaseResult>.unmodifiable(
         caseResults,
       ),
       warnings = List<String>.unmodifiable(warnings),
       errors = List<String>.unmodifiable(errors),
       verifiedPositiveFingerprints = List<String>.unmodifiable(
         verifiedPositiveFingerprints,
       );

  /// Whether validation succeeded with no blocking errors and sufficient
  /// positive + adversarial coverage.
  final bool isValid;

  /// Total checks (dataset + adversarial) that passed.
  final int passedCount;

  /// Total checks that failed.
  final int failedCount;

  /// Positive examples that matched every expected field cleanly.
  final int positivePassedCount;

  /// Total checks evaluated.
  final int totalExamples;

  /// Validation timestamp.
  final DateTime validatedAt;

  /// Detailed per-case results.
  final List<TemplateValidationCaseResult> caseResults;

  /// Non-blocking validation warnings (such as incomplete validation sets).
  final List<String> warnings;

  /// Blocking errors preventing approval.
  final List<String> errors;

  /// Deduplicated SHA-256 fingerprints of positive SMS examples verified
  /// across prior and current validation passes (never contains raw SMS PII).
  final List<String> verifiedPositiveFingerprints;

  /// Converts this report to a persistable [TemplateValidationSummary].
  TemplateValidationSummary toSummary() {
    return TemplateValidationSummary(
      isValid: isValid,
      passedCount: passedCount,
      failedCount: failedCount,
      positivePassedCount: positivePassedCount,
      totalExamples: totalExamples,
      validatedAt: validatedAt,
      warnings: warnings,
      errors: errors,
    );
  }
}

/// Validates a candidate/pending [LearnedSmsTemplate] against a multi-example
/// dataset and adversarial rejection checks before user approval is permitted.
class SmsTemplateValidator {
  /// Creates an [SmsTemplateValidator].
  const SmsTemplateValidator({
    this.senderRegistry = const TrustedBankSenderRegistry(),
    this.formatDetector = const BankFormatDetector(),
    this.preprocessor = const SmsPreprocessor(),
    this.executor = const SmsTemplateExecutor(),
    this.transactionValidator = const SmsTransactionValidator(),
    this.minPositiveExamples = 2,
    this.clock,
  });

  final TrustedBankSenderRegistry senderRegistry;
  final BankFormatDetector formatDetector;
  final SmsPreprocessor preprocessor;
  final SmsTemplateExecutor executor;
  final SmsTransactionValidator transactionValidator;

  /// Minimum positive examples required before a template can be marked valid
  /// for approval (never approve a template from a single SMS alone).
  final int minPositiveExamples;

  final DateTime Function()? clock;

  /// Computes a canonical, non-reversible, bank-scoped SHA-256 fingerprint for
  /// a positive validation SMS example so duplicates are never counted twice.
  static String computePositiveExampleFingerprint({
    required SmsBankFormat bankFormat,
    required String normalizedSender,
    required String normalizedSingleLineBody,
  }) {
    final String inner = SmsFingerprint.deferredIdempotencyFingerprint(
      normalizedSender: normalizedSender,
      normalizedSingleLineBody: normalizedSingleLineBody,
    );
    return SmsFingerprint.sha256Hex('tpl_pos_v1|${bankFormat.name}|$inner');
  }

  /// Computes a canonical, non-reversible, bank-scoped SHA-256 fingerprint for
  /// a source pending SMS fingerprint so the same SMS record cannot be counted
  /// twice across incremental reviews.
  static String? computeSourceSmsFingerprint({
    required SmsBankFormat bankFormat,
    required String? exactFingerprint,
  }) {
    final String trimmed = exactFingerprint?.trim() ?? '';
    if (trimmed.isEmpty) {
      return null;
    }
    return SmsFingerprint.sha256Hex('tpl_src_v1|${bankFormat.name}|$trimmed');
  }

  /// Validates [template] against [examples] plus built-in adversarial checks.
  ///
  /// When [priorVerifiedPositiveFingerprints] is supplied (incremental
  /// accumulation across independently reviewed SMS messages), distinct
  /// previously verified positive example fingerprints are preserved and
  /// deduplicated against [examples] without double-counting the same SMS.
  TemplateValidationReport validate({
    required LearnedSmsTemplate template,
    required List<TemplateValidationExample> examples,
    Set<String> priorVerifiedPositiveFingerprints = const <String>{},
  }) {
    final DateTime now = (clock ?? DateTime.now)();
    final List<String> errors = <String>[];
    final List<String> warnings = <String>[];
    final List<TemplateValidationCaseResult> caseResults =
        <TemplateValidationCaseResult>[];

    final Set<String> normalizedPriorFingerprints = <String>{
      for (final String fp in priorVerifiedPositiveFingerprints)
        if (fp.trim().isNotEmpty) fp.trim(),
    };

    final SmsBankFormat? bankFormat = _resolveKnownBankFormat(
      template.bankFormat,
    );
    if (bankFormat == null || !bankFormat.isKnown) {
      errors.add('Template bankFormat "${template.bankFormat}" is unknown.');
    } else if (!senderRegistry.isBankConfigured(bankFormat)) {
      errors.add(
        'Bank "${bankFormat.bankName}" has no trusted sender aliases configured.',
      );
    }

    final LearnedTemplateSpec? spec = LearnedTemplateSpec.tryFromJsonString(
      template.extractionSpecJson,
    );
    if (spec == null || !spec.hasSafeExtractionRules) {
      errors.add('Template contains invalid or unsafe extraction rules.');
    }

    if (bankFormat == null || spec == null || errors.isNotEmpty) {
      return TemplateValidationReport(
        isValid: false,
        passedCount: 0,
        failedCount: errors.length,
        positivePassedCount: 0,
        totalExamples: examples.length,
        validatedAt: now,
        caseResults: caseResults,
        warnings: warnings,
        errors: errors,
        verifiedPositiveFingerprints: normalizedPriorFingerprints.toList(
          growable: false,
        ),
      );
    }

    final Set<String> seenPositiveFingerprints = <String>{
      ...normalizedPriorFingerprints,
    };
    int passedCount = normalizedPriorFingerprints.length;
    int failedCount = 0;
    TemplateValidationExample? firstPositive;

    for (int i = 0; i < examples.length; i++) {
      final TemplateValidationExample ex = examples[i];
      final String label = ex.expectRejected
          ? 'Negative example #${i + 1}'
          : 'Positive example #${i + 1}';

      final TemplateValidationCaseResult result = _evaluateExample(
        label: label,
        template: template,
        spec: spec,
        expectedBank: bankFormat,
        example: ex,
        now: now,
      );
      caseResults.add(result);
      if (result.passed) {
        if (!ex.expectRejected) {
          final PreprocessedSms pre = preprocessor.preprocess(
            sender: ex.sender,
            body: ex.body,
          );
          final String posFp = computePositiveExampleFingerprint(
            bankFormat: bankFormat,
            normalizedSender: pre.normalizedSender,
            normalizedSingleLineBody: pre.normalizedSingleLine,
          );
          final bool isNewPositive = seenPositiveFingerprints.add(posFp);
          if (isNewPositive) {
            passedCount += 1;
          }
          firstPositive ??= ex;
        } else {
          passedCount += 1;
        }
      } else {
        failedCount += 1;
        if (result.failureMessage != null) {
          errors.add(result.failureMessage!);
        }
      }
    }

    final int positivePassed = seenPositiveFingerprints.length;
    if (positivePassed < minPositiveExamples) {
      final String msg =
          'At least $minPositiveExamples verified positive examples are required '
          '(found $positivePassed).';
      warnings.add(msg);
      errors.add(msg);
    }

    // Built-in adversarial safety checks.
    final List<TemplateValidationCaseResult> adversarial =
        _runAdversarialChecks(
          template: template,
          spec: spec,
          expectedBank: bankFormat,
          referencePositive: firstPositive,
          now: now,
        );
    for (final TemplateValidationCaseResult check in adversarial) {
      caseResults.add(check);
      if (check.passed) {
        passedCount += 1;
      } else {
        failedCount += 1;
        if (check.failureMessage != null) {
          errors.add(check.failureMessage!);
        }
      }
    }

    final bool isValid =
        errors.isEmpty &&
        failedCount == 0 &&
        positivePassed >= minPositiveExamples;

    return TemplateValidationReport(
      isValid: isValid,
      passedCount: passedCount,
      failedCount: failedCount,
      positivePassedCount: positivePassed,
      totalExamples: normalizedPriorFingerprints.length + caseResults.length,
      validatedAt: now,
      caseResults: caseResults,
      warnings: warnings,
      errors: errors,
      verifiedPositiveFingerprints: seenPositiveFingerprints.toList(
        growable: false,
      ),
    );
  }

  TemplateValidationCaseResult _evaluateExample({
    required String label,
    required LearnedSmsTemplate template,
    required LearnedTemplateSpec spec,
    required SmsBankFormat expectedBank,
    required TemplateValidationExample example,
    required DateTime now,
  }) {
    final String normalizedBody = preprocessor.normalizeBody(example.body);
    final TrustedBankSenderMatchResult senderMatch = senderRegistry
        .resolveSender(example.sender);
    final BankFormatDetectionResult detection = formatDetector.detect(
      sender: example.sender,
      message: normalizedBody,
    );

    final bool senderValid =
        senderMatch.isMatched &&
        senderMatch.format == expectedBank &&
        !detection.hasConflict;

    final TemplateExecutionResult exec = senderValid
        ? executor.execute(
            template: template,
            notification: IncomingSmsNotification(
              notificationKey: 'val_${template.id}_$label',
              packageName: 'template_validator',
              sender: example.sender,
              body: example.body,
              receivedAt: example.receivedAt ?? now,
            ),
            trustedBankFormat: expectedBank,
            overrideSpec: spec,
          )
        : const TemplateExecutionResult.noMatch();

    final bool txnValid =
        exec.isSuccess &&
        exec.transaction != null &&
        transactionValidator
            .validate(exec.transaction!, allowUnrecognizedBank: false)
            .isValid;

    if (example.expectRejected) {
      if (!senderValid || !exec.isSuccess || !txnValid) {
        return TemplateValidationCaseResult(label: label, passed: true);
      }
      return TemplateValidationCaseResult(
        label: label,
        passed: false,
        failureMessage:
            '$label: expected rejection but template extracted a valid transaction.',
      );
    }

    if (!senderValid) {
      return TemplateValidationCaseResult(
        label: label,
        passed: false,
        failureMessage:
            '$label: sender "${example.sender}" did not match trusted ${expectedBank.bankName}.',
      );
    }
    if (!exec.isSuccess || exec.transaction == null) {
      return TemplateValidationCaseResult(
        label: label,
        passed: false,
        failureMessage:
            '$label: ${exec.failureReason ?? 'template failed to match or extract.'}',
      );
    }

    final ParsedSmsTransaction tx = exec.transaction!;
    final SmsValidationResult val = transactionValidator.validate(
      tx,
      allowUnrecognizedBank: false,
    );
    if (!val.isValid) {
      return TemplateValidationCaseResult(
        label: label,
        passed: false,
        failureMessage: '$label: ${val.errors.join(' ')}',
      );
    }

    final String expectedCurrency =
        Currency.tryFromToken(example.expectedCurrency)?.code ??
        (example.expectedCurrency ?? '').trim().toUpperCase();

    if (tx.transactionType != example.expectedDirection) {
      return TemplateValidationCaseResult(
        label: label,
        passed: false,
        failureMessage:
            '$label: expected direction ${example.expectedDirection?.name}, got ${tx.transactionType.name}.',
      );
    }
    if (tx.resolvedAmountMinor != example.expectedAmountMinor) {
      return TemplateValidationCaseResult(
        label: label,
        passed: false,
        failureMessage:
            '$label: expected amountMinor ${example.expectedAmountMinor}, got ${tx.resolvedAmountMinor}.',
      );
    }
    if (tx.currency != expectedCurrency) {
      return TemplateValidationCaseResult(
        label: label,
        passed: false,
        failureMessage:
            '$label: expected currency $expectedCurrency, got ${tx.currency}.',
      );
    }
    if ((tx.accountReference ?? '') !=
        (example.expectedAccountReference ?? '')) {
      return TemplateValidationCaseResult(
        label: label,
        passed: false,
        failureMessage:
            '$label: expected accountReference "${example.expectedAccountReference}", got "${tx.accountReference}".',
      );
    }
    if (tx.description.trim() != example.expectedDescription?.trim()) {
      return TemplateValidationCaseResult(
        label: label,
        passed: false,
        failureMessage:
            '$label: expected description "${example.expectedDescription}", got "${tx.description}".',
      );
    }
    if (tx.resolvedAvailableBalanceMinor !=
        example.expectedAvailableBalanceMinor) {
      return TemplateValidationCaseResult(
        label: label,
        passed: false,
        failureMessage:
            '$label: expected balanceMinor ${example.expectedAvailableBalanceMinor}, got ${tx.resolvedAvailableBalanceMinor}.',
      );
    }
    if (example.expectedOccurredAt != null &&
        tx.occurredAt != example.expectedOccurredAt) {
      return TemplateValidationCaseResult(
        label: label,
        passed: false,
        failureMessage:
            '$label: expected occurredAt ${example.expectedOccurredAt}, got ${tx.occurredAt}.',
      );
    }

    return TemplateValidationCaseResult(label: label, passed: true);
  }

  List<TemplateValidationCaseResult> _runAdversarialChecks({
    required LearnedSmsTemplate template,
    required LearnedTemplateSpec spec,
    required SmsBankFormat expectedBank,
    required TemplateValidationExample? referencePositive,
    required DateTime now,
  }) {
    final List<TemplateValidationCaseResult> results =
        <TemplateValidationCaseResult>[];

    final Set<String> configuredAliases = senderRegistry.aliasesFor(
      expectedBank,
    );
    final String trustedSender =
        referencePositive?.sender ??
        (configuredAliases.isNotEmpty ? configuredAliases.first : 'UNKNOWN');

    // 1. Unknown sender consistency check.
    if (referencePositive != null) {
      final TemplateValidationCaseResult unknownSenderCheck = _evaluateExample(
        label: 'Adversarial unknown sender rejection',
        template: template,
        spec: spec,
        expectedBank: expectedBank,
        example: TemplateValidationExample.negative(
          sender: '+94771234567',
          body: referencePositive.body,
        ),
        now: now,
      );
      results.add(unknownSenderCheck);

      // 2. Malformed amount check (0.00 / abc).
      final String amountMajorStr =
          Currency.tryFromToken(referencePositive.expectedCurrency)
              ?.toMajorDouble(referencePositive.expectedAmountMinor!)
              .toStringAsFixed(2) ??
          '';
      if (amountMajorStr.isNotEmpty) {
        final String zeroBody = referencePositive.body.replaceFirst(
          RegExp(r'[0-9,]+\.[0-9]{2}'),
          '0.00',
        );
        final String alphaBody = referencePositive.body.replaceFirst(
          RegExp(r'[0-9,]+\.[0-9]{2}'),
          'abc',
        );
        results.add(
          _evaluateExample(
            label: 'Adversarial zero amount rejection',
            template: template,
            spec: spec,
            expectedBank: expectedBank,
            example: TemplateValidationExample.negative(
              sender: trustedSender,
              body: zeroBody,
            ),
            now: now,
          ),
        );
        results.add(
          _evaluateExample(
            label: 'Adversarial non-numeric amount rejection',
            template: template,
            spec: spec,
            expectedBank: expectedBank,
            example: TemplateValidationExample.negative(
              sender: trustedSender,
              body: alphaBody,
            ),
            now: now,
          ),
        );
      }

      // 3. Invalid calendar date check when date capture is present.
      if (spec.dateGroup != null) {
        final String invalidDateToken = switch (spec.dateFormat) {
          'yyyy-MM-dd' => '2026-02-31',
          'dd.MM.yy' => '31.02.26',
          'dd-MM-yyyy' => '31-02-2026',
          'dd-MM' => '31-02',
          _ => '31/02/2026',
        };
        final String invalidDateBody = referencePositive.body.replaceFirst(
          RegExp(
            r'\b(?:\d{4}-\d{2}-\d{2}|\d{1,2}[./-]\d{1,2}(?:[./-]\d{2,4})?)\b',
          ),
          invalidDateToken,
        );
        results.add(
          _evaluateExample(
            label: 'Adversarial invalid date rejection',
            template: template,
            spec: spec,
            expectedBank: expectedBank,
            example: TemplateValidationExample.negative(
              sender: trustedSender,
              body: invalidDateBody,
            ),
            now: now,
          ),
        );
      }
    }

    // 4. Built-in OTP, promotional, and failed transaction alerts.
    for (final ({String label, String body}) adverse in const [
      (
        label: 'Adversarial OTP rejection',
        body: 'Your OTP is 482910 for LKR 2,500.00 payment. Do not share.',
      ),
      (
        label: 'Adversarial promo rejection',
        body: 'Flash sale! Get 25% off LKR 1,000 today only with promo code SAVE25.',
      ),
      (
        label: 'Adversarial failed notice rejection',
        body: 'Transaction declined: insufficient funds for LKR 3,000.00.',
      ),
    ]) {
      results.add(
        _evaluateExample(
          label: adverse.label,
          template: template,
          spec: spec,
          expectedBank: expectedBank,
          example: TemplateValidationExample.negative(
            sender: trustedSender,
            body: adverse.body,
          ),
          now: now,
        ),
      );
    }

    return results;
  }

  static SmsBankFormat? _resolveKnownBankFormat(String rawFormat) {
    final String trimmed = rawFormat.trim();
    for (final SmsBankFormat value in SmsBankFormat.values) {
      if (value.name == trimmed && value.isKnown) {
        return value;
      }
    }
    return null;
  }
}
