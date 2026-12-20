import '../../../data/repositories/learned_sms_template_repository.dart';
import '../../../domain/models/learned_sms_template.dart';
import '../models/learned_template_spec.dart';
import '../models/sms_bank_format.dart';
import 'sms_template_validator.dart';
import 'trusted_bank_sender_registry.dart';

/// Result returned by [SmsTemplateLifecycleService] mutations.
class TemplateLifecycleMutationResult {
  /// Creates a [TemplateLifecycleMutationResult].
  const TemplateLifecycleMutationResult({
    required this.succeeded,
    this.template,
    this.errorMessage,
    this.validationReport,
  });

  /// Whether the requested lifecycle action succeeded.
  final bool succeeded;

  /// Updated template after the mutation, when present.
  final LearnedSmsTemplate? template;

  /// User-facing explanation when [succeeded] is `false`.
  final String? errorMessage;

  /// Validation report computed during validation or approval, if applicable.
  final TemplateValidationReport? validationReport;
}

/// Manages the governance lifecycle and reliability auto-suspension for
/// locally learned SMS templates:
///
/// `candidate -> pendingApproval -> active -> suspended -> retired`
///
/// Enforces explicit user approval, validation prerequisites, version
/// preservation, rollback safety, and automatic suspension after consecutive
/// runtime failures.
class SmsTemplateLifecycleService {
  /// Default conservative limit of consecutive live failures before automatic
  /// suspension.
  static const int defaultConsecutiveFailureSuspensionThreshold = 3;

  /// Creates an [SmsTemplateLifecycleService].
  const SmsTemplateLifecycleService({
    required this._templateRepository,
    this.senderRegistry = const TrustedBankSenderRegistry(),
    this.validator = const SmsTemplateValidator(),
    this.consecutiveFailureSuspensionThreshold =
        defaultConsecutiveFailureSuspensionThreshold,
    this.clock,
  }) : assert(
         consecutiveFailureSuspensionThreshold >= 1,
         'consecutiveFailureSuspensionThreshold must be >= 1',
       );

  final LearnedSmsTemplateRepository _templateRepository;

  /// Registry used to ensure bank senders are trusted before approval.
  final TrustedBankSenderRegistry senderRegistry;

  /// Validator used to verify multi-example accuracy and adversarial safety.
  final SmsTemplateValidator validator;

  /// Conservative threshold of consecutive live match failures before an active
  /// template is automatically suspended.
  final int consecutiveFailureSuspensionThreshold;

  /// Optional clock override for deterministic tests.
  final DateTime Function()? clock;

  /// Moves a `candidate` template into `pendingApproval` for user review.
  Future<TemplateLifecycleMutationResult> submitForApproval(
    String templateId,
  ) async {
    final LearnedSmsTemplate? existing = await _templateRepository.getById(
      templateId,
    );
    if (existing == null) {
      return const TemplateLifecycleMutationResult(
        succeeded: false,
        errorMessage: 'Template not found.',
      );
    }
    if (existing.lifecycleStatus != LearnedTemplateLifecycleStatus.candidate) {
      return TemplateLifecycleMutationResult(
        succeeded: false,
        template: existing,
        errorMessage:
            'Only candidate templates can be submitted for approval '
            '(current: ${existing.lifecycleStatus.name}).',
      );
    }

    final DateTime now = (clock ?? DateTime.now)();
    await _templateRepository.transitionLifecycle(
      id: existing.id,
      nextStatus: LearnedTemplateLifecycleStatus.pendingApproval,
      timestamp: now,
    );
    return TemplateLifecycleMutationResult(
      succeeded: true,
      template: await _templateRepository.getById(existing.id),
    );
  }

