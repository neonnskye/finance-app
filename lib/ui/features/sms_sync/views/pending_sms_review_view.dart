import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/account.dart';
import '../../../../domain/models/currency.dart';
import '../../../../domain/models/dashboard_transaction.dart';
import '../../../../domain/models/pending_sms_transaction.dart';
import '../../../../domain/models/sms_account_mapping.dart';
import '../../../../domain/models/transaction_record.dart';
import '../../../../sms_parser/domain/models/native_sms_queue_models.dart';
import '../../../../sms_parser/domain/services/sms_account_matcher.dart';
import '../../../../sms_parser/domain/services/smart_categorizer.dart';
import '../../../../sms_parser/domain/services/sms_sync_processor.dart';
import '../../../core/formatters/money_formatter.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/atmospheric_lime_glow.dart';
import '../../../core/widgets/frosted_subpage_top_bar.dart';
import '../../../core/widgets/section_label.dart';
import '../../../core/widgets/squircle_inset_card.dart';
import '../../accounts/view_models/accounts_view_model.dart';
import '../view_models/sms_sync_coordinator.dart';
import 'widgets/pending_sms_edit_sheet.dart';
import 'widgets/sms_parsing_provenance_badge.dart';

/// Screen for reviewing, editing, confirming, dismissing, and retrying parsed
/// pending bank SMS transactions.
class PendingSmsReviewView extends StatefulWidget {
  /// Creates a [PendingSmsReviewView].
  const PendingSmsReviewView({
    super.key,
    required this.coordinator,
    required this.accountsViewModel,
    this.initialTransactionId,
    this.onOpenSettings,
  });

  /// Coordinator managing pending SMS queue, settings, and confirmations.
  final SmsSyncCoordinator coordinator;

  /// Accounts provider used to resolve and select target Dhare accounts.
  final AccountsViewModel accountsViewModel;

  /// Optional pending transaction ID highlighted on arrival from a notification.
  final String? initialTransactionId;

  /// Optional callback to navigate to SMS Sync Settings.
  final VoidCallback? onOpenSettings;

  @override
  State<PendingSmsReviewView> createState() => _PendingSmsReviewViewState();
}

class _PendingSmsReviewViewState extends State<PendingSmsReviewView> {
  Future<void> _openEditSheet(PendingSmsTransaction item) async {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final PendingSmsEditResult? result =
        await showModalBottomSheet<PendingSmsEditResult>(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          backgroundColor: colorScheme.surfaceContainerHigh,
          shape: AppShapes.topSquircle(24),
          builder: (BuildContext context) => PendingSmsEditSheet(
            pending: item,
            accounts: widget.accountsViewModel.accounts,
            mappings: widget.coordinator.mappings,
          ),
        );

    if (!mounted || result == null) {
      return;
    }

    if (result.action == PendingSmsEditAction.dismiss) {
      await _dismissItem(item);
      return;
    }

    final Account? account = result.account;
    final TransactionDirection? direction = result.transactionType;
    final int? amountMinor = result.amountMinor;
    final TransactionCategory? category = result.category;
    final String? description = result.description;
    final DateTime? occurredAt = result.occurredAt;
    if ((account == null && !result.useMonitoredBankDestination) ||
        direction == null ||
        amountMinor == null ||
        category == null ||
        description == null ||
        occurredAt == null) {
      return;
    }

    final bool confirmed = await widget.coordinator.confirmPendingTransaction(
      pending: item,
      account: account,
      transactionType: direction,
      amountMinor: amountMinor,
      description: description,
      category: category,
      categoryName: result.categoryName,
      occurredAt: occurredAt,
    );
    if (!mounted) {
      return;
    }
    final String destinationName =
        account?.name ?? result.destinationLabel ?? item.bankName;
    _showOutcomeMessage(
      success: confirmed,
      successMessage: 'Transaction recorded to $destinationName.',
      failureFallback:
          widget.coordinator.errorMessage ?? 'Could not confirm transaction.',
    );
  }

