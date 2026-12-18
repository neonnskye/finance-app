import 'package:material_ui/material_ui.dart';

import '../../../../../domain/models/dashboard_transaction.dart';
import '../../../../core/formatters/money_formatter.dart';
import '../../../../core/theme/app_theme.dart';

class RecentTransactionsSection extends StatelessWidget {
  const RecentTransactionsSection({
    super.key,
    required this.categories,
    required this.selectedCategory,
    required this.transactions,
    required this.onSelectCategory,
    this.isFilteringByCategory = true,
    this.isFilteringByAccount = false,
  });

  final List<TransactionCategory> categories;
  final TransactionCategory? selectedCategory;
  final List<DashboardTransaction> transactions;
  final ValueChanged<TransactionCategory> onSelectCategory;
  final bool isFilteringByCategory;
  final bool isFilteringByAccount;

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
            children: categories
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
        if (transactions.isEmpty)
          _EmptyTransactionsState(
            category: selectedCategory,
            isFilteredByCategory: isFilteringByCategory,
            isFilteredByAccount: isFilteringByAccount,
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

  final DashboardTransaction transaction;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final bool isIncome = transaction.type == TransactionType.income;
    final String amountPrefix = isIncome ? '+' : '-';

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Row(
        children: [
          _MerchantAvatar(transaction: transaction),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  transaction.merchant,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleSmall?.copyWith(
                    color: colorScheme.onSurface,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  transaction.timestampLabel,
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
                '$amountPrefix${MoneyFormatter.formatCentsWithCode(transaction.amountCents, transaction.currency)}',
                style: textTheme.titleSmall?.copyWith(
                  color: isIncome
                      ? const Color(0xFF38BDF8)
                      : colorScheme.onSurface,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '+${MoneyFormatter.formatCentsWithCode(transaction.cashbackCents, transaction.currency)}',
                style: textTheme.labelSmall?.copyWith(
                  color: transaction.highlightCashback
                      ? colorScheme.primary
                      : colorScheme.onSurfaceVariant,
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

class _MerchantAvatar extends StatelessWidget {
  const _MerchantAvatar({required this.transaction});

  final DashboardTransaction transaction;

  @override
  Widget build(BuildContext context) {
    final TransactionCategory category = transaction.category;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: category.badgeBackground,
        shape: BoxShape.circle,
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

class _EmptyTransactionsState extends StatelessWidget {
  const _EmptyTransactionsState({
    required this.category,
    required this.isFilteredByCategory,
    required this.isFilteredByAccount,
  });

  final TransactionCategory? category;
  final bool isFilteredByCategory;
  final bool isFilteredByAccount;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final String headline = switch ((
      isFilteredByCategory,
      isFilteredByAccount,
    )) {
      (true, true) => 'No transactions in this category for this account yet',
      (true, false) => 'No transactions in this category yet',
      (false, true) => 'No transactions for this account yet',
      (false, false) => 'No transactions yet',
    };

    return SizedBox(
      width: double.infinity,
      child: DecoratedBox(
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
                size: 32,
                color: colorScheme.onSurfaceVariant,
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                headline,
                textAlign: TextAlign.center,
                style: textTheme.titleSmall?.copyWith(
                  color: colorScheme.onSurface,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (isFilteredByCategory && category != null) ...[
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Transactions in ${category!.label} will appear here.',
                  textAlign: TextAlign.center,
                  style: textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
