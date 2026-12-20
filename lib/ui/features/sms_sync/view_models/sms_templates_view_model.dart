import 'package:material_ui/material_ui.dart';

import '../../../../data/repositories/learned_sms_template_repository.dart';
import '../../../../domain/models/learned_sms_template.dart';
import '../../../../sms_parser/domain/models/learned_template_spec.dart';
import '../../../../sms_parser/domain/models/sms_bank_format.dart';
import '../../../../sms_parser/domain/services/sms_template_lifecycle_service.dart';
import '../../../../sms_parser/domain/services/trusted_bank_sender_registry.dart';

/// Immutable UI presentation metadata for a [LearnedSmsTemplate].
class LearnedTemplateDisplayInfo {
  /// Creates a [LearnedTemplateDisplayInfo].
  const LearnedTemplateDisplayInfo({
    required this.template,
    required this.spec,
    required this.bankFormat,
    required this.bankLabel,
    required this.senderTrustStatus,
    required this.senderTrustLabel,
    required this.isValidationMissing,
    required this.isValidationIncomplete,
    required this.positiveExampleCount,
    required this.minPositiveExamplesRequired,
    required this.validationStatusLabel,
    required this.isEligibleForApproval,
    required this.approvalBlockReason,
  });

  final LearnedSmsTemplate template;
  final LearnedTemplateSpec? spec;
  final SmsBankFormat bankFormat;
  final String bankLabel;
  final SenderAliasVerificationStatus senderTrustStatus;
  final String senderTrustLabel;
  final bool isValidationMissing;
  final bool isValidationIncomplete;
  final int positiveExampleCount;
  final int minPositiveExamplesRequired;
  final String validationStatusLabel;
  final bool isEligibleForApproval;
  final String? approvalBlockReason;
}

/// ViewModel backing [SmsTemplatesView] for inspecting, approving, rejecting,
/// suspending, retiring, and rolling back locally learned SMS templates.
class SmsTemplatesViewModel extends ChangeNotifier {
  /// Creates an [SmsTemplatesViewModel].
  SmsTemplatesViewModel({
    required LearnedSmsTemplateRepository templateRepository,
    TrustedBankSenderRegistry senderRegistry =
        const TrustedBankSenderRegistry(),
    SmsTemplateLifecycleService? lifecycleService,
    DateTime Function()? clock,
  }) : _templateRepository = templateRepository,
       _senderRegistry = senderRegistry,
       _lifecycleService =
           lifecycleService ??
           SmsTemplateLifecycleService(
             templateRepository: templateRepository,
             senderRegistry: senderRegistry,
             clock: clock,
           );

  final LearnedSmsTemplateRepository _templateRepository;
  final TrustedBankSenderRegistry _senderRegistry;
  final SmsTemplateLifecycleService _lifecycleService;

  List<LearnedSmsTemplate> _allTemplates = const [];
  LearnedTemplateLifecycleStatus? _selectedFilter;
  bool _isLoading = false;
  bool _isBusy = false;
  String? _errorMessage;
  String? _statusMessage;
  bool _isDisposed = false;

  /// All persisted templates across all lifecycle states.
  List<LearnedSmsTemplate> get allTemplates => List.unmodifiable(_allTemplates);

  /// Active lifecycle status filter, or `null` when showing all templates.
  LearnedTemplateLifecycleStatus? get selectedFilter => _selectedFilter;

  /// Templates matching [_selectedFilter], ordered newest-version first.
  List<LearnedSmsTemplate> get filteredTemplates {
    if (_selectedFilter == null) {
      return List.unmodifiable(_allTemplates);
    }
    return List<LearnedSmsTemplate>.unmodifiable(
      _allTemplates.where(
        (LearnedSmsTemplate t) => t.lifecycleStatus == _selectedFilter,
      ),
    );
  }

  /// Whether initial or explicit refresh loading is running.
  bool get isLoading => _isLoading;

  /// Whether a lifecycle mutation is in flight.
  bool get isBusy => _isBusy;

  /// Latest user-facing error message, if any.
  String? get errorMessage => _errorMessage;

  /// Latest user-facing success/confirmation message, if any.
  String? get statusMessage => _statusMessage;

