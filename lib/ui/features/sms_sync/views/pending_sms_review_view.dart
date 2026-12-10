import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/account.dart';
import '../../../../domain/models/currency.dart';
import '../../../../domain/models/dashboard_transaction.dart';
import '../../../../domain/models/pending_sms_transaction.dart';
import '../../../../domain/models/transaction_record.dart';
import '../../../core/formatters/money_formatter.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/atmospheric_lime_glow.dart';
import '../../accounts/view_models/accounts_view_model.dart';
import '../view_models/sms_sync_coordinator.dart';
import 'widgets/pending_sms_edit_sheet.dart';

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
          backgroundColor: colorScheme.surfaceContainerHigh,
          shape: AppShapes.topSquircle(24),
          builder: (BuildContext context) => PendingSmsEditSheet(
            pending: item,
            accounts: widget.accountsViewModel.accounts,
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
    if (account == null ||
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
      occurredAt: occurredAt,
    );
    if (!mounted) {
      return;
    }
    _showOutcomeMessage(
      success: confirmed,
      successMessage: 'Transaction recorded to ${account.name}.',
      failureFallback:
          widget.coordinator.errorMessage ?? 'Could not confirm transaction.',
    );
  }

  Future<void> _quickConfirm(
    PendingSmsTransaction item,
    Account account,
  ) async {
    final TransactionDirection direction = item.transactionType == 'credit'
        ? TransactionDirection.credit
        : TransactionDirection.debit;
    final bool confirmed = await widget.coordinator.confirmPendingTransaction(
      pending: item,
      account: account,
      transactionType: direction,
      amountMinor: item.amountMinor,
      description: item.description,
      category: TransactionCategory.bills,
      occurredAt: item.occurredAt,
    );
    if (!mounted) {
      return;
    }
    _showOutcomeMessage(
      success: confirmed,
      successMessage: 'Transaction recorded to ${account.name}.',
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
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: const Text('Pending SMS Review'),
        actions: [
          if (widget.onOpenSettings != null)
            IconButton(
              tooltip: 'SMS Sync Settings',
              onPressed: widget.onOpenSettings,
              icon: const Icon(Icons.tune_rounded),
            ),
          IconButton(
            tooltip: 'Sync Pending Queue',
            onPressed: widget.coordinator.isSyncing
                ? null
                : () => widget.coordinator.refresh(),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: Stack(
        children: [
          const AtmosphericLimeGlow(height: 240, alpha: 0.22),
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

                if (widget.coordinator.isLoading && pending.isEmpty) {
                  return const Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(),
                        SizedBox(height: AppSpacing.md),
                        Text('Loading pending SMS transactions...'),
                      ],
                    ),
                  );
                }

                return CustomScrollView(
                  slivers: [
                    if (widget.coordinator.isSyncing ||
                        widget.coordinator.isSaving)
                      const SliverToBoxAdapter(
                        child: LinearProgressIndicator(),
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
                    else
                      SliverPadding(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        sliver: SliverList.separated(
                          itemCount: pending.length,
                          separatorBuilder: (_, int _) =>
                              const SizedBox(height: 12),
                          itemBuilder: (BuildContext context, int index) {
                            final PendingSmsTransaction item = pending[index];
                            return _PendingSmsReviewCard(
                              item: item,
                              accounts: accounts,
                              isHighlighted:
                                  widget.initialTransactionId == item.id ||
                                  widget.initialTransactionId ==
                                      'txn_${item.id}',
                              isBusy: widget.coordinator.isSaving,
                              onEdit: () => _openEditSheet(item),
                              onDismiss: () => _dismissItem(item),
                              onQuickConfirm: (Account acc) =>
                                  _quickConfirm(item, acc),
                            );
                          },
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

class _PendingSmsReviewCard extends StatelessWidget {
  const _PendingSmsReviewCard({
    required this.item,
    required this.accounts,
    required this.isHighlighted,
    required this.isBusy,
    required this.onEdit,
    required this.onDismiss,
    required this.onQuickConfirm,
  });

  static final DateFormat _dateFormat = DateFormat('dd MMM yyyy · hh:mm a');

  final PendingSmsTransaction item;
  final List<Account> accounts;
  final bool isHighlighted;
  final bool isBusy;
  final VoidCallback onEdit;
  final VoidCallback onDismiss;
  final void Function(Account account) onQuickConfirm;

  Account? _resolveMatchedAccount() {
    final String? id = item.matchedAccountId;
    if (id == null) {
      return null;
    }
    for (final Account acc in accounts) {
      if (acc.id == id) {
        return acc;
      }
    }
    return null;
  }

  bool _hasAnyCompatibleAccount(Currency? pendingCurrency) {
    if (pendingCurrency == null) {
      return false;
    }
    return accounts.any((Account a) => a.currency == pendingCurrency);
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final Currency? pendingCurrency = Currency.tryFromToken(item.currency);
    final Account? matchedAccount = _resolveMatchedAccount();
    final bool matchedCompatible =
        matchedAccount != null &&
        pendingCurrency != null &&
        matchedAccount.currency == pendingCurrency;
    final bool hasCurrencyMismatchWarning =
        pendingCurrency == null ||
        !_hasAnyCompatibleAccount(pendingCurrency) ||
        (matchedAccount != null && !matchedCompatible) ||
        item.validationWarnings.any(
          (String w) => w.toLowerCase().contains('currency'),
        );

    final bool isCredit = item.transactionType == 'credit';
    final String amountText = pendingCurrency != null
        ? MoneyFormatter.formatWithCodeMinor(
            item.amountMinor,
            pendingCurrency,
            alwaysShowDecimals: true,
          )
        : '${item.currency} ${item.amountMinor}';

    final bool canQuickConfirm =
        !isBusy &&
        matchedCompatible &&
        item.validationErrors.isEmpty &&
        !item.isPossibleDuplicate;

    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.all(Radius.circular(AppSpacing.md)),
        side: BorderSide(
          color: isHighlighted
              ? colorScheme.primary
              : colorScheme.outlineVariant,
          width: isHighlighted ? 1.5 : 1,
        ),
      ),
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
                          color: colorScheme.primary,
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
                            ? const Color(0xFF4ADE80)
                            : colorScheme.onSurface,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isCredit ? 'Credit' : 'Debit',
                      style: textTheme.labelSmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              '${_dateFormat.format(item.occurredAt)} · Sender: ${item.sender}'
              '${item.accountReference != null ? ' · A/C ${item.accountReference}' : ''}',
              style: textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              matchedAccount != null
                  ? 'Matched account: ${matchedAccount.name} (${matchedAccount.currency.code})'
                  : 'Matched account: None selected yet',
              style: textTheme.bodySmall?.copyWith(
                color: matchedCompatible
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
                body: _hasAnyCompatibleAccount(pendingCurrency)
                    ? 'Review and choose a matching ${item.currency} account before confirming.'
                    : 'No ${item.currency} account available. Add or select a ${item.currency} account to confirm.',
                color: colorScheme.error,
              ),
            ],
            for (final String error in item.validationErrors) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(
                '• $error',
                style: textTheme.bodySmall?.copyWith(color: colorScheme.error),
              ),
            ],
            for (final String warning in item.validationWarnings)
              if (!warning.toLowerCase().contains('duplicate') &&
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
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              alignment: WrapAlignment.end,
              children: [
                TextButton(
                  onPressed: isBusy ? null : onDismiss,
                  style: TextButton.styleFrom(
                    foregroundColor: colorScheme.error,
                  ),
                  child: const Text('Dismiss'),
                ),
                OutlinedButton(
                  onPressed: isBusy ? null : onEdit,
                  child: const Text('Edit'),
                ),
                FilledButton(
                  onPressed: canQuickConfirm
                      ? () => onQuickConfirm(matchedAccount)
                      : null,
                  child: const Text('Confirm'),
                ),
              ],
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
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: const BorderRadius.all(Radius.circular(AppSpacing.sm)),
        border: Border.all(color: color.withValues(alpha: 0.65)),
      ),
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
                Text(body, style: textTheme.bodySmall?.copyWith(color: color)),
              ],
            ),
          ),
        ],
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
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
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
              child: Text(
                message,
                style: textTheme.bodySmall?.copyWith(color: colorScheme.error),
              ),
            ),
            TextButton(onPressed: onRetry, child: const Text('Retry')),
            IconButton(
              onPressed: onDismiss,
              icon: const Icon(Icons.close_rounded, size: 18),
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
    return Card(
      color: amber.withValues(alpha: 0.12),
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.all(Radius.circular(AppSpacing.md)),
        side: BorderSide(color: amber.withValues(alpha: 0.7)),
      ),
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
            FilledButton.tonal(onPressed: onRetry, child: const Text('Retry')),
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
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.mark_email_read_outlined,
              size: 48,
              color: colorScheme.primary,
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
                  icon: const Icon(Icons.sync_rounded, size: 18),
                  label: const Text('Sync Now'),
                ),
                if (onOpenSettings != null)
                  OutlinedButton.icon(
                    onPressed: onOpenSettings,
                    icon: const Icon(Icons.tune_rounded, size: 18),
                    label: const Text('SMS Sync Settings'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
