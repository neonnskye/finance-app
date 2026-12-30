import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/account.dart';
import '../../../../domain/models/sms_account_mapping.dart';
import '../../../../domain/models/sms_sync_settings.dart';
import '../../../../sms_parser/domain/models/sms_bank_format.dart';
import '../../../../sms_parser/domain/services/sms_sync_processor.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/atmospheric_lime_glow.dart';
import '../../../core/widgets/frosted_subpage_top_bar.dart';
import '../../../core/widgets/section_label.dart';
import '../../../core/widgets/squircle_inset_card.dart';
import '../../accounts/view_models/accounts_view_model.dart';
import '../models/supported_sync_bank.dart';
import '../view_models/sms_sync_coordinator.dart';
import 'pending_sms_review_view.dart';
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
  AppLifecycleListener? _lifecycleListener;

  @override
  void initState() {
    super.initState();
    _lifecycleListener = AppLifecycleListener(
      onResume: _refreshPermissionsIfMounted,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _refreshPermissionsIfMounted();
    });
  }

  @override
  void dispose() {
    _lifecycleListener?.dispose();
    super.dispose();
  }

  void _refreshPermissionsIfMounted() {
    if (!mounted) {
      return;
    }
    unawaited(widget.coordinator.refreshPermissions());
  }

  Future<void> _openPendingReview() async {
    final VoidCallback? custom = widget.onOpenPendingReview;
    if (custom != null) {
      custom();
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => PendingSmsReviewView(
          coordinator: widget.coordinator,
          accountsViewModel: widget.accountsViewModel,
        ),
      ),
    );
    _refreshPermissionsIfMounted();
  }

  Future<void> _openAddMappingSheet({SmsAccountMapping? initialMapping}) async {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final SmsAccountMappingFormResult? result =
        await showModalBottomSheet<SmsAccountMappingFormResult>(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          backgroundColor: colorScheme.surfaceContainerHigh,
          shape: AppShapes.topSquircle(24),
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
      targetAccountType: result.targetAccountType.name,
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

  Future<void> _simulateDummySms() async {
    final SmsSyncCycleResult? result = await widget.coordinator
        .simulateDummySms();
    if (!mounted) {
      return;
    }
    if (result == null) {
      _showSnack(
        widget.coordinator.errorMessage ?? 'Could not simulate dummy SMS.',
        isError: true,
      );
      return;
    }
    final int recorded = result.autoRecorded;
    final int pending = result.pendingSaved;
    _showSnack(
      'Simulated ${result.incomingClaimed} SMS: '
      '$pending pending, $recorded auto-recorded.',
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
      backgroundColor: AppColors.darkBackground,
      body: Stack(
        children: [
          const AtmosphericLimeGlow(height: 260, alpha: 0.24),
          SafeArea(
            child: ListenableBuilder(
              listenable: combined,
              builder: (BuildContext context, Widget? child) {
                if (widget.coordinator.isLoading &&
                    widget.coordinator.mappings.isEmpty &&
                    widget.coordinator.pendingTransactions.isEmpty) {
                  return const Center(child: CircularProgressIndicator());
                }

                final SmsSyncSettings settings = widget.coordinator.settings;
                final bool isMasterEnabled = settings.isEnabled;
                final int failedCount =
                    widget.coordinator.queueDiagnostics.failedIncomingCount +
                    widget.coordinator.queueDiagnostics.failedActionCount;
                final int rejectedCount =
                    widget.coordinator.queueDiagnostics.rejectedIncomingCount;
                final List<SmsAccountMapping> mappings =
                    widget.coordinator.mappings;

                return ListView(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.md,
                    12,
                    AppSpacing.md,
                    AppSpacing.xl,
                  ),
                  children: [
                    const FrostedSubpageTopBar(title: 'Bank SMS Auto-Sync'),
                    const SizedBox(height: AppSpacing.md),
                    if (widget.coordinator.errorMessage != null) ...[
                      _SettingsErrorCard(
                        message: widget.coordinator.errorMessage!,
                        onRetry: widget.coordinator.refresh,
                        onDismiss: widget.coordinator.clearError,
                      ),
                      const SizedBox(height: AppSpacing.md),
                    ],
                    _PendingQueueBanner(
                      pendingCount: widget.coordinator.pendingCount,
                      failedCount: failedCount,
                      rejectedCount: rejectedCount,
                      onOpenReview: _openPendingReview,
                      onRetryFailed: failedCount > 0 ? _retryFailedQueue : null,
                    ),
                    const SizedBox(height: 20),
                    // Master Switch Card
                    SquircleInsetCard(
                      child: SwitchListTile(
                        value: isMasterEnabled,
                        activeThumbColor: AppColors.onLime,
                        activeTrackColor: AppColors.lime,
                        onChanged: widget.coordinator.isSaving
                            ? null
                            : (bool value) => _handleSettingUpdate(
                                () => widget.coordinator.setSyncEnabled(value),
                                value
                                    ? 'Bank SMS sync enabled.'
                                    : 'Bank SMS sync disabled.',
                                requestAppNotificationsIfDisabled: value,
                              ),
                        title: Text(
                          'Enable Bank SMS Sync',
                          style: textTheme.titleSmall?.copyWith(
                            color: colorScheme.onSurface,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    // Dependent Settings (dimmed & locked when master switch is OFF)
                    AnimatedOpacity(
                      opacity: isMasterEnabled ? 1.0 : 0.42,
                      duration: const Duration(milliseconds: 200),
                      child: AbsorbPointer(
                        absorbing: !isMasterEnabled,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const SectionLabel(title: 'PROCESSING & ALERTS'),
                            const SizedBox(height: 10),
                            SquircleInsetCard(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.all(
                                      AppSpacing.md,
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Processing Mode',
                                          style: textTheme.titleSmall?.copyWith(
                                            color: colorScheme.onSurface,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        const SizedBox(height: 10),
                                        Row(
                                          children: [
                                            Expanded(
                                              child: _ModeOptionTile(
                                                title: 'Review First',
                                                selected:
                                                    isMasterEnabled &&
                                                    settings.syncMode ==
                                                        SmsSyncMode.review,
                                                onTap:
                                                    widget.coordinator.isSaving
                                                    ? null
                                                    : () => _handleSettingUpdate(
                                                        () => widget.coordinator
                                                            .setSyncMode(
                                                              SmsSyncMode
                                                                  .review,
                                                            ),
                                                        'Switched to Review mode.',
                                                        requestAppNotificationsIfDisabled:
                                                            settings.isEnabled,
                                                      ),
                                              ),
                                            ),
                                            const SizedBox(width: 10),
                                            Expanded(
                                              child: _ModeOptionTile(
                                                title: 'Auto-Sync',
                                                selected:
                                                    isMasterEnabled &&
                                                    settings.syncMode ==
                                                        SmsSyncMode.autoSync,
                                                onTap:
                                                    widget.coordinator.isSaving
                                                    ? null
                                                    : () =>
                                                          _handleSettingUpdate(
                                                            () => widget
                                                                .coordinator
                                                                .setSyncMode(
                                                                  SmsSyncMode
                                                                      .autoSync,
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
                                  Divider(
                                    height: 1,
                                    indent: AppSpacing.md,
                                    endIndent: AppSpacing.md,
                                    color: Colors.white.withValues(alpha: 0.06),
                                  ),
                                  SwitchListTile(
                                    value: settings.showPostRecordAlerts,
                                    activeThumbColor: isMasterEnabled
                                        ? AppColors.onLime
                                        : colorScheme.onSurfaceVariant,
                                    activeTrackColor: isMasterEnabled
                                        ? AppColors.lime
                                        : Colors.white.withValues(alpha: 0.14),
                                    onChanged: widget.coordinator.isSaving
                                        ? null
                                        : (bool value) => _handleSettingUpdate(
                                            () => widget.coordinator
                                                .setShowPostRecordAlerts(value),
                                            'Post-record alert preference saved.',
                                          ),
                                    title: Text(
                                      'Transaction Added Alerts',
                                      style: textTheme.titleSmall?.copyWith(
                                        color: colorScheme.onSurface,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 20),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const SectionLabel(title: 'MONITORED BANKS'),
                                TextButton.icon(
                                  onPressed: widget.coordinator.isSaving
                                      ? null
                                      : () => _openAddMappingSheet(),
                                  style: TextButton.styleFrom(
                                    foregroundColor: colorScheme.primary,
                                    visualDensity: VisualDensity.compact,
                                  ),
                                  icon: const Icon(Icons.add_rounded, size: 18),
                                  label: const Text('Add'),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            SquircleInsetCard(
                              child: mappings.isEmpty
                                  ? _EmptyMonitoredBanksRow(
                                      onTap: widget.coordinator.isSaving
                                          ? null
                                          : () => _openAddMappingSheet(),
                                    )
                                  : Column(
                                      children: [
                                        for (
                                          int i = 0;
                                          i < mappings.length;
                                          i++
                                        ) ...[
                                          if (i > 0)
                                            Divider(
                                              height: 1,
                                              indent: 68,
                                              endIndent: AppSpacing.md,
                                              color: Colors.white.withValues(
                                                alpha: 0.06,
                                              ),
                                            ),
                                          _MonitoredBankMappingRow(
                                            mapping: mappings[i],
                                            accounts: widget
                                                .accountsViewModel
                                                .accounts,
                                            isBusy: widget.coordinator.isSaving,
                                            onEdit: () => _openAddMappingSheet(
                                              initialMapping: mappings[i],
                                            ),
                                            onDelete: () =>
                                                _deleteMapping(mappings[i]),
                                          ),
                                        ],
                                      ],
                                    ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    const SectionLabel(title: 'DEVICE PERMISSIONS'),
                    const SizedBox(height: 10),
                    SquircleInsetCard(
                      child: ListTile(
                        onTap:
                            widget.coordinator.openNotificationAccessSettings,
                        title: Text(
                          'Notification Listener Access',
                          style: textTheme.titleSmall?.copyWith(
                            color: colorScheme.onSurface,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(
                          'Required to capture incoming bank SMS alerts',
                          style: textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _PermissionStatusBadge(
                              enabled: widget
                                  .coordinator
                                  .isNotificationAccessEnabled,
                            ),
                            const SizedBox(width: 6),
                            Icon(
                              Icons.chevron_right_rounded,
                              color: colorScheme.onSurfaceVariant.withValues(
                                alpha: 0.65,
                              ),
                              size: 20,
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (kDebugMode) ...[
                      const SizedBox(height: 20),
                      const SectionLabel(title: 'DEBUG TOOLS'),
                      const SizedBox(height: 10),
                      SquircleInsetCard(
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                'Send realistic Sri Lankan bank SMS samples '
                                'through parsing and SmartCategorizer.',
                                style: textTheme.bodySmall?.copyWith(
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: 12),
                              FilledButton.icon(
                                onPressed: widget.coordinator.isSyncing
                                    ? null
                                    : _simulateDummySms,
                                style: FilledButton.styleFrom(
                                  backgroundColor: AppColors.lime,
                                  foregroundColor: AppColors.onLime,
                                  shape: AppShapes.squircle(12),
                                ),
                                icon: const Icon(Icons.sms_outlined, size: 18),
                                label: const Text('Simulate Dummy SMS'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _PendingQueueBanner extends StatelessWidget {
  const _PendingQueueBanner({
    required this.pendingCount,
    required this.failedCount,
    this.rejectedCount = 0,
    required this.onOpenReview,
    this.onRetryFailed,
  });

  final int pendingCount;
  final int failedCount;
  final int rejectedCount;
  final VoidCallback onOpenReview;
  final VoidCallback? onRetryFailed;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final bool hasPending = pendingCount > 0;

    if (!hasPending && failedCount == 0 && rejectedCount == 0) {
      return Material(
        color: colorScheme.surfaceContainerHigh,
        shape: AppShapes.squircle(
          20,
          side: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onOpenReview,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: 14,
            ),
            child: Row(
              children: [
                Icon(
                  Icons.check_circle_outline_rounded,
                  color: colorScheme.onSurfaceVariant,
                  size: 20,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '0 Pending SMS Transactions',
                        style: textTheme.titleSmall?.copyWith(
                          color: colorScheme.onSurface,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'All caught up',
                        style: textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Icon(
                  Icons.chevron_right_rounded,
                  color: colorScheme.onSurfaceVariant.withValues(alpha: 0.65),
                  size: 20,
                ),
              ],
            ),
          ),
        ),
      );
    }

    return DecoratedBox(
      decoration: ShapeDecoration(
        color: colorScheme.primary.withValues(alpha: 0.08),
        shape: AppShapes.squircle(
          20,
          side: BorderSide(color: colorScheme.primary.withValues(alpha: 0.35)),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$pendingCount Pending SMS ${pendingCount == 1 ? 'Transaction' : 'Transactions'}',
                        style: textTheme.titleSmall?.copyWith(
                          color: colorScheme.onSurface,
                          fontWeight: FontWeight.w700,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Review and confirm queued bank alerts.',
                        style: textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                FilledButton(
                  onPressed: onOpenReview,
                  style: FilledButton.styleFrom(
                    backgroundColor: colorScheme.primary,
                    foregroundColor: colorScheme.onPrimary,
                    shape: AppShapes.squircle(12),
                  ),
                  child: const Text('Review'),
                ),
              ],
            ),
            if (failedCount > 0 && onRetryFailed != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Row(
                children: [
                  Icon(
                    Icons.warning_amber_rounded,
                    color: colorScheme.error,
                    size: 18,
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: Text(
                      '$failedCount queued item(s) need retry',
                      style: textTheme.bodySmall?.copyWith(
                        color: colorScheme.error,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: onRetryFailed,
                    child: const Text('Retry'),
                  ),
                ],
              ),
            ],
            if (rejectedCount > 0) ...[
              const SizedBox(height: AppSpacing.sm),
              Row(
                children: [
                  const Icon(
                    Icons.shield_outlined,
                    color: AppColors.skyBlue,
                    size: 18,
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: Text(
                      '$rejectedCount held notification${rejectedCount == 1 ? '' : 's'} awaiting verification or review',
                      style: textTheme.bodySmall?.copyWith(
                        color: AppColors.skyBlue,
                      ),
                    ),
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
    required this.selected,
    required this.onTap,
  });

  final String title;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Material(
      color: selected
          ? colorScheme.primary.withValues(alpha: 0.10)
          : colorScheme.surfaceContainerHighest,
      shape: AppShapes.squircle(
        14,
        side: BorderSide(
          color: selected
              ? colorScheme.primary
              : Colors.white.withValues(alpha: 0.08),
          width: selected ? 1.4 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          child: Center(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.labelLarge?.copyWith(
                color: selected ? colorScheme.primary : colorScheme.onSurface,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptyMonitoredBanksRow extends StatelessWidget {
  const _EmptyMonitoredBanksRow({this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: 16,
        ),
        child: Row(
          children: [
            DecoratedBox(
              decoration: ShapeDecoration(
                color: Colors.white.withValues(alpha: 0.06),
                shape: AppShapes.squircle(11),
              ),
              child: SizedBox(
                width: 38,
                height: 38,
                child: Icon(
                  Icons.account_balance_outlined,
                  color: colorScheme.onSurfaceVariant,
                  size: 19,
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'No banks added',
                    style: textTheme.titleSmall?.copyWith(
                      color: colorScheme.onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Tap Add to link a bank for SMS sync.',
                    style: textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MonitoredBankMappingRow extends StatelessWidget {
  const _MonitoredBankMappingRow({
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

  Account? _resolveAccount(String? accountId) {
    final String? trimmed = accountId?.trim();
    if (trimmed == null || trimmed.isEmpty) {
      return null;
    }
    for (final Account acc in accounts) {
      if (acc.id == trimmed) {
        return acc;
      }
    }
    return null;
  }

  Color _badgeColor(Account? linkedAccount) {
    if (linkedAccount != null) {
      return linkedAccount.color;
    }
    return SupportedSyncBank.badgeColorForId(mapping.bankFormat);
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final Account? linkedAccount = _resolveAccount(mapping.accountId);

    return InkWell(
      onTap: isBusy ? null : onEdit,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: 12,
        ),
        child: Row(
          children: [
            DecoratedBox(
              decoration: ShapeDecoration(
                color: _badgeColor(linkedAccount),
                shape: AppShapes.squircle(11),
              ),
              child: const SizedBox(
                width: 38,
                height: 38,
                child: Icon(
                  Icons.account_balance_rounded,
                  color: Colors.white,
                  size: 19,
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                _resolveBankLabel(mapping.bankFormat),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: textTheme.titleSmall?.copyWith(
                  color: colorScheme.onSurface,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
            IconButton(
              tooltip: 'Remove bank account link',
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(
                minWidth: AppSizes.tapTarget,
                minHeight: AppSizes.tapTarget,
              ),
              onPressed: isBusy ? null : onDelete,
              icon: Icon(
                Icons.delete_outline_rounded,
                size: 18,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PermissionStatusBadge extends StatelessWidget {
  const _PermissionStatusBadge({required this.enabled});

  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return DecoratedBox(
      decoration: ShapeDecoration(
        color: enabled
            ? colorScheme.primary.withValues(alpha: 0.16)
            : Colors.white.withValues(alpha: 0.06),
        shape: const StadiumBorder(),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Text(
          enabled ? 'Enabled' : 'Disabled',
          style: textTheme.labelSmall?.copyWith(
            color: enabled ? colorScheme.primary : colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w700,
          ),
        ),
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
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: colorScheme.error.withValues(alpha: 0.14),
        shape: AppShapes.squircle(
          16,
          side: BorderSide(color: colorScheme.error),
        ),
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