  /// Number of templates per lifecycle state for filter badges.
  int countForStatus(LearnedTemplateLifecycleStatus? status) {
    if (status == null) {
      return _allTemplates.length;
    }
    int count = 0;
    for (final LearnedSmsTemplate item in _allTemplates) {
      if (item.lifecycleStatus == status) {
        count++;
      }
    }
    return count;
  }

  /// Sets the active status filter.
  void setFilter(LearnedTemplateLifecycleStatus? filter) {
    if (_selectedFilter == filter) {
      return;
    }
    _selectedFilter = filter;
    _safeNotify();
  }

  /// Clears transient feedback banners.
  void dismissFeedback() {
    _errorMessage = null;
    _statusMessage = null;
    _safeNotify();
  }

  /// Loads all learned templates from storage.
  Future<void> loadTemplates({bool showLoading = true}) async {
    if (showLoading) {
      _isLoading = true;
      _safeNotify();
    }
    try {
      final List<LearnedSmsTemplate> rows = await _templateRepository
          .getTemplates();
      _allTemplates = List<LearnedSmsTemplate>.unmodifiable(rows);
      _errorMessage = null;
    } catch (e) {
      _errorMessage = 'Failed to load learned templates: $e';
    } finally {
      _isLoading = false;
      _safeNotify();
    }
  }

  /// Builds safe presentation metadata (without exposing raw SMS PII) for
  /// [template].
  LearnedTemplateDisplayInfo describe(LearnedSmsTemplate template) {
    final SmsBankFormat bankFormat = _resolveBankFormat(template.bankFormat);
    final SenderAliasVerificationStatus trustStatus = bankFormat.isKnown
        ? _senderRegistry.verificationStatusFor(bankFormat)
        : SenderAliasVerificationStatus.unconfigured;

    final LearnedTemplateSpec? spec = LearnedTemplateSpec.tryFromJsonString(
      template.extractionSpecJson,
    );
    final TemplateValidationSummary? validation = spec?.validationSummary;
    final int minPositive = _lifecycleService.validator.minPositiveExamples;
    final int positiveExamples =
        validation?.positivePassedCount ??
        spec?.verifiedPositiveExampleFingerprints.length ??
        0;

    final bool validationMissing = validation == null;
    final bool validationIncomplete =
        validation != null &&
        (!validation.isValid ||
            validation.failedCount > 0 ||
            validation.positivePassedCount < minPositive ||
            validation.warnings.isNotEmpty);

    final String validationStatusLabel;
    if (validation == null) {
      validationStatusLabel = 'Not validated';
    } else if (validation.isValid &&
        validation.failedCount == 0 &&
        positiveExamples >= minPositive) {
      validationStatusLabel = 'Passed';
    } else if (validation.failedCount == 0 && positiveExamples < minPositive) {
      validationStatusLabel = 'Needs more examples';
    } else {
      validationStatusLabel = 'Validation failed';
    }

    final bool isCandidateOrPending =
        template.lifecycleStatus == LearnedTemplateLifecycleStatus.candidate ||
        template.lifecycleStatus ==
            LearnedTemplateLifecycleStatus.pendingApproval;
    String? blockReason;
    if (isCandidateOrPending) {
      blockReason = _lifecycleService.checkApprovalBlockReason(template);
    }

    return LearnedTemplateDisplayInfo(
      template: template,
      spec: spec,
      bankFormat: bankFormat,
      bankLabel: bankFormat.isKnown
          ? bankFormat.bankName
          : 'Unknown Bank (${template.bankFormat})',
      senderTrustStatus: trustStatus,
      senderTrustLabel: switch (trustStatus) {
        SenderAliasVerificationStatus.verified => 'Verified sender',
        SenderAliasVerificationStatus.legacyUnverified =>
          'Legacy aliases (unverified)',
        SenderAliasVerificationStatus.unconfigured =>
          bankFormat.isKnown
              ? 'Sender unconfigured'
              : 'Untrusted / unknown bank',
      },
      isValidationMissing: validationMissing,
      isValidationIncomplete: validationIncomplete,
      positiveExampleCount: positiveExamples,
      minPositiveExamplesRequired: minPositive,
      validationStatusLabel: validationStatusLabel,
      isEligibleForApproval: isCandidateOrPending && blockReason == null,
      approvalBlockReason: blockReason,
    );
  }

