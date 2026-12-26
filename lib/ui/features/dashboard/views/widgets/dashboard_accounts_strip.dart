import 'package:material_ui/material_ui.dart';

import '../../../../../domain/models/account.dart';
import '../../../../core/formatters/money_formatter.dart';
import '../../../../core/theme/app_theme.dart';

class DashboardAccountsStrip extends StatelessWidget {
  const DashboardAccountsStrip({
    super.key,
    required this.accounts,
    required this.isBalanceVisible,
    this.selectedAccountId,
    this.onSelectAccount,
    this.onAccountTap,
    this.onAddAccountTap,
  });

  final List<Account> accounts;
  final bool isBalanceVisible;
  final String? selectedAccountId;
  final ValueChanged<String?>? onSelectAccount;
  final VoidCallback? onAccountTap;
  final VoidCallback? onAddAccountTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 106,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
        itemCount: accounts.length + 1,
        separatorBuilder: (BuildContext context, int index) =>
            const SizedBox(width: 10),
        itemBuilder: (BuildContext context, int index) {
          if (index == accounts.length) {
            return _ManageAccountsBox(
              onTap: onAddAccountTap ?? onAccountTap ?? () {},
            );
          }
          final Account account = accounts[index];
          return _DashboardAccountBox(
            account: account,
            isBalanceVisible: isBalanceVisible,
            isSelected: selectedAccountId == account.id,
            onTap: () {
              if (onSelectAccount != null) {
                onSelectAccount!(account.id);
              } else {
                onAccountTap?.call();
              }
            },
          );
        },
      ),
    );
  }
}

class _DashboardAccountBox extends StatelessWidget {
  const _DashboardAccountBox({
    required this.account,
    required this.isBalanceVisible,
    required this.isSelected,
    required this.onTap,
  });

  final Account account;
  final bool isBalanceVisible;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final bool isCash = account.type == AccountType.cash;

    final String digitsText = isBalanceVisible
        ? MoneyFormatter.formatMinorNumber(
            account.balanceMinor,
            account.currency,
          )
        : '••••';

    return Material(
      color: isSelected
          ? colorScheme.primary.withValues(alpha: 0.12)
          : colorScheme.surfaceContainerHigh,
      shape: AppShapes.squircle(
        18,
        side: BorderSide(
          color: isSelected
              ? colorScheme.primary
              : account.isPrimary
              ? colorScheme.primary.withValues(alpha: 0.45)
              : colorScheme.brightness == Brightness.dark
              ? Colors.white.withValues(alpha: 0.08)
              : colorScheme.outlineVariant,
          width: isSelected ? 1.6 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          width: 152,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    DecoratedBox(
                      decoration: ShapeDecoration(
                        color: account.color,
                        shape: AppShapes.squircle(8),
                      ),
                      child: SizedBox(
                        width: 28,
                        height: 28,
                        child: Icon(
                          isCash
                              ? Icons.account_balance_wallet_outlined
                              : Icons.account_balance_rounded,
                          color: Colors.white,
                          size: 15,
                        ),
                      ),
                    ),
                    const Spacer(),
                    Icon(
                      isSelected
                          ? Icons.check_circle_rounded
                          : Icons.chevron_right_rounded,
                      size: 16,
                      color: isSelected
                          ? colorScheme.primary
                          : colorScheme.onSurfaceVariant.withValues(alpha: 0.6),
                    ),
                  ],
                ),
                const Spacer(),
                Text(
                  account.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.labelMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        account.currency.code,
                        style: textTheme.labelSmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                          fontSize: 10,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        digitsText,
                        style: textTheme.titleSmall?.copyWith(
                          color: account.balance < 0
                              ? colorScheme.error
                              : colorScheme.onSurface,
                          fontWeight: FontWeight.w700,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ManageAccountsBox extends StatelessWidget {
  const _ManageAccountsBox({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Material(
      color: colorScheme.surfaceContainerHigh.withValues(alpha: 0.65),
      shape: AppShapes.squircle(
        18,
        side: BorderSide(
          color: colorScheme.brightness == Brightness.dark
              ? Colors.white.withValues(alpha: 0.08)
              : colorScheme.outlineVariant,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          width: 104,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: colorScheme.primary,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: colorScheme.primary.withValues(alpha: 0.30),
                      blurRadius: 12,
                    ),
                  ],
                ),
                child: SizedBox(
                  width: 34,
                  height: 34,
                  child: Icon(
                    Icons.add_rounded,
                    color: colorScheme.onPrimary,
                    size: 20,
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'Account',
                style: textTheme.labelSmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
