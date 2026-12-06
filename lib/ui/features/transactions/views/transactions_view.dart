import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/account.dart';
import '../../../../domain/models/dashboard_transaction.dart';
import '../../../../domain/models/transaction_record.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/transaction_list_tile.dart';
import '../../accounts/view_models/accounts_view_model.dart';
import '../view_models/transactions_view_model.dart';
import 'widgets/transaction_form_sheet.dart';

/// Full ledger screen displaying persisted transactions with account and
/// category filtering plus add, edit, and delete flows.
class TransactionsView extends StatelessWidget {
  /// Creates a [TransactionsView].
  const TransactionsView({
    super.key,
    required this.transactionsViewModel,
    required this.accountsViewModel,
  });

  /// ViewModel backing the transaction list and mutations.
  final TransactionsViewModel transactionsViewModel;

  /// ViewModel supplying available accounts and live account balances.
  final AccountsViewModel accountsViewModel;

  Future<void> _openAddTransactionSheet(BuildContext context) async {
    final TransactionFormResult? result = await _showTransactionSheet(context);
    if (!context.mounted || result == null) {
      return;
    }

    final bool saved = await transactionsViewModel.addTransaction(
      account: result.account,
      transactionType: result.transactionType,
      amountMinor: result.amountMinor,
      description: result.description,
      category: result.category,
      occurredAt: result.occurredAt,
    );
    if (!context.mounted) {
      return;
    }
    if (!saved) {
      _showMutationErrorIfPresent(context);
    }
  }

  Future<void> _openEditTransactionSheet(
    BuildContext context,
    TransactionRecord transaction,
  ) async {
    final TransactionFormResult? result = await _showTransactionSheet(
      context,
      initialTransaction: transaction,
    );
    if (!context.mounted || result == null) {
      return;
    }

    final bool updated = await transactionsViewModel.editTransaction(
      original: transaction,
      account: result.account,
      transactionType: result.transactionType,
      amountMinor: result.amountMinor,
      description: result.description,
      category: result.category,
      occurredAt: result.occurredAt,
    );
    if (!context.mounted) {
      return;
    }
    if (!updated) {
      _showMutationErrorIfPresent(context);
    }
  }

