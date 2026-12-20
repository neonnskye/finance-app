import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../ui/core/theme/app_theme.dart';
import '../../../domain/models/parsed_sms_transaction.dart';

/// Displays extracted fields of a [ParsedSmsTransaction] without inventing
/// missing optional values.
class ParsedTransactionCard extends StatelessWidget {
  const ParsedTransactionCard({super.key, required this.transaction});

  final ParsedSmsTransaction transaction;

  static final NumberFormat _amountFormatter = NumberFormat(
    '#,##0.00',
    'en_US',
  );
  static final DateFormat _dateFormatter = DateFormat('dd MMM yyyy, hh:mm a');

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final String formattedAmount =
        '${transaction.currency} ${_amountFormatter.format(transaction.amount)}';
    final int confidencePercent = (transaction.confidence * 100).round();

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHigh,
        borderRadius: const BorderRadius.all(Radius.circular(20)),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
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
                      Text(
                        'Extracted Transaction',
                        style: textTheme.labelLarge?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          formattedAmount,
                          style: textTheme.headlineMedium?.copyWith(
                            color: colorScheme.onSurface,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                _TransactionTypeBadge(type: transaction.transactionType),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            Divider(
              height: 1,
              color: colorScheme.outlineVariant.withValues(alpha: 0.7),
            ),
            const SizedBox(height: 12),
            _DetailRow(label: 'Bank', value: transaction.bankName),
            _DetailRow(label: 'Description', value: transaction.description),
            _DetailRow(
              label: 'Account / Card',
              value: transaction.accountReference ?? 'Not found in SMS',
              isMissing: transaction.accountReference == null,
            ),
            _DetailRow(
              label: 'Date & Time',
              value: transaction.occurredAt == null
                  ? 'Not found in SMS'
                  : _dateFormatter.format(transaction.occurredAt!),
              isMissing: transaction.occurredAt == null,
            ),
            if (transaction.availableBalance != null)
              _DetailRow(
                label: 'Available Balance',
                value:
                    '${transaction.currency} '
                    '${_amountFormatter.format(transaction.availableBalance!)}',
              ),
            const SizedBox(height: AppSpacing.sm),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Parser Confidence',
                  style: textTheme.labelMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                Text(
                  '$confidencePercent%',
                  style: textTheme.labelLarge?.copyWith(
                    color: colorScheme.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: const BorderRadius.all(Radius.circular(999)),
              child: LinearProgressIndicator(
                value: transaction.confidence,
                minHeight: 6,
                backgroundColor: colorScheme.surfaceContainerHighest,
                valueColor: AlwaysStoppedAnimation<Color>(colorScheme.primary),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TransactionTypeBadge extends StatelessWidget {
  const _TransactionTypeBadge({required this.type});

  final SmsTransactionType type;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    final (Color bg, Color fg) = switch (type) {
      SmsTransactionType.credit => (
        colorScheme.secondaryContainer,
        colorScheme.primary,
      ),
      SmsTransactionType.debit => (
        colorScheme.secondary.withValues(alpha: 0.16),
        colorScheme.secondary,
      ),
      SmsTransactionType.unknown => (
        colorScheme.error.withValues(alpha: 0.16),
        colorScheme.error,
      ),
    };

    return DecoratedBox(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: const BorderRadius.all(Radius.circular(999)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Text(
          type.label,
          style: textTheme.labelMedium?.copyWith(
            color: fg,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.label,
    required this.value,
    this.isMissing = false,
  });

  final String label;
  final String value;
  final bool isMissing;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 118,
            child: Text(
              label,
              style: textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: textTheme.bodyMedium?.copyWith(
                color: isMissing
                    ? colorScheme.onSurfaceVariant
                    : colorScheme.onSurface,
                fontStyle: isMissing ? FontStyle.italic : FontStyle.normal,
                fontWeight: isMissing ? FontWeight.w400 : FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
