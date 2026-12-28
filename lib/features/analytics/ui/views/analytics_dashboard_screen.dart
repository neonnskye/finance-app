import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../ui/core/widgets/app_bottom_nav_bar.dart';
import '../../data/repositories/analytics_repository.dart';
import '../../domain/models/analytics_period.dart';
import '../../domain/models/analytics_preferences.dart';
import '../../domain/models/analytics_series.dart';
import '../../domain/period.dart';
import '../formatters/analytics_money_formatter.dart';
import '../providers/analytics_preferences_controller.dart';
import '../providers/analytics_provider.dart';
import 'analytics_customization_screen.dart';
import 'anomaly_analysis_screen.dart';
import 'expense_analytics_screen.dart';
import 'expense_prediction_screen.dart';
import 'export_reports_screen.dart';
import 'goal_savings_analytics_screen.dart';
import 'income_analytics_screen.dart';
import 'theme/analytics_theme.dart';
import 'widgets/analytics_dashboard_hero_header.dart';
import 'widgets/analytics_grouped_list_card.dart';
import 'widgets/analytics_period_toggle_bar.dart';
import 'widgets/analytics_screen_header.dart';
import 'widgets/analytics_total_trend_chart_card.dart';
import 'widgets/income_vs_expense_chart_card.dart';
import 'widgets/prediction_comparison_chart_card.dart';

enum _DashboardHeroMetric { income, expenses, goals }

/// Main Financial Analytics Dashboard screen.
///
/// Displays period tabs (Weekly / Monthly / Yearly), a floating hero amount for
/// the present week/month/year selectable across Income, Expenses, and Goals,
/// a grouped Breakdown inset list, an Income vs Expenses bar chart, and a
/// grouped Insights & Tools list.
class AnalyticsDashboardScreen extends StatefulWidget {
  /// Creates an [AnalyticsDashboardScreen].
  const AnalyticsDashboardScreen({
    super.key,
    this.provider,
    this.repository,
    this.preferencesController,
    this.initialPeriod = AnalyticsPeriod.monthly,
    this.clock,
    this.onBackPressed,
    this.onNavTabSelected,
    this.onOpenExpensePrediction,
    this.onOpenAnomalyDetection,
    this.onOpenExportReports,
    this.onOpenCustomization,
  });

  /// Optional externally managed [AnalyticsProvider].
  final AnalyticsProvider? provider;

  /// Optional [AnalyticsRepository] used when creating an internal provider.
  final AnalyticsRepository? repository;

  /// Optional customization preferences controller.
  final AnalyticsPreferencesController? preferencesController;

  /// Initial period granularity when creating an internal provider.
  final AnalyticsPeriod initialPeriod;

  /// Optional clock used for deterministic date calculations.
  final DateTime Function()? clock;

  /// Optional back button handler.
  final VoidCallback? onBackPressed;

  /// Optional bottom navigation bar handler.
  final ValueChanged<AppNavTab>? onNavTabSelected;

  /// Optional handler invoked when tapping the Expenses Prediction row.
  final VoidCallback? onOpenExpensePrediction;

  /// Optional handler invoked when tapping the Anomaly Detection row.
  final VoidCallback? onOpenAnomalyDetection;

  /// Optional handler invoked when tapping the Export Reports row.
  final VoidCallback? onOpenExportReports;

  /// Optional handler invoked when tapping the Customize button in the header.
  final VoidCallback? onOpenCustomization;

  @override
  State<AnalyticsDashboardScreen> createState() =>
      _AnalyticsDashboardScreenState();
}

class _AnalyticsDashboardScreenState extends State<AnalyticsDashboardScreen> {
  late final AnalyticsProvider _provider;
  late final bool _ownsProvider;
  late final AnalyticsPreferencesController _preferencesController;
  _DashboardHeroMetric _selectedHeroMetric = _DashboardHeroMetric.income;

