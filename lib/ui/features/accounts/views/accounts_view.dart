import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/account.dart';
import '../../../core/formatters/money_formatter.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_bottom_nav_bar.dart';
import '../view_models/accounts_view_model.dart';
import 'widgets/account_card.dart';
import 'widgets/add_account_sheet.dart';
import 'widgets/liquid_balance_hero_card.dart';

class AccountsView extends StatefulWidget {
  const AccountsView({
    super.key,
    required this.viewModel,
    this.onOpenProfile,
    this.openAddAccountOnLoad = false,
  });

  final AccountsViewModel viewModel;
  final VoidCallback? onOpenProfile;
  final bool openAddAccountOnLoad;

  @override
  State<AccountsView> createState() => _AccountsViewState();
}

class _AccountsViewState extends State<AccountsView> {
  @override
  void initState() {
    super.initState();
    if (widget.openAddAccountOnLoad) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          unawaited(_openAddAccountSheet(context));
        }
      });
    }
  }

  Future<void> _openAddAccountSheet(BuildContext context) async {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final AddAccountResult? result =
        await showModalBottomSheet<AddAccountResult>(
          context: context,
          isScrollControlled: true,
          backgroundColor: colorScheme.surfaceContainerHigh,
          shape: AppShapes.topSquircle(24),
          builder: (BuildContext context) => const AddAccountSheet(),
        );

    if (result == null) {
      return;
    }

    await widget.viewModel.addAccount(
      name: result.name,
      subtitle: result.subtitle,
      balance: result.balance,
      currency: result.currency,
      type: result.type,
      color: result.color,
      isPrimary: result.isPrimary,
    );
  }

  Future<void> _openEditAccountSheet(
    BuildContext context,
    Account account,
  ) async {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final AddAccountResult? result =
        await showModalBottomSheet<AddAccountResult>(
          context: context,
          isScrollControlled: true,
          backgroundColor: colorScheme.surfaceContainerHigh,
          shape: AppShapes.topSquircle(24),
          builder: (BuildContext context) =>
              AddAccountSheet(initialAccount: account),
        );

    if (result == null) {
      return;
    }

    await widget.viewModel.updateAccount(
      existing: account,
      name: result.name,
      subtitle: result.subtitle,
      balance: result.balance,
      currency: result.currency,
      type: result.type,
      color: result.color,
      isPrimary: result.isPrimary,
    );
  }

  Future<void> _confirmDeleteAccount(
    BuildContext context,
    Account account,
  ) async {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          backgroundColor: colorScheme.surfaceContainerHigh,
          title: const Text('Remove account?'),
          content: Text(
            'Remove "${account.name}" from your saved accounts? This cannot be undone.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              style: FilledButton.styleFrom(
                backgroundColor: colorScheme.error,
                foregroundColor: colorScheme.onError,
              ),
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );

    if (confirmed ?? false) {
      await widget.viewModel.deleteAccount(account.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final AccountsViewModel viewModel = widget.viewModel;

    return Scaffold(
      bottomNavigationBar: AppBottomNavBar(
        selectedTab: AppNavTab.budget,
        onTabSelected: (AppNavTab tab) {
          if (tab == AppNavTab.overview) {
            Navigator.of(context).popUntil((Route<dynamic> r) => r.isFirst);
          } else if (tab == AppNavTab.profile) {
            widget.onOpenProfile?.call();
          }
        },
      ),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: viewModel,
          builder: (BuildContext context, Widget? child) {
            final List<Account> bankAccounts = viewModel.bankAccounts;
            final List<Account> cashAccounts = viewModel.cashAccounts;

            return CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.md,
                    AppSpacing.md,
                    AppSpacing.md,
                    AppSpacing.md,
                  ),
                  sliver: SliverToBoxAdapter(
                    child: _AccountsHeader(
                      onAddPressed: () => _openAddAccountSheet(context),
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                  ),
                  sliver: SliverToBoxAdapter(
                    child: LiquidBalanceHeroCard(
                      totalBalance: viewModel.totalLiquidBalance,
                      bankTotal: viewModel.bankTotal,
                      cashTotal: viewModel.cashTotal,
                      bankPercentage: viewModel.bankPercentage,
                      cashPercentage: viewModel.cashPercentage,
                      currency: viewModel.primaryCurrency,
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.md,
                    AppSpacing.md,
                    AppSpacing.md,
                    AppSpacing.sm,
                  ),
                  sliver: SliverToBoxAdapter(
                    child: _FilterBar(
                      selectedFilter: viewModel.selectedFilter,
                      totalCount: viewModel.accounts.length,
                      bankCount: bankAccounts.length,
                      cashCount: cashAccounts.length,
                      onSelect: viewModel.setFilter,
                    ),
                  ),
                ),
                if (viewModel.isLoading)
                  const SliverPadding(
                    padding: EdgeInsets.all(AppSpacing.xl),
                    sliver: SliverToBoxAdapter(
                      child: Center(child: CircularProgressIndicator()),
                    ),
                  )
                else if (viewModel.accounts.isEmpty)
                  SliverPadding(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    sliver: SliverToBoxAdapter(
                      child: _EmptyAccountsState(
                        onAddPressed: () => _openAddAccountSheet(context),
                      ),
                    ),
                  )
                else ...[
                  if (viewModel.showBankSection) ...[
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.md,
                        AppSpacing.md,
                        AppSpacing.md,
                        AppSpacing.sm,
                      ),
                      sliver: SliverToBoxAdapter(
                        child: _SectionHeader(
                          title:
                              'LINKED BANK ACCOUNTS (${bankAccounts.length})',
                          totalLabel: MoneyFormatter.formatWithCode(
                            viewModel.bankTotal,
                            viewModel.primaryCurrency,
                          ),
                          totalColor: colorScheme.secondary,
                        ),
                      ),
                    ),
                    SliverPadding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                      ),
                      sliver: SliverList.separated(
                        itemCount: bankAccounts.length,
                        separatorBuilder: (BuildContext context, int index) =>
                            const SizedBox(height: 12),
                        itemBuilder: (BuildContext context, int index) {
                          final Account account = bankAccounts[index];
                          return AccountCard(
                            account: account,
                            onEdit: () =>
                                _openEditAccountSheet(context, account),
                            onDelete: () =>
                                _confirmDeleteAccount(context, account),
                          );
                        },
                      ),
                    ),
                  ],
                  if (viewModel.showCashSection) ...[
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.md,
                        AppSpacing.lg,
                        AppSpacing.md,
                        AppSpacing.sm,
                      ),
                      sliver: SliverToBoxAdapter(
                        child: _SectionHeader(
                          title: 'CASH IN HAND (${cashAccounts.length})',
                          totalLabel: MoneyFormatter.formatWithCode(
                            viewModel.cashTotal,
                            viewModel.primaryCurrency,
                          ),
                          totalColor: colorScheme.primary,
                        ),
                      ),
                    ),
                    SliverPadding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                      ),
                      sliver: SliverList.separated(
                        itemCount: cashAccounts.length,
                        separatorBuilder: (BuildContext context, int index) =>
                            const SizedBox(height: 12),
                        itemBuilder: (BuildContext context, int index) {
                          final Account account = cashAccounts[index];
                          return AccountCard(
                            account: account,
                            onEdit: () =>
                                _openEditAccountSheet(context, account),
                            onDelete: () =>
                                _confirmDeleteAccount(context, account),
                          );
                        },
                      ),
                    ),
                  ],
                ],
                const SliverToBoxAdapter(
                  child: SizedBox(height: AppSpacing.lg),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _EmptyAccountsState extends StatelessWidget {
  const _EmptyAccountsState({required this.onAddPressed});

  final VoidCallback onAddPressed;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return DecoratedBox(
      decoration: ShapeDecoration(
        color: colorScheme.surfaceContainerHigh,
        shape: AppShapes.squircle(
          AppSpacing.md,
          side: BorderSide(color: colorScheme.outlineVariant),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          children: [
            Icon(
              Icons.account_balance_wallet_outlined,
              size: 36,
              color: colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'No accounts yet',
              style: textTheme.titleMedium?.copyWith(
                color: colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Tap + to add your first bank account or cash wallet.',
              textAlign: TextAlign.center,
              style: textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            FilledButton.icon(
              onPressed: onAddPressed,
              icon: const Icon(Icons.add),
              label: const Text('Add Account'),
              style: FilledButton.styleFrom(
                backgroundColor: colorScheme.primary,
                foregroundColor: colorScheme.onPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AccountsHeader extends StatelessWidget {
  const _AccountsHeader({required this.onAddPressed});

  final VoidCallback onAddPressed;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Row(
      children: [
        Material(
          color: colorScheme.surfaceContainerHigh,
          shape: AppShapes.squircle(
            12,
            side: BorderSide(color: colorScheme.outlineVariant),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => Navigator.of(context).maybePop(),
            child: SizedBox(
              width: 40,
              height: 40,
              child: Icon(Icons.chevron_left, color: colorScheme.onSurface),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            'Bank & Cash Balances',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textTheme.titleLarge?.copyWith(
              color: colorScheme.onSurface,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Material(
          color: colorScheme.secondaryContainer,
          shape: AppShapes.squircle(
            12,
            side: BorderSide(color: colorScheme.primary, width: 1.5),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onAddPressed,
            child: SizedBox(
              width: 40,
              height: 40,
              child: Icon(Icons.add, color: colorScheme.primary),
            ),
          ),
        ),
      ],
    );
  }
}

class _FilterBar extends StatelessWidget {
  const _FilterBar({
    required this.selectedFilter,
    required this.totalCount,
    required this.bankCount,
    required this.cashCount,
    required this.onSelect,
  });

  final AccountFilter selectedFilter;
  final int totalCount;
  final int bankCount;
  final int cashCount;
  final ValueChanged<AccountFilter> onSelect;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _FilterPill(
            label: 'All ($totalCount)',
            selected: selectedFilter == AccountFilter.all,
            accentBorder: false,
            onTap: () => onSelect(AccountFilter.all),
          ),
          const SizedBox(width: AppSpacing.sm),
          _FilterPill(
            label: 'Bank Accounts ($bankCount)',
            selected: selectedFilter == AccountFilter.bank,
            accentBorder: true,
            onTap: () => onSelect(AccountFilter.bank),
          ),
          const SizedBox(width: AppSpacing.sm),
          _FilterPill(
            label: 'Cash Wallets ($cashCount)',
            selected: selectedFilter == AccountFilter.cash,
            accentBorder: false,
            onTap: () => onSelect(AccountFilter.cash),
          ),
        ],
      ),
    );
  }
}

class _FilterPill extends StatelessWidget {
  const _FilterPill({
    required this.label,
    required this.selected,
    required this.accentBorder,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool accentBorder;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    final Color backgroundColor = selected
        ? colorScheme.primary
        : colorScheme.surfaceContainerHigh;
    final Color borderColor = selected
        ? colorScheme.primary
        : accentBorder
        ? colorScheme.primary.withValues(alpha: 0.45)
        : colorScheme.outlineVariant;
    final Color textColor = selected
        ? colorScheme.onPrimary
        : accentBorder
        ? colorScheme.primary
        : colorScheme.onSurfaceVariant;

    return GestureDetector(
      onTap: onTap,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: backgroundColor,
          borderRadius: const BorderRadius.all(Radius.circular(999)),
          border: Border.all(color: borderColor),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Text(
            label,
            style: textTheme.labelLarge?.copyWith(
              color: textColor,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
    required this.totalLabel,
    required this.totalColor,
  });

  final String title;
  final String totalLabel;
  final Color totalColor;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: textTheme.labelMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
            ),
          ),
        ),
        Text(
          totalLabel,
          style: textTheme.labelLarge?.copyWith(
            color: totalColor,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}
