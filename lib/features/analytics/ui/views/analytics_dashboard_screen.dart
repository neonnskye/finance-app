import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../ui/core/widgets/app_bottom_nav_bar.dart';
import '../../data/datasources/analytics_data_source.dart';
import '../../data/repositories/analytics_repository.dart';
import '../../domain/models/analytics_period.dart';
import '../../domain/models/analytics_series.dart';
import '../../domain/period.dart';
import '../formatters/analytics_money_formatter.dart';
import '../providers/analytics_provider.dart';
import '../view_models/analytics_dashboard_view_model.dart';
import 'anomaly_analysis_screen.dart';
import 'expense_analytics_screen.dart';
import 'expense_prediction_screen.dart';
import 'export_reports_screen.dart';
import 'goal_savings_analytics_screen.dart';
import 'income_analytics_screen.dart';
import 'theme/analytics_theme.dart';
import 'widgets/analytics_floating_hero.dart';
import 'widgets/analytics_header_glow.dart';
import 'widgets/analytics_inset_row.dart';
import 'widgets/analytics_inset_section.dart';
import 'widgets/analytics_minimal_period_selector.dart';
import 'widgets/income_vs_expense_bar_chart_card.dart';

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
    this.viewModel,
    this.dataSource,
    this.initialPeriod = AnalyticsPeriod.monthly,
    this.clock,
    this.onBackPressed,
    this.onNavTabSelected,
    this.onOpenExpensePrediction,
    this.onOpenAnomalyDetection,
    this.onOpenExportReports,
  });

  /// Optional externally managed [AnalyticsProvider].
  final AnalyticsProvider? provider;

  /// Optional [AnalyticsRepository] used when creating an internal provider.
  final AnalyticsRepository? repository;

  /// Optional externally managed legacy view model.
  final AnalyticsDashboardViewModel? viewModel;

  /// Optional legacy read-only analytics data source.
  final AnalyticsDataSource? dataSource;

  /// Initial period granularity when creating an internal view model.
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

  @override
  State<AnalyticsDashboardScreen> createState() =>
      _AnalyticsDashboardScreenState();
}

class _AnalyticsDashboardScreenState extends State<AnalyticsDashboardScreen> {
  AnalyticsProvider? _provider;
  bool _ownsProvider = false;
  AnalyticsDashboardViewModel? _legacyViewModel;
  bool _ownsLegacyViewModel = false;
  _DashboardHeroMetric _selectedHeroMetric = _DashboardHeroMetric.income;

  bool get _useLegacyViewModel =>
      widget.viewModel != null || widget.dataSource != null;

  @override
  void initState() {
    super.initState();
    if (_useLegacyViewModel) {
      _ownsLegacyViewModel = widget.viewModel == null;
      _legacyViewModel =
          widget.viewModel ??
          AnalyticsDashboardViewModel(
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
        builder: (BuildContext context) => _useLegacyViewModel
            ? IncomeAnalyticsScreen(
                dataSource: _legacyViewModel!.dataSource,
                initialPeriod: _legacyViewModel!.selectedPeriod,
                clock: _legacyViewModel!.clock,
                onNavTabSelected: widget.onNavTabSelected,
              )
            : IncomeAnalyticsScreen(
                provider: _provider,
                onNavTabSelected: widget.onNavTabSelected,
              ),
      ),
    );
  }