  Future<TransactionFormResult?> _showTransactionSheet(
    BuildContext context, {
    TransactionRecord? initialTransaction,
  }) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    return showModalBottomSheet<TransactionFormResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: colorScheme.surfaceContainerHigh,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (BuildContext sheetContext) => TransactionFormSheet(
        accounts: accountsViewModel.accounts,
        initialTransaction: initialTransaction,
      ),
    );
  }

  Future<void> _confirmDeleteTransaction(
    BuildContext context,
    TransactionRecord transaction,
  ) async {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          backgroundColor: colorScheme.surfaceContainerHigh,
          title: const Text('Delete transaction?'),
          content: Text(
            'Remove "${transaction.description}"? Your account balance will be adjusted automatically.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              style: FilledButton.styleFrom(
                backgroundColor: colorScheme.error,
                foregroundColor: colorScheme.onError,
              ),
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );

    if (!(confirmed ?? false) || !context.mounted) {
      return;
    }

    final bool deleted = await transactionsViewModel.deleteTransaction(
      transaction.id,
    );
    if (!context.mounted) {
      return;
    }
    if (!deleted) {
      _showMutationErrorIfPresent(context);
    }
  }

  void _showMutationErrorIfPresent(BuildContext context) {
    final String? message = transactionsViewModel.mutationErrorMessage;
    if (message == null) {
      return;
    }
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
    transactionsViewModel.clearMutationError();
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final Listenable combined = Listenable.merge([
      transactionsViewModel,
      accountsViewModel,
    ]);

    return Scaffold(
      body: SafeArea(
        child: ListenableBuilder(
          listenable: combined,
          builder: (BuildContext context, Widget? child) {
            final List<Account> accounts = accountsViewModel.accounts;
            final List<TransactionRecord> visibleTransactions =
                transactionsViewModel.transactions;

            return CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  sliver: SliverToBoxAdapter(
                    child: _TransactionsHeader(
                      isSaving: transactionsViewModel.isSaving,
                      onAddPressed: () => _openAddTransactionSheet(context),
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.md,
                    0,
                    AppSpacing.md,
                    AppSpacing.sm,
                  ),
                  sliver: SliverToBoxAdapter(
                    child: _AccountFilterBar(
                      accounts: accounts,
                      selectedAccountId:
                          transactionsViewModel.selectedAccountId,
                      onSelectAccount: transactionsViewModel.setAccountFilter,
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.md,
                    0,
                    AppSpacing.md,
                    AppSpacing.md,
                  ),
                  sliver: SliverToBoxAdapter(
                    child: _CategoryFilterBar(
                      selectedCategory: transactionsViewModel.selectedCategory,
                      onSelectCategory: transactionsViewModel.setCategoryFilter,
                    ),
                  ),
                ),
                if (transactionsViewModel.isLoading)
                  const SliverPadding(
                    padding: EdgeInsets.all(AppSpacing.xl),
                    sliver: SliverToBoxAdapter(
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            CircularProgressIndicator(),
                            SizedBox(height: AppSpacing.sm),
                            Text('Loading transactions...'),
                          ],
                        ),
                      ),
                    ),
                  )
                else if (transactionsViewModel.errorMessage != null)
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                    ),
                    sliver: SliverToBoxAdapter(
                      child: _TransactionsErrorState(
                        message: transactionsViewModel.errorMessage!,
                        onRetry: transactionsViewModel.loadTransactions,
                      ),
                    ),
                  )
                else if (visibleTransactions.isEmpty)
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                    ),
                    sliver: SliverToBoxAdapter(
                      child: _TransactionsEmptyState(
                        hasFilteredEmpty:
                            transactionsViewModel.hasActiveFilters &&
                            transactionsViewModel.hasTransactions,
                        onClearFilters: transactionsViewModel.clearFilters,
                        onAddPressed: () => _openAddTransactionSheet(context),
                      ),
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                    ),
                    sliver: SliverList.separated(
                      itemCount: visibleTransactions.length,
                      separatorBuilder: (BuildContext context, int index) =>
                          Divider(
                            height: 1,
                            color: colorScheme.outlineVariant.withValues(
                              alpha: 0.6,
                            ),
                          ),
                      itemBuilder: (BuildContext context, int index) {
                        final TransactionRecord transaction =
                            visibleTransactions[index];
                        return TransactionListTile(
                          transaction: transaction,
                          onTap: () =>
                              _openEditTransactionSheet(context, transaction),
                          onDelete: () =>
                              _confirmDeleteTransaction(context, transaction),
                        );
                      },
                    ),
                  ),
                const SliverToBoxAdapter(
                  child: SizedBox(height: AppSpacing.lg),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _TransactionsHeader extends StatelessWidget {
  const _TransactionsHeader({
    required this.isSaving,
    required this.onAddPressed,
  });

  final bool isSaving;
  final VoidCallback onAddPressed;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Row(
      children: [
        Material(
          color: colorScheme.surfaceContainerHigh,
          shape: RoundedRectangleBorder(
            borderRadius: const BorderRadius.all(Radius.circular(12)),
            side: BorderSide(color: colorScheme.outlineVariant),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => Navigator.of(context).maybePop(),
            child: SizedBox(
              width: 40,
              height: 40,
              child: Icon(Icons.chevron_left, color: colorScheme.onSurface),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            'Transaction History',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textTheme.titleLarge?.copyWith(
              color: colorScheme.onSurface,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Material(
          color: colorScheme.secondaryContainer,
          shape: RoundedRectangleBorder(
            borderRadius: const BorderRadius.all(Radius.circular(12)),
            side: BorderSide(color: colorScheme.primary, width: 1.5),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: isSaving ? null : onAddPressed,
            child: Tooltip(
              message: 'Add transaction',
              child: SizedBox(
                width: 40,
                height: 40,
                child: Icon(Icons.add, color: colorScheme.primary),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _AccountFilterBar extends StatelessWidget {
  const _AccountFilterBar({
    required this.accounts,
    required this.selectedAccountId,
    required this.onSelectAccount,
  });

  final List<Account> accounts;
  final String? selectedAccountId;
  final ValueChanged<String?> onSelectAccount;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _FilterPillChip(
            label: 'All Accounts',
            selected: selectedAccountId == null,
            onTap: () => onSelectAccount(null),
          ),
          for (final Account account in accounts) ...[
            const SizedBox(width: AppSpacing.sm),
            _FilterPillChip(
              label: account.name,
              selected: selectedAccountId == account.id,
              onTap: () => onSelectAccount(account.id),
            ),
          ],
        ],
      ),
    );
  }
}

class _CategoryFilterBar extends StatelessWidget {
  const _CategoryFilterBar({
    required this.selectedCategory,
    required this.onSelectCategory,
  });

  final TransactionCategory? selectedCategory;
  final ValueChanged<TransactionCategory?> onSelectCategory;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _FilterPillChip(
            label: 'All Categories',
            selected: selectedCategory == null,
            onTap: () => onSelectCategory(null),
          ),
          for (final TransactionCategory category
              in TransactionCategory.values) ...[
            const SizedBox(width: AppSpacing.sm),
            _FilterPillChip(
              label: category.label,
              icon: category.icon,
              selected: selectedCategory == category,
              onTap: () => onSelectCategory(category),
            ),
          ],
        ],
      ),
    );
  }
}

class _FilterPillChip extends StatelessWidget {
  const _FilterPillChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return GestureDetector(
      onTap: onTap,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: selected
              ? colorScheme.primary
              : colorScheme.surfaceContainerHigh,
          borderRadius: const BorderRadius.all(Radius.circular(14)),
          border: Border.all(
            color: selected ? colorScheme.primary : colorScheme.outlineVariant,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(
                  icon,
                  size: 16,
                  color: selected
                      ? colorScheme.onPrimary
                      : colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                style: textTheme.labelMedium?.copyWith(
                  color: selected
                      ? colorScheme.onPrimary
                      : colorScheme.onSurfaceVariant,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TransactionsErrorState extends StatelessWidget {
  const _TransactionsErrorState({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHigh,
        borderRadius: const BorderRadius.all(Radius.circular(AppSpacing.md)),
        border: Border.all(color: colorScheme.error.withValues(alpha: 0.45)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.error_outline_rounded, color: colorScheme.error),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    message,
                    style: textTheme.bodyMedium?.copyWith(
                      color: colorScheme.onSurface,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            FilledButton.tonal(onPressed: onRetry, child: const Text('Retry')),
          ],
        ),
      ),
    );
  }
}

class _TransactionsEmptyState extends StatelessWidget {
  const _TransactionsEmptyState({
    required this.hasFilteredEmpty,
    required this.onClearFilters,
    required this.onAddPressed,
  });

  final bool hasFilteredEmpty;
  final VoidCallback onClearFilters;
  final VoidCallback onAddPressed;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHigh,
        borderRadius: const BorderRadius.all(Radius.circular(AppSpacing.md)),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          children: [
            Icon(
              Icons.receipt_long_outlined,
              size: 36,
              color: colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              hasFilteredEmpty
                  ? 'No matching transactions'
                  : 'No transactions yet',
              textAlign: TextAlign.center,
              style: textTheme.titleMedium?.copyWith(
                color: colorScheme.onSurface,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              hasFilteredEmpty
                  ? 'Clear or adjust your account and category filters to view all activity.'
                  : 'Tap + to add your first manual transaction.',
              textAlign: TextAlign.center,
              style: textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            if (hasFilteredEmpty)
              FilledButton.tonal(
                onPressed: onClearFilters,
                child: const Text('Clear filters'),
              )
            else
              FilledButton.icon(
                onPressed: onAddPressed,
                icon: const Icon(Icons.add),
                label: const Text('Add Transaction'),
                style: FilledButton.styleFrom(
                  backgroundColor: colorScheme.primary,
                  foregroundColor: colorScheme.onPrimary,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
