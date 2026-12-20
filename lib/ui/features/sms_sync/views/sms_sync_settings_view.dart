import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/account.dart';
import '../../../../domain/models/sms_account_mapping.dart';
import '../../../../domain/models/sms_sync_settings.dart';
import '../../../../sms_parser/domain/models/llm_sms_interpretation.dart';
import '../../../../sms_parser/domain/models/sms_bank_format.dart';
import '../../../core/theme/app_theme.dart';
import '../../accounts/view_models/accounts_view_model.dart';
import '../models/supported_sync_bank.dart';
import '../view_models/sms_sync_coordinator.dart';
import '../view_models/sms_templates_view_model.dart';
import 'deferred_sms_recovery_view.dart';
import 'pending_sms_review_view.dart';
import 'sms_templates_view.dart';
import 'widgets/sms_account_mapping_sheet.dart';

/// Settings and bank-to-account mapping screen for Dhare Bank SMS Auto-Sync.
class SmsSyncSettingsView extends StatefulWidget {
  /// Creates an [SmsSyncSettingsView].
  const SmsSyncSettingsView({
    super.key,
    required this.coordinator,
    required this.accountsViewModel,
    this.onOpenPendingReview,
  });

  /// Coordinator managing persisted SMS sync settings, mappings, and queue.
  final SmsSyncCoordinator coordinator;

  /// Accounts provider used when configuring bank-to-account mappings.
  final AccountsViewModel accountsViewModel;

  /// Optional override invoked when opening Pending SMS Review.
  final VoidCallback? onOpenPendingReview;

  @override
  State<SmsSyncSettingsView> createState() => _SmsSyncSettingsViewState();
}

