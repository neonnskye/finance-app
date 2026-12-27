import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/expense_input.dart';
import '../../../../features/analytics/ui/views/analytics_dashboard_screen.dart';
import '../../../../sms_parser/domain/models/native_sms_queue_models.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_bottom_nav_bar.dart';
import '../../accounts/view_models/accounts_view_model.dart';
import '../../accounts/views/accounts_view.dart';
import '../../profile/view_models/profile_view_model.dart';
import '../../profile/views/profile_view.dart';
import '../../sms_sync/view_models/sms_sync_coordinator.dart';
import '../../sms_sync/views/pending_sms_review_view.dart';
import '../../sms_sync/views/sms_sync_settings_view.dart';
import '../../transactions/view_models/transactions_view_model.dart';
import '../../transactions/views/transactions_view.dart';
import '../view_models/dashboard_view_model.dart';
import 'widgets/add_expense_sheet.dart';
import 'widgets/budget_hero_card.dart';
import 'widgets/dashboard_accounts_strip.dart';
import 'widgets/dashboard_quick_cards.dart';
import 'widgets/recent_transactions_section.dart';

class DashboardView extends StatefulWidget {
  const DashboardView({
    super.key,
    required this.dashboardViewModel,
    required this.accountsViewModel,
    this.transactionsViewModel,
    this.profileViewModel,
    this.smsSyncCoordinator,
    this.onSignOut,
  });

  final DashboardViewModel dashboardViewModel;
  final AccountsViewModel accountsViewModel;
  final TransactionsViewModel? transactionsViewModel;
  final ProfileViewModel? profileViewModel;
  final SmsSyncCoordinator? smsSyncCoordinator;
  final Future<void> Function()? onSignOut;

  @override
  State<DashboardView> createState() => _DashboardViewState();
}

class _DashboardViewState extends State<DashboardView> {
  bool _isHandlingNavigationIntent = false;

  @override
  void initState() {
    super.initState();
    widget.smsSyncCoordinator?.addListener(_onSmsSyncChanged);
    _scheduleNavigationIntentCheck();
  }

