import 'package:material_ui/material_ui.dart';

import '../../../../../domain/models/account.dart';
import '../../../../../domain/models/transaction_record.dart';
import '../../../../core/formatters/money_formatter.dart';
import '../../../../core/theme/app_theme.dart';

class AccountTransactionsSheet extends StatelessWidget {
  const AccountTransactionsSheet({
    super.key,
    required this.account,
    required this.transactions,
    this.onTransactionTap,
  });

  final Account account;
  final List<TransactionRecord> transactions;
  final ValueChanged<TransactionRecord>? onTransactionTap;

  static Future<void> show(
    BuildContext context, {
    required Account account,
    required List<TransactionRecord> transactions,
    ValueChanged<TransactionRecord>? onTransactionTap,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.darkBackground,
      shape: AppShapes.topSquircle(24),
      builder: (BuildContext context) {
        return AccountTransactionsSheet(
          account: account,
          transactions: transactions,
          onTransactionTap: onTransactionTap,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return DraggableScrollableSheet(
      initialChildSize: 0.65,
      minChildSize: 0.4,
      maxChildSize: 0.92,
      expand: false,
      builder: (BuildContext context, ScrollController scrollController) {
        return Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.darkOnSurfaceVariant.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.sm,
                AppSpacing.sm,
                AppSpacing.sm,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      account.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleLarge?.copyWith(
                        color: AppColors.darkOnSurface,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(
                      Icons.close_rounded,
                      color: AppColors.darkOnSurfaceVariant,
                    ),
                    tooltip: 'Close',
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: AppColors.darkCardBorder),
            Expanded(
              child: transactions.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.xl),
                        child: Text(
                          'No transactions for this account yet',
                          textAlign: TextAlign.center,
                          style: textTheme.bodyMedium?.copyWith(
                            color: AppColors.darkOnSurfaceVariant,
                          ),
                        ),
                      ),
                    )
                  : ListView.separated(
                      controller: scrollController,
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                        vertical: AppSpacing.sm,
                      ),
                      itemCount: transactions.length,
                      separatorBuilder: (_, _) => const Divider(
                        height: 1,
                        color: AppColors.darkCardBorder,
                      ),
                      itemBuilder: (BuildContext context, int index) {
                        final TransactionRecord tx = transactions[index];
                        final bool isIncome =
                            tx.transactionType == TransactionDirection.credit;
                        final String amountLabel = MoneyFormatter.formatMinor(
                          tx.amountMinor,
                          account.currency,
                        );
                        final String dateLabel =
                            '${tx.occurredAt.year}-${tx.occurredAt.month.toString().padLeft(2, '0')}-${tx.occurredAt.day.toString().padLeft(2, '0')}';

                        return InkWell(
                          onTap: onTransactionTap == null
                              ? null
                              : () => onTransactionTap!(tx),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Row(
                              children: [
                                DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: tx.category.accentColor,
                                    borderRadius: const BorderRadius.all(
                                      Radius.circular(12),
                                    ),
                                  ),
                                  child: SizedBox(
                                    width: 40,
                                    height: 40,
                                    child: Icon(
                                      tx.category.icon,
                                      color: Colors.white,
                                      size: 18,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        tx.description.isNotEmpty
                                            ? tx.description
                                            : tx.category.label,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: textTheme.bodyLarge?.copyWith(
                                          color: AppColors.darkOnSurface,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        dateLabel,
                                        style: textTheme.bodySmall?.copyWith(
                                          color: AppColors.darkOnSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Text(
                                  isIncome ? '+$amountLabel' : '-$amountLabel',
                                  style: textTheme.titleSmall?.copyWith(
                                    color: isIncome
                                        ? colorScheme.primary
                                        : AppColors.darkOnSurface,
                                    fontWeight: FontWeight.w700,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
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
        );
      },
    );
  }
}