  @override
  void initState() {
    super.initState();
    _preferencesController =
        widget.preferencesController ?? analyticsPreferencesController;

    final bool useSavedDefaultPeriod =
        widget.provider == null &&
        widget.repository == null &&
        widget.clock == null;
    final PeriodType initialProviderPeriod =
        useSavedDefaultPeriod && _preferencesController.isLoaded
        ? _preferencesController.preferences.defaultPeriod
        : _toPeriodType(widget.initialPeriod);

    _ownsProvider = widget.provider == null;
    _provider =
        widget.provider ??
        AnalyticsProvider(
          repository: widget.repository,
          initialPeriod: initialProviderPeriod,
          clock: widget.clock,
        );
    if (_ownsProvider) {
      unawaited(_provider.load());
    }

    unawaited(_loadPreferences(applyDefaultPeriod: useSavedDefaultPeriod));
  }

  Future<void> _loadPreferences({required bool applyDefaultPeriod}) async {
    final AnalyticsPreferences loaded = await _preferencesController.load();
    if (!mounted || !applyDefaultPeriod) {
      return;
    }
    if (_provider.selectedPeriod != loaded.defaultPeriod) {
      await _provider.selectPeriod(loaded.defaultPeriod);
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

  static String _heroPeriodLabel({
    required AnalyticsPeriod period,
    required String? periodKey,
    required bool isExplicitSelection,
  }) {
    final String? formatted = periodKey == null || periodKey.isEmpty
        ? null
        : _formatPeriodKey(period, periodKey);

    if (isExplicitSelection && formatted != null) {
      return formatted;
    }

    // Hero period label ("This Week", "This Month", "This Year")
    final String prefix = switch (period) {
      AnalyticsPeriod.weekly => 'This Week',
      AnalyticsPeriod.monthly => 'This Month',
      AnalyticsPeriod.yearly => 'This Year',
    };
    return formatted == null ? prefix : '$prefix · $formatted';
  }

  static String _formatPeriodKey(AnalyticsPeriod period, String key) {
    const List<String> months = <String>[
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];

    if (period == AnalyticsPeriod.yearly) {
      return key;
    }

    final List<String> parts = key.split('-');
    if (period == AnalyticsPeriod.monthly && parts.length >= 2) {
      final int? year = int.tryParse(parts[0]);
      final int? month = int.tryParse(parts[1]);
      if (year != null && month != null && month >= 1 && month <= 12) {
        return '${months[month - 1]} $year';
      }
    }

    if (period == AnalyticsPeriod.weekly && parts.length >= 3) {
      final int? year = int.tryParse(parts[0]);
      final int? month = int.tryParse(parts[1]);
      final int? day = int.tryParse(parts[2]);
      if (year != null && month != null && day != null) {
        final DateTime start = DateTime.utc(year, month, day);
        final DateTime end = start.add(const Duration(days: 6));
        final String startMonth = months[start.month - 1];
        final String endMonth = months[end.month - 1];
        if (start.month == end.month) {
          return '$startMonth ${start.day} – ${end.day}';
        }
        return '$startMonth ${start.day} – $endMonth ${end.day}';
      }
    }

    return key;
  }

  Future<void> _openIncomeAnalytics() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => IncomeAnalyticsScreen(
          provider: _provider,
          onNavTabSelected: widget.onNavTabSelected,
        ),
      ),
    );
  }

  Future<void> _openExpenseAnalytics() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => ExpenseAnalyticsScreen(
          provider: _provider,
          onNavTabSelected: widget.onNavTabSelected,
        ),
      ),
    );
  }

  Future<void> _openGoalSavingsAnalytics() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => GoalSavingsAnalyticsScreen(
          provider: _provider,
          onNavTabSelected: widget.onNavTabSelected,
        ),
      ),
    );
  }

  Future<void> _openExpensePrediction() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => ExpensePredictionScreen(
          provider: _provider,
          repository: widget.repository,
          clock: widget.clock,
          onNavTabSelected: widget.onNavTabSelected,
        ),
      ),
    );
  }

  Future<void> _openAnomalyAnalysis() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => AnomalyAnalysisScreen(
          provider: _provider,
          repository: widget.repository,
          clock: widget.clock,
          onNavTabSelected: widget.onNavTabSelected,
        ),
      ),
    );
  }

  Future<void> _openExportReports() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => ExportReportsScreen(
          provider: _provider,
          repository: widget.repository,
          preferencesController: _preferencesController,
          clock: widget.clock,
          onNavTabSelected: widget.onNavTabSelected,
        ),
      ),
    );
  }

  Future<void> _openCustomization() async {
    final AnalyticsPreferences? saved = await Navigator.of(context)
        .push<AnalyticsPreferences>(
          MaterialPageRoute<AnalyticsPreferences>(
            builder: (BuildContext context) => AnalyticsCustomizationScreen(
              preferencesController: _preferencesController,
              onNavTabSelected: widget.onNavTabSelected,
            ),
          ),
        );
    if (!mounted || saved == null) {
      return;
    }
    if (_provider.selectedPeriod != saved.defaultPeriod) {
      await _provider.selectPeriod(saved.defaultPeriod);
    }
  }

  void _selectHeroMetric(_DashboardHeroMetric metric) {
    if (_selectedHeroMetric == metric) {
      return;
    }
    setState(() {
      _selectedHeroMetric = metric;
    });
  }

  @override
  Widget build(BuildContext context) {
    final Listenable listenable = Listenable.merge([
      _provider,
      _preferencesController,
    ]);

    // Dashboard screen background color & top ambient glow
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
              listenable: listenable,
              builder: (BuildContext context, Widget? child) {
                final AnalyticsProvider p = _provider;
                final AnalyticsPeriod selectedPeriod = p.selectedUiPeriod;
                final bool isLoading = p.isLoading;
                final String? errorMessage = p.errorMessage;
                final String currency = p.currencyCode;
                final int totalIncomeMinor = p.dashboardIncomeAmount;
                final int totalExpenseMinor = p.dashboardExpenseAmount;
                final int totalGoalSavingsMinor = p.dashboardGoalSavingsAmount;
                final int presentIncomeMinor = p.summary.totalIncome;
                final int presentExpenseMinor = p.summary.totalExpenses;
                final int presentGoalSavingsMinor = p.summary.totalGoalSavings;
                final String heroLabel = _heroPeriodLabel(
                  period: p.selectedUiPeriod,
                  periodKey: p.selectedPeriodKey,
                  isExplicitSelection: p.hasExplicitBucketSelection,
                );
                final List<IncomeExpensePairPoint> series =
                    p.incomeVsExpenseSeries;
                final bool hasChartData = p.hasDashboardChartData;
                final String chartRangeLabel = p.chartRangeLabel;
                void onRetry() => unawaited(p.load());
                void onPeriodSelected(AnalyticsPeriod period) =>
                    unawaited(p.selectUiPeriod(period));
                void onBucketSelected(String key) =>
                    unawaited(p.selectPeriodKey(key));

                final AnalyticsPreferences prefs =
                    _preferencesController.preferences;
                final int heroAmountMinor = switch (_selectedHeroMetric) {
                  _DashboardHeroMetric.income => presentIncomeMinor,
                  _DashboardHeroMetric.expenses => presentExpenseMinor,
                  _DashboardHeroMetric.goals => presentGoalSavingsMinor,
                };

                final List<Widget> pinnedGraphSlivers =
                    _buildPinnedGraphSlivers(
                      prefs: prefs,
                      currency: currency,
                      series: series,
                      hasChartData: hasChartData,
                      chartRangeLabel: chartRangeLabel,
                      onBucketSelected: onBucketSelected,
                    );

                return CustomScrollView(
                  slivers: [
                    // Top bar: back button, "Financial Analytics" title & Customize button (analytics_screen_header.dart)
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
                      sliver: SliverToBoxAdapter(
                        child: AnalyticsActionHeader(
                          title: 'Financial Analytics',
                          onBackPressed: widget.onBackPressed,
                          actionIcon: Icons.tune_rounded,
                          actionTooltip: 'Customize Analytics',
                          onActionPressed:
                              widget.onOpenCustomization ?? _openCustomization,
                        ),
                      ),
                    ),
                    // Weekly / Monthly / Yearly toggle bar (analytics_period_toggle_bar.dart)
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(18, 0, 18, 22),
                      sliver: SliverToBoxAdapter(
                        child: AnalyticsPeriodToggleBar(
                          selectedPeriod: selectedPeriod,
                          onPeriodSelected: onPeriodSelected,
                        ),
                      ),
                    ),
                    if (isLoading)
                      SliverPadding(
                        padding: EdgeInsets.all(40),
                        sliver: SliverToBoxAdapter(
                          child: Center(
                            // Loading spinner color
                            child: CircularProgressIndicator(
                              color: AnalyticsTheme.primaryLime,
                            ),
                          ),
                        ),
                      )
                    else if (errorMessage != null)
                      SliverPadding(
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                        sliver: SliverToBoxAdapter(
                          child: _DashboardErrorCard(
                            message: errorMessage,
                            onRetry: onRetry,
                          ),
                        ),
                      )
                    else ...[
                      // Hero total: period label, currency ("LKR"), big amount & metric pill (analytics_dashboard_hero_header.dart)
                      SliverPadding(
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                        sliver: SliverToBoxAdapter(
                          child: AnalyticsDashboardHeroHeader(
                            label: heroLabel,
                            currencyCode: currency,
                            formattedAmount:
                                AnalyticsMoneyFormatter.formatAmount(
                                  heroAmountMinor,
                                ),
                            pill: _DashboardHeroMetricPill(
                              selected: _selectedHeroMetric,
                              onSelected: _selectHeroMetric,
                            ),
                          ),
                        ),
                      ),
                      // Breakdown card: badge colors, icons, amounts & right arrow marks (analytics_grouped_list_card.dart)
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(18, 0, 18, 22),
                        sliver: SliverToBoxAdapter(
                          child: AnalyticsGroupedListCard(
                            title: 'Breakdown',
                            children: [
                              AnalyticsListRow(
                                badgeColor: AnalyticsTheme.incomeBadge,
                                icon: Icons.trending_up_rounded,
                                title: 'Income',
                                subtitle: 'Inflows',
                                currencyCode: currency,
                                formattedAmount:
                                    AnalyticsMoneyFormatter.formatAmount(
                                      totalIncomeMinor,
                                    ),
                                onTap: _openIncomeAnalytics,
                              ),
                              AnalyticsListRow(
                                badgeColor: AnalyticsTheme.expenseRed,
                                icon: Icons.trending_down_rounded,
                                title: 'Expenses',
                                subtitle: 'Outflows',
                                currencyCode: currency,
                                formattedAmount:
                                    AnalyticsMoneyFormatter.formatAmount(
                                      totalExpenseMinor,
                                    ),
                                onTap: _openExpenseAnalytics,
                              ),
                              AnalyticsListRow(
                                badgeColor: AnalyticsTheme.goalBlue,
                                icon: Icons.track_changes_rounded,
                                title: 'Goal Savings',
                                subtitle: 'Allocated',
                                currencyCode: currency,
                                formattedAmount:
                                    AnalyticsMoneyFormatter.formatAmount(
                                      totalGoalSavingsMinor,
                                    ),
                                onTap: _openGoalSavingsAnalytics,
                              ),
                            ],
                          ),
                        ),
                      ),
                      ...pinnedGraphSlivers,
                      // Insights & Tools card: badge colors, icons & right arrow marks (analytics_grouped_list_card.dart)
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(18, 0, 18, 26),
                        sliver: SliverToBoxAdapter(
                          child: AnalyticsGroupedListCard(
                            title: 'Insights & Tools',
                            children: [
                              AnalyticsListRow(
                                badgeColor: AnalyticsTheme.expenseRed,
                                icon: Icons.query_stats_rounded,
                                title: 'Expenses prediction',
                                subtitle: 'Forecast',
                                onTap:
                                    widget.onOpenExpensePrediction ??
                                    _openExpensePrediction,
                              ),
                              AnalyticsListRow(
                                badgeColor: AnalyticsTheme.anomalyOrange,
                                icon: Icons.warning_amber_rounded,
                                title: 'Anomaly Detection',
                                subtitle: 'Alerts',
                                onTap:
                                    widget.onOpenAnomalyDetection ??
                                    _openAnomalyAnalysis,
                              ),
                              AnalyticsListRow(
                                badgeColor: AnalyticsTheme.exportBlue,
                                icon: Icons.upload_rounded,
                                title: 'Export Reports',
                                subtitle: 'Documents',
                                onTap:
                                    widget.onOpenExportReports ??
                                    _openExportReports,
                              ),
                            ],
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

  List<Widget> _buildPinnedGraphSlivers({
    required AnalyticsPreferences prefs,
    required String currency,
    required List<IncomeExpensePairPoint> series,
    required bool hasChartData,
    required String chartRangeLabel,
    required ValueChanged<String> onBucketSelected,
  }) {
    final List<DashboardWidgetId> pinned = prefs.visibleWidgets.isEmpty
        ? DashboardWidgetId.defaultOrder
        : prefs.visibleWidgets;

    final List<Widget> slivers = <Widget>[];
    for (final DashboardWidgetId graphId in pinned) {
      final Widget? card = _buildPinnedGraphWidget(
        graphId: graphId,
        prefs: prefs,
        currency: currency,
        series: series,
        hasChartData: hasChartData,
        chartRangeLabel: chartRangeLabel,
        onBucketSelected: onBucketSelected,
      );
      if (card != null) {
        slivers.add(
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 22),
            sliver: SliverToBoxAdapter(child: card),
          ),
        );
      }
    }
    return slivers;
  }

  Widget? _buildPinnedGraphWidget({
    required DashboardWidgetId graphId,
    required AnalyticsPreferences prefs,
    required String currency,
    required List<IncomeExpensePairPoint> series,
    required bool hasChartData,
    required String chartRangeLabel,
    required ValueChanged<String> onBucketSelected,
  }) {
    // Pinned dashboard trend graphs (chart colors & card surfaces)
    if (graphId == DashboardWidgetId.cashflowTrend) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const AnalyticsSectionLabel(title: 'Cashflow Trend'),
          IncomeVsExpenseChartCard(
            series: series,
            hasData: hasChartData,
            rangeLabel: chartRangeLabel,
            chartStyle: prefs.mainChartStyle,
            onBucketSelected: onBucketSelected,
          ),
        ],
      );
    }

    final AnalyticsProvider p = _provider;

    return switch (graphId) {
      DashboardWidgetId.cashflowTrend => null,
      DashboardWidgetId.incomeGraph => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const AnalyticsSectionLabel(title: 'Income Trend'),
          AnalyticsTotalTrendChartCard(
            caption: 'TOTAL INCOME',
            totalAmountMinor: p.incomeWindowTotal,
            currencyCode: currency,
            points: p.incomeTrendPoints,
            hasData: p.hasIncomeTrendData,
            accentColor: AnalyticsTheme.primaryLime,
            surfaceColor: AnalyticsTheme.surface,
            chartStyle: prefs.mainChartStyle,
            emptyMessage: 'No income recorded for this period yet.',
            onHeaderTap: _openIncomeAnalytics,
          ),
        ],
      ),
      DashboardWidgetId.expensesGraph => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const AnalyticsSectionLabel(title: 'Expenses Trend'),
          AnalyticsTotalTrendChartCard(
            caption: 'TOTAL EXPENSES',
            totalAmountMinor: p.expenseWindowTotal,
            currencyCode: currency,
            points: p.expenseTrendPoints,
            hasData: p.hasExpenseTrendData,
            accentColor: AnalyticsTheme.expenseRed,
            surfaceColor: AnalyticsTheme.surface,
            chartStyle: prefs.mainChartStyle,
            emptyMessage: 'No expenses recorded for this period yet.',
            onHeaderTap: _openExpenseAnalytics,
          ),
        ],
      ),
      DashboardWidgetId.goalsGraph => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const AnalyticsSectionLabel(title: 'Goal Savings Trend'),
          AnalyticsTotalTrendChartCard(
            caption: 'GOAL SAVINGS',
            totalAmountMinor: p.totalGoalsContributed,
            currencyCode: currency,
            points: p.goalSavingsTrendPoints,
            hasData: p.hasGoalTrendData,
            accentColor: AnalyticsTheme.goalBlue,
            surfaceColor: AnalyticsTheme.surface,
            chartStyle: prefs.mainChartStyle,
            emptyMessage: 'No goal savings contributions recorded yet.',
            onHeaderTap: _openGoalSavingsAnalytics,
          ),
        ],
      ),
      DashboardWidgetId.predictionGraph => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const AnalyticsSectionLabel(title: 'Expenses Prediction'),
          PredictionComparisonChartCard(
            title: p.predictionChartTitle,
            actualBars: p.predictionActualPast5Bars,
            forecastBar: p.predictionForecastBar,
            hasData: p.hasPredictionData,
            chartStyle: prefs.mainChartStyle,
            onHeaderTap:
                widget.onOpenExpensePrediction ?? _openExpensePrediction,
          ),
        ],
      ),
      DashboardWidgetId.anomalyGraph => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const AnalyticsSectionLabel(title: 'Anomaly Detection'),
          AnalyticsTotalTrendChartCard(
            caption: 'ANOMALY SPEND',
            totalAmountMinor: p.anomalyHeroTotalAmount,
            currencyCode: currency,
            points: p.anomalyHeroTrendPoints,
            hasData: p.hasAnomalyHeroTrendData,
            accentColor: AnalyticsTheme.expenseRed,
            surfaceColor: AnalyticsTheme.surface,
            chartStyle: prefs.mainChartStyle,
            emptyMessage: 'No spending anomalies detected in this window.',
            onHeaderTap: widget.onOpenAnomalyDetection ?? _openAnomalyAnalysis,
          ),
        ],
      ),
    };
  }
}

