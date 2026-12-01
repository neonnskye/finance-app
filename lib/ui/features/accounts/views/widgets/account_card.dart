import 'package:material_ui/material_ui.dart';

import '../../../../../domain/models/account.dart';
import '../../../../core/formatters/money_formatter.dart';
import '../../../../core/theme/app_theme.dart';

class AccountCard extends StatelessWidget {
  const AccountCard({super.key, required this.account});

  final Account account;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Card.filled(
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ColoredBox(
              color: account.color,
              child: const SizedBox(width: AppSpacing.xs),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            account.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.titleLarge,
                          ),
                          Text(
                            _transactionLabel(account.transactionCount),
                            style: textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                          if (account.isPrimary) ...[
                            const SizedBox(height: AppSpacing.sm),
                            const Chip(
                              label: Text('Primary'),
                              visualDensity: VisualDensity.compact,
                              materialTapTargetSize:
                                  MaterialTapTargetSize.shrinkWrap,
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    _BalanceSummary(account: account),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _transactionLabel(int count) {
    final String noun = count == 1 ? 'transaction' : 'transactions';
    return '$count $noun';
  }
}

class _BalanceSummary extends StatelessWidget {
  const _BalanceSummary({required this.account});

  final Account account;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    final bool isPositive = account.balance >= 0;
    final Color amountColor = isPositive
        ? colorScheme.primary
        : colorScheme.error;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          account.currency.code,
          style: textTheme.labelMedium?.copyWith(
            color: colorScheme.onSurfaceVariant,
          ),
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isPositive ? Icons.arrow_drop_up : Icons.arrow_drop_down,
              color: amountColor,
            ),
            Text(
              MoneyFormatter.format(account.balance, account.currency),
              style: textTheme.titleLarge?.copyWith(color: amountColor),
            ),
          ],
        ),
      ],
    );
  }
}
