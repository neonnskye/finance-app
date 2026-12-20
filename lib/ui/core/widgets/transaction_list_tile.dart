import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../domain/models/category.dart';
import '../../../domain/models/currency.dart';
import '../../../domain/models/transaction_record.dart';
import '../formatters/money_formatter.dart';
import '../theme/app_theme.dart';

/// Shared transaction list row displaying description, occurrence date, bank,
/// signed minor-unit amount, category badge, and optional edit/delete actions.
class TransactionListTile extends StatelessWidget {
  /// Creates a [TransactionListTile].
  const TransactionListTile({
    super.key,
    required this.transaction,
    this.categoryItem,
    this.onTap,
    this.onDelete,
    this.contentPadding = const EdgeInsets.symmetric(vertical: 14),
  });

  static final DateFormat _dateFormatter = DateFormat('dd MMM yyyy, hh:mm a');

  /// Persisted transaction record to render.
  final TransactionRecord transaction;

  /// Optional database-backed category metadata for matching icon & label.
  final CategoryItem? categoryItem;

  /// Optional callback invoked when tapping the row.
  final VoidCallback? onTap;

  /// Optional callback invoked when tapping the delete icon button.
  final VoidCallback? onDelete;

  /// Inner row padding around the tile contents.
  final EdgeInsetsGeometry contentPadding;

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

    final Widget rowContent = Padding(
      padding: contentPadding,
      child: Row(
        children: [
          _CategoryAvatar(
            icon: categoryItem?.icon ?? transaction.category.icon,
            accentColor:
                categoryItem?.accentColor ?? transaction.category.accentColor,
          ),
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
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 2),
              Text(
                categoryItem?.label ?? transaction.category.label,
                style: textTheme.labelSmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          if (onDelete != null) ...[
            const SizedBox(width: 4),
            IconButton(
              onPressed: onDelete,
              tooltip: 'Delete ${transaction.description}',
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
              icon: Icon(
                Icons.delete_outline_rounded,
                size: 18,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );

    if (onTap == null) {
      return rowContent;
    }

    return InkWell(
      onTap: onTap,
      borderRadius: const BorderRadius.all(Radius.circular(12)),
      child: rowContent,
    );
  }
}

class _CategoryAvatar extends StatelessWidget {
  const _CategoryAvatar({required this.icon, required this.accentColor});

  final IconData icon;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    final Color iconColor = accentColor.computeLuminance() > 0.55
        ? AppColors.onLime
        : Colors.white;

    return DecoratedBox(
      decoration: ShapeDecoration(
        color: accentColor,
        shape: AppShapes.squircle(12),
      ),
      child: SizedBox(
        width: 42,
        height: 42,
        child: Center(child: Icon(icon, color: iconColor, size: 20)),
      ),
    );
  }
}