class _DashboardHeroMetricPill extends StatelessWidget {
  const _DashboardHeroMetricPill({
    required this.selected,
    required this.onSelected,
  });

  final _DashboardHeroMetric selected;
  final ValueChanged<_DashboardHeroMetric> onSelected;

  @override
  Widget build(BuildContext context) {
    // Income · Expenses · Goals pill: dot colors & active highlight fills
    return AnalyticsSummaryPill(
      padding: const EdgeInsets.all(3),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _MetricChip(
            label: 'Income',
            dotColor: AnalyticsTheme.primaryLime,
            activeFill: AnalyticsTheme.primaryLime.withValues(alpha: 0.16),
            selected: selected == _DashboardHeroMetric.income,
            onTap: () => onSelected(_DashboardHeroMetric.income),
          ),
          const SizedBox(width: 2),
          _MetricChip(
            label: 'Expenses',
            dotColor: AnalyticsTheme.expenseRed,
            activeFill: AnalyticsTheme.expenseRed.withValues(alpha: 0.20),
            selected: selected == _DashboardHeroMetric.expenses,
            onTap: () => onSelected(_DashboardHeroMetric.expenses),
          ),
          const SizedBox(width: 2),
          _MetricChip(
            label: 'Goals',
            dotColor: AnalyticsTheme.goalBlue,
            activeFill: AnalyticsTheme.goalBlue.withValues(alpha: 0.18),
            selected: selected == _DashboardHeroMetric.goals,
            onTap: () => onSelected(_DashboardHeroMetric.goals),
          ),
        ],
      ),
    );
  }
}