  /// Runs [SmsTemplateValidator] against [examples] and stores the summary in
  /// `extractionSpecJson` without activating the template.
  ///
  /// Only `candidate` or `pendingApproval` templates may be validated; active,
  /// suspended, and retired versions are never overwritten. When
  /// [mergeWithPriorVerifiedExamples] is `true`, previously recorded non-PII
  /// positive example fingerprints are preserved and deduplicated against
  /// [examples] for incremental multi-example accumulation.
  Future<TemplateLifecycleMutationResult> validateTemplate({
    required String templateId,
    required List<TemplateValidationExample> examples,
    bool mergeWithPriorVerifiedExamples = false,
    String? newSourceSmsFingerprint,
  }) async {
    final LearnedSmsTemplate? existing = await _templateRepository.getById(
      templateId,
    );
    if (existing == null) {
      return const TemplateLifecycleMutationResult(
        succeeded: false,
        errorMessage: 'Template not found.',
      );
    }
    if (existing.lifecycleStatus != LearnedTemplateLifecycleStatus.candidate &&
        existing.lifecycleStatus !=
            LearnedTemplateLifecycleStatus.pendingApproval) {
      return TemplateLifecycleMutationResult(
        succeeded: false,
        template: existing,
        errorMessage:
            'Only candidate or pending-approval templates can be validated '
            '(current: ${existing.lifecycleStatus.name}).',
      );
    }
    final LearnedTemplateSpec? spec = LearnedTemplateSpec.tryFromJsonString(
      existing.extractionSpecJson,
    );
    if (spec == null) {
      return TemplateLifecycleMutationResult(
        succeeded: false,
        template: existing,
        errorMessage: 'Template extraction specification is malformed.',
      );
    }

    final Set<String> priorPositiveFingerprints = mergeWithPriorVerifiedExamples
        ? spec.verifiedPositiveExampleFingerprints.toSet()
        : const <String>{};
    final TemplateValidationReport report = validator.validate(
      template: existing,
      examples: examples,
      priorVerifiedPositiveFingerprints: priorPositiveFingerprints,
    );

    final Set<String> updatedSourceFingerprints = mergeWithPriorVerifiedExamples
        ? spec.verifiedSourceSmsFingerprints.toSet()
        : <String>{};
    final String trimmedSourceFp = newSourceSmsFingerprint?.trim() ?? '';
    final bool addedVerifiedPositive =
        report.failedCount == 0 &&
        report.verifiedPositiveFingerprints.length >
            priorPositiveFingerprints.length;
    if (trimmedSourceFp.isNotEmpty && addedVerifiedPositive) {
      updatedSourceFingerprints.add(trimmedSourceFp);
    }

    final LearnedTemplateSpec updatedSpec = spec.copyWith(
      validationSummary: report.toSummary(),
      verifiedPositiveExampleFingerprints: report.verifiedPositiveFingerprints,
      verifiedSourceSmsFingerprints: updatedSourceFingerprints.toList(
        growable: false,
      ),
    );
    final DateTime now = (clock ?? DateTime.now)();
    await _templateRepository.updateSpecJson(
      id: existing.id,
      extractionSpecJson: updatedSpec.toJsonString(),
      timestamp: now,
    );

    return TemplateLifecycleMutationResult(
      succeeded: report.isValid,
      template: await _templateRepository.getById(existing.id),
      errorMessage: report.isValid ? null : report.errors.join(' '),
      validationReport: report,
    );
  }

