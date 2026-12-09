import 'package:material_ui/material_ui.dart';

import '../../../../../domain/models/account.dart';
import '../../../../core/formatters/money_formatter.dart';
import '../../../../core/theme/app_theme.dart';

class AccountCard extends StatelessWidget {
  const AccountCard({
    super.key,
    required this.account,
    this.onEdit,
    this.onDelete,
  });

  final Account account;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final bool isCash = account.type == AccountType.cash;
    final Color borderColor = isCash
        ? colorScheme.primary.withValues(alpha: 0.35)
        : colorScheme.outlineVariant;

    return Material(
      color: colorScheme.surfaceContainerHigh,
      shape: AppShapes.squircle(
        AppSpacing.md,
        side: BorderSide(color: borderColor),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onEdit,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: 14,
          ),
          child: Row(
            children: [
              _AccountIconBadge(account: account),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: AppSpacing.sm,
                      runSpacing: 2,
                      children: [
                        Text(
                          account.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.titleMedium?.copyWith(
                            color: colorScheme.onSurface,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (account.isPrimary) const _PrimaryTag(),
                      ],
                    ),
                    if (account.subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        account.subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    MoneyFormatter.formatWithCode(
                      account.balance,
                      account.currency,
                    ),
                    style: textTheme.titleMedium?.copyWith(
                      color: account.balance < 0
                          ? colorScheme.error
                          : colorScheme.onSurface,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (onEdit != null || onDelete != null) ...[
                    const SizedBox(height: 2),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (onEdit != null)
                          IconButton(
                            onPressed: onEdit,
                            tooltip: 'Edit ${account.name}',
                            visualDensity: VisualDensity.compact,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                              minWidth: 28,
                              minHeight: 28,
                            ),
                            icon: Icon(
                              Icons.edit_outlined,
                              size: 18,
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        if (onDelete != null)
                          IconButton(
                            onPressed: onDelete,
                            tooltip: 'Delete ${account.name}',
                            visualDensity: VisualDensity.compact,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                              minWidth: 28,
                              minHeight: 28,
                            ),
                            icon: Icon(
                              Icons.delete_outline_rounded,
                              size: 18,
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AccountIconBadge extends StatelessWidget {
  const _AccountIconBadge({required this.account});

  final Account account;

  @override
  Widget build(BuildContext context) {
    final bool isCash = account.type == AccountType.cash;

    return DecoratedBox(
      decoration: ShapeDecoration(
        color: account.color.withValues(alpha: 0.18),
        shape: AppShapes.squircle(
          10,
          side: BorderSide(color: account.color.withValues(alpha: 0.45)),
        ),
      ),
      child: SizedBox(
        width: 42,
        height: 42,
        child: Icon(
          isCash ? Icons.account_balance_wallet_rounded : Icons.account_balance,
          color: account.color,
          size: 22,
        ),
      ),
    );
  }
}

class _PrimaryTag extends StatelessWidget {
  const _PrimaryTag();

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return DecoratedBox(
      decoration: ShapeDecoration(
        color: colorScheme.secondaryContainer,
        shape: AppShapes.squircle(6),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        child: Text(
          'Primary',
          style: textTheme.labelSmall?.copyWith(
            color: colorScheme.onSecondaryContainer,
            fontWeight: FontWeight.w600,
            fontSize: 10,
          ),
        ),
      ),
    );
  }
}
