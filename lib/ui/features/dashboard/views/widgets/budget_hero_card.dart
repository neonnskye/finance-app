import 'package:material_ui/material_ui.dart';

import '../../../../../domain/models/currency.dart';
import '../../../../core/formatters/money_formatter.dart';
import '../../../../core/theme/app_theme.dart';

class BudgetHeroCard extends StatelessWidget {
  const BudgetHeroCard({
    super.key,
    required this.totalBudgetMinor,
    required this.currency,
    required this.monthlySpent,
    required this.monthlyBudgetLimit,
    required this.progress,
    required this.isBalanceVisible,
    required this.onToggleVisibility,
    this.onTap,
  });

  final int totalBudgetMinor;
  final Currency currency;
  final double monthlySpent;
  final double monthlyBudgetLimit;
  final double progress;
  final bool isBalanceVisible;
  final VoidCallback onToggleVisibility;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    final String balanceText = isBalanceVisible
        ? MoneyFormatter.formatWithCodeMinor(totalBudgetMinor, currency)
        : '${currency.code} ••••••';
    final String spentLabel = MoneyFormatter.formatWithCode(
      monthlySpent,
      currency,
    );
    final String limitLabel = MoneyFormatter.formatWithCode(
      monthlyBudgetLimit,
      currency,
    ).replaceFirst('${currency.code} ', '');

    return Material(
      color: colorScheme.primary,
      borderRadius: const BorderRadius.all(Radius.circular(AppSpacing.lg)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: colorScheme.primaryContainer,
                        borderRadius: const BorderRadius.all(
                          Radius.circular(999),
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 6,
                        ),
                        child: Text(
                          'Active Budget Plan',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.labelLarge?.copyWith(
                            color: colorScheme.onSurface,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  IconButton(
                    onPressed: onToggleVisibility,
                    tooltip: isBalanceVisible ? 'Hide balance' : 'Show balance',
                    padding: EdgeInsets.zero,
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints(
                      minWidth: 36,
                      minHeight: 36,
                    ),
                    icon: Icon(
                      isBalanceVisible
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                      color: colorScheme.onPrimary,
                      size: 26,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                'Total Available Budget:',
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
                  balanceText,
                  style: textTheme.displaySmall?.copyWith(
                    color: colorScheme.onPrimary,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.5,
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  'Monthly Spend Progress: $spentLabel / $limitLabel',
                  style: textTheme.labelMedium?.copyWith(
                    color: colorScheme.onPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              ClipRRect(
                borderRadius: const BorderRadius.all(Radius.circular(999)),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 7,
                  backgroundColor: colorScheme.onPrimary.withValues(alpha: 0.2),
                  valueColor: AlwaysStoppedAnimation<Color>(
                    colorScheme.onPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