  Future<void> _openExpenseAnalytics() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => _useLegacyViewModel
            ? ExpenseAnalyticsScreen(
                dataSource: _legacyViewModel!.dataSource,
                initialPeriod: _legacyViewModel!.selectedPeriod,
                clock: _legacyViewModel!.clock,
                onNavTabSelected: widget.onNavTabSelected,
              )
            : ExpenseAnalyticsScreen(
                provider: _provider,
                onNavTabSelected: widget.onNavTabSelected,
              ),
      ),
    );
  }

  Future<void> _openGoalSavingsAnalytics() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => _useLegacyViewModel
            ? GoalSavingsAnalyticsScreen(
                dataSource: _legacyViewModel!.dataSource,
                initialPeriod: _legacyViewModel!.selectedPeriod,
                clock: _legacyViewModel!.clock,
                onNavTabSelected: widget.onNavTabSelected,
              )
            : GoalSavingsAnalyticsScreen(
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
          clock: widget.clock,
          onNavTabSelected: widget.onNavTabSelected,
        ),
      ),
    );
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
    final Listenable listenable = _useLegacyViewModel
        ? _legacyViewModel!
        : _provider!;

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
                final AnalyticsPeriod selectedPeriod;
                final bool isLoading;
                final String? errorMessage;
                final String currency;
                final int totalIncomeMinor;
                final int totalExpenseMinor;
                final int totalGoalSavingsMinor;
                final int presentIncomeMinor;
                final int presentExpenseMinor;
                final int presentGoalSavingsMinor;
                final String heroLabel;
                final List<IncomeExpensePairPoint> series;
                final bool hasChartData;
                final String chartRangeLabel;
                final VoidCallback onRetry;
                final ValueChanged<AnalyticsPeriod> onPeriodSelected;
                final ValueChanged<String> onBucketSelected;

                if (_useLegacyViewModel) {
                  final AnalyticsDashboardViewModel vm = _legacyViewModel!;
                  selectedPeriod = vm.selectedPeriod;
                  isLoading = vm.isLoading;
                  errorMessage = vm.errorMessage;
                  currency = vm.currencyCode;
                  totalIncomeMinor = vm.summary.totalIncomeMinor;
                  totalExpenseMinor = vm.summary.totalExpenseMinor;
                  totalGoalSavingsMinor = vm.summary.totalGoalSavingsMinor;
                  presentIncomeMinor = vm.summary.totalIncomeMinor;
                  presentExpenseMinor = vm.summary.totalExpenseMinor;
                  presentGoalSavingsMinor = vm.summary.totalGoalSavingsMinor;
                  heroLabel = _heroPeriodLabel(
                    period: vm.selectedPeriod,
                    periodKey: null,
                    isExplicitSelection: false,
                  );
                  series = vm.incomeVsExpenseSeries;
                  hasChartData = vm.hasChartData;
                  chartRangeLabel = vm.chartRangeLabel;
                  onRetry = () => unawaited(vm.load());
                  onPeriodSelected = (AnalyticsPeriod p) =>
                      unawaited(vm.selectPeriod(p));
                  onBucketSelected = vm.selectBucket;
                } else {
                  final AnalyticsProvider p = _provider!;
                  selectedPeriod = p.selectedUiPeriod;
                  isLoading = p.isLoading;
                  errorMessage = p.errorMessage;
                  currency = p.currencyCode;
                  totalIncomeMinor = p.dashboardIncomeAmount;
                  totalExpenseMinor = p.dashboardExpenseAmount;
                  totalGoalSavingsMinor = p.dashboardGoalSavingsAmount;
                  presentIncomeMinor = p.summary.totalIncome;
                  presentExpenseMinor = p.summary.totalExpenses;
                  presentGoalSavingsMinor = p.summary.totalGoalSavings;
                  heroLabel = _heroPeriodLabel(
                    period: p.selectedUiPeriod,
                    periodKey: p.selectedPeriodKey,
                    isExplicitSelection: p.hasExplicitBucketSelection,
                  );
                  series = p.incomeVsExpenseSeries;
                  hasChartData = p.hasDashboardChartData;
                  chartRangeLabel = p.chartRangeLabel;
                  onRetry = () => unawaited(p.load());
                  onPeriodSelected = (AnalyticsPeriod period) =>
                      unawaited(p.selectUiPeriod(period));
                  onBucketSelected = (String key) =>
                      unawaited(p.selectPeriodKey(key));
                }

                final int heroAmountMinor = switch (_selectedHeroMetric) {
                  _DashboardHeroMetric.income => presentIncomeMinor,
                  _DashboardHeroMetric.expenses => presentExpenseMinor,
                  _DashboardHeroMetric.goals => presentGoalSavingsMinor,
                };

                return CustomScrollView(
                  slivers: [
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
                      sliver: SliverToBoxAdapter(
                        child: AnalyticsHeaderGlow(
                          title: 'Financial Analytics',
                          onBackPressed: widget.onBackPressed,
                        ),
                      ),
                    ),
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(18, 0, 18, 22),
                      sliver: SliverToBoxAdapter(
                        child: AnalyticsMinimalPeriodSelector(
                          selectedPeriod: selectedPeriod,
                          onPeriodSelected: onPeriodSelected,
                        ),
                      ),
                    ),
                    if (isLoading)
                      const SliverPadding(
                        padding: EdgeInsets.all(40),
                        sliver: SliverToBoxAdapter(
                          child: Center(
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
                      SliverPadding(
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                        sliver: SliverToBoxAdapter(
                          child: AnalyticsFloatingHero(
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
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(18, 0, 18, 22),
                        sliver: SliverToBoxAdapter(
                          child: AnalyticsInsetSection(
                            title: 'Breakdown',
                            children: [
                              AnalyticsInsetRow(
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
                              AnalyticsInsetRow(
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
                              AnalyticsInsetRow(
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
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(18, 0, 18, 22),
                        sliver: SliverToBoxAdapter(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const AnalyticsSectionLabel(
                                title: 'Cashflow Trend',
                              ),
                              IncomeVsExpenseBarChartCard(
                                series: series,
                                hasData: hasChartData,
                                rangeLabel: chartRangeLabel,
                                onBucketSelected: onBucketSelected,
                              ),
                            ],
                          ),
                        ),
                      ),
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(18, 0, 18, 26),
                        sliver: SliverToBoxAdapter(
                          child: AnalyticsInsetSection(
                            title: 'Insights & Tools',
                            children: [
                              AnalyticsInsetRow(
                                badgeColor: AnalyticsTheme.expenseRed,
                                icon: Icons.query_stats_rounded,
                                title: 'Expenses prediction',
                                subtitle: 'Forecast',
                                onTap:
                                    widget.onOpenExpensePrediction ??
                                    _openExpensePrediction,
                              ),
                              AnalyticsInsetRow(
                                badgeColor: AnalyticsTheme.anomalyOrange,
                                icon: Icons.warning_amber_rounded,
                                title: 'Anomaly Detection',
                                subtitle: 'Alerts',
                                onTap:
                                    widget.onOpenAnomalyDetection ??
                                    _openAnomalyAnalysis,
                              ),
                              AnalyticsInsetRow(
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
              style: const TextStyle(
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
