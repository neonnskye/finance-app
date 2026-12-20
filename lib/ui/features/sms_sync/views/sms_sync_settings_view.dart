import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/account.dart';
import '../../../../domain/models/sms_account_mapping.dart';
import '../../../../domain/models/sms_sync_settings.dart';
import '../../../../sms_parser/domain/models/sms_bank_format.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/atmospheric_lime_glow.dart';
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
  double? _confidenceDraft;
  bool _advancedExpanded = false;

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

  Future<void> _openAddMappingSheet({SmsAccountMapping? initialMapping}) async {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final SmsAccountMappingFormResult? result =
        await showModalBottomSheet<SmsAccountMappingFormResult>(
          context: context,
          isScrollControlled: true,
          backgroundColor: colorScheme.surfaceContainerHigh,
          shape: AppShapes.topSquircle(24),
          builder: (BuildContext context) => SmsAccountMappingSheet(
            accounts: widget.accountsViewModel.accounts,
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

  Future<void> _toggleMappingAutoSync(
    SmsAccountMapping mapping,
    bool allowAutoSync,
  ) async {
    final bool saved = await widget.coordinator.upsertAccountMapping(
      bankFormat: mapping.bankFormat,
      accountReference: mapping.accountReferenceNormalized,
      accountId: mapping.accountId,
      allowAutoSync: allowAutoSync,
    );
    if (!mounted) {
      return;
    }
    _showResultSnackBar(
      success: saved,
      successMessage: allowAutoSync
          ? 'Bank auto-sync enabled.'
          : 'Bank auto-sync disabled.',
      failureFallback:
          widget.coordinator.errorMessage ?? 'Could not update bank sync.',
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
    String successMessage,
  ) async {
    final bool ok = await action();
    if (!mounted) {
      return;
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
                final double sliderValue =
                    _confidenceDraft ?? settings.minAutoSyncConfidence;
                final int failedCount =
                    widget.coordinator.queueDiagnostics.failedIncomingCount +
                    widget.coordinator.queueDiagnostics.failedActionCount;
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
                    _SmsSyncTopBar(
                      isSyncing: widget.coordinator.isSyncing,
                      onRefresh: widget.coordinator.refresh,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    if (widget.coordinator.isSaving ||
                        widget.coordinator.isSyncing)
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
                    _PendingQueueBanner(
                      pendingCount: widget.coordinator.pendingCount,
                      failedCount: failedCount,
                      onOpenReview: _openPendingReview,
                      onRetryFailed: failedCount > 0 ? _retryFailedQueue : null,
                    ),
                    const SizedBox(height: 20),
                    // Master Switch Card
                    _InsetGroupCard(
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
                              ),
                        title: Text(
                          'Enable Bank SMS Sync',
                          style: textTheme.titleSmall?.copyWith(
                            color: colorScheme.onSurface,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        subtitle: Text(
                          isMasterEnabled
                              ? 'Monitoring incoming bank SMS alerts'
                              : 'Turn on to configure sync mode & monitored banks',
                          style: textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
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
                            const _SectionLabel(title: 'PROCESSING & ALERTS'),
                            const SizedBox(height: 10),
                            _InsetGroupCard(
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
                                                subtitle:
                                                    'Approve before recording',
                                                selected:
                                                    isMasterEnabled &&
                                                    settings.syncMode ==
                                                        SmsSyncMode.review,
                                                onTap:
                                                    widget.coordinator.isSaving
                                                    ? null
                                                    : () =>
                                                          _handleSettingUpdate(
                                                            () => widget
                                                                .coordinator
                                                                .setSyncMode(
                                                                  SmsSyncMode
                                                                      .review,
                                                                ),
                                                            'Switched to Review mode.',
                                                          ),
                                              ),
                                            ),
                                            const SizedBox(width: 10),
                                            Expanded(
                                              child: _ModeOptionTile(
                                                title: 'Auto-Sync',
                                                subtitle: 'Auto-record trusted matches',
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
                                    subtitle: Text(
                                      'Notify when Auto-Sync records a transaction.',
                                      style: textTheme.bodySmall?.copyWith(
                                        color: colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 22),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const _SectionLabel(title: 'MONITORED BANKS'),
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
                            _InsetGroupCard(
                              child: Column(
                                children: [
                                  _BuiltInBocBankRow(
                                    enabled: settings.bocEnabled,
                                    isMasterEnabled: isMasterEnabled,
                                    isBusy: widget.coordinator.isSaving,
                                    onChanged: (bool value) =>
                                        _handleSettingUpdate(
                                          () => widget.coordinator
                                              .setBocEnabled(value),
                                          value
                                              ? 'Bank of Ceylon (BOC) sync enabled.'
                                              : 'Bank of Ceylon (BOC) sync disabled.',
                                        ),
                                  ),
                                  for (final SmsAccountMapping mapping
                                      in mappings) ...[
                                    Divider(
                                      height: 1,
                                      indent: 68,
                                      endIndent: AppSpacing.md,
                                      color: Colors.white.withValues(
                                        alpha: 0.06,
                                      ),
                                    ),
                                    _MonitoredBankMappingRow(
                                      mapping: mapping,
                                      accounts:
                                          widget.accountsViewModel.accounts,
                                      isMasterEnabled: isMasterEnabled,
                                      isBusy: widget.coordinator.isSaving,
                                      onToggleAutoSync: (bool value) =>
                                          _toggleMappingAutoSync(
                                            mapping,
                                            value,
                                          ),
                                      onEdit: () => _openAddMappingSheet(
                                        initialMapping: mapping,
                                      ),
                                      onDelete: () => _deleteMapping(mapping),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(height: 20),
                            _InsetGroupCard(
                              child: Column(
                                children: [
                                  InkWell(
                                    onTap: () => setState(
                                      () => _advancedExpanded =
                                          !_advancedExpanded,
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: AppSpacing.md,
                                        vertical: 14,
                                      ),
                                      child: Row(
                                        children: [
                                          DecoratedBox(
                                            decoration: ShapeDecoration(
                                              color: const Color(0xFF334155),
                                              shape: AppShapes.squircle(10),
                                            ),
                                            child: const SizedBox(
                                              width: 36,
                                              height: 36,
                                              child: Icon(
                                                Icons.tune_rounded,
                                                color: Colors.white,
                                                size: 19,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 14),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  'Advanced Settings',
                                                  style: textTheme.titleSmall
                                                      ?.copyWith(
                                                        color: colorScheme
                                                            .onSurface,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                      ),
                                                ),
                                                const SizedBox(height: 2),
                                                Text(
                                                  '${(sliderValue * 100).round()}% confidence · ${settings.rawSmsRetentionDays} days retention',
                                                  style: textTheme.bodySmall
                                                      ?.copyWith(
                                                        color: colorScheme
                                                            .onSurfaceVariant,
                                                        fontFeatures: const [
                                                          FontFeature.tabularFigures(),
                                                        ],
                                                      ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          Icon(
                                            _advancedExpanded
                                                ? Icons.expand_less_rounded
                                                : Icons.expand_more_rounded,
                                            color: colorScheme.onSurfaceVariant,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  if (_advancedExpanded) ...[
                                    Divider(
                                      height: 1,
                                      indent: AppSpacing.md,
                                      endIndent: AppSpacing.md,
                                      color: Colors.white.withValues(
                                        alpha: 0.06,
                                      ),
                                    ),
                                    Padding(
                                      padding: const EdgeInsets.all(
                                        AppSpacing.md,
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.spaceBetween,
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  'Minimum Auto-Sync Confidence',
                                                  style: textTheme.bodyMedium
                                                      ?.copyWith(
                                                        color: colorScheme
                                                            .onSurface,
                                                        fontWeight:
                                                            FontWeight.w600,
                                                      ),
                                                ),
                                              ),
                                              Text(
                                                '${(sliderValue * 100).round()}%',
                                                style: textTheme.labelLarge?.copyWith(
                                                  color: isMasterEnabled
                                                      ? colorScheme.primary
                                                      : colorScheme
                                                            .onSurfaceVariant,
                                                  fontWeight: FontWeight.w700,
                                                  fontFeatures: const [
                                                    FontFeature.tabularFigures(),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                          Slider(
                                            value: sliderValue.clamp(0.5, 1.0),
                                            min: 0.5,
                                            max: 1.0,
                                            divisions: 10,
                                            activeColor: isMasterEnabled
                                                ? colorScheme.primary
                                                : colorScheme.onSurfaceVariant,
                                            label:
                                                '${(sliderValue * 100).round()}%',
                                            onChanged: (double value) {
                                              setState(
                                                () => _confidenceDraft = value,
                                              );
                                            },
                                            onChangeEnd: (double value) {
                                              setState(
                                                () => _confidenceDraft = null,
                                              );
                                              _handleSettingUpdate(
                                                () => widget.coordinator
                                                    .setMinAutoSyncConfidence(
                                                      value,
                                                    ),
                                                'Confidence threshold updated.',
                                              );
                                            },
                                          ),
                                          const SizedBox(height: 12),
                                          Text(
                                            'Raw SMS Retention',
                                            style: textTheme.bodyMedium
                                                ?.copyWith(
                                                  color: colorScheme.onSurface,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                          ),
                                          const SizedBox(height: 10),
                                          _RetentionSegmentedControl(
                                            selectedDays:
                                                settings.rawSmsRetentionDays,
                                            isMasterEnabled: isMasterEnabled,
                                            onSelect: (int days) {
                                              _handleSettingUpdate(
                                                () => widget.coordinator
                                                    .setRawSmsRetentionDays(
                                                      days,
                                                    ),
                                                'Raw SMS retention set to $days days.',
                                              );
                                            },
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 22),
                    const _SectionLabel(title: 'DEVICE PERMISSIONS'),
                    const SizedBox(height: 10),
                    _InsetGroupCard(
                      child: Column(
                        children: [
                          ListTile(
                            title: const Text('Notification Listener Access'),
                            subtitle: Text(
                              widget.coordinator.isNotificationAccessEnabled
                                  ? 'Enabled'
                                  : 'Disabled · Required to capture incoming bank SMS alerts',
                              style: textTheme.bodySmall?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                            trailing: TextButton(
                              onPressed: widget
                                  .coordinator
                                  .openNotificationAccessSettings,
                              child: const Text('Open'),
                            ),
                          ),
                          Divider(
                            height: 1,
                            indent: AppSpacing.md,
                            endIndent: AppSpacing.md,
                            color: Colors.white.withValues(alpha: 0.06),
                          ),
                          ListTile(
                            title: const Text('Confirmation Notifications'),
                            subtitle: Text(
                              widget.coordinator.areAppNotificationsEnabled
                                  ? 'Allowed'
                                  : 'Not allowed · Required for Review/Auto-Sync alerts',
                              style: textTheme.bodySmall?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                              ),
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
        ],
      ),
    );
  }
}

class _SmsSyncTopBar extends StatelessWidget {
  const _SmsSyncTopBar({required this.isSyncing, required this.onRefresh});

  final bool isSyncing;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Row(
      children: [
        Material(
          color: Colors.white.withValues(alpha: 0.07),
          shape: CircleBorder(
            side: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => Navigator.of(context).maybePop(),
            child: SizedBox(
              width: 40,
              height: 40,
              child: Icon(
                Icons.chevron_left_rounded,
                color: colorScheme.onSurface,
                size: 24,
              ),
            ),
          ),
        ),
        Expanded(
          child: Text(
            'Bank SMS Auto-Sync',
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textTheme.titleMedium?.copyWith(
              color: colorScheme.onSurface,
              fontWeight: FontWeight.w700,
              fontSize: 18,
            ),
          ),
        ),
        Material(
          color: Colors.white.withValues(alpha: 0.07),
          shape: CircleBorder(
            side: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: isSyncing ? null : onRefresh,
            child: Tooltip(
              message: 'Sync Pending Queue',
              child: SizedBox(
                width: 40,
                height: 40,
                child: Icon(
                  Icons.sync_rounded,
                  color: colorScheme.onSurface,
                  size: 20,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _PendingQueueBanner extends StatelessWidget {
  const _PendingQueueBanner({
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
    final bool hasPending = pendingCount > 0;

    if (!hasPending && failedCount == 0) {
      return Material(
        color: colorScheme.surfaceContainerHigh,
        shape: AppShapes.squircle(
          18,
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
          ],
        ),
      ),
    );
  }
}

class _InsetGroupCard extends StatelessWidget {
  const _InsetGroupCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;

    return Material(
      color: colorScheme.surfaceContainerHigh,
      shape: AppShapes.squircle(
        20,
        side: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        title,
        style: textTheme.labelMedium?.copyWith(
          color: colorScheme.onSurfaceVariant,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.9,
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

class _BuiltInBocBankRow extends StatelessWidget {
  const _BuiltInBocBankRow({
    required this.enabled,
    required this.isMasterEnabled,
    required this.isBusy,
    required this.onChanged,
  });

  final bool enabled;
  final bool isMasterEnabled;
  final bool isBusy;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return InkWell(
      onTap: isBusy ? null : () => onChanged(!enabled),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: 12,
        ),
        child: Row(
          children: [
            DecoratedBox(
              decoration: ShapeDecoration(
                color: const Color(0xFFD97706),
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
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Bank of Ceylon (BOC)',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.titleSmall?.copyWith(
                      color: colorScheme.onSurface,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Process debit and credit SMS alerts',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Switch(
              value: enabled,
              activeThumbColor: isMasterEnabled
                  ? AppColors.onLime
                  : colorScheme.onSurfaceVariant,
              activeTrackColor: isMasterEnabled
                  ? AppColors.lime
                  : Colors.white.withValues(alpha: 0.14),
              onChanged: isBusy ? null : onChanged,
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
    required this.isMasterEnabled,
    required this.isBusy,
    required this.onToggleAutoSync,
    required this.onEdit,
    required this.onDelete,
  });

  final SmsAccountMapping mapping;
  final List<Account> accounts;
  final bool isMasterEnabled;
  final bool isBusy;
  final ValueChanged<bool> onToggleAutoSync;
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

  Color _badgeColor(Account? linkedAccount) {
    if (linkedAccount != null) {
      return linkedAccount.color;
    }
    return switch (mapping.bankFormat) {
      'commercialBankOfCeylon' => const Color(0xFF2563EB),
      'sampathBank' => const Color(0xFFD97706),
      'hattonNationalBank' => const Color(0xFF0EA5E9),
      'peoplesBank' => const Color(0xFFE11D48),
      'seylanBank' => const Color(0xFF7C3AED),
      'panAsiaBank' => const Color(0xFF10B981),
      _ => const Color(0xFF475569),
    };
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
        : SupportedSyncBank.formatAccountLabel(linkedAccount);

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
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _resolveBankLabel(mapping.bankFormat),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.titleSmall?.copyWith(
                      color: colorScheme.onSurface,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '$refLabel · $accountLabel',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            Switch(
              value: mapping.allowAutoSync,
              activeThumbColor: isMasterEnabled
                  ? AppColors.onLime
                  : colorScheme.onSurfaceVariant,
              activeTrackColor: isMasterEnabled
                  ? AppColors.lime
                  : Colors.white.withValues(alpha: 0.14),
              onChanged: isBusy ? null : onToggleAutoSync,
            ),
            IconButton(
              tooltip: 'Remove bank account link',
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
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

class _RetentionSegmentedControl extends StatelessWidget {
  const _RetentionSegmentedControl({
    required this.selectedDays,
    required this.isMasterEnabled,
    required this.onSelect,
  });

  static const List<int> _options = [7, 30, 90];

  final int selectedDays;
  final bool isMasterEnabled;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return DecoratedBox(
      decoration: ShapeDecoration(
        color: AppColors.darkBackground,
        shape: AppShapes.squircle(
          12,
          side: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Row(
          children: _options
              .map((int days) {
                final bool selected = selectedDays == days;
                return Expanded(
                  child: GestureDetector(
                    onTap: () => onSelect(days),
                    child: DecoratedBox(
                      decoration: ShapeDecoration(
                        color: selected
                            ? (isMasterEnabled
                                  ? colorScheme.primary
                                  : Colors.white.withValues(alpha: 0.14))
                            : Colors.transparent,
                        shape: AppShapes.squircle(9),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 9),
                        child: Text(
                          '$days days',
                          textAlign: TextAlign.center,
                          style: textTheme.labelMedium?.copyWith(
                            color: selected
                                ? (isMasterEnabled
                                      ? colorScheme.onPrimary
                                      : colorScheme.onSurface)
                                : colorScheme.onSurfaceVariant,
                            fontWeight: selected
                                ? FontWeight.w700
                                : FontWeight.w500,
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              })
              .toList(growable: false),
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
