import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/account.dart';
import '../../../../domain/models/currency.dart';
import '../../../core/formatters/money_formatter.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_bottom_nav_bar.dart';
import '../view_models/accounts_view_model.dart';
import 'widgets/account_card.dart';
import 'widgets/add_account_sheet.dart';

class AccountsView extends StatefulWidget {
  const AccountsView({
    super.key,
    required this.viewModel,
    this.onOpenProfile,
    this.onOpenAnalytics,
    this.openAddAccountOnLoad = false,
  });

  final AccountsViewModel viewModel;
  final VoidCallback? onOpenProfile;
  final VoidCallback? onOpenAnalytics;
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
      balanceMinor: result.balanceMinor,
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
    bool deleteRequested = false;

    final AddAccountResult? result =
        await showModalBottomSheet<AddAccountResult>(
          context: context,
          isScrollControlled: true,
          backgroundColor: colorScheme.surfaceContainerHigh,
          shape: AppShapes.topSquircle(24),
          builder: (BuildContext sheetContext) => AddAccountSheet(
            initialAccount: account,
            onDelete: () {
              deleteRequested = true;
              Navigator.of(sheetContext).pop();
            },
          ),
        );

    if (!mounted) {
      return;
    }

    if (deleteRequested) {
      await _confirmDeleteAccount(this.context, account);
      return;
    }

    if (result == null) {
      return;
    }

    await widget.viewModel.updateAccount(
      existing: account,
      name: result.name,
      subtitle: result.subtitle,
      balanceMinor: result.balanceMinor,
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
    final AccountsViewModel viewModel = widget.viewModel;

    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      bottomNavigationBar: AppBottomNavBar(
        selectedTab: AppNavTab.budget,
        onTabSelected: (AppNavTab tab) {
          if (tab == AppNavTab.overview) {
            Navigator.of(context).popUntil((Route<dynamic> r) => r.isFirst);
          } else if (tab == AppNavTab.analytics) {
            widget.onOpenAnalytics?.call();
          } else if (tab == AppNavTab.profile) {
            widget.onOpenProfile?.call();
          }
        },
      ),
      body: Stack(
        children: [
          const Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 300,
            child: IgnorePointer(child: _AtmosphericLimeGlow()),
          ),
          SafeArea(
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
                        12,
                        AppSpacing.md,
                        AppSpacing.sm,
                      ),
                      sliver: SliverToBoxAdapter(
                        child: _BalancesTopBar(
                          onAddPressed: () => _openAddAccountSheet(context),
                        ),
                      ),
                    ),
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.lg,
                        28,
                        AppSpacing.lg,
                        32,
                      ),
                      sliver: SliverToBoxAdapter(
                        child: _FloatingTotalBalance(
                          totalBalance: viewModel.totalLiquidBalance,
                          bankTotal: viewModel.bankTotal,
                          cashTotal: viewModel.cashTotal,
                          currency: viewModel.primaryCurrency,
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
                      if (bankAccounts.isNotEmpty) ...[
                        const SliverPadding(
                          padding: EdgeInsets.fromLTRB(
                            20,
                            AppSpacing.sm,
                            20,
                            10,
                          ),
                          sliver: SliverToBoxAdapter(
                            child: _SectionHeader(title: 'BANK ACCOUNTS'),
                          ),
                        ),
                        SliverPadding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.md,
                          ),
                          sliver: SliverToBoxAdapter(
                            child: _GroupedAccountsContainer(
                              accounts: bankAccounts,
                              onAccountTap: (Account account) =>
                                  _openEditAccountSheet(context, account),
                            ),
                          ),
                        ),
                      ],
                      if (cashAccounts.isNotEmpty) ...[
                        const SliverPadding(
                          padding: EdgeInsets.fromLTRB(
                            20,
                            AppSpacing.lg,
                            20,
                            10,
                          ),
                          sliver: SliverToBoxAdapter(
                            child: _SectionHeader(title: 'CASH'),
                          ),
                        ),
                        SliverPadding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.md,
                          ),
                          sliver: SliverToBoxAdapter(
                            child: _GroupedAccountsContainer(
                              accounts: cashAccounts,
                              onAccountTap: (Account account) =>
                                  _openEditAccountSheet(context, account),
                            ),
                          ),
                        ),
                      ],
                    ],
                    const SliverToBoxAdapter(
                      child: SizedBox(height: AppSpacing.xl),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _AtmosphericLimeGlow extends StatelessWidget {
  const _AtmosphericLimeGlow();

  @override
  Widget build(BuildContext context) {
    final Color lime = Theme.of(context).colorScheme.primary;

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: const Alignment(0.0, -1.15),
          radius: 1.35,
          colors: [
            lime.withValues(alpha: 0.30),
            lime.withValues(alpha: 0.12),
            lime.withValues(alpha: 0.03),
            Colors.transparent,
          ],
          stops: const [0.0, 0.38, 0.72, 1.0],
        ),
      ),
    );
  }
}

class _BalancesTopBar extends StatelessWidget {
  const _BalancesTopBar({required this.onAddPressed});

