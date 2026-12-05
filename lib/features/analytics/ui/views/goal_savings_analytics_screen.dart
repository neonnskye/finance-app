import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../ui/core/theme/app_theme.dart';
import '../../../../ui/core/widgets/app_bottom_nav_bar.dart';
import '../../data/datasources/analytics_data_source.dart';
import '../../domain/models/analytics_goal.dart';
import '../../domain/models/analytics_period.dart';
import '../formatters/analytics_money_formatter.dart';
import '../view_models/goal_savings_analytics_view_model.dart';
import 'widgets/analytics_area_line_chart_card.dart';
import 'widgets/analytics_colors.dart';
import 'widgets/analytics_distribution_list_card.dart';
import 'widgets/analytics_filter_pill_bar.dart';
import 'widgets/analytics_header.dart';
import 'widgets/analytics_single_bar_chart_card.dart';

/// Goal Savings Analytics screen displaying total goal savings trend, goal
/// filter pills, selected goal progress and contribution bars, and other active
/// savings targets.
class GoalSavingsAnalyticsScreen extends StatefulWidget {
  /// Creates a [GoalSavingsAnalyticsScreen].
  const GoalSavingsAnalyticsScreen({
    super.key,
    this.viewModel,
    this.dataSource,
    this.initialPeriod = AnalyticsPeriod.monthly,
    this.clock,
    this.onBackPressed,
    this.onNavTabSelected,
  });

  /// Optional externally managed view model.
  final GoalSavingsAnalyticsViewModel? viewModel;

  /// Optional read-only data source used when [viewModel] is omitted.
  final AnalyticsDataSource? dataSource;

  /// Initial period granularity when creating an internal view model.
  final AnalyticsPeriod initialPeriod;

  /// Optional clock used for deterministic date calculations.
  final DateTime Function()? clock;

  /// Optional back button handler.
  final VoidCallback? onBackPressed;

  /// Optional bottom navigation bar handler.
  final ValueChanged<AppNavTab>? onNavTabSelected;

  @override
  State<GoalSavingsAnalyticsScreen> createState() =>
      _GoalSavingsAnalyticsScreenState();
}

class _GoalSavingsAnalyticsScreenState
    extends State<GoalSavingsAnalyticsScreen> {
  late final GoalSavingsAnalyticsViewModel _viewModel;
  late final bool _ownsViewModel;

  @override
  void initState() {
    super.initState();
    _ownsViewModel = widget.viewModel == null;
    _viewModel =
        widget.viewModel ??
        GoalSavingsAnalyticsViewModel(
          dataSource: widget.dataSource,
          initialPeriod: widget.initialPeriod,
          clock: widget.clock,
        );
    if (_ownsViewModel) {
      unawaited(_viewModel.load());
    }
  }

  @override
  void dispose() {
    if (_ownsViewModel) {
      _viewModel.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      bottomNavigationBar: AppBottomNavBar(
        selectedTab: AppNavTab.analytics,
        onTabSelected: widget.onNavTabSelected,
      ),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: _viewModel,
          builder: (BuildContext context, Widget? child) {
            final List<AnalyticsGoal> goals = _viewModel.goals;
            final String currency = _viewModel.currencyCode;
            final int targetMinor = _viewModel.selectedGoalTargetMinor;
            final String? targetSuffix = targetMinor > 0
                ? '/ ${AnalyticsMoneyFormatter.formatAmount(targetMinor)}'
                : null;

            final List<AnalyticsFilterOption> filterOptions = [
              AnalyticsFilterOption(id: null, label: 'All (${goals.length})'),
              for (final AnalyticsGoal goal in goals)
                AnalyticsFilterOption(id: goal.id, label: goal.name),
            ];

            final List<AnalyticsDistributionRow> targetRows = [
              for (final AnalyticsGoal goal in _viewModel.otherActiveGoals)
                AnalyticsDistributionRow(
                  id: goal.id,
                  label: goal.name,
                  valueText:
                      '${AnalyticsMoneyFormatter.formatCompactWithCode(goal.currentMinor, currency)} / ${AnalyticsMoneyFormatter.formatCompact(goal.targetMinor)}',
                  accentColor: Color(goal.colorValue),
                  isSelected: _viewModel.selectedGoalId == goal.id,
                ),
            ];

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
                    child: AnalyticsHeader(
                      title: 'Goal Savings Analytics',
                      onBackPressed: widget.onBackPressed,
                      periodBadgeLabel: _viewModel.periodBadgeLabel,
                      onPeriodBadgePressed: () {
                        unawaited(_viewModel.cyclePeriod());
                      },
                    ),
                  ),
                ),
                if (_viewModel.isLoading)
                  const SliverPadding(
                    padding: EdgeInsets.all(AppSpacing.xl),
                    sliver: SliverToBoxAdapter(
                      child: Center(child: CircularProgressIndicator()),
                    ),
                  )
                else ...[
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                    ),
                    sliver: SliverToBoxAdapter(
                      child: AnalyticsAreaLineChartCard(
                        totalAmountMinor: _viewModel.totalSavedMinor,
                        currencyCode: currency,
                        points: _viewModel.totalTrendPoints,
                        hasData: _viewModel.hasTrendData,
                        accentColor: AnalyticsColors.goalAccent,
                        surfaceColor: AnalyticsColors.goalHeroSurface,
                        emptyMessage:
                            'No goal savings contributions recorded yet.',
                      ),
                    ),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.md,
                      AppSpacing.md,
                      AppSpacing.md,
                      AppSpacing.md,
                    ),
                    sliver: SliverToBoxAdapter(
                      child: AnalyticsFilterPillBar(
                        options: filterOptions,
                        selectedId: _viewModel.selectedGoalId,
                        selectedFillColor: AnalyticsColors.goalAccent,
                        selectedForegroundColor: AnalyticsColors.onVibrantDark,
                        onSelected: _viewModel.selectGoal,
                      ),
                    ),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                    ),
                    sliver: SliverToBoxAdapter(
                      child: AnalyticsSingleBarChartCard(
                        title: _viewModel.selectedGoalTitle,
                        primaryAmountText:
                            AnalyticsMoneyFormatter.formatWithCode(
                              _viewModel.selectedGoalCurrentMinor,
                              currency,
                            ),
                        primaryAmountColor: AnalyticsColors.incomeAccent,
                        secondaryAmountText: targetSuffix,
                        progressRatio: targetMinor > 0
                            ? _viewModel.selectedGoalProgressRatio
                            : null,
                        progressColor: AnalyticsColors.incomeAccent,
                        points: _viewModel.selectedGoalBarPoints,
                        hasData: _viewModel.hasSelectedGoalBarData,
                        barColor: AnalyticsColors.goalAccent,
                        highlightedBarColor: AnalyticsColors.incomeAccent,
                        highlightedValueLabelColor:
                            AnalyticsColors.incomeAccent,
                        highlightedAxisLabelColor: AnalyticsColors.incomeAccent,
                        emptyMessage: 'No contributions recorded for this savings target.',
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
                      child: AnalyticsDistributionListCard(
                        title: _viewModel.targetsSectionTitle,
                        rows: targetRows,
                        emptyMessage: 'No active savings targets yet.',
                        onRowTap: _viewModel.selectGoal,
                      ),
                    ),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}
