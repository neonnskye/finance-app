import 'package:flutter/foundation.dart';

import '../../../data/repositories/learned_sms_template_repository.dart';
import '../../../domain/models/learned_sms_template.dart';
import '../../../domain/models/sms_parsing_provenance.dart';
import '../models/incoming_sms_notification.dart';
import '../models/parsed_sms_transaction.dart';
import '../models/sms_bank_format.dart';
import 'sms_preprocessor.dart';
import 'sms_template_executor.dart';
import 'sms_template_lifecycle_service.dart';
import 'sms_transaction_parser.dart';
import 'sms_transaction_validator.dart';
import 'trusted_bank_sender_registry.dart';

/// Optional pure extraction callback invoked for an approved active
/// [LearnedSmsTemplate].
///
/// Implementations must not bypass bank validation or invent missing fields.
typedef LearnedTemplateExtractor = ParsedSmsTransaction? Function({
  required LearnedSmsTemplate template,
  required IncomingSmsNotification notification,
  required PreprocessedSms preprocessed,
  required SmsBankFormat trustedBankFormat,
});

/// Contract for attempting interpretation through approved, active local
/// learned templates when deterministic bank rules do not match.
abstract interface class LocalSmsTemplateMatcher {
  /// Attempts to parse [notification] using active templates bound strictly to
  /// [senderMatch.format].
  ///
  /// Must return `null` when sender is untrusted, conflicting, or when no
  /// approved active template matches.
  Future<SmsParseResult?> tryParse({
    required IncomingSmsNotification notification,
    required PreprocessedSms preprocessed,
    required TrustedBankSenderMatchResult senderMatch,
    required BankFormatDetectionResult detection,
  });
}

/// Routes eligible SMS notifications through approved, active local
/// `learned_sms_templates` with strict sender trust, validation, and
/// reliability telemetry.
///
/// Enforces:
/// 1. Bank identity must come strictly from [TrustedBankSenderRegistry] without
///    body conflict (templates never assign an untrusted bank identity).
/// 2. Only `active` templates with explicit `approvedAt` are queried;
///    `candidate`, `pendingApproval`, `suspended`, and `retired` templates are
///    never eligible for live parsing.
/// 3. Extracted transactions must pass [SmsTransactionValidator] and carry
///    [SmsParsingSource.learnedTemplate], `templateId`, `templateVersion`, and
///    `notificationReceivedAt` provenance.
/// 4. Matched templates update `successCount`, `failureCount`, and
///    `consecutiveFailureCount`, automatically suspending templates after
///    repeated consecutive match failures.
class RepositoryLocalSmsTemplateMatcher implements LocalSmsTemplateMatcher {
  /// Creates a [RepositoryLocalSmsTemplateMatcher].
  const RepositoryLocalSmsTemplateMatcher({
    required this._templateRepository,
    this.extractor,
    this.templateExecutor = const SmsTemplateExecutor(),
    this.validator = const SmsTransactionValidator(),
    this.lifecycleService,
    this.allowLegacyUnverifiedSenders = false,
    this.isReleaseBuild = kReleaseMode,
    this.trackPerformance = true,
    this.consecutiveFailureSuspensionThreshold = SmsTemplateLifecycleService
        .defaultConsecutiveFailureSuspensionThreshold,
    this.clock,
  });

  final LearnedSmsTemplateRepository _templateRepository;

  /// Exposes the backing repository for read-only Auto-Sync eligibility checks.
  LearnedSmsTemplateRepository get templateRepository => _templateRepository;

  /// Optional custom extraction callback for tests; when `null`, uses
  /// [templateExecutor].
  final LearnedTemplateExtractor? extractor;

  /// Pure deterministic executor for `LearnedTemplateSpec` patterns.
  final SmsTemplateExecutor templateExecutor;

  /// Transaction validator applied to every candidate extracted from a template.
  final SmsTransactionValidator validator;

  /// Optional lifecycle service used to record match outcomes and enforce
  /// automatic suspension on repeated consecutive failures.
  final SmsTemplateLifecycleService? lifecycleService;

  /// Mirrors `BankFormatDetector.allowLegacyUnverifiedSenders` policy.
  /// Defaults to `false` and is always forced to `false` in release builds.
  final bool allowLegacyUnverifiedSenders;

