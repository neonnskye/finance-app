import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../ui/core/theme/app_theme.dart';
import '../../../../ui/core/widgets/app_bottom_nav_bar.dart';
import '../../data/repositories/analytics_repository.dart';
import '../../domain/grouping_calculator.dart';
import '../../domain/models/analytics_period.dart';
import '../../domain/period.dart';
import '../formatters/analytics_money_formatter.dart';
import '../providers/analytics_preferences_controller.dart';
import '../providers/analytics_provider.dart';
import 'theme/analytics_theme.dart';
import 'widgets/analytics_area_line_chart_card.dart';
import 'widgets/analytics_distribution_list_card.dart';
import 'widgets/analytics_filter_pill_bar.dart';
import 'widgets/analytics_header_glow.dart';
import 'widgets/analytics_single_bar_chart_card.dart';

/// Income Analytics screen displaying total income trends, filterable income
/// streams, a per-stream breakdown chart, and an all-streams summary list.
class IncomeAnalyticsScreen extends StatefulWidget {
  /// Creates an [IncomeAnalyticsScreen].
  const IncomeAnalyticsScreen({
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
  State<IncomeAnalyticsScreen> createState() => _IncomeAnalyticsScreenState();
}

class _IncomeAnalyticsScreenState extends State<IncomeAnalyticsScreen> {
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
                final List<IncomeMethodTotal> methods = p.incomeWindowByMethod;
                final String currency = p.currencyCode;
                final String? selectedId = p.selectedIncomeMethod;

                Color selectedAccentColor = AnalyticsTheme.primaryLime;
                if (selectedId != null) {
                  final int idx = methods.indexWhere(
                    (IncomeMethodTotal m) => m.method == selectedId,
                  );
                  selectedAccentColor = p.categoryColorFor(
                    selectedId,
                    fallbackIndex: idx < 0 ? 0 : idx,
                  );
                }

                final List<AnalyticsFilterOption> filterOptions = [
                  AnalyticsFilterOption(
                    id: null,
                    label: 'All (${methods.length})',
                  ),
                  for (int i = 0; i < methods.length; i++)
                    AnalyticsFilterOption(
                      id: methods[i].method,
                      label: AnalyticsProvider.formatLabel(methods[i].method),
                      color: p.categoryColorFor(
                        methods[i].method,
                        fallbackIndex: i,
                      ),
                    ),
                ];

                final List<AnalyticsDistributionRow> distributionRows = [
                  for (int i = 0; i < methods.length; i++)
                    AnalyticsDistributionRow(
                      id: methods[i].method,
                      label: AnalyticsProvider.formatLabel(methods[i].method),
                      valueText: AnalyticsMoneyFormatter.formatWithCode(
                        methods[i].totalAmount,
                        currency,
                      ),
                      accentColor: p.categoryColorFor(
                        methods[i].method,
                        fallbackIndex: i,
                      ),
                      isSelected: p.selectedIncomeMethod == methods[i].method,
                    ),
                ];

                return CustomScrollView(
                  slivers: [
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
                      sliver: SliverToBoxAdapter(
                        child: AnalyticsHeader(
                          title: 'Income Analytics',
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
                            child: CircularProgressIndicator(
                              color: AnalyticsTheme.primaryLime,
                            ),
                          ),
                        ),
                      )
                    else ...[
                      SliverPadding(
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                        sliver: SliverToBoxAdapter(
                          child: AnalyticsAreaLineChartCard(
                            totalAmountMinor: p.incomeWindowTotal,
                            currencyCode: currency,
                            points: p.incomeTrendPoints,
                            hasData: p.hasIncomeTrendData,
                            accentColor: AnalyticsTheme.primaryLime,
                            surfaceColor: AnalyticsTheme.surface,
                            chartStyle: analyticsPreferencesController
                                .preferences
                                .subOverallChartStyle,
                            emptyMessage:
                                'No income recorded for this period yet.',
                          ),
                        ),
                      ),
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                        sliver: SliverToBoxAdapter(
                          child: AnalyticsFilterPillBar(
                            options: filterOptions,
                            selectedId: selectedId,
                            selectedFillColor: selectedAccentColor,
                            selectedForegroundColor:
                                AnalyticsProvider.contrastForegroundFor(
                                  selectedAccentColor,
                                ),
                            onSelected: p.selectIncomeMethod,
                          ),
                        ),
                      ),
                      SliverPadding(
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                        sliver: SliverToBoxAdapter(
                          child: AnalyticsSingleBarChartCard(
                            title: p.selectedIncomeMethodLabel,
                            primaryAmountText:
                                AnalyticsMoneyFormatter.formatWithCode(
                                  p.selectedIncomeMethodTotal,
                                  currency,
                                ),
                            primaryAmountColor: selectedAccentColor,
                            chartStyle: analyticsPreferencesController
                                .preferences
                                .subCategoryChartStyle,
                            points: p.selectedIncomeMethodBars,
                            hasData: p.hasSelectedIncomeBars,
                            barColor: selectedAccentColor,
                            highlightedBarColor: selectedAccentColor,
                            valueLabelColor: AnalyticsTheme.textPrimary,
                            highlightedValueLabelColor:
                                AnalyticsTheme.textPrimary,
                            highlightedAxisLabelColor: selectedAccentColor,
                            emptyMessage: 'No income breakdown available for this selection.',
                          ),
                        ),
                      ),
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
                        sliver: SliverToBoxAdapter(
                          child: AnalyticsDistributionListCard(
                            title: 'All Income Streams',
                            rows: distributionRows,
                            emptyMessage:
                                'No income streams found in this period.',
                            onRowTap: p.selectIncomeMethod,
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