  /// Approves and activates a `candidate` or `pendingApproval` template after
  /// verifying trusted bank identity, safe rules, and passing validation.
  ///
  /// Retires any previously active version in the same `templateGroupId` while
  /// preserving its historical record.
  Future<TemplateLifecycleMutationResult> approveAndActivate({
    required String templateId,
    List<TemplateValidationExample>? validationExamples,
  }) async {
    final LearnedSmsTemplate? existing = await _templateRepository.getById(
      templateId,
    );
    if (existing == null) {
      return const TemplateLifecycleMutationResult(
        succeeded: false,
        errorMessage: 'Template not found.',
      );
    }

    if (existing.lifecycleStatus != LearnedTemplateLifecycleStatus.candidate &&
        existing.lifecycleStatus !=
            LearnedTemplateLifecycleStatus.pendingApproval) {
      return TemplateLifecycleMutationResult(
        succeeded: false,
        template: existing,
        errorMessage:
            'Only candidate or pending-approval templates can be approved '
            '(current: ${existing.lifecycleStatus.name}).',
      );
    }

    final String? gateError = _checkApprovalPrerequisites(existing);
    if (gateError != null) {
      return TemplateLifecycleMutationResult(
        succeeded: false,
        template: existing,
        errorMessage: gateError,
      );
    }

    LearnedSmsTemplate latest = existing;
    TemplateValidationReport? report;

    if (validationExamples != null) {
      final TemplateLifecycleMutationResult valResult = await validateTemplate(
        templateId: existing.id,
        examples: validationExamples,
      );
      report = valResult.validationReport;
      latest = valResult.template ?? existing;
      if (!valResult.succeeded) {
        return TemplateLifecycleMutationResult(
          succeeded: false,
          template: latest,
          errorMessage:
              valResult.errorMessage ?? 'Template failed validation suite.',
          validationReport: report,
        );
      }
    } else {
      final LearnedTemplateSpec? spec = LearnedTemplateSpec.tryFromJsonString(
        latest.extractionSpecJson,
      );
      final TemplateValidationSummary? stored = spec?.validationSummary;
      if (stored == null ||
          !stored.isValid ||
          stored.failedCount > 0 ||
          stored.positivePassedCount < validator.minPositiveExamples) {
        return TemplateLifecycleMutationResult(
          succeeded: false,
          template: latest,
          errorMessage:
              'Template must pass multi-example validation before approval.',
        );
      }
    }

    final DateTime now = (clock ?? DateTime.now)();
    String? retiredActiveId;

    // Retire previously active version(s) in the same group without overwriting history.
    final List<LearnedSmsTemplate> groupTemplates = await _templateRepository
        .getTemplates(bankFormat: latest.bankFormat);
    for (final LearnedSmsTemplate peer in groupTemplates) {
      if (peer.templateGroupId == latest.templateGroupId &&
          peer.id != latest.id &&
          peer.lifecycleStatus == LearnedTemplateLifecycleStatus.active) {
        retiredActiveId = peer.id;
        await _templateRepository.transitionLifecycle(
          id: peer.id,
          nextStatus: LearnedTemplateLifecycleStatus.retired,
          timestamp: now,
        );
      }
    }

    await _templateRepository.transitionLifecycle(
      id: latest.id,
      nextStatus: LearnedTemplateLifecycleStatus.active,
      timestamp: now,
      supersededTemplateId: latest.supersededTemplateId ?? retiredActiveId,
    );

    return TemplateLifecycleMutationResult(
      succeeded: true,
      template: await _templateRepository.getById(latest.id),
      validationReport: report,
    );
  }

  /// Rejects a `candidate` or `pendingApproval` template cleanly to `retired`.
  Future<TemplateLifecycleMutationResult> rejectCandidate(
    String templateId,
  ) async {
    final LearnedSmsTemplate? existing = await _templateRepository.getById(
      templateId,
    );
    if (existing == null) {
      return const TemplateLifecycleMutationResult(
        succeeded: false,
        errorMessage: 'Template not found.',
      );
    }
    if (existing.lifecycleStatus != LearnedTemplateLifecycleStatus.candidate &&
        existing.lifecycleStatus !=
            LearnedTemplateLifecycleStatus.pendingApproval) {
      return TemplateLifecycleMutationResult(
        succeeded: false,
        template: existing,
        errorMessage: 'Only candidate or pending templates can be rejected.',
      );
    }

    final DateTime now = (clock ?? DateTime.now)();
    await _templateRepository.transitionLifecycle(
      id: existing.id,
      nextStatus: LearnedTemplateLifecycleStatus.retired,
      timestamp: now,
    );
    return TemplateLifecycleMutationResult(
      succeeded: true,
      template: await _templateRepository.getById(existing.id),
    );
  }

  /// Suspends an active template manually or automatically and records [reason].
  Future<TemplateLifecycleMutationResult> suspendTemplate({
    required String templateId,
    required String reason,
  }) async {
    final LearnedSmsTemplate? existing = await _templateRepository.getById(
      templateId,
    );
    if (existing == null) {
      return const TemplateLifecycleMutationResult(
        succeeded: false,
        errorMessage: 'Template not found.',
      );
    }
    if (existing.lifecycleStatus != LearnedTemplateLifecycleStatus.active) {
      return TemplateLifecycleMutationResult(
        succeeded: false,
        template: existing,
        errorMessage: 'Only active templates can be suspended.',
      );
    }

    final DateTime now = (clock ?? DateTime.now)();
    final LearnedTemplateSpec? spec = LearnedTemplateSpec.tryFromJsonString(
      existing.extractionSpecJson,
    );
    if (spec != null) {
      await _templateRepository.updateSpecJson(
        id: existing.id,
        extractionSpecJson: spec
            .copyWith(suspensionReason: reason.trim())
            .toJsonString(),
        timestamp: now,
      );
    }
    await _templateRepository.transitionLifecycle(
      id: existing.id,
      nextStatus: LearnedTemplateLifecycleStatus.suspended,
      timestamp: now,
    );
    return TemplateLifecycleMutationResult(
      succeeded: true,
      template: await _templateRepository.getById(existing.id),
    );
  }