  @override
  void didUpdateWidget(covariant DashboardView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.smsSyncCoordinator != widget.smsSyncCoordinator) {
      oldWidget.smsSyncCoordinator?.removeListener(_onSmsSyncChanged);
      widget.smsSyncCoordinator?.addListener(_onSmsSyncChanged);
      _scheduleNavigationIntentCheck();
    }
  }

  @override
  void dispose() {
    widget.smsSyncCoordinator?.removeListener(_onSmsSyncChanged);
    super.dispose();
  }

  void _onSmsSyncChanged() {
    _scheduleNavigationIntentCheck();
  }

  void _scheduleNavigationIntentCheck() {
    final SmsSyncCoordinator? coordinator = widget.smsSyncCoordinator;
    if (_isHandlingNavigationIntent ||
        coordinator == null ||
        coordinator.pendingNavigationIntent == null) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _isHandlingNavigationIntent) {
        return;
      }
      _processPendingNavigationIntent();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  Future<void> _processPendingNavigationIntent() async {
    final SmsSyncCoordinator? coordinator = widget.smsSyncCoordinator;
    if (coordinator == null || _isHandlingNavigationIntent) {
      return;
    }
    final NativeNotificationNavigationIntent? intent = coordinator
        .consumePendingNavigationIntent();
    if (intent == null) {
      return;
    }

    _isHandlingNavigationIntent = true;
    try {
      switch (intent.action) {
        case SmsConfirmationActionType.review:
          await _openPendingSmsReviewScreen(
            context,
            initialTransactionId: intent.transactionId,
          );
        case SmsConfirmationActionType.viewDetails:
          if (widget.transactionsViewModel != null) {
            await _openTransactionsScreen(context);
          } else {
            await _openPendingSmsReviewScreen(
              context,
              initialTransactionId: intent.transactionId,
            );
          }
        case SmsConfirmationActionType.accept:
        case SmsConfirmationActionType.dismiss:
          break;
      }
    } finally {
      if (mounted) {
        _isHandlingNavigationIntent = false;
      }
    }
  }

  Future<void> _openAccountsScreen(
    BuildContext context, {
    bool openAddAccount = false,
  }) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext routeContext) => AccountsView(
          viewModel: widget.accountsViewModel,
          openAddAccountOnLoad: openAddAccount,
          onOpenProfile: widget.profileViewModel == null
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

  Future<void> _openTransactionsScreen(BuildContext context) async {
    final TransactionsViewModel? txVm = widget.transactionsViewModel;
    if (txVm == null) {
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => TransactionsView(
          transactionsViewModel: txVm,
          accountsViewModel: widget.accountsViewModel,
        ),
      ),
    );
  }

  Future<void> _openSmsSyncSettingsScreen(BuildContext context) async {
    final SmsSyncCoordinator? coordinator = widget.smsSyncCoordinator;
    if (coordinator == null) {
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => SmsSyncSettingsView(
          coordinator: coordinator,
          accountsViewModel: widget.accountsViewModel,
        ),
      ),
    );
  }

  Future<void> _openPendingSmsReviewScreen(
    BuildContext context, {
    String? initialTransactionId,
  }) async {
    final SmsSyncCoordinator? coordinator = widget.smsSyncCoordinator;
    if (coordinator == null) {
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext reviewContext) => PendingSmsReviewView(
          coordinator: coordinator,
          accountsViewModel: widget.accountsViewModel,
          initialTransactionId: initialTransactionId,
          onOpenSettings: () => _openSmsSyncSettingsScreen(reviewContext),
        ),
      ),
    );
  }

  Future<void> _openProfileScreen(BuildContext context) async {
    final ProfileViewModel? profile = widget.profileViewModel;
    if (profile == null) {
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext profileContext) => ProfileView(
          profileViewModel: profile,
          accountsViewModel: widget.accountsViewModel,
          onOpenTransactions: widget.transactionsViewModel == null
              ? null
              : () => _openTransactionsScreen(profileContext),
          onOpenSmsSync: widget.smsSyncCoordinator == null
              ? null
              : () => _openSmsSyncSettingsScreen(profileContext),
          onOpenAnalytics: () {
            Navigator.of(profileContext)
                .popUntil((Route<dynamic> r) => r.isFirst);
            _openAnalyticsScreen(context);
          },
          onSignOut: widget.onSignOut,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final Listenable combined = Listenable.merge([
      widget.dashboardViewModel,
      widget.accountsViewModel,
    ]);

    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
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
                          accounts: widget.accountsViewModel.accounts,
                          isBalanceVisible:
                              widget.dashboardViewModel.isBalanceVisible,
                          selectedAccountId:
                              widget.dashboardViewModel.selectedAccountId,
                          onSelectAccount:
                              widget.dashboardViewModel.selectAccount,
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
                          totalBudgetMinor:
                              widget.accountsViewModel.totalLiquidBalanceMinor,
                          currency: widget.accountsViewModel.primaryCurrency,
                          monthlySpent: widget.dashboardViewModel.monthlySpent,
                          monthlyBudgetLimit:
                              widget.dashboardViewModel.monthlyBudgetLimit,
                          progress: widget.dashboardViewModel.spendProgress,
                          isBalanceVisible:
                              widget.dashboardViewModel.isBalanceVisible,
                          onToggleVisibility:
                              widget.dashboardViewModel.toggleBalanceVisibility,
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
                          goalName: widget.dashboardViewModel.topGoalName,
                          goalCurrentLabel:
                              widget.dashboardViewModel.topGoalCurrentLabel,
                          goalTargetLabel:
                              widget.dashboardViewModel.topGoalTargetLabel,
                          goalProgress:
                              widget.dashboardViewModel.topGoalProgress,
                          onQuickAddTap: () => AddExpenseSheet.show(
                            context,
                            accounts: widget.accountsViewModel.accounts,
                            categories: widget.dashboardViewModel.categories,
                            initialAccountId:
                                widget.dashboardViewModel.selectedAccountId,
                            onConfirm: (NewExpenseData data) async {
                              await widget.dashboardViewModel.addExpense(data);
                              await widget.accountsViewModel.loadAccounts();
                              await widget.transactionsViewModel
                                  ?.loadTransactions();
                            },
                          ),
                        ),
                      ),
                    ),
                    SliverPadding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                      ),
                      sliver: SliverToBoxAdapter(
                        child: RecentTransactionsSection(
                          selectedCategory:
                              widget.dashboardViewModel.selectedCategory,
                          categoryItems: widget.dashboardViewModel.categories,
                          selectedCategoryItem:
                              widget.dashboardViewModel.selectedCategoryItem,
                          onSelectCategoryItem:
                              widget.dashboardViewModel.selectCategoryItem,
                          isFilteringByCategory:
                              widget.dashboardViewModel.isFilteringByCategory,
                          isFilteringByAccount:
                              widget.dashboardViewModel.selectedAccountId !=
                              null,
                          onClearAccountFilter: () =>
                              widget.dashboardViewModel.selectAccount(null),
                          transactions: widget.dashboardViewModel.transactions,
                          hasAnyTransactions:
                              widget.dashboardViewModel.hasTransactions,
                          isLoading: widget.dashboardViewModel.isLoading,
                          errorMessage: widget.dashboardViewModel.errorMessage,
                          onSelectCategory:
                              widget.dashboardViewModel.selectCategory,
                          onRetry: widget.dashboardViewModel.loadTransactions,
                          onViewAllPressed: widget.transactionsViewModel == null
                              ? null
                              : () => _openTransactionsScreen(context),
                          onTransactionTap: widget.transactionsViewModel == null
                              ? null
                              : (_) => _openTransactionsScreen(context),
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
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final bool isDark = colorScheme.brightness == Brightness.dark;
    final Color glow = colorScheme.primary;
    final double peakAlpha = isDark ? 0.28 : 0.34;

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: const Alignment(0.0, -1.15),
          radius: 1.35,
          colors: [
            glow.withValues(alpha: peakAlpha),
            glow.withValues(alpha: peakAlpha * (isDark ? 0.42 : 0.52)),
            glow.withValues(alpha: peakAlpha * (isDark ? 0.12 : 0.18)),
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
