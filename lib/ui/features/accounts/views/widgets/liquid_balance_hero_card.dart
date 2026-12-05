import 'package:material_ui/material_ui.dart';

import '../../../../../domain/models/currency.dart';
import '../../../../core/formatters/money_formatter.dart';
import '../../../../core/theme/app_theme.dart';

class LiquidBalanceHeroCard extends StatelessWidget {
  const LiquidBalanceHeroCard({
    super.key,
    required this.totalBalanceMinor,
    required this.bankTotalMinor,
    required this.cashTotalMinor,
    required this.bankPercentage,
    required this.cashPercentage,
    required this.currency,
  });

  final int totalBalanceMinor;
  final int bankTotalMinor;
  final int cashTotalMinor;
  final double bankPercentage;
  final double cashPercentage;
  final Currency currency;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colorScheme.primary,
        borderRadius: const BorderRadius.all(Radius.circular(AppSpacing.lg)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Total Liquid Balance (Bank + Cash):',
              style: textTheme.titleSmall?.copyWith(
                color: colorScheme.onPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                MoneyFormatter.formatWithCodeMinor(totalBalanceMinor, currency),
                style: textTheme.displaySmall?.copyWith(
                  color: colorScheme.onPrimary,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                Expanded(
                  child: _BalanceBreakdownTile(
                    label: 'Bank Total (${bankPercentage.toStringAsFixed(1)}%)',
                    amount: MoneyFormatter.formatWithCodeMinor(
                      bankTotalMinor,
                      currency,
                    ),
                    amountColor: colorScheme.secondary,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _BalanceBreakdownTile(
                    label: 'Cash Total (${cashPercentage.toStringAsFixed(1)}%)',
                    amount: MoneyFormatter.formatWithCodeMinor(
                      cashTotalMinor,
                      currency,
                    ),
                    amountColor: colorScheme.primary,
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

class _BalanceBreakdownTile extends StatelessWidget {
  const _BalanceBreakdownTile({
    required this.label,
    required this.amount,
    required this.amountColor,
  });

  final String label;
  final String amount;
  final Color amountColor;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colorScheme.primaryContainer,
        borderRadius: const BorderRadius.all(Radius.circular(14)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm,
          vertical: 12,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                style: textTheme.labelSmall?.copyWith(
                  color: colorScheme.onSurface.withValues(alpha: 0.85),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                amount,
                style: textTheme.titleSmall?.copyWith(
                  color: amountColor,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