  /// Retires an obsolete template without deleting its version record.
  Future<TemplateLifecycleMutationResult> retireTemplate(
    String templateId,
  ) async {
    final LearnedSmsTemplate? existing = await _templateRepository.getById(
      templateId,
    );
    if (existing == null) {
      return const TemplateLifecycleMutationResult(
        succeeded: false,
        errorMessage: 'Template not found.',
      );
    }
    if (existing.lifecycleStatus == LearnedTemplateLifecycleStatus.retired) {
      return TemplateLifecycleMutationResult(
        succeeded: true,
        template: existing,
      );
    }
    final DateTime now = (clock ?? DateTime.now)();
    await _templateRepository.transitionLifecycle(
      id: existing.id,
      nextStatus: LearnedTemplateLifecycleStatus.retired,
      timestamp: now,
    );
    return TemplateLifecycleMutationResult(
      succeeded: true,
      template: await _templateRepository.getById(existing.id),
    );
  }

  /// Rolls back an active or suspended group to an earlier validated version
  /// [targetTemplateId] while preserving full version history.
  Future<TemplateLifecycleMutationResult> rollbackToVersion({
    required String targetTemplateId,
    List<TemplateValidationExample>? validationExamples,
  }) async {
    final LearnedSmsTemplate? target = await _templateRepository.getById(
      targetTemplateId,
    );
    if (target == null) {
      return const TemplateLifecycleMutationResult(
        succeeded: false,
        errorMessage: 'Target rollback template not found.',
      );
    }
    if (target.lifecycleStatus == LearnedTemplateLifecycleStatus.active) {
      return TemplateLifecycleMutationResult(succeeded: true, template: target);
    }

    final String? prereqError = _checkApprovalPrerequisites(target);
    if (prereqError != null) {
      return TemplateLifecycleMutationResult(
        succeeded: false,
        template: target,
        errorMessage: prereqError,
      );
    }

    LearnedSmsTemplate verifiedTarget = target;
    if (validationExamples != null) {
      final TemplateLifecycleMutationResult valRes = await validateTemplate(
        templateId: target.id,
        examples: validationExamples,
      );
      if (!valRes.succeeded) {
        return TemplateLifecycleMutationResult(
          succeeded: false,
          template: valRes.template,
          errorMessage:
              valRes.errorMessage ?? 'Target version failed safety validation.',
          validationReport: valRes.validationReport,
        );
      }
      verifiedTarget = valRes.template ?? target;
    } else {
      final LearnedTemplateSpec? spec = LearnedTemplateSpec.tryFromJsonString(
        verifiedTarget.extractionSpecJson,
      );
      final TemplateValidationSummary? stored = spec?.validationSummary;
      if (stored == null ||
          !stored.isValid ||
          stored.failedCount > 0 ||
          verifiedTarget.approvedAt == null) {
        return TemplateLifecycleMutationResult(
          succeeded: false,
          template: verifiedTarget,
          errorMessage:
              'Rollback target must be previously validated and approved.',
        );
      }
    }

    final DateTime now = (clock ?? DateTime.now)();
    final List<LearnedSmsTemplate> groupTemplates = await _templateRepository
        .getTemplates(bankFormat: verifiedTarget.bankFormat);
    for (final LearnedSmsTemplate peer in groupTemplates) {
      if (peer.templateGroupId == verifiedTarget.templateGroupId &&
          peer.id != verifiedTarget.id &&
          (peer.lifecycleStatus == LearnedTemplateLifecycleStatus.active ||
              peer.lifecycleStatus ==
                  LearnedTemplateLifecycleStatus.suspended)) {
        await _templateRepository.transitionLifecycle(
          id: peer.id,
          nextStatus: LearnedTemplateLifecycleStatus.retired,
          timestamp: now,
        );
      }
    }

    final LearnedTemplateSpec? targetSpec =
        LearnedTemplateSpec.tryFromJsonString(
          verifiedTarget.extractionSpecJson,
        );
    if (targetSpec != null) {
      await _templateRepository.updateSpecJson(
        id: verifiedTarget.id,
        extractionSpecJson: targetSpec
            .copyWith(clearSuspensionReason: true)
            .toJsonString(),
        timestamp: now,
      );
    }

    await _templateRepository.transitionLifecycle(
      id: verifiedTarget.id,
      nextStatus: LearnedTemplateLifecycleStatus.active,
      timestamp: now,
    );
    return TemplateLifecycleMutationResult(
      succeeded: true,
      template: await _templateRepository.getById(verifiedTarget.id),
    );
  }