  /// Returns all stored versions belonging to [templateGroupId], newest first.
  List<LearnedSmsTemplate> versionsForGroup(String templateGroupId) {
    final List<LearnedSmsTemplate> matches = _allTemplates
        .where((LearnedSmsTemplate t) => t.templateGroupId == templateGroupId)
        .toList();
    matches.sort(
      (LearnedSmsTemplate a, LearnedSmsTemplate b) =>
          b.templateVersion.compareTo(a.templateVersion),
    );
    return List<LearnedSmsTemplate>.unmodifiable(matches);
  }

  /// Returns whether [version] is safe to restore as a rollback target when
  /// viewing a group's history.
  bool canRollbackTo(LearnedSmsTemplate version) {
    if (version.lifecycleStatus == LearnedTemplateLifecycleStatus.active ||
        version.approvedAt == null) {
      return false;
    }
    return _lifecycleService.checkApprovalBlockReason(version) == null;
  }

  /// Moves a `candidate` template to `pendingApproval`.
  Future<bool> submitForApproval(String templateId) {
    return _runMutation(
      action: () => _lifecycleService.submitForApproval(templateId),
      successMessage: 'Template moved to pending approval.',
    );
  }

  /// Explicitly approves and activates a validated `candidate` or
  /// `pendingApproval` template.
  Future<bool> approveAndActivate(String templateId) {
    return _runMutation(
      action: () =>
          _lifecycleService.approveAndActivate(templateId: templateId),
      successMessage: 'Template approved and activated.',
    );
  }

  /// Rejects a `candidate` or `pendingApproval` template.
  Future<bool> rejectCandidate(String templateId) {
    return _runMutation(
      action: () => _lifecycleService.rejectCandidate(templateId),
      successMessage: 'Candidate rejected and retired.',
    );
  }

  /// Suspends an active template with [reason].
  Future<bool> suspendTemplate({
    required String templateId,
    required String reason,
  }) {
    final String normalizedReason = reason.trim().isEmpty
        ? 'Suspended manually by user review.'
        : reason.trim();
    return _runMutation(
      action: () => _lifecycleService.suspendTemplate(
        templateId: templateId,
        reason: normalizedReason,
      ),
      successMessage: 'Template suspended.',
    );
  }

  /// Retires an obsolete template while keeping version history intact.
  Future<bool> retireTemplate(String templateId) {
    return _runMutation(
      action: () => _lifecycleService.retireTemplate(templateId),
      successMessage: 'Template retired.',
    );
  }

  /// Rolls back the group to an earlier approved [targetTemplateId].
  Future<bool> rollbackToVersion(String targetTemplateId) {
    return _runMutation(
      action: () => _lifecycleService.rollbackToVersion(
        targetTemplateId: targetTemplateId,
      ),
      successMessage: 'Rolled back to selected template version.',
    );
  }

  Future<bool> _runMutation({
    required Future<TemplateLifecycleMutationResult> Function() action,
    required String successMessage,
  }) async {
    if (_isBusy) {
      return false;
    }
    _isBusy = true;
    _errorMessage = null;
    _statusMessage = null;
    _safeNotify();
    try {
      final TemplateLifecycleMutationResult result = await action();
      await loadTemplates(showLoading: false);
      if (!result.succeeded) {
        _errorMessage = result.errorMessage ?? 'Action could not be completed.';
        return false;
      }
      _statusMessage = successMessage;
      return true;
    } catch (e) {
      _errorMessage = 'Template update failed: $e';
      return false;
    } finally {
      _isBusy = false;
      _safeNotify();
    }
  }

  static SmsBankFormat _resolveBankFormat(String bankFormatName) {
    for (final SmsBankFormat format in SmsBankFormat.values) {
      if (format.name == bankFormatName) {
        return format;
      }
    }
    return SmsBankFormat.unknown;
  }

  void _safeNotify() {
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }
}