class _MetricChip extends StatelessWidget {
  const _MetricChip({
    required this.label,
    required this.dotColor,
    required this.activeFill,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final Color dotColor;
  final Color activeFill;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // Active chip background color
    return Material(
      color: selected ? activeFill : Colors.transparent,
      borderRadius: const BorderRadius.all(Radius.circular(999)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Text.rich(
            TextSpan(
              children: <InlineSpan>[
                // Colored dot beside Income / Expenses / Goals
                WidgetSpan(
                  alignment: PlaceholderAlignment.middle,
                  child: Container(
                    width: 6,
                    height: 6,
                    margin: const EdgeInsets.only(right: 6),
                    decoration: BoxDecoration(
                      color: dotColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
                // Chip text font size & selected/unselected color
                TextSpan(
                  text: label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                    color: selected
                        ? AnalyticsTheme.textPrimary
                        : AnalyticsTheme.textSecondary,
                  ),
                ),
              ],
            ),
            maxLines: 1,
          ),
        ),
      ),
    );
  }
}

class _DashboardErrorCard extends StatelessWidget {
  const _DashboardErrorCard({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    // Error card surface, border color, message text & Retry button colors
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AnalyticsTheme.surface,
        borderRadius: const BorderRadius.all(
          Radius.circular(AnalyticsTheme.insetRadius),
        ),
        border: Border.all(
          color: AnalyticsTheme.expenseRed.withValues(alpha: 0.55),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Text(
              message,
              style: TextStyle(
                fontSize: 13.5,
                color: AnalyticsTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 10),
            FilledButton(
              onPressed: onRetry,
              style: FilledButton.styleFrom(
                backgroundColor: AnalyticsTheme.primaryLime,
                foregroundColor: AnalyticsTheme.onLime,
              ),
              child: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}