  Future<void> _quickConfirm(
    PendingSmsTransaction item,
    SmsReviewAccountResolution resolution,
  ) async {
    final TransactionDirection direction = item.transactionType == 'credit'
        ? TransactionDirection.credit
        : TransactionDirection.debit;
    final bool confirmed = await widget.coordinator.confirmPendingTransaction(
      pending: item,
      account: resolution.account,
      transactionType: direction,
      amountMinor: item.amountMinor,
      description: item.description,
      category: SmartCategorizer.legacyCategoryForName(item.categoryName),
      categoryName: item.categoryName,
      occurredAt: item.occurredAt,
    );
    if (!mounted) {
      return;
    }
    final String destinationName =
        resolution.account?.name ?? resolution.displayLabel ?? item.bankName;
    _showOutcomeMessage(
      success: confirmed,
      successMessage: 'Transaction recorded to $destinationName.',
      failureFallback:
          widget.coordinator.errorMessage ?? 'Could not confirm transaction.',
    );
  }

  Future<void> _dismissItem(PendingSmsTransaction item) async {
    final bool dismissed = await widget.coordinator.dismissPendingTransaction(
      item.id,
    );
    if (!mounted) {
      return;
    }
    _showOutcomeMessage(
      success: dismissed,
      successMessage: 'Pending SMS dismissed.',
      failureFallback:
          widget.coordinator.errorMessage ?? 'Could not dismiss pending SMS.',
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

  Future<void> _retryRejectedQueue({int? queueId}) async {
    final int retried = await widget.coordinator.retryRejectedQueueItems(
      queueId: queueId,
    );
    if (!mounted) {
      return;
    }
    if (retried > 0) {
      final int stillRejected =
          widget.coordinator.queueDiagnostics.rejectedIncomingCount;
      _showSnack(
        stillRejected > 0
            ? 'Rechecked $retried notification(s). $stillRejected still held.'
            : 'Rechecked $retried held notification(s).',
      );
    } else if (widget.coordinator.errorMessage != null) {
      _showSnack(widget.coordinator.errorMessage!, isError: true);
    } else {
      _showSnack('No held notifications to recheck.');
    }
  }

  Future<void> _dismissRejectedItem(RejectedIncomingQueueItem item) async {
    final bool dismissed = await widget.coordinator.dismissRejectedQueueItem(
      item.queueId,
    );
    if (!mounted) {
      return;
    }
    _showOutcomeMessage(
      success: dismissed,
      successMessage: 'Held notification dismissed.',
      failureFallback:
          widget.coordinator.errorMessage ??
          'Could not dismiss held notification.',
    );
  }

  void _showOutcomeMessage({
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
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: isError ? AppColors.darkError : null,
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
                final List<PendingSmsTransaction> pending =
                    widget.coordinator.pendingTransactions;
                final List<Account> accounts =
                    widget.accountsViewModel.accounts;
                final int failedCount =
                    widget.coordinator.queueDiagnostics.failedIncomingCount +
                    widget.coordinator.queueDiagnostics.failedActionCount;
                final int rejectedCount =
                    widget.coordinator.queueDiagnostics.rejectedIncomingCount;
                final List<RejectedIncomingQueueItem> rejectedItems =
                    widget.coordinator.queueDiagnostics.rejectedIncomingItems;

                final Widget topBar = FrostedSubpageTopBar(
                  title: 'Pending SMS Review',
                  trailing: _TopBarActions(
                    onOpenSettings: widget.onOpenSettings,
                    onRefresh: widget.coordinator.isSyncing
                        ? null
                        : () => widget.coordinator.refresh(),
                  ),
                );

                if (widget.coordinator.isLoading && pending.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.md,
                      12,
                      AppSpacing.md,
                      AppSpacing.lg,
                    ),
                    child: Column(
                      children: [
                        topBar,
                        const Expanded(
                          child: Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                CircularProgressIndicator(),
                                SizedBox(height: AppSpacing.md),
                                Text('Loading pending SMS transactions...'),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }

                return CustomScrollView(
                  slivers: [
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.md,
                        12,
                        AppSpacing.md,
                        AppSpacing.sm,
                      ),
                      sliver: SliverToBoxAdapter(child: topBar),
                    ),
                    if (widget.coordinator.isSyncing ||
                        widget.coordinator.isSaving)
                      const SliverPadding(
                        padding: EdgeInsets.symmetric(
                          horizontal: AppSpacing.md,
                        ),
                        sliver: SliverToBoxAdapter(
                          child: ClipRRect(
                            borderRadius: BorderRadius.all(
                              Radius.circular(999),
                            ),
                            child: LinearProgressIndicator(minHeight: 3),
                          ),
                        ),
                      ),
                    if (widget.coordinator.errorMessage != null)
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.md,
                          AppSpacing.md,
                          AppSpacing.md,
                          0,
                        ),
                        sliver: SliverToBoxAdapter(
                          child: _ErrorBannerCard(
                            message: widget.coordinator.errorMessage!,
                            onRetry: widget.coordinator.refresh,
                            onDismiss: widget.coordinator.clearError,
                          ),
                        ),
                      ),
                    if (failedCount > 0)
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.md,
                          AppSpacing.md,
                          AppSpacing.md,
                          0,
                        ),
                        sliver: SliverToBoxAdapter(
                          child: _RetryQueueBanner(
                            failedCount: failedCount,
                            onRetry: _retryFailedQueue,
                          ),
                        ),
                      ),
                    if (rejectedCount > 0)
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.md,
                          AppSpacing.md,
                          AppSpacing.md,
                          0,
                        ),
                        sliver: SliverToBoxAdapter(
                          child: _RejectedNotificationsBanner(
                            rejectedCount: rejectedCount,
                            items: rejectedItems,
                            isBusy:
                                widget.coordinator.isSyncing ||
                                widget.coordinator.isSaving,
                            onRetryAll: () => _retryRejectedQueue(),
                            onRetryItem: (RejectedIncomingQueueItem item) =>
                                _retryRejectedQueue(queueId: item.queueId),
                            onDismissItem: _dismissRejectedItem,
                          ),
                        ),
                      ),
                    if (pending.isEmpty)
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: _EmptyReviewState(
                          onSyncNow: widget.coordinator.refresh,
                          onOpenSettings: widget.onOpenSettings,
                          textTheme: textTheme,
                          colorScheme: colorScheme,
                        ),
                      )
                    else ...[
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.md,
                          AppSpacing.md,
                          AppSpacing.md,
                          10,
                        ),
                        sliver: SliverToBoxAdapter(
                          child: SectionLabel(
                            title: 'AWAITING REVIEW (${pending.length})',
                          ),
                        ),
                      ),
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.md,
                          0,
                          AppSpacing.md,
                          AppSpacing.xl,
                        ),
                        sliver: SliverList.separated(
                          itemCount: pending.length,
                          separatorBuilder: (_, int _) =>
                              const SizedBox(height: 12),
                          itemBuilder: (BuildContext context, int index) {
                            final PendingSmsTransaction item = pending[index];
                            return _PendingSmsReviewCard(
                              item: item,
                              accounts: accounts,
                              mappings: widget.coordinator.mappings,
                              isHighlighted:
                                  widget.initialTransactionId == item.id ||
                                  widget.initialTransactionId ==
                                      'txn_${item.id}',
                              isBusy: widget.coordinator.isSaving,
                              onEdit: () => _openEditSheet(item),
                              onDismiss: () => _dismissItem(item),
                              onQuickConfirm: (
                                SmsReviewAccountResolution resolution,
                              ) => _quickConfirm(item, resolution),
                            );
                          },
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

class _TopBarActions extends StatelessWidget {
  const _TopBarActions({required this.onOpenSettings, required this.onRefresh});

  final VoidCallback? onOpenSettings;
  final VoidCallback? onRefresh;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (onOpenSettings != null) ...[
          _FrostedIconButton(
            icon: Icons.tune_rounded,
            tooltip: 'SMS Sync Settings',
            onPressed: onOpenSettings,
          ),
          const SizedBox(width: AppSpacing.sm),
        ],
        _FrostedIconButton(
          icon: Icons.refresh_rounded,
          tooltip: 'Sync Pending Queue',
          onPressed: onRefresh,
        ),
      ],
    );
  }
}

