import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../ui/core/theme/app_theme.dart';
import '../../../../ui/core/widgets/app_bottom_nav_bar.dart';
import '../../data/datasources/analytics_data_source.dart';
import '../../domain/models/analytics_period.dart';
import '../../domain/models/analytics_series.dart';
import '../formatters/analytics_money_formatter.dart';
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
    this.viewModel,
    this.dataSource,
    this.initialPeriod = AnalyticsPeriod.monthly,
    this.clock,
    this.onBackPressed,
    this.onNavTabSelected,
  });

  /// Optional externally managed view model.
  final IncomeAnalyticsViewModel? viewModel;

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
  State<IncomeAnalyticsScreen> createState() => _IncomeAnalyticsScreenState();
}

class _IncomeAnalyticsScreenState extends State<IncomeAnalyticsScreen> {
  late final IncomeAnalyticsViewModel _viewModel;
  late final bool _ownsViewModel;

  @override
  void initState() {
    super.initState();
    _ownsViewModel = widget.viewModel == null;
    _viewModel =
        widget.viewModel ??
        IncomeAnalyticsViewModel(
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
            final List<AnalyticsBreakdownItem> streams = _viewModel.streams;
            final String currency = _viewModel.currencyCode;

            final List<AnalyticsFilterOption> filterOptions = [
              AnalyticsFilterOption(id: null, label: 'All (${streams.length})'),
              for (final AnalyticsBreakdownItem stream in streams)
                AnalyticsFilterOption(id: stream.id, label: stream.name),
            ];

            final List<AnalyticsDistributionRow> distributionRows = [
              for (final AnalyticsBreakdownItem stream in streams)
                AnalyticsDistributionRow(
                  id: stream.id,
                  label: stream.name,
                  valueText: AnalyticsMoneyFormatter.formatWithCode(
                    stream.totalMinor,
                    currency,
                  ),
                  accentColor: Color(stream.colorValue),
                  isSelected: _viewModel.selectedStreamId == stream.id,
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
                      title: 'Income Analytics',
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
                        totalAmountMinor: _viewModel.totalIncomeMinor,
                        currencyCode: currency,
                        points: _viewModel.totalTrendPoints,
                        hasData: _viewModel.hasIncomeData,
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
                        selectedId: _viewModel.selectedStreamId,
                        selectedFillColor: AnalyticsColors.incomeAccent,
                        selectedForegroundColor: AnalyticsColors.onVibrantDark,
                        onSelected: _viewModel.selectStream,
                      ),
                    ),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                    ),
                    sliver: SliverToBoxAdapter(
                      child: AnalyticsSingleBarChartCard(
                        title: _viewModel.selectedStreamName,
                        primaryAmountText:
                            AnalyticsMoneyFormatter.formatWithCode(
                              _viewModel.selectedStreamTotalMinor,
                              currency,
                            ),
                        primaryAmountColor: AnalyticsColors.incomeAccent,
                        points: _viewModel.selectedStreamBarPoints,
                        hasData: _viewModel.hasSelectedStreamData,
                        barColor: AnalyticsColors.incomeAccent,
                        highlightedBarColor: AnalyticsColors.incomeAccent,
                        highlightedValueLabelColor:
                            AnalyticsColors.incomeAccent,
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
                        onRowTap: _viewModel.selectStream,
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
