import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../ui/core/theme/app_theme.dart';
import '../../../../ui/core/widgets/app_bottom_nav_bar.dart';
import '../../data/datasources/analytics_data_source.dart';
import '../../data/repositories/analytics_repository.dart';
import '../../domain/grouping_calculator.dart';
import '../../domain/models/analytics_period.dart';
import '../../domain/models/analytics_series.dart';
import '../../domain/period.dart';
import '../formatters/analytics_money_formatter.dart';
import '../providers/analytics_provider.dart';
import '../view_models/income_analytics_view_model.dart';
import 'widgets/analytics_area_line_chart_card.dart';
import 'widgets/analytics_colors.dart';
import 'widgets/analytics_distribution_list_card.dart';
import 'widgets/analytics_filter_pill_bar.dart';
import 'widgets/analytics_header.dart';
import 'widgets/analytics_single_bar_chart_card.dart';

/// Income Analytics screen displaying total income trends, filterable income
/// streams, a per-stream bar breakdown, and an all-streams summary list.
class IncomeAnalyticsScreen extends StatefulWidget {
  /// Creates an [IncomeAnalyticsScreen].
  const IncomeAnalyticsScreen({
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
  final IncomeAnalyticsViewModel? viewModel;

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
  State<IncomeAnalyticsScreen> createState() => _IncomeAnalyticsScreenState();
}

class _IncomeAnalyticsScreenState extends State<IncomeAnalyticsScreen> {
  AnalyticsProvider? _provider;
  bool _ownsProvider = false;
  IncomeAnalyticsViewModel? _legacyViewModel;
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
          IncomeAnalyticsViewModel(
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
            final int totalIncomeMinor;
            final List<AnalyticsTimePoint> totalTrendPoints;
            final bool hasIncomeData;
            final List<AnalyticsFilterOption> filterOptions;
            final String? selectedId;
            final ValueChanged<String?> onSelectStream;
            final String selectedTitle;
            final int selectedTotalMinor;
            final List<AnalyticsTimePoint> selectedBarPoints;
            final bool hasSelectedBars;
            final List<AnalyticsDistributionRow> distributionRows;

            if (_useLegacyViewModel) {
              final IncomeAnalyticsViewModel vm = _legacyViewModel!;
              final List<AnalyticsBreakdownItem> streams = vm.streams;
              isLoading = vm.isLoading;
              currency = vm.currencyCode;
              periodBadgeLabel = vm.periodBadgeLabel;
              onCyclePeriod = () => unawaited(vm.cyclePeriod());
              totalIncomeMinor = vm.totalIncomeMinor;
              totalTrendPoints = vm.totalTrendPoints;
              hasIncomeData = vm.hasIncomeData;
              selectedId = vm.selectedStreamId;
              onSelectStream = vm.selectStream;
              selectedTitle = vm.selectedStreamName;
              selectedTotalMinor = vm.selectedStreamTotalMinor;
              selectedBarPoints = vm.selectedStreamBarPoints;
              hasSelectedBars = vm.hasSelectedStreamData;
              filterOptions = [
                AnalyticsFilterOption(
                  id: null,
                  label: 'All (${streams.length})',
                ),
                for (final AnalyticsBreakdownItem stream in streams)
                  AnalyticsFilterOption(id: stream.id, label: stream.name),
              ];
              distributionRows = [
                for (final AnalyticsBreakdownItem stream in streams)
                  AnalyticsDistributionRow(
                    id: stream.id,
                    label: stream.name,
                    valueText: AnalyticsMoneyFormatter.formatWithCode(
                      stream.totalMinor,
                      currency,
                    ),
                    accentColor: Color(stream.colorValue),
                    isSelected: vm.selectedStreamId == stream.id,
                  ),
              ];
            } else {
              final AnalyticsProvider p = _provider!;
              final List<IncomeMethodTotal> methods = p.incomeWindowByMethod;
              isLoading = p.isLoading;
              currency = p.currencyCode;
              periodBadgeLabel = p.periodBadgeLabel;
              onCyclePeriod = () => unawaited(p.cyclePeriod());
              totalIncomeMinor = p.incomeWindowTotal;
              totalTrendPoints = p.incomeTrendPoints;
              hasIncomeData = p.hasIncomeTrendData;
              selectedId = p.selectedIncomeMethod;
              onSelectStream = p.selectIncomeMethod;
              selectedTitle = p.selectedIncomeMethodLabel;
              selectedTotalMinor = p.selectedIncomeMethodTotal;
              selectedBarPoints = p.selectedIncomeMethodBars;
              hasSelectedBars = p.hasSelectedIncomeBars;
              filterOptions = [
                AnalyticsFilterOption(
                  id: null,
                  label: 'All (${methods.length})',
                ),
                for (final IncomeMethodTotal method in methods)
                  AnalyticsFilterOption(
                    id: method.method,
                    label: AnalyticsProvider.formatLabel(method.method),
                  ),
              ];
              distributionRows = [
                for (int i = 0; i < methods.length; i++)
                  AnalyticsDistributionRow(
                    id: methods[i].method,
                    label: AnalyticsProvider.formatLabel(methods[i].method),
                    valueText: AnalyticsMoneyFormatter.formatWithCode(
                      methods[i].totalAmount,
                      currency,
                    ),
                    accentColor: AnalyticsProvider.colorForKey(
                      methods[i].method,
                      i,
                    ),
                    isSelected: p.selectedIncomeMethod == methods[i].method,
                  ),
              ];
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
                      title: 'Income Analytics',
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
                        totalAmountMinor: totalIncomeMinor,
                        currencyCode: currency,
                        points: totalTrendPoints,
                        hasData: hasIncomeData,
                        accentColor: AnalyticsColors.incomeAccent,
                        surfaceColor: AnalyticsColors.incomeHeroSurface,
                        emptyMessage: 'No income recorded for this period yet.',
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
                        selectedId: selectedId,
                        selectedFillColor: AnalyticsColors.incomeAccent,
                        selectedForegroundColor: AnalyticsColors.onVibrantDark,
                        onSelected: onSelectStream,
                      ),
                    ),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                    ),
                    sliver: SliverToBoxAdapter(
                      child: AnalyticsSingleBarChartCard(
                        title: selectedTitle,
                        primaryAmountText:
                            AnalyticsMoneyFormatter.formatWithCode(
                              selectedTotalMinor,
                              currency,
                            ),
                        primaryAmountColor: AnalyticsColors.incomeAccent,
                        points: selectedBarPoints,
                        hasData: hasSelectedBars,
                        barColor: AnalyticsColors.incomeAccent,
                        highlightedBarColor: AnalyticsColors.incomeAccent,
                        valueLabelColor: Colors.white,
                        highlightedValueLabelColor: Colors.white,
                        highlightedAxisLabelColor: AnalyticsColors.incomeAccent,
                        emptyMessage:
                            'No income breakdown available for this selection.',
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
                        title: 'All Income Streams',
                        rows: distributionRows,
                        emptyMessage: 'No income streams found in this period.',
                        onRowTap: onSelectStream,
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