  /// Records a successful validated match for active template [templateId].
  ///
  /// Increments `successCount` and resets `consecutiveFailureCount` to 0.
  /// Never promotes or reactivates a non-active template.
  Future<LearnedSmsTemplate?> recordMatchSuccess(String templateId) async {
    final LearnedSmsTemplate? existing = await _templateRepository.getById(
      templateId,
    );
    if (existing == null || !existing.isUsableForLiveParsing) {
      return existing;
    }
    final DateTime now = (clock ?? DateTime.now)();
    await _templateRepository.recordMatchOutcome(
      id: templateId,
      succeeded: true,
      timestamp: now,
    );
    return _templateRepository.getById(templateId);
  }

  /// Records a failed runtime match for active template [templateId] and
  /// automatically suspends it if `consecutiveFailureCount` reaches
  /// [consecutiveFailureSuspensionThreshold].
  Future<LearnedSmsTemplate?> recordMatchFailure({
    required String templateId,
    required String reason,
  }) async {
    final LearnedSmsTemplate? existing = await _templateRepository.getById(
      templateId,
    );
    if (existing == null ||
        existing.lifecycleStatus != LearnedTemplateLifecycleStatus.active) {
      return existing;
    }

    final DateTime now = (clock ?? DateTime.now)();
    await _templateRepository.recordMatchOutcome(
      id: templateId,
      succeeded: false,
      timestamp: now,
    );

    final LearnedSmsTemplate? updated = await _templateRepository.getById(
      templateId,
    );
    if (updated != null &&
        updated.consecutiveFailureCount >=
            consecutiveFailureSuspensionThreshold) {
      final String suspensionNote =
          'Auto-suspended after ${updated.consecutiveFailureCount} consecutive '
          'failures: ${reason.trim()}';
      await suspendTemplate(templateId: templateId, reason: suspensionNote);
      return _templateRepository.getById(templateId);
    }
    return updated;
  }

  /// Checks bank trust and spec safety without approving. Returns `null` if
  /// prerequisites pass; otherwise returns a blocking error message.
  String? checkApprovalBlockReason(LearnedSmsTemplate template) {
    final String? prereq = _checkApprovalPrerequisites(template);
    if (prereq != null) {
      return prereq;
    }
    final LearnedTemplateSpec? spec = LearnedTemplateSpec.tryFromJsonString(
      template.extractionSpecJson,
    );
    final TemplateValidationSummary? stored = spec?.validationSummary;
    if (stored == null) {
      return 'Validation has not been run yet.';
    }
    if (!stored.isValid || stored.failedCount > 0) {
      return stored.errors.isNotEmpty
          ? stored.errors.join(' ')
          : 'Template validation failed.';
    }
    if (stored.positivePassedCount < validator.minPositiveExamples) {
      return 'Validation incomplete: at least ${validator.minPositiveExamples} positive examples required.';
    }
    return null;
  }

  String? _checkApprovalPrerequisites(LearnedSmsTemplate template) {
    SmsBankFormat? knownFormat;
    for (final SmsBankFormat fmt in SmsBankFormat.values) {
      if (fmt.name == template.bankFormat && fmt.isKnown) {
        knownFormat = fmt;
        break;
      }
    }
    if (knownFormat == null) {
      return 'Bank identity is unknown or unrecognized.';
    }
    if (!senderRegistry.isBankConfigured(knownFormat)) {
      return 'Sender aliases for ${knownFormat.bankName} are not configured in TrustedBankSenderRegistry.';
    }
    final LearnedTemplateSpec? spec = LearnedTemplateSpec.tryFromJsonString(
      template.extractionSpecJson,
    );
    if (spec == null || !spec.hasSafeExtractionRules) {
      return 'Template contains invalid or ambiguous extraction rules.';
    }
    return null;
  }
}
