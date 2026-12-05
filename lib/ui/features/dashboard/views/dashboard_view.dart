import 'package:material_ui/material_ui.dart';

import '../../../../features/analytics/ui/views/analytics_dashboard_screen.dart';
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

  Future<void> _openAccountsScreen(BuildContext context) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext routeContext) => AccountsView(
          viewModel: accountsViewModel,
          onOpenProfile: profileViewModel == null
              ? null
              : () {
                  Navigator.of(routeContext)
                      .popUntil((Route<dynamic> r) => r.isFirst);
                  _openProfileScreen(context);
                },
          onOpenAnalytics: () {
            Navigator.of(routeContext)
                .popUntil((Route<dynamic> r) => r.isFirst);
            _openAnalyticsScreen(context);
          },
        ),
      ),
    );
  }

  Future<void> _openAnalyticsScreen(BuildContext context) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: '/analytics'),
        builder: (BuildContext routeContext) => AnalyticsDashboardScreen(
          onNavTabSelected: (AppNavTab tab) {
            final NavigatorState nav = Navigator.of(routeContext);
            if (tab == AppNavTab.overview) {
              nav.popUntil((Route<dynamic> r) => r.isFirst);
            } else if (tab == AppNavTab.analytics) {
              nav.popUntil(
                (Route<dynamic> r) =>
                    r.settings.name == '/analytics' || r.isFirst,
              );
            } else if (tab == AppNavTab.budget) {
              nav.popUntil((Route<dynamic> r) => r.isFirst);
              _openAccountsScreen(context);
            } else if (tab == AppNavTab.profile) {
              nav.popUntil((Route<dynamic> r) => r.isFirst);
              _openProfileScreen(context);
            }
          },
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
        builder: (BuildContext routeContext) => ProfileView(
          profileViewModel: profile,
          accountsViewModel: accountsViewModel,
          onOpenAnalytics: () {
            Navigator.of(routeContext)
                .popUntil((Route<dynamic> r) => r.isFirst);
            _openAnalyticsScreen(context);
          },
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
      bottomNavigationBar: AppBottomNavBar(
        selectedTab: AppNavTab.overview,
        onTabSelected: (AppNavTab tab) {
          if (tab == AppNavTab.budget) {
            _openAccountsScreen(context);
          } else if (tab == AppNavTab.analytics) {
            _openAnalyticsScreen(context);
          } else if (tab == AppNavTab.profile) {
            _openProfileScreen(context);
          }
        },
      ),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: combined,
          builder: (BuildContext context, Widget? child) {
            return CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.md,
                    AppSpacing.md,
                    AppSpacing.md,
                    12,
                  ),
                  sliver: SliverToBoxAdapter(
                    child: _DashboardHeader(
                      onProfileTap: () => _openProfileScreen(context),
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.md),
                  sliver: SliverToBoxAdapter(
                    child: DashboardAccountsStrip(
                      accounts: accountsViewModel.accounts,
                      isBalanceVisible: dashboardViewModel.isBalanceVisible,
                      onAccountTap: () => _openAccountsScreen(context),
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
                      monthlyBudgetLimit: dashboardViewModel.monthlyBudgetLimit,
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
                    AppSpacing.md,
                    AppSpacing.md,
                    AppSpacing.lg,
                  ),
                  sliver: SliverToBoxAdapter(
                    child: DashboardQuickCards(
                      goalName: dashboardViewModel.topGoalName,
                      goalCurrentLabel: dashboardViewModel.topGoalCurrentLabel,
                      goalTargetLabel: dashboardViewModel.topGoalTargetLabel,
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

class _DashboardHeader extends StatelessWidget {
  const _DashboardHeader({this.onProfileTap});

  final VoidCallback? onProfileTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Row(
      children: [
        Expanded(
          child: Text(
            'Your Dashboard',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textTheme.headlineSmall?.copyWith(
              color: colorScheme.onSurface,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Material(
          color: colorScheme.surfaceContainerHigh,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onProfileTap,
            child: SizedBox(
              width: 40,
              height: 40,
              child: Icon(
                Icons.person_rounded,
                color: colorScheme.primary,
                size: 22,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