  final VoidCallback onAddPressed;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Row(
      children: [
        Material(
          color: colorScheme.brightness == Brightness.dark
              ? Colors.white.withValues(alpha: 0.07)
              : colorScheme.surfaceContainerHigh,
          shape: CircleBorder(
            side: BorderSide(
              color: colorScheme.brightness == Brightness.dark
                  ? Colors.white.withValues(alpha: 0.12)
                  : colorScheme.outlineVariant,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => Navigator.of(context).maybePop(),
            child: SizedBox(
              width: 40,
              height: 40,
              child: Icon(
                Icons.chevron_left_rounded,
                color: colorScheme.onSurface,
                size: 24,
              ),
            ),
          ),
        ),
        Expanded(
          child: Text(
            'Balances',
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textTheme.titleMedium?.copyWith(
              color: colorScheme.onSurface,
              fontWeight: FontWeight.w700,
              fontSize: 18,
            ),
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: colorScheme.primary.withValues(alpha: 0.35),
                blurRadius: 18,
                spreadRadius: 1,
              ),
            ],
          ),
          child: Material(
            color: colorScheme.primary,
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onAddPressed,
              child: SizedBox(
                width: 40,
                height: 40,
                child: Icon(
                  Icons.add_rounded,
                  color: colorScheme.onPrimary,
                  size: 24,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _FloatingTotalBalance extends StatelessWidget {
  const _FloatingTotalBalance({
    required this.totalBalance,
    required this.bankTotal,
    required this.cashTotal,
    required this.currency,
  });

  final double totalBalance;
  final double bankTotal;
  final double cashTotal;
  final Currency currency;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: colorScheme.primary,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: colorScheme.primary.withValues(alpha: 0.6),
                    blurRadius: 6,
                  ),
                ],
              ),
              child: const SizedBox(width: 6, height: 6),
            ),
            const SizedBox(width: AppSpacing.sm),
            Text(
              'TOTAL BALANCE',
              style: textTheme.labelSmall?.copyWith(
                color: colorScheme.onSurface.withValues(alpha: 0.72),
                fontWeight: FontWeight.w600,
                letterSpacing: 1.4,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                currency.code,
                style: textTheme.headlineMedium?.copyWith(
                  color: colorScheme.primary,
                  fontWeight: FontWeight.w800,
                  fontSize: 28,
                ),
              ),
              const SizedBox(width: 10),
              Text(
                MoneyFormatter.formatNumber(totalBalance),
                style: textTheme.displayLarge?.copyWith(
                  color: colorScheme.onSurface,
                  fontWeight: FontWeight.w800,
                  fontSize: 48,
                  letterSpacing: -1.2,
                  height: 1.05,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        _BalanceSplitPill(bankTotal: bankTotal, cashTotal: cashTotal),
      ],
    );
  }
}

class _BalanceSplitPill extends StatelessWidget {
  const _BalanceSplitPill({required this.bankTotal, required this.cashTotal});

  final double bankTotal;
  final double cashTotal;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return DecoratedBox(
      decoration: ShapeDecoration(
        color: Colors.white.withValues(alpha: 0.04),
        shape: StadiumBorder(
          side: BorderSide(color: colorScheme.primary.withValues(alpha: 0.28)),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Bank ',
                style: textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w500,
                ),
              ),
              Text(
                MoneyFormatter.formatNumber(bankTotal),
                style: textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurface,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: colorScheme.primary,
                    shape: BoxShape.circle,
                  ),
                  child: const SizedBox(width: 4, height: 4),
                ),
              ),
              Text(
                'Cash ',
                style: textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w500,
                ),
              ),
              Text(
                MoneyFormatter.formatNumber(cashTotal),
                style: textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurface,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GroupedAccountsContainer extends StatelessWidget {
  const _GroupedAccountsContainer({
    required this.accounts,
    required this.onAccountTap,
  });

  final List<Account> accounts;
  final ValueChanged<Account> onAccountTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;

    return Material(
      color: colorScheme.surfaceContainerHigh,
      shape: AppShapes.squircle(
        20,
        side: BorderSide(
          color: colorScheme.brightness == Brightness.dark
              ? Colors.white.withValues(alpha: 0.08)
              : colorScheme.outlineVariant,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (int i = 0; i < accounts.length; i++) ...[
            AccountCard(
              account: accounts[i],
              onTap: () => onAccountTap(accounts[i]),
            ),
            if (i < accounts.length - 1)
              Divider(
                height: 1,
                indent: 72,
                endIndent: AppSpacing.md,
                color: colorScheme.brightness == Brightness.dark
                    ? Colors.white.withValues(alpha: 0.06)
                    : colorScheme.outlineVariant,
              ),
          ],
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Text(
      title,
      style: textTheme.labelMedium?.copyWith(
        color: colorScheme.onSurfaceVariant,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.9,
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
          20,
          side: BorderSide(
            color: colorScheme.brightness == Brightness.dark
                ? Colors.white.withValues(alpha: 0.08)
                : colorScheme.outlineVariant,
          ),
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
                shape: AppShapes.squircle(14),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
