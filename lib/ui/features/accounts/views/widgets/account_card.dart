import 'package:material_ui/material_ui.dart';

import '../../../../../domain/models/account.dart';
import '../../../../core/formatters/money_formatter.dart';
import '../../../../core/theme/app_theme.dart';

class AccountCard extends StatelessWidget {
  const AccountCard({super.key, required this.account, this.onDelete});

  final Account account;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final bool isCash = account.type == AccountType.cash;
    final Color borderColor = isCash
        ? colorScheme.primary.withValues(alpha: 0.35)
        : colorScheme.outlineVariant;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHigh,
        borderRadius: const BorderRadius.all(Radius.circular(AppSpacing.md)),
        border: Border.all(color: borderColor),
      ),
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
            Text(
              MoneyFormatter.formatWithCodeMinor(
                account.balanceMinor,
                account.currency,
              ),
              style: textTheme.titleMedium?.copyWith(
                color: account.balanceMinor < 0
                    ? colorScheme.error
                    : colorScheme.onSurface,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (onDelete != null) ...[
              const SizedBox(width: 4),
              IconButton(
                onPressed: onDelete,
                tooltip: 'Delete ${account.name}',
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
      decoration: BoxDecoration(
        color: account.color.withValues(alpha: 0.18),
        borderRadius: const BorderRadius.all(Radius.circular(10)),
        border: Border.all(color: account.color.withValues(alpha: 0.45)),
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
      decoration: BoxDecoration(
        color: colorScheme.secondaryContainer,
        borderRadius: const BorderRadius.all(Radius.circular(6)),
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
