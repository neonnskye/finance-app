import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/learned_sms_template.dart';
import '../../../../sms_parser/domain/models/learned_template_spec.dart';
import '../../../../sms_parser/domain/services/trusted_bank_sender_registry.dart';
import '../../../core/theme/app_theme.dart';
import '../view_models/sms_templates_view_model.dart';

/// User review, approval, suspension, and version management screen for locally
/// learned SMS templates.
class SmsTemplatesView extends StatefulWidget {
  /// Creates an [SmsTemplatesView].
  const SmsTemplatesView({super.key, required this.viewModel});

  /// ViewModel coordinating template loading and lifecycle actions.
  final SmsTemplatesViewModel viewModel;

  @override
  State<SmsTemplatesView> createState() => _SmsTemplatesViewState();
}

class _SmsTemplatesViewState extends State<SmsTemplatesView> {
  @override
  void initState() {
    super.initState();
    widget.viewModel.loadTemplates();
  }

  Future<void> _confirmSuspend(LearnedSmsTemplate template) async {
    final TextEditingController reasonController = TextEditingController(
      text: 'Suspended after manual review',
    );
    final String? reason = await showDialog<String>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text('Suspend Template'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Suspended templates immediately stop parsing incoming SMS '
                'messages and will not reactivate automatically.',
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: reasonController,
                decoration: const InputDecoration(
                  labelText: 'Suspension reason',
                  border: OutlineInputBorder(),
                ),
                maxLines: 2,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.of(dialogContext).pop(reasonController.text),
              child: const Text('Suspend'),
            ),
          ],
        );
      },
    );
    reasonController.dispose();
    if (reason == null || !mounted) {
      return;
    }
    await widget.viewModel.suspendTemplate(
      templateId: template.id,
      reason: reason,
    );
  }

  Future<void> _showVersionHistory(LearnedSmsTemplate template) async {
    final List<LearnedSmsTemplate> versions = widget.viewModel.versionsForGroup(
      template.templateGroupId,
    );
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext sheetContext) {
        final ColorScheme colorScheme = Theme.of(sheetContext).colorScheme;
        final TextTheme textTheme = Theme.of(sheetContext).textTheme;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Template Versions (${versions.length})',
                  style: textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Group: ${template.templateGroupId}',
                  style: textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: versions.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (BuildContext context, int index) {
                      final LearnedSmsTemplate ver = versions[index];
                      final LearnedTemplateDisplayInfo info = widget.viewModel
                          .describe(ver);
                      final bool canRestore = widget.viewModel.canRollbackTo(
                        ver,
                      );
                      final TemplateValidationSummary? validation =
                          info.spec?.validationSummary;
                      return Card(
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    'Version ${ver.templateVersion}',
                                    style: textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(width: AppSpacing.sm),
                                  _StatusChip(status: ver.lifecycleStatus),
                                  const Spacer(),
                                  if (canRestore)
                                    TextButton(
                                      onPressed: () async {
                                        Navigator.of(sheetContext).pop();
                                        await widget.viewModel
                                            .rollbackToVersion(ver.id);
                                      },
                                      child: const Text('Restore'),
                                    ),
                                ],
                              ),
                              if (ver.supersededTemplateId != null)
                                Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Text(
                                    'Supersedes: ${ver.supersededTemplateId}',
                                    style: textTheme.bodySmall?.copyWith(
                                      color: colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              if (validation != null)
                                Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Text(
                                    'Validation: ${validation.passedCount} passed · '
                                    '${validation.failedCount} failed',
                                    style: textTheme.bodySmall,
                                  ),
                                ),
                              if (info.spec?.suspensionReason != null &&
                                  info.spec!.suspensionReason!.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Text(
                                    'Suspension reason: ${info.spec!.suspensionReason}',
                                    style: textTheme.bodySmall?.copyWith(
                                      color: colorScheme.error,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Learned SMS Templates')),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: widget.viewModel,
          builder: (BuildContext context, _) {
            if (widget.viewModel.isLoading) {
              return const Center(child: CircularProgressIndicator());
            }

            final List<LearnedSmsTemplate> items =
                widget.viewModel.filteredTemplates;

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg,
                    AppSpacing.sm,
                    AppSpacing.lg,
                    AppSpacing.xs,
                  ),
                  child: Row(
                    children: [
                      _FilterChipButton(
                        label: 'All (${widget.viewModel.countForStatus(null)})',
                        selected: widget.viewModel.selectedFilter == null,
                        onSelected: () => widget.viewModel.setFilter(null),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      _FilterChipButton(
                        label:
                            'Candidates (${widget.viewModel.countForStatus(LearnedTemplateLifecycleStatus.candidate)})',
                        selected:
                            widget.viewModel.selectedFilter ==
                            LearnedTemplateLifecycleStatus.candidate,
                        onSelected: () => widget.viewModel.setFilter(
                          LearnedTemplateLifecycleStatus.candidate,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      _FilterChipButton(
                        label:
                            'Pending (${widget.viewModel.countForStatus(LearnedTemplateLifecycleStatus.pendingApproval)})',
                        selected:
                            widget.viewModel.selectedFilter ==
                            LearnedTemplateLifecycleStatus.pendingApproval,
                        onSelected: () => widget.viewModel.setFilter(
                          LearnedTemplateLifecycleStatus.pendingApproval,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      _FilterChipButton(
                        label:
                            'Active (${widget.viewModel.countForStatus(LearnedTemplateLifecycleStatus.active)})',
                        selected:
                            widget.viewModel.selectedFilter ==
                            LearnedTemplateLifecycleStatus.active,
                        onSelected: () => widget.viewModel.setFilter(
                          LearnedTemplateLifecycleStatus.active,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      _FilterChipButton(
                        label:
                            'Suspended (${widget.viewModel.countForStatus(LearnedTemplateLifecycleStatus.suspended)})',
                        selected:
                            widget.viewModel.selectedFilter ==
                            LearnedTemplateLifecycleStatus.suspended,
                        onSelected: () => widget.viewModel.setFilter(
                          LearnedTemplateLifecycleStatus.suspended,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      _FilterChipButton(
                        label:
                            'Retired (${widget.viewModel.countForStatus(LearnedTemplateLifecycleStatus.retired)})',
                        selected:
                            widget.viewModel.selectedFilter ==
                            LearnedTemplateLifecycleStatus.retired,
                        onSelected: () => widget.viewModel.setFilter(
                          LearnedTemplateLifecycleStatus.retired,
                        ),
                      ),
                    ],
                  ),
                ),
                if (widget.viewModel.errorMessage != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.lg,
                      vertical: AppSpacing.xs,
                    ),
                    child: _BannerCard(
                      message: widget.viewModel.errorMessage!,
                      isError: true,
                      onDismiss: widget.viewModel.dismissFeedback,
                    ),
                  ),
                if (widget.viewModel.statusMessage != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.lg,
                      vertical: AppSpacing.xs,
                    ),
                    child: _BannerCard(
                      message: widget.viewModel.statusMessage!,
                      isError: false,
                      onDismiss: widget.viewModel.dismissFeedback,
                    ),
                  ),
                Expanded(
                  child: items.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(AppSpacing.xl),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.rule_folder_outlined,
                                  size: 44,
                                  color: colorScheme.onSurfaceVariant,
                                ),
                                const SizedBox(height: AppSpacing.md),
                                Text(
                                  'No learned SMS templates in this view',
                                  style: textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: AppSpacing.xs),
                                Text(
                                  'Reviewed transaction examples generate local '
                                  'candidates here. Candidates never run live '
                                  'until validated and approved by you.',
                                  textAlign: TextAlign.center,
                                  style: textTheme.bodySmall?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(
                            AppSpacing.lg,
                            AppSpacing.sm,
                            AppSpacing.lg,
                            AppSpacing.xl,
                          ),
                          itemCount: items.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: AppSpacing.md),
                          itemBuilder: (BuildContext context, int index) {
                            final LearnedSmsTemplate tpl = items[index];
                            final LearnedTemplateDisplayInfo info = widget
                                .viewModel
                                .describe(tpl);
                            return _TemplateCard(
                              info: info,
                              isBusy: widget.viewModel.isBusy,
                              onSubmitForReview: () =>
                                  widget.viewModel.submitForApproval(tpl.id),
                              onApprove: () =>
                                  widget.viewModel.approveAndActivate(tpl.id),
                              onReject: () =>
                                  widget.viewModel.rejectCandidate(tpl.id),
                              onSuspend: () => _confirmSuspend(tpl),
                              onRetire: () =>
                                  widget.viewModel.retireTemplate(tpl.id),
                              onShowVersions: () => _showVersionHistory(tpl),
                            );
                          },
                        ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _FilterChipButton extends StatelessWidget {
  const _FilterChipButton({
    required this.label,
    required this.selected,
    required this.onSelected,
  });

  final String label;
  final bool selected;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onSelected(),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status});

  final LearnedTemplateLifecycleStatus status;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final (String label, Color bg, Color fg) = switch (status) {
      LearnedTemplateLifecycleStatus.candidate => (
        'Candidate',
        colorScheme.surfaceContainerHighest,
        colorScheme.onSurfaceVariant,
      ),
      LearnedTemplateLifecycleStatus.pendingApproval => (
        'Pending Approval',
        colorScheme.tertiaryContainer,
        colorScheme.onTertiaryContainer,
      ),
      LearnedTemplateLifecycleStatus.active => (
        'Active',
        colorScheme.primaryContainer,
        colorScheme.onPrimaryContainer,
      ),
      LearnedTemplateLifecycleStatus.suspended => (
        'Suspended',
        colorScheme.errorContainer,
        colorScheme.onErrorContainer,
      ),
      LearnedTemplateLifecycleStatus.retired => (
        'Retired',
        colorScheme.surfaceContainerHigh,
        colorScheme.onSurfaceVariant,
      ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(color: fg, fontWeight: FontWeight.w600),
      ),
    );
  }
}

class _BannerCard extends StatelessWidget {
  const _BannerCard({
    required this.message,
    required this.isError,
    required this.onDismiss,
  });

  final String message;
  final bool isError;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final Color accent = isError ? colorScheme.error : colorScheme.primary;
    return Card(
      color: accent.withValues(alpha: 0.12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            Icon(
              isError
                  ? Icons.error_outline_rounded
                  : Icons.check_circle_outline,
              color: accent,
              size: 18,
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(message, style: TextStyle(color: accent)),
            ),
            IconButton(
              onPressed: onDismiss,
              icon: const Icon(Icons.close_rounded, size: 18),
            ),
          ],
        ),
      ),
    );
  }
}

class _TemplateCard extends StatelessWidget {
  const _TemplateCard({
    required this.info,
    required this.isBusy,
    required this.onSubmitForReview,
    required this.onApprove,
    required this.onReject,
    required this.onSuspend,
    required this.onRetire,
    required this.onShowVersions,
  });

  final LearnedTemplateDisplayInfo info;
  final bool isBusy;
  final VoidCallback onSubmitForReview;
  final VoidCallback onApprove;
  final VoidCallback onReject;
  final VoidCallback onSuspend;
  final VoidCallback onRetire;
  final VoidCallback onShowVersions;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final LearnedSmsTemplate tpl = info.template;
    final LearnedTemplateSpec? spec = info.spec;
    final TemplateValidationSummary? validation = spec?.validationSummary;
    final bool isCandidateOrPending =
        tpl.lifecycleStatus == LearnedTemplateLifecycleStatus.candidate ||
        tpl.lifecycleStatus == LearnedTemplateLifecycleStatus.pendingApproval;
    final bool approvalBlocked = info.approvalBlockReason != null;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${info.bankLabel} · v${tpl.templateVersion}',
                    style: textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                _StatusChip(status: tpl.lifecycleStatus),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Sender trust: ${info.senderTrustLabel}',
              style: textTheme.bodySmall?.copyWith(
                color:
                    info.senderTrustStatus ==
                        SenderAliasVerificationStatus.unconfigured
                    ? colorScheme.error
                    : colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Redacted structural preview',
              style: textTheme.labelMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 4),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(AppSpacing.sm),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(AppSpacing.sm),
              ),
              child: Text(
                tpl.structuralPreview,
                style: textTheme.bodySmall?.copyWith(fontFamily: 'monospace'),
              ),
            ),
            if (spec != null && spec.extractedFieldSummary.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                'Extracted field placeholders',
                style: textTheme.labelMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 4),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final MapEntry<String, String> entry
                      in spec.extractedFieldSummary.entries)
                    Chip(
                      visualDensity: VisualDensity.compact,
                      label: Text('${entry.key}: ${entry.value}'),
                    ),
                ],
              ),
            ],
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Positive examples: ${info.positiveExampleCount} / '
              '${info.minPositiveExamplesRequired} required · '
              '${info.validationStatusLabel}',
              style: textTheme.bodySmall?.copyWith(
                color:
                    info.positiveExampleCount >=
                            info.minPositiveExamplesRequired &&
                        validation != null &&
                        validation.isValid &&
                        validation.failedCount == 0
                    ? colorScheme.primary
                    : colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (validation != null) ...[
              const SizedBox(height: 2),
              Text(
                'Validation: ${validation.passedCount} passed · '
                '${validation.failedCount} failed · '
                '${validation.positivePassedCount} positive examples',
                style: textTheme.bodySmall?.copyWith(
                  color: validation.isValid && validation.failedCount == 0
                      ? colorScheme.primary
                      : colorScheme.error,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (validation.errors.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  validation.errors.join(' '),
                  style: textTheme.bodySmall?.copyWith(
                    color: colorScheme.error,
                  ),
                ),
              ],
            ],
            if (info.isValidationMissing || info.isValidationIncomplete) ...[
              const SizedBox(height: AppSpacing.xs),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(AppSpacing.sm),
                decoration: BoxDecoration(
                  color: colorScheme.tertiaryContainer.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(AppSpacing.sm),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.warning_amber_rounded,
                      size: 16,
                      color: colorScheme.onTertiaryContainer,
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Expanded(
                      child: Text(
                        info.isValidationMissing
                            ? 'Validation incomplete: no validation dataset run yet.'
                            : 'Validation warning: template does not meet full validation criteria.',
                        style: textTheme.bodySmall?.copyWith(
                          color: colorScheme.onTertiaryContainer,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (info.isEligibleForApproval) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Ready for approval',
                style: textTheme.bodySmall?.copyWith(
                  color: colorScheme.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
            if (approvalBlocked && isCandidateOrPending) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Approval blocked: ${info.approvalBlockReason}',
                style: textTheme.bodySmall?.copyWith(
                  color: colorScheme.error,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            if (spec?.suspensionReason != null &&
                spec!.suspensionReason!.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Suspension reason: ${spec.suspensionReason}',
                style: textTheme.bodySmall?.copyWith(
                  color: colorScheme.error,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Runtime performance: ${tpl.successCount} matched · '
              '${tpl.failureCount} failed · '
              '${tpl.consecutiveFailureCount} consecutive',
              style: textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                if (tpl.lifecycleStatus ==
                    LearnedTemplateLifecycleStatus.candidate)
                  OutlinedButton(
                    onPressed: isBusy ? null : onSubmitForReview,
                    child: const Text('Submit for Review'),
                  ),
                if (isCandidateOrPending)
                  FilledButton(
                    onPressed: (isBusy || approvalBlocked) ? null : onApprove,
                    child: const Text('Approve'),
                  ),
                if (isCandidateOrPending)
                  TextButton(
                    onPressed: isBusy ? null : onReject,
                    child: const Text('Reject'),
                  ),
                if (tpl.lifecycleStatus ==
                    LearnedTemplateLifecycleStatus.active)
                  OutlinedButton(
                    onPressed: isBusy ? null : onSuspend,
                    child: const Text('Suspend'),
                  ),
                if (tpl.lifecycleStatus !=
                        LearnedTemplateLifecycleStatus.retired &&
                    !isCandidateOrPending)
                  TextButton(
                    onPressed: isBusy ? null : onRetire,
                    child: const Text('Retire'),
                  ),
                TextButton(
                  onPressed: isBusy ? null : onShowVersions,
                  child: const Text('Versions'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