class _FrostedIconButton extends StatelessWidget {
  const _FrostedIconButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;

    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.white.withValues(alpha: 0.07),
        shape: CircleBorder(
          side: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: SizedBox(
            width: 40,
            height: 40,
            child: Icon(
              icon,
              size: 20,
              color: onPressed == null
                  ? colorScheme.onSurfaceVariant.withValues(alpha: 0.5)
                  : colorScheme.onSurface,
            ),
          ),
        ),
      ),
    );
  }
}

class _PendingSmsReviewCard extends StatelessWidget {
  const _PendingSmsReviewCard({
    required this.item,
    required this.accounts,
    required this.mappings,
    required this.isHighlighted,
    required this.isBusy,
    required this.onEdit,
    required this.onDismiss,
    required this.onQuickConfirm,
  });

  static final DateFormat _dateFormat = DateFormat('dd MMM yyyy · hh:mm a');

  final PendingSmsTransaction item;
  final List<Account> accounts;
  final List<SmsAccountMapping> mappings;
  final bool isHighlighted;
  final bool isBusy;
  final VoidCallback onEdit;
  final VoidCallback onDismiss;
  final void Function(SmsReviewAccountResolution resolution) onQuickConfirm;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final Currency? pendingCurrency = Currency.tryFromToken(item.currency);
    final SmsReviewAccountResolution resolution =
        SmsAccountMatcher.resolveReviewAccountDestination(
          pending: item,
          accounts: accounts,
          mappings: mappings,
        );
    final bool hasCurrencyMismatchWarning =
        pendingCurrency == null ||
        resolution.status == SmsReviewAccountStatus.currencyMismatch ||
        (!resolution.canConfirm &&
            item.validationWarnings.any(
              (String w) => w.toLowerCase().contains('currency'),
            ));
    final bool hasNoBankAccount =
        !resolution.canConfirm &&
        resolution.status == SmsReviewAccountStatus.noMatchingAccount;
    final bool needsManualAccountChoice =
        !resolution.canConfirm &&
        resolution.status == SmsReviewAccountStatus.ambiguousMultipleAccounts;

