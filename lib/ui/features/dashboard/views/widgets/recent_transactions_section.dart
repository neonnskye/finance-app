import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../domain/models/currency.dart';
import '../../../../../domain/models/dashboard_transaction.dart';
import '../../../../../domain/models/transaction_record.dart';
import '../../../../core/formatters/money_formatter.dart';
import '../../../../core/theme/app_theme.dart';

class RecentTransactionsSection extends StatelessWidget {
  const RecentTransactionsSection({
    super.key,
    required this.selectedCategory,
    required this.transactions,
    required this.onSelectCategory,
    this.isFilteringByCategory = false,
    this.hasAnyTransactions = false,
    this.isLoading = false,
    this.errorMessage,
    this.onRetry,
  });

  final TransactionCategory selectedCategory;
  final bool isFilteringByCategory;
  final List<TransactionRecord> transactions;
  final bool hasAnyTransactions;
  final bool isLoading;
  final String? errorMessage;
  final ValueChanged<TransactionCategory> onSelectCategory;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Recent Categorized Transactions',
          style: textTheme.titleMedium?.copyWith(
            color: colorScheme.onSurface,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 14),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: TransactionCategory.values
                .map((TransactionCategory category) {
                  final bool isSelected = category == selectedCategory;
                  return Padding(
                    padding: const EdgeInsets.only(right: 10),
                    child: _CategoryFilterItem(
                      category: category,
                      selected: isSelected,
                      onTap: () => onSelectCategory(category),
                    ),
                  );
                })
                .toList(growable: false),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        if (isLoading)
          const _TransactionsLoadingCard()
        else if (errorMessage != null)
          _TransactionsErrorCard(message: errorMessage!, onRetry: onRetry)
        else if (transactions.isEmpty)
          _TransactionsEmptyCard(
            category: selectedCategory,
            isFiltered: isFilteringByCategory && hasAnyTransactions,
            onClearFilter: () => onSelectCategory(selectedCategory),
          )
        else
          for (int i = 0; i < transactions.length; i++) ...[
            _TransactionRow(transaction: transactions[i]),
            if (i < transactions.length - 1)
              Divider(
                height: 1,
                color: colorScheme.outlineVariant.withValues(alpha: 0.6),
              ),
          ],
      ],
    );
  }
}

class _TransactionsLoadingCard extends StatelessWidget {
  const _TransactionsLoadingCard();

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
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.lg,
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator(),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'Loading recent transactions...',
                style: textTheme.bodyMedium?.copyWith(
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

class _TransactionsErrorCard extends StatelessWidget {
  const _TransactionsErrorCard({required this.message, this.onRetry});

  final String message;
  final VoidCallback? onRetry;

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
            if (onRetry != null) ...[
              const SizedBox(height: AppSpacing.sm),
              FilledButton.tonal(
                onPressed: onRetry,
                child: const Text('Retry'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _TransactionsEmptyCard extends StatelessWidget {
  const _TransactionsEmptyCard({
    required this.category,
    required this.isFiltered,
    required this.onClearFilter,
  });

  final TransactionCategory category;
  final bool isFiltered;
  final VoidCallback onClearFilter;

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
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.receipt_long_outlined,
                color: colorScheme.onSurfaceVariant,
                size: 28,
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                isFiltered
                    ? 'No ${category.label} transactions yet'
                    : 'No recent transactions yet',
                textAlign: TextAlign.center,
                style: textTheme.titleSmall?.copyWith(
                  color: colorScheme.onSurface,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                isFiltered
                    ? 'Try another category or show all recent activity.'
                    : 'Confirmed manual and SMS transactions will appear here.',
                textAlign: TextAlign.center,
                style: textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              if (isFiltered) ...[
                const SizedBox(height: AppSpacing.sm),
                TextButton(
                  onPressed: onClearFilter,
                  child: const Text('Show all'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _CategoryFilterItem extends StatelessWidget {
  const _CategoryFilterItem({
    required this.category,
    required this.selected,
    required this.onTap,
  });

  final TransactionCategory category;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    if (selected) {
      return GestureDetector(
        onTap: onTap,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: colorScheme.surfaceContainerHigh,
            borderRadius: const BorderRadius.all(Radius.circular(999)),
            border: Border.all(color: colorScheme.primary),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(6, 5, 16, 5),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: category.badgeBackground,
                    shape: BoxShape.circle,
                  ),
                  child: SizedBox(
                    width: 30,
                    height: 30,
                    child: Icon(
                      category.icon,
                      size: 18,
                      color: category.iconColor,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Text(
                  category.label,
                  style: textTheme.labelLarge?.copyWith(
                    color: colorScheme.onSurface,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return GestureDetector(
      onTap: onTap,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: category.badgeBackground,
          shape: BoxShape.circle,
          border: Border.all(color: category.accentColor, width: 2),
        ),
        child: SizedBox(
          width: 40,
          height: 40,
          child: Icon(category.icon, size: 20, color: category.iconColor),
        ),
      ),
    );
  }
}

class _TransactionRow extends StatelessWidget {
  const _TransactionRow({required this.transaction});

  static final DateFormat _dateFormatter = DateFormat('dd MMM yyyy, hh:mm a');

  final TransactionRecord transaction;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final Currency currency =
        Currency.tryFromCode(transaction.currency) ?? Currency.lkr;
    final bool isCredit =
        transaction.transactionType == TransactionDirection.credit;
    final String sign = isCredit ? '+' : '-';
    final String formattedAmount =
        '$sign${MoneyFormatter.formatWithCodeMinor(transaction.amountMinor, currency)}';

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Row(
        children: [
          _CategoryAvatar(category: transaction.category),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  transaction.description,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleSmall?.copyWith(
                    color: colorScheme.onSurface,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${_dateFormatter.format(transaction.occurredAt)} · ${transaction.bankName}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                formattedAmount,
                style: textTheme.titleSmall?.copyWith(
                  color: isCredit ? colorScheme.primary : colorScheme.onSurface,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                transaction.category.label,
                style: textTheme.labelSmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CategoryAvatar extends StatelessWidget {
  const _CategoryAvatar({required this.category});

  final TransactionCategory category;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: category.badgeBackground,
        shape: BoxShape.circle,
        border: Border.all(color: category.accentColor, width: 1.5),
      ),
      child: SizedBox(
        width: 44,
        height: 44,
        child: Center(
          child: Icon(category.icon, color: category.iconColor, size: 22),
        ),
      ),
    );
  }
}