class _SmsSyncSettingsViewState extends State<SmsSyncSettingsView> {
  void _openPendingReview() {
    final VoidCallback? custom = widget.onOpenPendingReview;
    if (custom != null) {
      custom();
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => PendingSmsReviewView(
          coordinator: widget.coordinator,
          accountsViewModel: widget.accountsViewModel,
        ),
      ),
    );
  }

  void _openLearnedTemplates() {
    final repo = widget.coordinator.learnedTemplateRepository;
    if (repo == null) {
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => SmsTemplatesView(
          viewModel: SmsTemplatesViewModel(templateRepository: repo),
        ),
      ),
    );
  }

  void _openDeferredRecovery() {
    if (widget.coordinator.deferredSmsRepository == null) {
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext context) =>
            DeferredSmsRecoveryView(coordinator: widget.coordinator),
      ),
    );
  }

  Future<void> _checkBackendHealth() async {
    await widget.coordinator.checkBackendHealth();
  }

  Future<void> _openAddMappingSheet({SmsAccountMapping? initialMapping}) async {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final SmsAccountMappingFormResult? result =
        await showModalBottomSheet<SmsAccountMappingFormResult>(
          context: context,
          isScrollControlled: true,
          backgroundColor: colorScheme.surfaceContainerHigh,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          builder: (BuildContext context) => SmsAccountMappingSheet(
            accounts: widget.accountsViewModel.accounts,
            accountsViewModel: widget.accountsViewModel,
            initialMapping: initialMapping,
          ),
        );

    if (!mounted || result == null) {
      return;
    }

    final bool saved = await widget.coordinator.upsertAccountMapping(
      bankFormat: result.bankFormat,
      accountReference: result.accountReference,
      accountId: result.accountId,
      allowAutoSync: result.allowAutoSync,
    );
    if (!mounted) {
      return;
    }
    _showResultSnackBar(
      success: saved,
      successMessage: 'Bank account saved.',
      failureFallback:
          widget.coordinator.errorMessage ?? 'Could not save bank account.',
    );
  }

  Future<void> _deleteMapping(SmsAccountMapping mapping) async {
    final bool deleted = await widget.coordinator.deleteAccountMapping(
      mapping.id,
    );
    if (!mounted) {
      return;
    }
    _showResultSnackBar(
      success: deleted,
      successMessage: 'Bank account removed.',
      failureFallback:
          widget.coordinator.errorMessage ?? 'Could not remove bank account.',
    );
  }

  Future<void> _handleSettingUpdate(
    Future<bool> Function() action,
    String successMessage, {
    bool requestAppNotificationsIfDisabled = false,
  }) async {
    final bool ok = await action();
    if (!mounted) {
      return;
    }
    if (ok &&
        requestAppNotificationsIfDisabled &&
        !widget.coordinator.areAppNotificationsEnabled) {
      await widget.coordinator.requestAppNotificationsPermission();
      if (!mounted) {
        return;
      }
    }
    _showResultSnackBar(
      success: ok,
      successMessage: successMessage,
      failureFallback:
          widget.coordinator.errorMessage ?? 'Failed to save SMS sync setting.',
    );
  }

  Future<void> _retryFailedQueue() async {
    final int retried = await widget.coordinator.retryFailedQueueItems();
    if (!mounted) {
      return;
    }
    if (retried > 0) {
      _showSnack('Retried $retried failed queue item(s).');
    } else if (widget.coordinator.errorMessage != null) {
      _showSnack(widget.coordinator.errorMessage!, isError: true);
    } else {
      _showSnack('No failed queue items to retry.');
    }
  }

  void _showResultSnackBar({
    required bool success,
    required String successMessage,
    required String failureFallback,
  }) {
    if (success) {
      _showSnack(successMessage);
    } else {
      _showSnack(failureFallback, isError: true);
    }
  }

  void _showSnack(String message, {bool isError = false}) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: isError ? colorScheme.error : null,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final Listenable combined = Listenable.merge([
      widget.coordinator,
      widget.accountsViewModel,
    ]);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Bank SMS Auto-Sync'),
        actions: [
          IconButton(
            tooltip: 'Sync Pending Queue',
            onPressed: widget.coordinator.isSyncing
                ? null
                : () => widget.coordinator.refresh(),
            icon: const Icon(Icons.sync_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: combined,
          builder: (BuildContext context, Widget? child) {
            if (widget.coordinator.isLoading &&
                widget.coordinator.mappings.isEmpty &&
                widget.coordinator.pendingTransactions.isEmpty) {
              return const Center(child: CircularProgressIndicator());
            }

            final SmsSyncSettings settings = widget.coordinator.settings;
            final int failedCount =
                widget.coordinator.queueDiagnostics.failedIncomingCount +
                widget.coordinator.queueDiagnostics.failedActionCount;

            return ListView(
              padding: const EdgeInsets.all(AppSpacing.md),
              children: [
                if (widget.coordinator.isSaving || widget.coordinator.isSyncing)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 12),
                    child: LinearProgressIndicator(),
                  ),
                if (widget.coordinator.errorMessage != null) ...[
                  _SettingsErrorCard(
                    message: widget.coordinator.errorMessage!,
                    onRetry: widget.coordinator.refresh,
                    onDismiss: widget.coordinator.clearError,
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],
                _PendingQueueSummaryCard(
                  pendingCount: widget.coordinator.pendingCount,
                  failedCount: failedCount,
                  onOpenReview: _openPendingReview,
                  onRetryFailed: failedCount > 0 ? _retryFailedQueue : null,
                ),
                const SizedBox(height: AppSpacing.md),
                _SectionHeader(
                  title: 'Synchronization Settings',
                  textTheme: textTheme,
                  colorScheme: colorScheme,
                ),
                const SizedBox(height: AppSpacing.sm),
                Card(
                  child: Column(
                    children: [
                      SwitchListTile(
                        value: settings.isEnabled,
                        onChanged: widget.coordinator.isSaving
                            ? null
                            : (bool value) => _handleSettingUpdate(
                                () => widget.coordinator.setSyncEnabled(value),
                                value
                                    ? 'Bank SMS sync enabled.'
                                    : 'Bank SMS sync disabled.',
                                requestAppNotificationsIfDisabled: value,
                              ),
                        title: const Text('Enable Bank SMS Sync'),
                        subtitle: const Text(
                          'Read incoming bank SMS alerts and queue or auto-record transactions.',
                        ),
                      ),
                      Divider(height: 1, color: colorScheme.outlineVariant),
                      Padding(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Processing Mode',
                              style: textTheme.titleSmall?.copyWith(
                                color: colorScheme.onSurface,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            Row(
                              children: [
                                Expanded(
                                  child: _ModeOptionTile(
                                    title: 'Review First',
                                    subtitle: 'Approve before recording',
                                    selected:
                                        settings.syncMode == SmsSyncMode.review,
                                    onTap: widget.coordinator.isSaving
                                        ? null
                                        : () => _handleSettingUpdate(
                                            () =>
                                                widget.coordinator.setSyncMode(
                                                  SmsSyncMode.review,
                                                ),
                                            'Switched to Review mode.',
                                            requestAppNotificationsIfDisabled:
                                                settings.isEnabled,
                                          ),
                                  ),
                                ),
                                const SizedBox(width: AppSpacing.sm),
                                Expanded(
                                  child: _ModeOptionTile(
                                    title: 'Auto-Sync',
                                    subtitle: 'Auto-record trusted matches',
                                    selected:
                                        settings.syncMode ==
                                        SmsSyncMode.autoSync,
                                    onTap: widget.coordinator.isSaving
                                        ? null
                                        : () => _handleSettingUpdate(
                                            () =>
                                                widget.coordinator.setSyncMode(
                                                  SmsSyncMode.autoSync,
                                                ),
                                            'Switched to Auto-Sync mode.',
                                          ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      Divider(height: 1, color: colorScheme.outlineVariant),
                      SwitchListTile(
                        value: settings.showPostRecordAlerts,
                        onChanged: widget.coordinator.isSaving
                            ? null
                            : (bool value) => _handleSettingUpdate(
                                () => widget.coordinator
                                    .setShowPostRecordAlerts(value),
                                'Post-record alert preference saved.',
                              ),
                        title: const Text('Transaction Added Alerts'),
                        subtitle: const Text(
                          'Notify when Auto-Sync records a transaction.',
                        ),
                      ),
                      Divider(height: 1, color: colorScheme.outlineVariant),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.md,
                          12,
                          AppSpacing.md,
                          AppSpacing.md,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Raw SMS Retention',
                              style: textTheme.bodyMedium?.copyWith(
                                color: colorScheme.onSurface,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            Wrap(
                              spacing: AppSpacing.sm,
                              children: [7, 30, 90]
                                  .map(
                                    (int days) => ChoiceChip(
                                      label: Text('$days days'),
                                      selected:
                                          settings.rawSmsRetentionDays == days,
                                      onSelected: (bool selected) {
                                        if (selected) {
                                          _handleSettingUpdate(
                                            () => widget.coordinator
                                                .setRawSmsRetentionDays(days),
                                            'Raw SMS retention set to $days days.',
                                          );
                                        }
                                      },
                                    ),
                                  )
                                  .toList(growable: false),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _SectionHeader(
                      title: 'Add Bank Accounts',
                      textTheme: textTheme,
                      colorScheme: colorScheme,
                    ),
                    TextButton.icon(
                      onPressed: widget.coordinator.isSaving
                          ? null
                          : () => _openAddMappingSheet(),
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('Add'),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                Card(
                  child: widget.coordinator.mappings.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'No bank accounts linked',
                                style: textTheme.titleSmall?.copyWith(
                                  color: colorScheme.onSurface,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Link a bank and account reference to match transactions automatically.',
                                style: textTheme.bodySmall?.copyWith(
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        )
                      : Column(
                          children: [
                            for (
                              int i = 0;
                              i < widget.coordinator.mappings.length;
                              i++
                            ) ...[
                              if (i > 0)
                                Divider(
                                  height: 1,
                                  color: colorScheme.outlineVariant,
                                ),
                              _MappingTile(
                                mapping: widget.coordinator.mappings[i],
                                accounts: widget.accountsViewModel.accounts,
                                isBusy: widget.coordinator.isSaving,
                                onEdit: () => _openAddMappingSheet(
                                  initialMapping:
                                      widget.coordinator.mappings[i],
                                ),
                                onDelete: () => _deleteMapping(
                                  widget.coordinator.mappings[i],
                                ),
                              ),
                            ],
                          ],
                        ),
                ),
                if (widget.coordinator.learnedTemplateRepository != null) ...[
                  const SizedBox(height: AppSpacing.lg),
                  _SectionHeader(
                    title: 'Learned SMS Templates',
                    textTheme: textTheme,
                    colorScheme: colorScheme,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Card(
                    child: ListTile(
                      leading: Icon(
                        Icons.auto_fix_high_outlined,
                        color: colorScheme.primary,
                      ),
                      title: const Text('Manage Learned Templates'),
                      subtitle: const Text(
                        'Review candidates, inspect validation, approve, suspend, or roll back',
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: _openLearnedTemplates,
                    ),
                  ),
                ],
                if (widget.coordinator.deferredSmsRepository != null) ...[
                  const SizedBox(height: AppSpacing.lg),
                  _SectionHeader(
                    title: 'Deferred SMS & Recovery',
                    textTheme: textTheme,
                    colorScheme: colorScheme,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  _DeferredRecoverySummaryCard(
                    scheduledCount: widget.coordinator.deferredActiveRetryCount,
                    failedCount: widget.coordinator.deferredFailedCount,
                    uncertainCount: widget.coordinator.deferredUncertainCount,
                    onOpen: _openDeferredRecovery,
                  ),
                ],
                const SizedBox(height: AppSpacing.lg),
                _SectionHeader(
                  title: 'Cloud AI Backend',
                  textTheme: textTheme,
                  colorScheme: colorScheme,
                ),
                const SizedBox(height: AppSpacing.sm),
                _CloudBackendHealthCard(
                  isConfigured: widget.coordinator.isBackendConfigured,
                  isChecking: widget.coordinator.isCheckingBackendHealth,
                  result: widget.coordinator.backendHealthResult,
                  onRefresh: _checkBackendHealth,
                ),
                const SizedBox(height: AppSpacing.lg),
                _SectionHeader(
                  title: 'Device Permissions',
                  textTheme: textTheme,
                  colorScheme: colorScheme,
                ),
                const SizedBox(height: AppSpacing.sm),
                Card(
                  child: Column(
                    children: [
                      ListTile(
                        title: const Text('Notification Listener Access'),
                        subtitle: Text(
                          widget.coordinator.isNotificationAccessEnabled
                              ? 'Enabled'
                              : 'Disabled · Required to capture incoming bank SMS alerts',
                        ),
                        trailing: TextButton(
                          onPressed:
                              widget.coordinator.openNotificationAccessSettings,
                          child: const Text('Open'),
                        ),
                      ),
                      Divider(height: 1, color: colorScheme.outlineVariant),
                      ListTile(
                        title: const Text('Confirmation Notifications'),
                        subtitle: Text(
                          widget.coordinator.areAppNotificationsEnabled
                              ? 'Allowed'
                              : 'Not allowed · Required for Review/Auto-Sync alerts',
                        ),
                        trailing: TextButton(
                          onPressed: widget
                              .coordinator
                              .requestAppNotificationsPermission,
                          child: const Text('Allow'),
                        ),
                      ),
                    ],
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

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
    required this.textTheme,
    required this.colorScheme,
  });

  final String title;
  final TextTheme textTheme;
  final ColorScheme colorScheme;

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: textTheme.titleMedium?.copyWith(
        color: colorScheme.onSurface,
        fontWeight: FontWeight.w700,
      ),
    );
  }
}

class _PendingQueueSummaryCard extends StatelessWidget {
  const _PendingQueueSummaryCard({
    required this.pendingCount,
    required this.failedCount,
    required this.onOpenReview,
    this.onRetryFailed,
  });

  final int pendingCount;
  final int failedCount;
  final VoidCallback onOpenReview;
  final VoidCallback? onRetryFailed;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    return Card(
      color: colorScheme.primaryContainer,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.all(Radius.circular(AppSpacing.md)),
        side: BorderSide(color: colorScheme.primary.withValues(alpha: 0.4)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.sms_outlined, color: colorScheme.primary),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    pendingCount == 1
                        ? '1 Pending SMS Transaction'
                        : '$pendingCount Pending SMS Transactions',
                    style: textTheme.titleMedium?.copyWith(
                      color: colorScheme.onSurface,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                FilledButton(
                  onPressed: onOpenReview,
                  child: const Text('Review'),
                ),
              ],
            ),
            if (failedCount > 0 && onRetryFailed != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Some queued SMS items failed previously.',
                      style: TextStyle(color: Color(0xFFFBBF24)),
                    ),
                  ),
                  TextButton(
                    onPressed: onRetryFailed,
                    child: const Text('Retry Failed'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ModeOptionTile extends StatelessWidget {
  const _ModeOptionTile({
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    return Material(
      color: selected
          ? colorScheme.primary.withValues(alpha: 0.14)
          : colorScheme.surfaceContainerHighest,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.all(Radius.circular(12)),
        side: BorderSide(
          color: selected ? colorScheme.primary : colorScheme.outlineVariant,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: textTheme.labelLarge?.copyWith(
                  color: selected ? colorScheme.primary : colorScheme.onSurface,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MappingTile extends StatelessWidget {
  const _MappingTile({
    required this.mapping,
    required this.accounts,
    required this.isBusy,
    required this.onEdit,
    required this.onDelete,
  });

  final SmsAccountMapping mapping;
  final List<Account> accounts;
  final bool isBusy;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  String _resolveBankLabel(String bankFormatKey) {
    return SupportedSyncBank.displayNameForId(
      bankFormatKey,
      legacyResolver: (String id) {
        for (final SmsBankFormat format in SmsBankFormat.values) {
          if (format.name == id) {
            return format.bankName;
          }
        }
        return null;
      },
    );
  }

  Account? _resolveAccount(String accountId) {
    for (final Account acc in accounts) {
      if (acc.id == accountId) {
        return acc;
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final Account? linkedAccount = _resolveAccount(mapping.accountId);
    final String refLabel = mapping.isBankWideDefault
        ? 'Bank-wide default'
        : 'Ref: ${mapping.accountReferenceNormalized}';
    final String accountLabel = linkedAccount == null
        ? 'Missing account (${mapping.accountId})'
        : SupportedSyncBank.formatAccountTypeLabel(linkedAccount);

    return ListTile(
      onTap: isBusy ? null : onEdit,
      title: Text(_resolveBankLabel(mapping.bankFormat)),
      subtitle: Text('$refLabel · $accountLabel'),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (mapping.allowAutoSync)
            Padding(
              padding: const EdgeInsets.only(right: AppSpacing.xs),
              child: Chip(
                label: Text(
                  'Auto-Sync',
                  style: textTheme.labelSmall?.copyWith(
                    color: colorScheme.onSecondaryContainer,
                  ),
                ),
              ),
            ),
          IconButton(
            tooltip: 'Remove bank account link',
            onPressed: isBusy ? null : onDelete,
            icon: Icon(Icons.delete_outline_rounded, color: colorScheme.error),
          ),
        ],
      ),
    );
  }
}

class _SettingsErrorCard extends StatelessWidget {
  const _SettingsErrorCard({
    required this.message,
    required this.onRetry,
    required this.onDismiss,
  });

  final String message;
  final VoidCallback onRetry;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    return Card(
      color: colorScheme.error.withValues(alpha: 0.14),
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.all(Radius.circular(AppSpacing.md)),
        side: BorderSide(color: colorScheme.error),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Icon(Icons.error_outline_rounded, color: colorScheme.error),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(message, style: TextStyle(color: colorScheme.error)),
            ),
            TextButton(onPressed: onRetry, child: const Text('Retry')),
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

class _DeferredRecoverySummaryCard extends StatelessWidget {
  const _DeferredRecoverySummaryCard({
    required this.scheduledCount,
    required this.failedCount,
    required this.uncertainCount,
    required this.onOpen,
  });

  final int scheduledCount;
  final int failedCount;
  final int uncertainCount;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final bool hasIssues = failedCount > 0 || uncertainCount > 0;
    final String summary = hasIssues
        ? 'Failed: $failedCount · Uncertain: $uncertainCount · Scheduled: $scheduledCount'
        : scheduledCount > 0
        ? '$scheduledCount message(s) scheduled for automatic retry'
        : 'Inspect deferred retries, permanent failures, or uncertain outcomes';

    return Card(
      child: ListTile(
        leading: Icon(
          hasIssues ? Icons.report_problem_outlined : Icons.history_toggle_off,
          color: hasIssues ? const Color(0xFFFBBF24) : colorScheme.primary,
        ),
        title: const Text('Deferred SMS Recovery'),
        subtitle: Text(summary),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: onOpen,
      ),
    );
  }
}

class _CloudBackendHealthCard extends StatelessWidget {
  const _CloudBackendHealthCard({
    required this.isConfigured,
    required this.isChecking,
    required this.result,
    required this.onRefresh,
  });

  static final DateFormat _checkedFormat = DateFormat('hh:mm:ss a');

  final bool isConfigured;
  final bool isChecking;
  final BackendHealthCheckResult? result;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    final BackendHealthCheckState? effectiveState =
        result?.state ??
        (isConfigured ? null : BackendHealthCheckState.notConfigured);

    final (
      IconData icon,
      Color tint,
      String title,
      String detail,
    ) = switch (effectiveState) {
      null => (
        Icons.cloud_queue_rounded,
        colorScheme.onSurfaceVariant,
        'Status not checked yet',
        'Tap Check Health to verify whether the Dhare Cloud AI backend is '
            'currently reachable.',
      ),
      BackendHealthCheckState.notConfigured => (
        Icons.cloud_off_rounded,
        colorScheme.onSurfaceVariant,
        'Backend not configured',
        result?.description ??
            'Cloud AI fallback is disabled. Dhare continues using built-in '
                'bank parsers and approved local templates.',
      ),
      BackendHealthCheckState.reachable => (
        Icons.cloud_done_rounded,
        const Color(0xFF4ADE80),
        result!.label,
        result!.description,
      ),
      BackendHealthCheckState.unavailable => (
        Icons.cloud_off_rounded,
        colorScheme.error,
        result!.label,
        result!.description,
      ),
      BackendHealthCheckState.authOrConfigProblem => (
        Icons.gpp_maybe_outlined,
        const Color(0xFFFBBF24),
        result!.label,
        result!.description,
      ),
      BackendHealthCheckState.timedOut => (
        Icons.timer_off_outlined,
        const Color(0xFFFBBF24),
        result!.label,
        result!.description,
      ),
    };

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: tint),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    title,
                    style: textTheme.titleSmall?.copyWith(
                      color: colorScheme.onSurface,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                TextButton.icon(
                  onPressed: isChecking ? null : onRefresh,
                  icon: isChecking
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.refresh_rounded, size: 18),
                  label: Text(result == null ? 'Check Health' : 'Refresh'),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              detail,
              style: textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            if (result != null) ...[
              const SizedBox(height: 4),
              Text(
                'Last checked: ${_checkedFormat.format(result!.checkedAt)}',
                style: textTheme.labelSmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Note: Backend availability does not guarantee successful Cloud '
              'AI interpretation for every SMS.',
              style: textTheme.labelSmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
