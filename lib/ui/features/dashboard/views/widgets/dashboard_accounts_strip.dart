import 'package:material_ui/material_ui.dart';

import '../../../../../domain/models/account.dart';
import '../../../../core/formatters/money_formatter.dart';
import '../../../../core/theme/app_theme.dart';

class DashboardAccountsStrip extends StatelessWidget {
  const DashboardAccountsStrip({
    super.key,
    required this.accounts,
    required this.isBalanceVisible,
    required this.onSelectAccount,
    required this.onManageAccountsTap,
    this.selectedAccountId,
  });

  final List<Account> accounts;
  final bool isBalanceVisible;
  final String? selectedAccountId;
  final ValueChanged<String> onSelectAccount;
  final VoidCallback onManageAccountsTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 108,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
        itemCount: accounts.length + 1,
        separatorBuilder: (BuildContext context, int index) =>
            const SizedBox(width: 12),
        itemBuilder: (BuildContext context, int index) {
          if (index == accounts.length) {
            return _ManageAccountsBox(onTap: onManageAccountsTap);
          }
          final Account account = accounts[index];
          return _DashboardAccountBox(
            account: account,
            isBalanceVisible: isBalanceVisible,
            isSelected: account.id == selectedAccountId,
            hasSelection: selectedAccountId != null,
            onTap: () => onSelectAccount(account.id),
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
    required this.hasSelection,
    required this.onTap,
  });

  final Account account;
  final bool isBalanceVisible;
  final bool isSelected;
  final bool hasSelection;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    final String balanceText = isBalanceVisible
        ? MoneyFormatter.formatCentsWithCode(
            account.balanceCents,
            account.currency,
          )
        : '${account.currency.code} ••••';
    final int count = account.transactionCount;
    final String txLabel =
        '$count ${count == 1 ? 'transaction' : 'transactions'}';

    final bool showPrimaryOutline = account.isPrimary && !hasSelection;
    final Color cardColor = isSelected
        ? Color.alphaBlend(
            colorScheme.primary.withValues(alpha: 0.1),
            colorScheme.surfaceContainerHigh,
          )
        : colorScheme.surfaceContainerHigh;
    final Color borderColor = isSelected
        ? colorScheme.primary
        : showPrimaryOutline
        ? colorScheme.primary.withValues(alpha: 0.5)
        : colorScheme.outlineVariant;
    final double borderWidth = isSelected
        ? 2
        : showPrimaryOutline
        ? 1.5
        : 1;

    return Semantics(
      selected: isSelected,
      button: true,
      child: Material(
        color: cardColor,
        shape: RoundedRectangleBorder(
          borderRadius: const BorderRadius.all(Radius.circular(AppSpacing.md)),
          side: BorderSide(color: borderColor, width: borderWidth),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: 156,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          account.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.titleSmall?.copyWith(
                            color: colorScheme.onSurface,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: account.color,
                          shape: BoxShape.circle,
                        ),
                        child: const SizedBox(width: 12, height: 12),
                      ),
                    ],
                  ),
                  const Spacer(),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      balanceText,
                      style: textTheme.titleSmall?.copyWith(
                        color: account.balanceCents < 0
                            ? colorScheme.error
                            : colorScheme.onSurface,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    txLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.labelSmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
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
      color: colorScheme.surfaceContainerHigh.withValues(alpha: 0.6),
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.all(Radius.circular(AppSpacing.md)),
        side: BorderSide(color: colorScheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          width: 112,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.playlist_add_rounded,
                color: colorScheme.primary,
                size: 26,
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Account',
                style: textTheme.labelMedium?.copyWith(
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
