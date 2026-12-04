import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../ui/core/theme/app_theme.dart';
import '../../../domain/models/parsed_sms_transaction.dart';

/// Displays the in-memory list of confirmed transactions, an empty state when
/// none exist, individual delete actions, and a clear-all trigger.
class TemporaryTransactionHistorySection extends StatelessWidget {
  const TemporaryTransactionHistorySection({
    super.key,
    required this.transactions,
    required this.onRemoveTransaction,
    required this.onClearAllPressed,
  });

  final List<ParsedSmsTransaction> transactions;
  final ValueChanged<String> onRemoveTransaction;
  final VoidCallback onClearAllPressed;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Confirmed Transactions (${transactions.length})',
                style: textTheme.titleMedium?.copyWith(
                  color: colorScheme.onSurface,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            if (transactions.isNotEmpty)
              TextButton.icon(
                onPressed: onClearAllPressed,
                icon: Icon(
                  Icons.delete_sweep_outlined,
                  size: 18,
                  color: colorScheme.error,
                ),
                label: Text(
                  'Clear All',
                  style: TextStyle(color: colorScheme.error),
                ),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        if (transactions.isEmpty)
          const _EmptyHistoryCard()
        else
          for (int i = 0; i < transactions.length; i++) ...[
            _SavedTransactionTile(
              transaction: transactions[i],
              onRemove: () => onRemoveTransaction(transactions[i].id),
            ),
            if (i < transactions.length - 1)
              const SizedBox(height: AppSpacing.sm),
          ],
      ],
    );
  }
}

class _EmptyHistoryCard extends StatelessWidget {
  const _EmptyHistoryCard();

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHigh,
        borderRadius: const BorderRadius.all(Radius.circular(20)),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          children: [
            Icon(
              Icons.receipt_long_outlined,
              color: colorScheme.onSurfaceVariant,
              size: 32,
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'No confirmed transactions yet',
              style: textTheme.titleSmall?.copyWith(
                color: colorScheme.onSurface,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Parse, review, and confirm a mock SMS above to keep it in '
              'temporary session memory.',
              textAlign: TextAlign.center,
              style: textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SavedTransactionTile extends StatelessWidget {
  const _SavedTransactionTile({
    required this.transaction,
    required this.onRemove,
  });

  final ParsedSmsTransaction transaction;
  final VoidCallback onRemove;

  static final NumberFormat _amountFormatter = NumberFormat(
    '#,##0.00',
    'en_US',
  );
  static final DateFormat _dateFormatter = DateFormat('dd MMM yyyy, hh:mm a');

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    final bool isCredit =
        transaction.transactionType == SmsTransactionType.credit;
    final Color typeColor = isCredit
        ? colorScheme.primary
        : colorScheme.secondary;
    final String amountLabel =
        '${transaction.currency} ${_amountFormatter.format(transaction.amount)}';
    final String dateLabel = transaction.occurredAt == null
        ? 'Date not available'
        : _dateFormatter.format(transaction.occurredAt!);
    final String? accountRef = transaction.accountReference?.trim();
    final String bankLabel = (accountRef != null && accountRef.isNotEmpty)
        ? '${transaction.bankName} ($accountRef)'
        : transaction.bankName;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHigh,
        borderRadius: const BorderRadius.all(Radius.circular(16)),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.xs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        amountLabel,
                        style: textTheme.titleMedium?.copyWith(
                          color: colorScheme.onSurface,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: typeColor.withValues(alpha: 0.16),
                          borderRadius: const BorderRadius.all(
                            Radius.circular(999),
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          child: Text(
                            transaction.transactionType.label,
                            style: textTheme.labelSmall?.copyWith(
                              color: typeColor,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    transaction.description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodyMedium?.copyWith(
                      color: colorScheme.onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '$bankLabel • $dateLabel',
                    style: textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              onPressed: onRemove,
              tooltip: 'Remove ${transaction.description}',
              visualDensity: VisualDensity.compact,
              icon: Icon(
                Icons.delete_outline_rounded,
                size: 20,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
