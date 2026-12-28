import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../ui/core/theme/app_theme.dart';
import '../../../../ui/core/widgets/app_bottom_nav_bar.dart';
import '../../data/repositories/analytics_repository.dart';
import '../../domain/goal_savings_calculator.dart';
import '../../domain/models/analytics_period.dart';
import '../../domain/period.dart';
import '../formatters/analytics_money_formatter.dart';
import '../providers/analytics_preferences_controller.dart';
import '../providers/analytics_provider.dart';
import 'theme/analytics_theme.dart';
import 'widgets/analytics_category_breakdown_chart_card.dart';
import 'widgets/analytics_category_filter_bar.dart';
import 'widgets/analytics_category_list.dart';
import 'widgets/analytics_screen_header.dart';
import 'widgets/analytics_total_trend_chart_card.dart';

/// Goal Savings Analytics screen displaying total goal savings trend, goal
/// filter pills, selected goal progress and contribution breakdown, and other
/// active savings targets.
class GoalSavingsAnalyticsScreen extends StatefulWidget {
  /// Creates a [GoalSavingsAnalyticsScreen].
  const GoalSavingsAnalyticsScreen({
    super.key,
    this.provider,
    this.repository,
    this.initialPeriod = AnalyticsPeriod.monthly,
    this.clock,
    this.onBackPressed,
    this.onNavTabSelected,
  });

  /// Optional externally managed [AnalyticsProvider].
  final AnalyticsProvider? provider;

  /// Optional [AnalyticsRepository] used when creating an internal provider.
  final AnalyticsRepository? repository;

  /// Initial period granularity when creating an internal provider.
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
  late final AnalyticsProvider _provider;
  late final bool _ownsProvider;

  @override
  void initState() {
    super.initState();
    _ownsProvider = widget.provider == null;
    _provider =
        widget.provider ??
        AnalyticsProvider(
          repository: widget.repository,
          initialPeriod: _toPeriodType(widget.initialPeriod),
          clock: widget.clock,
        );
    if (_ownsProvider) {
      unawaited(_provider.load());
    }
  }

