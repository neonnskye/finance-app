import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../ui/core/theme/app_theme.dart';
import '../../../domain/models/parsed_sms_transaction.dart';
import '../../view_models/sms_parser_demo_view_model.dart';

/// Displays live debit/credit transactions detected from incoming SMS
/// notifications with explicit Review and Dismiss actions before saving.
class PendingLiveTransactionsSection extends StatelessWidget {
  /// Creates a [PendingLiveTransactionsSection].
  const PendingLiveTransactionsSection({
    super.key,
    required this.isNotificationAccessEnabled,
    required this.pendingTransactions,
    required this.ignoredNotificationCount,
    required this.onReviewTransaction,
    required this.onDismissTransaction,
  });

  /// Whether Android Notification Access is enabled.
  final bool isNotificationAccessEnabled;

  /// Unconfirmed live transactions awaiting Review or Dismiss.
  final List<PendingDetectedTransaction> pendingTransactions;

  /// Count of incoming non-transactional notifications ignored in session.
  final int ignoredNotificationCount;

  /// Called when the user taps Review for a detected transaction.
  final ValueChanged<PendingDetectedTransaction> onReviewTransaction;

  /// Called when the user taps Dismiss for a detected transaction.
  final ValueChanged<String> onDismissTransaction;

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
                'Live Detected Transactions (${pendingTransactions.length})',
                style: textTheme.titleMedium?.copyWith(
                  color: colorScheme.onSurface,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            if (ignoredNotificationCount > 0)
              DecoratedBox(
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerHighest,
                  borderRadius: const BorderRadius.all(Radius.circular(999)),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  child: Text(
                    '$ignoredNotificationCount ignored',
                    style: textTheme.labelSmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        if (pendingTransactions.isEmpty)
          _EmptyLiveQueueCard(
            isNotificationAccessEnabled: isNotificationAccessEnabled,
          )
        else
          for (int i = 0; i < pendingTransactions.length; i++) ...[
            _PendingTransactionCard(
              pending: pendingTransactions[i],
              onReview: () => onReviewTransaction(pendingTransactions[i]),
              onDismiss: () =>
                  onDismissTransaction(pendingTransactions[i].transaction.id),
            ),
            if (i < pendingTransactions.length - 1)
              const SizedBox(height: AppSpacing.sm),
          ],
      ],
    );
  }
}

class _EmptyLiveQueueCard extends StatelessWidget {
  const _EmptyLiveQueueCard({required this.isNotificationAccessEnabled});

  final bool isNotificationAccessEnabled;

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
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Row(
          children: [
            Icon(
              isNotificationAccessEnabled
                  ? Icons.radar_rounded
                  : Icons.notifications_paused_outlined,
              color: isNotificationAccessEnabled
                  ? colorScheme.primary
                  : colorScheme.onSurfaceVariant,
              size: 24,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                isNotificationAccessEnabled
                    ? 'Listening for incoming SMS alerts from any bank, shop, '
                          'merchant, or payment service. Detected debit and '
                          'credit transactions appear here for review.'
                    : 'Enable Live SMS Listener above to detect debit and '
                          'credit alerts from incoming SMS notifications.',
                style: textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PendingTransactionCard extends StatelessWidget {
  const _PendingTransactionCard({
    required this.pending,
    required this.onReview,
    required this.onDismiss,
  });

  final PendingDetectedTransaction pending;
  final VoidCallback onReview;
  final VoidCallback onDismiss;

  static final NumberFormat _amountFormatter = NumberFormat(
    '#,##0.00',
    'en_US',
  );
  static final DateFormat _dateFormatter = DateFormat('dd MMM yyyy, hh:mm a');

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final ParsedSmsTransaction tx = pending.transaction;
    final bool isCredit = tx.transactionType == SmsTransactionType.credit;
    final Color typeColor = isCredit
        ? colorScheme.primary
        : colorScheme.secondary;
    final String amountLabel =
        '${tx.currency} ${_amountFormatter.format(tx.amount)}';
    final String dateLabel = tx.occurredAt == null
        ? 'Date not available'
        : _dateFormatter.format(tx.occurredAt!);
    final String? accountRef = tx.accountReference?.trim();
    final String sourceLabel = (accountRef != null && accountRef.isNotEmpty)
        ? '${tx.bankName} ($accountRef)'
        : tx.bankName;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHigh,
        borderRadius: const BorderRadius.all(Radius.circular(18)),
        border: Border.all(color: colorScheme.primary.withValues(alpha: 0.45)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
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
                                tx.transactionType.label,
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
                        tx.description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.bodyMedium?.copyWith(
                          color: colorScheme.onSurface,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '$sourceLabel • $dateLabel',
                        style: textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                      if (tx.availableBalance != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          'Available balance: ${tx.currency} '
                          '${_amountFormatter.format(tx.availableBalance!)}',
                          style: textTheme.labelSmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            if (pending.validationResult.hasWarnings) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(
                pending.validationResult.warnings.first,
                style: textTheme.labelSmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: onDismiss,
                    child: const Text('Dismiss'),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  flex: 2,
                  child: FilledButton.icon(
                    onPressed: onReview,
                    icon: const Icon(Icons.rate_review_outlined, size: 18),
                    label: const Text('Review'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
