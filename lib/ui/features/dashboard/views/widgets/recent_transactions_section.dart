import 'package:material_ui/material_ui.dart';

import '../../../../../domain/models/dashboard_transaction.dart';
import '../../../../../domain/models/transaction_record.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/transaction_list_tile.dart';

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
    this.onViewAllPressed,
    this.onTransactionTap,
  });

  final TransactionCategory selectedCategory;
  final bool isFilteringByCategory;
  final List<TransactionRecord> transactions;
  final bool hasAnyTransactions;
  final bool isLoading;
  final String? errorMessage;
  final ValueChanged<TransactionCategory> onSelectCategory;
  final VoidCallback? onRetry;
  final VoidCallback? onViewAllPressed;
  final ValueChanged<TransactionRecord>? onTransactionTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(left: 4),
                child: Text(
                  'RECENT TRANSACTIONS',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.labelMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.9,
                  ),
                ),
              ),
            ),
            if (onViewAllPressed != null)
              TextButton(
                onPressed: onViewAllPressed,
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
                child: const Text('View All'),
              ),
          ],
        ),
        const SizedBox(height: 12),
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
        const SizedBox(height: 14),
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
          Material(
            color: colorScheme.surfaceContainerHigh,
            shape: AppShapes.squircle(
              20,
              side: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (int i = 0; i < transactions.length; i++) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                    ),
                    child: TransactionListTile(
                      transaction: transactions[i],
                      onTap: onTransactionTap == null
                          ? null
                          : () => onTransactionTap!(transactions[i]),
                    ),
                  ),
                  if (i < transactions.length - 1)
                    Divider(
                      height: 1,
                      indent: 72,
                      endIndent: AppSpacing.md,
                      color: Colors.white.withValues(alpha: 0.06),
                    ),
                ],
              ],
            ),
          ),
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
          decoration: ShapeDecoration(
            color: colorScheme.surfaceContainerHigh,
            shape: StadiumBorder(
              side: BorderSide(
                color: colorScheme.primary.withValues(alpha: 0.65),
              ),
            ),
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
                    width: 28,
                    height: 28,
                    child: Icon(
                      category.icon,
                      size: 16,
                      color: category.iconColor,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Text(
                  category.label,
                  style: textTheme.labelMedium?.copyWith(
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
          color: colorScheme.surfaceContainerHigh,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        ),
        child: SizedBox(
          width: 38,
          height: 38,
          child: Icon(category.icon, size: 18, color: category.accentColor),
        ),
      ),
    );
  }
}