  /// Whether the matcher is running in a release build (`kReleaseMode`).
  final bool isReleaseBuild;

  /// Effective legacy-unverified sender policy after enforcing release-build
  /// fail-closed protection.
  bool get effectiveAllowLegacyUnverifiedSenders =>
      !isReleaseBuild && allowLegacyUnverifiedSenders;

  /// Whether live attempts record `successCount`/`failureCount` telemetry.
  final bool trackPerformance;

  /// Consecutive failure count before an active template auto-suspends.
  final int consecutiveFailureSuspensionThreshold;

  /// Optional deterministic clock override.
  final DateTime Function()? clock;

  SmsTemplateLifecycleService get _effectiveLifecycleService =>
      lifecycleService ??
      SmsTemplateLifecycleService(
        templateRepository: _templateRepository,
        consecutiveFailureSuspensionThreshold:
            consecutiveFailureSuspensionThreshold,
        clock: clock,
      );

  @override
  Future<SmsParseResult?> tryParse({
    required IncomingSmsNotification notification,
    required PreprocessedSms preprocessed,
    required TrustedBankSenderMatchResult senderMatch,
    required BankFormatDetectionResult detection,
  }) async {
    if (!senderMatch.isMatched || detection.hasConflict) {
      return null;
    }
    if (senderMatch.isLegacyUnverified &&
        !effectiveAllowLegacyUnverifiedSenders) {
      return null;
    }

    final SmsBankFormat trustedBank = senderMatch.format;
    if (!trustedBank.isKnown) {
      return null;
    }

    final List<LearnedSmsTemplate> activeTemplates = await _templateRepository
        .getActiveTemplatesForBank(trustedBank.name);
    if (activeTemplates.isEmpty) {
      return null;
    }

    for (final LearnedSmsTemplate template in activeTemplates) {
      if (template.ownerUserId != _templateRepository.ownerUserId ||
          !template.isUsableForLiveParsing ||
          template.bankFormat != trustedBank.name) {
        continue;
      }

      ParsedSmsTransaction? extracted;
      bool patternMatched = false;
      String? failureReason;

      if (extractor != null) {
        extracted = extractor!(
          template: template,
          notification: notification,
          preprocessed: preprocessed,
          trustedBankFormat: trustedBank,
        );
        patternMatched = extracted != null;
      } else {
        final TemplateExecutionResult execResult = templateExecutor.execute(
          template: template,
          notification: notification,
          trustedBankFormat: trustedBank,
        );
        patternMatched = execResult.patternMatched;
        if (!patternMatched) {
          continue;
        }
        if (!execResult.isSuccess || execResult.transaction == null) {
          failureReason = execResult.failureReason ?? 'extraction_failed';
          if (trackPerformance) {
            await _effectiveLifecycleService.recordMatchFailure(
              templateId: template.id,
              reason: failureReason,
            );
          }
          continue;
        }
        extracted = execResult.transaction;
      }

      if (extracted == null) {
        continue;
      }

      final ParsedSmsTransaction stamped = extracted.copyWith(
        bankFormat: trustedBank,
        bankName: trustedBank.bankName,
        rawSms: notification.body.trim(),
        parsingSource: SmsParsingSource.learnedTemplate,
        templateId: template.id,
        templateVersion: template.templateVersion,
        notificationReceivedAt: notification.effectiveTimestamp,
      );

      final SmsValidationResult validationResult = validator.validate(stamped);
      if (!validationResult.isValid) {
        if (trackPerformance && patternMatched) {
          await _effectiveLifecycleService.recordMatchFailure(
            templateId: template.id,
            reason: 'validation_failed: ${validationResult.errors.join("; ")}',
          );
        }
        continue;
      }

      if (trackPerformance) {
        await _effectiveLifecycleService.recordMatchSuccess(template.id);
      }

      final BankFormatDetectionResult trustedDetection =
          detection.isRecognized && detection.format == trustedBank
          ? detection
          : BankFormatDetectionResult(
              format: trustedBank,
              matchSource: BankFormatMatchSource.senderOnly,
              confidence: 0.8,
              matchedClues: List.unmodifiable([
                'sender:${senderMatch.normalizedSender}',
                'verification:${senderMatch.verificationStatus.name}',
              ]),
            );

      return SmsParseResult.success(
        detection: trustedDetection,
        transaction: stamped,
      );
    }
    return null;
  }
}
