import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../ui/core/theme/app_theme.dart';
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
import 'goal_savings_analytics_screen.dart';
import 'income_analytics_screen.dart';
import 'widgets/analytics_action_banner_card.dart';
import 'widgets/analytics_colors.dart';
import 'widgets/analytics_header.dart';
import 'widgets/analytics_kpi_card.dart';
import 'widgets/analytics_period_selector.dart';
import 'widgets/income_vs_expense_bar_chart_card.dart';

/// Main Financial Analytics Dashboard screen.
///
/// Displays period tabs (Weekly / Monthly / Yearly), Income / Expenses / Goal
/// Savings KPI breakdown cards, an Income vs Expenses grouped bar chart, and
/// action banners for prediction, anomaly detection, and report exports.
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

  /// Optional handler invoked when tapping the Expenses Prediction banner.
  final VoidCallback? onOpenExpensePrediction;

  /// Optional handler invoked when tapping the Anomaly Detection banner.
  final VoidCallback? onOpenAnomalyDetection;

  /// Optional handler invoked when tapping the Export Reports banner.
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

  void _showNotImplementedNotice(String featureName) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text('$featureName screen is not built yet.')),
      );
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
            final AnalyticsPeriod selectedPeriod;
            final bool isLoading;
            final String? errorMessage;
            final String currency;
            final int totalIncomeMinor;
            final int totalExpenseMinor;
            final int totalGoalSavingsMinor;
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
              series = p.incomeVsExpenseSeries;
              hasChartData = p.hasDashboardChartData;
              chartRangeLabel = p.chartRangeLabel;
              onRetry = () => unawaited(p.load());
              onPeriodSelected = (AnalyticsPeriod period) =>
                  unawaited(p.selectUiPeriod(period));
              onBucketSelected = (String key) =>
                  unawaited(p.selectPeriodKey(key));
            }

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
                      title: 'Financial Analytics',
                      onBackPressed: widget.onBackPressed,
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                  ),
                  sliver: SliverToBoxAdapter(
                    child: AnalyticsPeriodSelector(
                      selectedPeriod: selectedPeriod,
                      onPeriodSelected: onPeriodSelected,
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
                else if (errorMessage != null)
                  SliverPadding(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    sliver: SliverToBoxAdapter(
                      child: _DashboardErrorCard(
                        message: errorMessage,
                        onRetry: onRetry,
                      ),
                    ),
                  )
                else ...[
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.md,
                      AppSpacing.md,
                      AppSpacing.md,
                      AppSpacing.md,
                    ),
                    sliver: SliverToBoxAdapter(
                      child: Row(
                        children: [
                          Expanded(
                            child: AnalyticsKpiCard(
                              title: 'Income',
                              currencyCode: currency,
                              formattedAmount:
                                  AnalyticsMoneyFormatter.formatAmount(
                                    totalIncomeMinor,
                                  ),
                              backgroundColor: AnalyticsColors.incomeAccent,
                              onTap: _openIncomeAnalytics,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: AnalyticsKpiCard(
                              title: 'Expenses',
                              currencyCode: currency,
                              formattedAmount:
                                  AnalyticsMoneyFormatter.formatAmount(
                                    totalExpenseMinor,
                                  ),
                              backgroundColor: AnalyticsColors.expenseKpiFill,
                              onTap: _openExpenseAnalytics,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: AnalyticsKpiCard(
                              title: 'Goal Savings',
                              currencyCode: currency,
                              formattedAmount:
                                  AnalyticsMoneyFormatter.formatAmount(
                                    totalGoalSavingsMinor,
                                  ),
                              backgroundColor: AnalyticsColors.goalAccent,
                              onTap: _openGoalSavingsAnalytics,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                    ),
                    sliver: SliverToBoxAdapter(
                      child: IncomeVsExpenseBarChartCard(
                        series: series,
                        hasData: hasChartData,
                        rangeLabel: chartRangeLabel,
                        onBucketSelected: onBucketSelected,
                      ),
                    ),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.md,
                      AppSpacing.lg,
                      AppSpacing.md,
                      AppSpacing.lg,
                    ),
                    sliver: SliverToBoxAdapter(
                      child: Column(
                        children: [
                          AnalyticsActionBannerCard(
                            title: 'Expenses prediction',
                            subtitle: 'Analysis',
                            icon: Icons.query_stats_rounded,
                            iconTileColor: Colors.white,
                            iconColor: AnalyticsColors.expenseKpiFill,
                            onTap:
                                widget.onOpenExpensePrediction ??
                                _openExpensePrediction,
                          ),
                          const SizedBox(height: 12),
                          AnalyticsActionBannerCard(
                            title: 'Anomaly Detection',
                            subtitle: 'Unusual spending alerts',
                            icon: Icons.warning_amber_rounded,
                            iconTileColor: Colors.white,
                            iconColor: AnalyticsColors.anomalyBannerFill,
                            onTap:
                                widget.onOpenAnomalyDetection ??
                                _openAnomalyAnalysis,
                          ),
                          const SizedBox(height: 12),
                          AnalyticsActionBannerCard(
                            title: 'Export Reports',
                            subtitle: 'PDF, XLSX, CSV',
                            icon: Icons.upload_rounded,
                            iconTileColor: AnalyticsColors.exportIconFill,
                            iconColor: Colors.white,
                            onTap:
                                widget.onOpenExportReports ??
                                () =>
                                    _showNotImplementedNotice('Export Reports'),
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
    );
  }
}

class _DashboardErrorCard extends StatelessWidget {
  const _DashboardErrorCard({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHigh,
        borderRadius: const BorderRadius.all(Radius.circular(16)),
        border: Border.all(color: colorScheme.error.withValues(alpha: 0.6)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          children: [
            Text(
              message,
              style: textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            FilledButton(onPressed: onRetry, child: const Text('Retry')),
          ],
        ),
      ),
    );
  }
}