    final bool isCredit = item.transactionType == 'credit';
    final String amountText = pendingCurrency != null
        ? MoneyFormatter.formatWithCodeMinor(
            item.amountMinor,
            pendingCurrency,
            alwaysShowDecimals: true,
          )
        : '${item.currency} ${item.amountMinor}';

    // Manual confirmation eligibility in Review First is strictly separate
    // from background Quick Accept / Auto-Sync: valid unverified candidates
    // CAN be explicitly confirmed here once an eligible bank account or
    // monitored-bank destination is resolved.
    final bool canManualConfirm =
        !isBusy &&
        resolution.canConfirm &&
        item.validationErrors.isEmpty &&
        !item.isPossibleDuplicate;

    return SquircleInsetCard(
      radius: 20,
      borderColor: isHighlighted ? AppColors.lime : null,
      borderWidth: isHighlighted ? 1.5 : 1,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.bankName,
                        style: textTheme.labelLarge?.copyWith(
                          color: AppColors.lime,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        item.description,
                        style: textTheme.titleMedium?.copyWith(
                          color: colorScheme.onSurface,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '${isCredit ? '+' : '-'}$amountText',
                      style: textTheme.titleMedium?.copyWith(
                        color: isCredit
                            ? AppColors.skyBlue
                            : colorScheme.onSurface,
                        fontWeight: FontWeight.w800,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isCredit ? 'Credit' : 'Debit',
                      style: textTheme.labelSmall?.copyWith(
                        color: isCredit
                            ? AppColors.skyBlue
                            : colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (!isCredit && item.categoryName != null) ...[
                      const SizedBox(height: 4),
                      DecoratedBox(
                        decoration: ShapeDecoration(
                          color: AppColors.lime.withValues(alpha: 0.14),
                          shape: AppShapes.squircle(
                            8,
                            side: BorderSide(
                              color: AppColors.lime.withValues(alpha: 0.35),
                            ),
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          child: Text(
                            item.categoryName!,
                            style: textTheme.labelSmall?.copyWith(
                              color: AppColors.lime,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: SmsParsingProvenanceBadge(
                parsingSource: item.parsingSource,
                templateId: item.templateId,
                templateVersion: item.templateVersion,
                isPendingReview: true,
              ),
            ),
            Text(
              '${_dateFormat.format(item.occurredAt)} · Sender: ${item.sender}'
              '${item.accountReference != null ? ' · A/C ${item.accountReference}' : ''}',
              style: textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              resolution.displayLabel != null
                  ? 'Matched account: ${resolution.displayLabel}'
                  : 'Matched account: None selected yet',
              style: textTheme.bodySmall?.copyWith(
                color: resolution.canConfirm
                    ? colorScheme.onSurface
                    : colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (item.availableBalanceMinor != null &&
                pendingCurrency != null) ...[
              const SizedBox(height: 4),
              Text(
                'Informational SMS balance: '
                '${MoneyFormatter.formatWithCodeMinor(item.availableBalanceMinor!, pendingCurrency, alwaysShowDecimals: true)}',
                style: textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
            if (item.isPossibleDuplicate) ...[
              const SizedBox(height: AppSpacing.sm),
              const _InlineWarningBox(
                icon: Icons.warning_amber_rounded,
                title: 'Possible Duplicate',
                body: 'Matches a recent pending or recorded transaction within 5 minutes.',
                color: Color(0xFFFBBF24),
              ),
            ],
            if (hasCurrencyMismatchWarning) ...[
              const SizedBox(height: AppSpacing.sm),
              _InlineWarningBox(
                icon: Icons.currency_exchange_rounded,
                title: 'Currency Mismatch',
                body:
                    resolution.warningMessage ??
                    'No ${item.bankName} (${item.currency}) account matches this SMS currency.',
                color: AppColors.darkError,
              ),
            ] else if (hasNoBankAccount) ...[
              const SizedBox(height: AppSpacing.sm),
              _InlineWarningBox(
                icon: Icons.account_balance_outlined,
                title: 'No Matching ${item.bankName} Account',
                body:
                    resolution.warningMessage ??
                    'Configure ${item.bankName} under SMS Sync → Monitored Banks before confirming.',
                color: AppColors.darkError,
              ),
            ] else if (needsManualAccountChoice) ...[
              const SizedBox(height: AppSpacing.sm),
              _InlineWarningBox(
                icon: Icons.account_balance_wallet_outlined,
                title: 'Account Selection Required',
                body:
                    resolution.warningMessage ??
                    'Multiple ${item.bankName} (${item.currency}) accounts found. Configure a monitored bank rule to resolve the destination.',
                color: const Color(0xFFFBBF24),
              ),
            ],
            for (final String error in item.validationErrors) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(
                '• $error',
                style: textTheme.bodySmall?.copyWith(
                  color: AppColors.darkError,
                ),
              ),
            ],
            for (final String warning in item.validationWarnings)
              if (warning != SmsSyncProcessor.unverifiedSenderReviewWarning &&
                  !warning.toLowerCase().contains('duplicate') &&
                  !warning.toLowerCase().contains('currency')) ...[
                const SizedBox(height: AppSpacing.xs),
                Text(
                  '• $warning',
                  style: textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            const SizedBox(height: AppSpacing.md),
            Align(
              alignment: Alignment.centerRight,
              child: Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  TextButton(
                    onPressed: isBusy ? null : onDismiss,
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.darkError,
                      minimumSize: const Size(0, AppSizes.tapTarget),
                      shape: AppShapes.squircle(14),
                    ),
                    child: const Text('Dismiss'),
                  ),
                  OutlinedButton(
                    onPressed: isBusy ? null : onEdit,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: colorScheme.onSurface,
                      side: BorderSide(
                        color: Colors.white.withValues(alpha: 0.14),
                      ),
                      minimumSize: const Size(0, AppSizes.tapTarget),
                      shape: AppShapes.squircle(14),
                    ),
                    child: const Text('Edit'),
                  ),
                  FilledButton(
                    onPressed: canManualConfirm
                        ? () => onQuickConfirm(resolution)
                        : null,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.lime,
                      foregroundColor: AppColors.onLime,
                      minimumSize: const Size(0, AppSizes.tapTarget),
                      shape: AppShapes.squircle(14),
                    ),
                    child: const Text('Confirm'),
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

class _InlineWarningBox extends StatelessWidget {
  const _InlineWarningBox({
    required this.icon,
    required this.title,
    required this.body,
    required this.color,
  });

  final IconData icon;
  final String title;
  final String body;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final TextTheme textTheme = Theme.of(context).textTheme;
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: color.withValues(alpha: 0.12),
        shape: AppShapes.squircle(
          14,
          side: BorderSide(color: color.withValues(alpha: 0.55)),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color, size: 18),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: textTheme.labelMedium?.copyWith(
                      color: color,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    body,
                    style: textTheme.bodySmall?.copyWith(color: color),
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

class _ErrorBannerCard extends StatelessWidget {
  const _ErrorBannerCard({
    required this.message,
    required this.onRetry,
    required this.onDismiss,
  });

  final String message;
  final VoidCallback onRetry;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final TextTheme textTheme = Theme.of(context).textTheme;
    return SquircleInsetCard(
      radius: 16,
      color: AppColors.darkError.withValues(alpha: 0.12),
      borderColor: AppColors.darkError.withValues(alpha: 0.65),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            const Icon(Icons.error_outline_rounded, color: AppColors.darkError),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                message,
                style: textTheme.bodySmall?.copyWith(
                  color: AppColors.darkError,
                ),
              ),
            ),
            TextButton(
              onPressed: onRetry,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.darkError,
                minimumSize: const Size(0, AppSizes.tapTarget),
                shape: AppShapes.squircle(12),
              ),
              child: const Text('Retry'),
            ),
            IconButton(
              onPressed: onDismiss,
              constraints: const BoxConstraints(
                minWidth: AppSizes.tapTarget,
                minHeight: AppSizes.tapTarget,
              ),
              icon: const Icon(
                Icons.close_rounded,
                size: 18,
                color: AppColors.darkError,
              ),
              tooltip: 'Dismiss error',
            ),
          ],
        ),
      ),
    );
  }
}

class _RetryQueueBanner extends StatelessWidget {
  const _RetryQueueBanner({required this.failedCount, required this.onRetry});

  final int failedCount;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final TextTheme textTheme = Theme.of(context).textTheme;
    const Color amber = Color(0xFFFBBF24);
    return SquircleInsetCard(
      radius: 16,
      color: amber.withValues(alpha: 0.10),
      borderColor: amber.withValues(alpha: 0.55),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            const Icon(Icons.sync_problem_rounded, color: amber),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                '$failedCount SMS queue item(s) failed previously and can be retried.',
                style: textTheme.bodySmall?.copyWith(color: amber),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            FilledButton.tonal(
              onPressed: onRetry,
              style: FilledButton.styleFrom(
                backgroundColor: amber.withValues(alpha: 0.18),
                foregroundColor: amber,
                minimumSize: const Size(0, AppSizes.tapTarget),
                shape: AppShapes.squircle(12),
              ),
              child: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}

class _RejectedNotificationsBanner extends StatelessWidget {
  const _RejectedNotificationsBanner({
    required this.rejectedCount,
    required this.items,
    required this.isBusy,
    required this.onRetryAll,
    required this.onRetryItem,
    required this.onDismissItem,
  });

  static final DateFormat _shortDate = DateFormat('dd MMM · hh:mm a');

  final int rejectedCount;
  final List<RejectedIncomingQueueItem> items;
  final bool isBusy;
  final VoidCallback onRetryAll;
  final ValueChanged<RejectedIncomingQueueItem> onRetryItem;
  final ValueChanged<RejectedIncomingQueueItem> onDismissItem;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    const Color accent = AppColors.skyBlue;

    return SquircleInsetCard(
      radius: 16,
      color: accent.withValues(alpha: 0.08),
      borderColor: accent.withValues(alpha: 0.38),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.shield_outlined, color: accent, size: 20),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$rejectedCount Held Notification${rejectedCount == 1 ? '' : 's'}',
                        style: textTheme.titleSmall?.copyWith(
                          color: colorScheme.onSurface,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Retained safely on device without importing. Message details are hidden for privacy.',
                        style: textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                if (items.length > 1) ...[
                  const SizedBox(width: AppSpacing.sm),
                  FilledButton.tonal(
                    onPressed: isBusy ? null : onRetryAll,
                    style: FilledButton.styleFrom(
                      backgroundColor: accent.withValues(alpha: 0.16),
                      foregroundColor: accent,
                      minimumSize: const Size(0, AppSizes.tapTarget),
                      shape: AppShapes.squircle(12),
                    ),
                    child: const Text('Retry All'),
                  ),
                ],
              ],
            ),
            for (final RejectedIncomingQueueItem item in items) ...[
              const SizedBox(height: 10),
              Divider(height: 1, color: Colors.white.withValues(alpha: 0.08)),
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.sender.isEmpty ? 'Unknown sender' : item.sender,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.labelLarge?.copyWith(
                            color: colorScheme.onSurface,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${item.rejectionReason.userLabel} · ${_shortDate.format(item.createdAt)}',
                          style: textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: isBusy ? null : () => onDismissItem(item),
                    style: TextButton.styleFrom(
                      foregroundColor: colorScheme.onSurfaceVariant,
                      minimumSize: const Size(0, AppSizes.tapTarget),
                      shape: AppShapes.squircle(12),
                    ),
                    child: const Text('Dismiss'),
                  ),
                  const SizedBox(width: 4),
                  FilledButton.tonal(
                    onPressed: isBusy ? null : () => onRetryItem(item),
                    style: FilledButton.styleFrom(
                      backgroundColor: accent.withValues(alpha: 0.16),
                      foregroundColor: accent,
                      minimumSize: const Size(0, AppSizes.tapTarget),
                      shape: AppShapes.squircle(12),
                    ),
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

class _EmptyReviewState extends StatelessWidget {
  const _EmptyReviewState({
    required this.onSyncNow,
    this.onOpenSettings,
    required this.textTheme,
    required this.colorScheme,
  });

  final VoidCallback onSyncNow;
  final VoidCallback? onOpenSettings;
  final TextTheme textTheme;
  final ColorScheme colorScheme;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: SquircleInsetCard(
          radius: 20,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DecoratedBox(
                  decoration: ShapeDecoration(
                    color: AppColors.lime.withValues(alpha: 0.12),
                    shape: AppShapes.squircle(16),
                  ),
                  child: const SizedBox(
                    width: 56,
                    height: 56,
                    child: Icon(
                      Icons.mark_email_read_outlined,
                      size: 28,
                      color: AppColors.lime,
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  'No pending SMS transactions',
                  style: textTheme.titleMedium?.copyWith(
                    color: colorScheme.onSurface,
                    fontWeight: FontWeight.w700,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Incoming bank SMS notifications awaiting your review will appear here.',
                  style: textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSpacing.lg),
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  alignment: WrapAlignment.center,
                  children: [
                    FilledButton.icon(
                      onPressed: onSyncNow,
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.lime,
                        foregroundColor: AppColors.onLime,
                        minimumSize: const Size(0, AppSizes.tapTarget),
                        shape: AppShapes.squircle(14),
                      ),
                      icon: const Icon(Icons.sync_rounded, size: 18),
                      label: const Text('Sync Now'),
                    ),
                    if (onOpenSettings != null)
                      OutlinedButton.icon(
                        onPressed: onOpenSettings,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: colorScheme.onSurface,
                          side: BorderSide(
                            color: Colors.white.withValues(alpha: 0.14),
                          ),
                          minimumSize: const Size(0, AppSizes.tapTarget),
                          shape: AppShapes.squircle(14),
                        ),
                        icon: const Icon(Icons.tune_rounded, size: 18),
                        label: const Text('SMS Sync Settings'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