  @override
  void dispose() {
    if (_ownsProvider) {
      _provider.dispose();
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
    // Screen background color & top ambient glow
    return Scaffold(
      backgroundColor: AnalyticsTheme.canvas,
      bottomNavigationBar: AppBottomNavBar(
        selectedTab: AppNavTab.analytics,
        onTabSelected: widget.onNavTabSelected,
      ),
      body: Stack(
        children: [
          const AnalyticsTopGlowBackdrop(),
          SafeArea(
            child: ListenableBuilder(
              listenable: Listenable.merge([
                _provider,
                analyticsPreferencesController,
              ]),
              builder: (BuildContext context, Widget? child) {
                final AnalyticsProvider p = _provider;
                final List<GoalProgress> goals = p.goalProgress;
                final String currency = p.currencyCode;
                final String? selectedGoalId = p.selectedGoalId;
                final int targetMinor = p.selectedGoalTargetAmount;

                // Selected goal accent color (defaults to blue for All)
                Color selectedGoalColor = AnalyticsTheme.goalBlue;
                if (selectedGoalId != null) {
                  final int idx = goals.indexWhere(
                    (GoalProgress g) => g.goal.id == selectedGoalId,
                  );
                  if (idx >= 0) {
                    selectedGoalColor = p.categoryColorFor(
                      goals[idx].goal.name,
                      fallbackIndex: idx,
                    );
                  }
                }

                final List<AnalyticsFilterOption> filterOptions = [
                  AnalyticsFilterOption(
                    id: null,
                    label: 'All (${goals.length})',
                  ),
                  for (int i = 0; i < goals.length; i++)
                    AnalyticsFilterOption(
                      id: goals[i].goal.id,
                      label: goals[i].goal.name,
                      color: p.categoryColorFor(
                        goals[i].goal.name,
                        fallbackIndex: i,
                      ),
                    ),
                ];

                final List<GoalProgress> otherTargets = p.otherGoalTargets;
                final List<AnalyticsCategoryListRow> targetRows = [
                  for (int i = 0; i < otherTargets.length; i++)
                    AnalyticsCategoryListRow(
                      id: otherTargets[i].goal.id,
                      label: otherTargets[i].goal.name,
                      valueText:
                          '${AnalyticsMoneyFormatter.formatCompactWithCode(otherTargets[i].totalContributed, currency)} / ${AnalyticsMoneyFormatter.formatCompact(otherTargets[i].goal.targetAmount)}',
                      accentColor: p.categoryColorFor(
                        otherTargets[i].goal.name,
                        fallbackIndex: i,
                      ),
                      isSelected: p.selectedGoalId == otherTargets[i].goal.id,
                    ),
                ];

                // Target suffix text beside saved amount ("/ LKR ...")
                final String? targetSuffix = targetMinor > 0
                    ? '/ ${AnalyticsMoneyFormatter.formatAmount(targetMinor, currencyCode: currency)}'
                    : null;

                return CustomScrollView(
                  slivers: [
                    // Top bar: back button, "Goal Savings Analytics" title & period badge (analytics_screen_header.dart)
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
                      sliver: SliverToBoxAdapter(
                        child: AnalyticsHeader(
                          title: 'Goal Savings Analytics',
                          onBackPressed: widget.onBackPressed,
                          periodBadgeLabel: p.periodBadgeLabel,
                          onPeriodBadgePressed: () =>
                              unawaited(p.cyclePeriod()),
                        ),
                      ),
                    ),
                    if (p.isLoading)
                      SliverPadding(
                        padding: EdgeInsets.all(AppSpacing.xl),
                        sliver: SliverToBoxAdapter(
                          child: Center(
                            // Loading spinner color
                            child: CircularProgressIndicator(
                              color: AnalyticsTheme.primaryLime,
                            ),
                          ),
                        ),
                      )
                    else ...[
                      // Top TOTAL goal savings card: headline amount, blue chart accent & card surface color (analytics_total_trend_chart_card.dart)
                      SliverPadding(
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                        sliver: SliverToBoxAdapter(
                          child: AnalyticsTotalTrendChartCard(
                            totalAmountMinor: p.totalGoalsContributed,
                            currencyCode: currency,
                            points: p.goalSavingsTrendPoints,
                            hasData: p.hasGoalTrendData,
                            accentColor: AnalyticsTheme.goalBlue,
                            surfaceColor: AnalyticsTheme.surface,
                            chartStyle: analyticsPreferencesController
                                .preferences
                                .subOverallChartStyle,
                            emptyMessage:
                                'No goal savings contributions recorded yet.',
                          ),
                        ),
                      ),
                      // Goal filter buttons: dots, borders, selected fill & checkmark (analytics_category_filter_bar.dart)
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                        sliver: SliverToBoxAdapter(
                          child: AnalyticsCategoryFilterBar(
                            options: filterOptions,
                            selectedId: selectedGoalId,
                            selectedFillColor: selectedGoalColor,
                            selectedForegroundColor:
                                AnalyticsProvider.contrastForegroundFor(
                                  selectedGoalColor,
                                ),
                            onSelected: p.selectGoal,
                          ),
                        ),
                      ),
                      // Selected goal card: saved amount, target suffix color, progress bar fill & contribution bar colors (analytics_category_breakdown_chart_card.dart)
                      SliverPadding(
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                        sliver: SliverToBoxAdapter(
                          child: AnalyticsCategoryBreakdownChartCard(
                            title: p.selectedGoalTitle,
                            primaryAmountText:
                                AnalyticsMoneyFormatter.formatWithCode(
                                  p.selectedGoalCurrentAmount,
                                  currency,
                                ),
                            primaryAmountColor: selectedGoalColor,
                            chartStyle: analyticsPreferencesController
                                .preferences
                                .subCategoryChartStyle,
                            secondaryAmountText: targetSuffix,
                            secondaryAmountColor: AnalyticsTheme.textSecondary,
                            progressRatio: targetMinor > 0
                                ? p.selectedGoalProgressRatio
                                : null,
                            progressColor: selectedGoalColor,
                            points: p.selectedGoalBars,
                            hasData: p.hasSelectedGoalBars,
                            barColor: selectedGoalColor,
                            highlightedBarColor: selectedGoalColor,
                            valueLabelColor: AnalyticsTheme.textPrimary,
                            highlightedValueLabelColor:
                                AnalyticsTheme.textPrimary,
                            highlightedAxisLabelColor: selectedGoalColor,
                            emptyMessage: 'No contributions recorded for this savings target.',
                          ),
                        ),
                      ),
                      // Active Savings Targets bottom list: dots, goal names & compact saved/target values (analytics_category_list.dart)
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
                        sliver: SliverToBoxAdapter(
                          child: AnalyticsCategoryList(
                            title: p.goalTargetsSectionTitle,
                            rows: targetRows,
                            emptyMessage: 'No active savings targets yet.',
                            onRowTap: p.selectGoal,
                          ),
                        ),
                      ),
                    ],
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
