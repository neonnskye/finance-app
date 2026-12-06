import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../ui/core/theme/app_theme.dart';
import '../../../../ui/core/widgets/app_bottom_nav_bar.dart';
import '../../data/datasources/analytics_data_source.dart';
import '../../data/repositories/analytics_repository.dart';
import '../../domain/goal_savings_calculator.dart';
import '../../domain/models/analytics_goal.dart';
import '../../domain/models/analytics_period.dart';
import '../../domain/models/analytics_series.dart';
import '../../domain/period.dart';
import '../formatters/analytics_money_formatter.dart';
import '../providers/analytics_provider.dart';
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
    this.provider,
    this.repository,
    this.viewModel,
    this.dataSource,
    this.initialPeriod = AnalyticsPeriod.monthly,
    this.clock,
    this.onBackPressed,
    this.onNavTabSelected,
  });

  /// Optional externally managed [AnalyticsProvider].
  final AnalyticsProvider? provider;

  /// Optional [AnalyticsRepository] used when creating an internal provider.
  final AnalyticsRepository? repository;

  /// Optional externally managed legacy view model.
  final GoalSavingsAnalyticsViewModel? viewModel;

  /// Optional legacy read-only data source.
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
  AnalyticsProvider? _provider;
  bool _ownsProvider = false;
  GoalSavingsAnalyticsViewModel? _legacyViewModel;
  bool _ownsLegacyViewModel = false;

  bool get _useLegacyViewModel =>
      widget.viewModel != null || widget.dataSource != null;

  @override
  void initState() {
    super.initState();
    if (_useLegacyViewModel) {
      _ownsLegacyViewModel = widget.viewModel == null;
      _legacyViewModel =
          widget.viewModel ??
          GoalSavingsAnalyticsViewModel(
            dataSource: widget.dataSource,
            initialPeriod: widget.initialPeriod,
            clock: widget.clock,
          );
      if (_ownsLegacyViewModel) {
        unawaited(_legacyViewModel!.load());
      }
    } else {
      _ownsProvider = widget.provider == null;
      _provider =
          widget.provider ??
          AnalyticsProvider(
            repository: widget.repository,
            initialPeriod: _toPeriodType(widget.initialPeriod),
            clock: widget.clock,
          );
      if (_ownsProvider) {
        unawaited(_provider!.load());
      }
    }
  }

  @override
  void dispose() {
    if (_ownsProvider) {
      _provider?.dispose();
    }
    if (_ownsLegacyViewModel) {
      _legacyViewModel?.dispose();
    }
    super.dispose();
  }

  static PeriodType _toPeriodType(AnalyticsPeriod period) {
    return switch (period) {
      AnalyticsPeriod.weekly => PeriodType.week,
      AnalyticsPeriod.monthly => PeriodType.month,
      AnalyticsPeriod.yearly => PeriodType.year,
    };
  }

  @override
  Widget build(BuildContext context) {
    final Listenable listenable = _useLegacyViewModel
        ? _legacyViewModel!
        : _provider!;

    return Scaffold(
      bottomNavigationBar: AppBottomNavBar(
        selectedTab: AppNavTab.analytics,
        onTabSelected: widget.onNavTabSelected,
      ),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: listenable,
          builder: (BuildContext context, Widget? child) {
            final bool isLoading;
            final String currency;
            final String periodBadgeLabel;
            final VoidCallback onCyclePeriod;
            final int totalSavedMinor;
            final List<AnalyticsTimePoint> totalTrendPoints;
            final bool hasTrendData;
            final List<AnalyticsFilterOption> filterOptions;
            final String? selectedGoalId;
            final ValueChanged<String?> onSelectGoal;
            final String selectedGoalTitle;
            final int selectedGoalCurrentMinor;
            final int targetMinor;
            final double selectedGoalProgressRatio;
            final List<AnalyticsTimePoint> selectedGoalBarPoints;
            final bool hasSelectedGoalBarData;
            final String targetsSectionTitle;
            final List<AnalyticsDistributionRow> targetRows;

            if (_useLegacyViewModel) {
              final GoalSavingsAnalyticsViewModel vm = _legacyViewModel!;
              final List<AnalyticsGoal> goals = vm.goals;
              isLoading = vm.isLoading;
              currency = vm.currencyCode;
              periodBadgeLabel = vm.periodBadgeLabel;
              onCyclePeriod = () => unawaited(vm.cyclePeriod());
              totalSavedMinor = vm.totalSavedMinor;
              totalTrendPoints = vm.totalTrendPoints;
              hasTrendData = vm.hasTrendData;
              selectedGoalId = vm.selectedGoalId;
              onSelectGoal = vm.selectGoal;
              selectedGoalTitle = vm.selectedGoalTitle;
              selectedGoalCurrentMinor = vm.selectedGoalCurrentMinor;
              targetMinor = vm.selectedGoalTargetMinor;
              selectedGoalProgressRatio = vm.selectedGoalProgressRatio;
              selectedGoalBarPoints = vm.selectedGoalBarPoints;
              hasSelectedGoalBarData = vm.hasSelectedGoalBarData;
              targetsSectionTitle = vm.targetsSectionTitle;
              filterOptions = [
                AnalyticsFilterOption(id: null, label: 'All (${goals.length})'),
                for (final AnalyticsGoal goal in goals)
                  AnalyticsFilterOption(id: goal.id, label: goal.name),
              ];
              targetRows = [
                for (final AnalyticsGoal goal in vm.otherActiveGoals)
                  AnalyticsDistributionRow(
                    id: goal.id,
                    label: goal.name,
                    valueText:
                        '${AnalyticsMoneyFormatter.formatCompactWithCode(goal.currentMinor, currency)} / ${AnalyticsMoneyFormatter.formatCompact(goal.targetMinor)}',
                    accentColor: Color(goal.colorValue),
                    isSelected: vm.selectedGoalId == goal.id,
                  ),
              ];
            } else {
              final AnalyticsProvider p = _provider!;
              final List<GoalProgress> goals = p.goalProgress;
              isLoading = p.isLoading;
              currency = p.currencyCode;
              periodBadgeLabel = p.periodBadgeLabel;
              onCyclePeriod = () => unawaited(p.cyclePeriod());
              totalSavedMinor = p.totalGoalsContributed;
              totalTrendPoints = p.goalSavingsTrendPoints;
              hasTrendData = p.hasGoalTrendData;
              selectedGoalId = p.selectedGoalId;
              onSelectGoal = p.selectGoal;
              selectedGoalTitle = p.selectedGoalTitle;
              selectedGoalCurrentMinor = p.selectedGoalCurrentAmount;
              targetMinor = p.selectedGoalTargetAmount;
              selectedGoalProgressRatio = p.selectedGoalProgressRatio;
              selectedGoalBarPoints = p.selectedGoalBars;
              hasSelectedGoalBarData = p.hasSelectedGoalBars;
              targetsSectionTitle = p.goalTargetsSectionTitle;
              filterOptions = [
                AnalyticsFilterOption(id: null, label: 'All (${goals.length})'),
                for (final GoalProgress item in goals)
                  AnalyticsFilterOption(
                    id: item.goal.id,
                    label: item.goal.name,
                  ),
              ];
              final List<GoalProgress> otherTargets = p.otherGoalTargets;
              targetRows = [
                for (int i = 0; i < otherTargets.length; i++)
                  AnalyticsDistributionRow(
                    id: otherTargets[i].goal.id,
                    label: otherTargets[i].goal.name,
                    valueText:
                        '${AnalyticsMoneyFormatter.formatCompactWithCode(otherTargets[i].totalContributed, currency)} / ${AnalyticsMoneyFormatter.formatCompact(otherTargets[i].goal.targetAmount)}',
                    accentColor: AnalyticsProvider.colorForKey(
                      otherTargets[i].goal.name,
                      i,
                    ),
                    isSelected: p.selectedGoalId == otherTargets[i].goal.id,
                  ),
              ];
            }

            final String? targetSuffix = targetMinor > 0
                ? '/ ${AnalyticsMoneyFormatter.formatAmount(targetMinor)}'
                : null;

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
                      periodBadgeLabel: periodBadgeLabel,
                      onPeriodBadgePressed: onCyclePeriod,
                    ),
                  ),
                ),
                if (isLoading)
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
                        totalAmountMinor: totalSavedMinor,
                        currencyCode: currency,
                        points: totalTrendPoints,
                        hasData: hasTrendData,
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
                        selectedId: selectedGoalId,
                        selectedFillColor: AnalyticsColors.goalAccent,
                        selectedForegroundColor: AnalyticsColors.onVibrantDark,
                        onSelected: onSelectGoal,
                      ),
                    ),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                    ),
                    sliver: SliverToBoxAdapter(
                      child: AnalyticsSingleBarChartCard(
                        title: selectedGoalTitle,
                        primaryAmountText:
                            AnalyticsMoneyFormatter.formatWithCode(
                              selectedGoalCurrentMinor,
                              currency,
                            ),
                        primaryAmountColor: AnalyticsColors.goalAccent,
                        secondaryAmountText: targetSuffix,
                        secondaryAmountColor: Colors.white,
                        progressRatio: targetMinor > 0
                            ? selectedGoalProgressRatio
                            : null,
                        progressColor: AnalyticsColors.goalAccent,
                        points: selectedGoalBarPoints,
                        hasData: hasSelectedGoalBarData,
                        barColor: AnalyticsColors.goalAccent,
                        highlightedBarColor: AnalyticsColors.goalAccent,
                        valueLabelColor: Colors.white,
                        highlightedValueLabelColor: Colors.white,
                        highlightedAxisLabelColor: Theme.of(context)
                            .colorScheme
                            .onSurfaceVariant,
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
                        title: targetsSectionTitle,
                        rows: targetRows,
                        emptyMessage: 'No active savings targets yet.',
                        onRowTap: onSelectGoal,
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
