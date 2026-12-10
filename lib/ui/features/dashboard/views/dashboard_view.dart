import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_bottom_nav_bar.dart';
import '../../accounts/view_models/accounts_view_model.dart';
import '../../accounts/views/accounts_view.dart';
import '../../profile/view_models/profile_view_model.dart';
import '../../profile/views/profile_view.dart';
import '../view_models/dashboard_view_model.dart';
import 'widgets/budget_hero_card.dart';
import 'widgets/dashboard_accounts_strip.dart';
import 'widgets/dashboard_quick_cards.dart';
import 'widgets/recent_transactions_section.dart';

class DashboardView extends StatelessWidget {
  const DashboardView({
    super.key,
    required this.dashboardViewModel,
    required this.accountsViewModel,
    this.profileViewModel,
  });

  final DashboardViewModel dashboardViewModel;
  final AccountsViewModel accountsViewModel;
  final ProfileViewModel? profileViewModel;

  Future<void> _openAccountsScreen(
    BuildContext context, {
    bool openAddAccount = false,
  }) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => AccountsView(
          viewModel: accountsViewModel,
          openAddAccountOnLoad: openAddAccount,
          onOpenProfile: profileViewModel == null
              ? null
              : () => _openProfileScreen(context),
        ),
      ),
    );
  }

  Future<void> _openProfileScreen(BuildContext context) async {
    final ProfileViewModel? profile = profileViewModel;
    if (profile == null) {
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => ProfileView(
          profileViewModel: profile,
          accountsViewModel: accountsViewModel,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final Listenable combined = Listenable.merge([
      dashboardViewModel,
      accountsViewModel,
    ]);

    return Scaffold(
      backgroundColor: AppColors.darkBackground,
      bottomNavigationBar: AppBottomNavBar(
        selectedTab: AppNavTab.overview,
        onTabSelected: (AppNavTab tab) {
          if (tab == AppNavTab.budget) {
            _openAccountsScreen(context);
          } else if (tab == AppNavTab.profile) {
            _openProfileScreen(context);
          }
        },
      ),
      body: Stack(
        children: [
          const Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 320,
            child: IgnorePointer(child: _DashboardAtmosphericGlow()),
          ),
          SafeArea(
            child: ListenableBuilder(
              listenable: combined,
              builder: (BuildContext context, Widget? child) {
                return CustomScrollView(
                  slivers: [
                    const SliverPadding(
                      padding: EdgeInsets.fromLTRB(
                        AppSpacing.md,
                        16,
                        AppSpacing.md,
                        14,
                      ),
                      sliver: SliverToBoxAdapter(child: _DashboardHeader()),
                    ),
                    SliverPadding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.md),
                      sliver: SliverToBoxAdapter(
                        child: DashboardAccountsStrip(
                          accounts: accountsViewModel.accounts,
                          isBalanceVisible: dashboardViewModel.isBalanceVisible,
                          onAccountTap: () {},
                          onAddAccountTap: () => _openAccountsScreen(
                            context,
                            openAddAccount: true,
                          ),
                        ),
                      ),
                    ),
                    SliverPadding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                      ),
                      sliver: SliverToBoxAdapter(
                        child: BudgetHeroCard(
                          totalBudget: accountsViewModel.totalLiquidBalance,
                          currency: accountsViewModel.primaryCurrency,
                          monthlySpent: dashboardViewModel.monthlySpent,
                          monthlyBudgetLimit:
                              dashboardViewModel.monthlyBudgetLimit,
                          progress: dashboardViewModel.spendProgress,
                          isBalanceVisible: dashboardViewModel.isBalanceVisible,
                          onToggleVisibility:
                              dashboardViewModel.toggleBalanceVisibility,
                        ),
                      ),
                    ),
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.md,
                        20,
                        AppSpacing.md,
                        AppSpacing.lg,
                      ),
                      sliver: SliverToBoxAdapter(
                        child: DashboardQuickCards(
                          goalName: dashboardViewModel.topGoalName,
                          goalCurrentLabel:
                              dashboardViewModel.topGoalCurrentLabel,
                          goalTargetLabel:
                              dashboardViewModel.topGoalTargetLabel,
                          goalProgress: dashboardViewModel.topGoalProgress,
                          onQuickAddTap: () {},
                        ),
                      ),
                    ),
                    SliverPadding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                      ),
                      sliver: SliverToBoxAdapter(
                        child: RecentTransactionsSection(
                          selectedCategory: dashboardViewModel.selectedCategory,
                          transactions: dashboardViewModel.transactions,
                          onSelectCategory: dashboardViewModel.selectCategory,
                        ),
                      ),
                    ),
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

class _DashboardAtmosphericGlow extends StatelessWidget {
  const _DashboardAtmosphericGlow();

  @override
  Widget build(BuildContext context) {
    final Color lime = Theme.of(context).colorScheme.primary;

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: const Alignment(0.0, -1.15),
          radius: 1.35,
          colors: [
            lime.withValues(alpha: 0.28),
            lime.withValues(alpha: 0.11),
            lime.withValues(alpha: 0.03),
            Colors.transparent,
          ],
          stops: const [0.0, 0.38, 0.72, 1.0],
        ),
      ),
    );
  }
}

class _DashboardHeader extends StatelessWidget {
  const _DashboardHeader();

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Text(
      'Your Dashboard',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: textTheme.headlineSmall?.copyWith(
        color: colorScheme.onSurface,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.4,
      ),
    );
  }
}
