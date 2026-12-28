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
import 'widgets/analytics_category_breakdown_chart_card.dart';
import 'widgets/analytics_category_filter_bar.dart';
import 'widgets/analytics_category_list.dart';
import 'widgets/analytics_screen_header.dart';
import 'widgets/analytics_total_trend_chart_card.dart';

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
                final List<IncomeMethodTotal> methods = p.incomeWindowByMethod;
                final String currency = p.currencyCode;
                final String? selectedId = p.selectedIncomeMethod;

                // Selected income stream accent color (defaults to green for All)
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

                final List<AnalyticsCategoryListRow> distributionRows = [
                  for (int i = 0; i < methods.length; i++)
                    AnalyticsCategoryListRow(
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
                    // Top bar: back button, "Income Analytics" title & period badge (analytics_screen_header.dart)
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
                            // Loading spinner color
                            child: CircularProgressIndicator(
                              color: AnalyticsTheme.primaryLime,
                            ),
                          ),
                        ),
                      )
                    else ...[
                      // Top TOTAL income card: headline amount, chart accent & card surface color (analytics_total_trend_chart_card.dart)
                      SliverPadding(
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                        sliver: SliverToBoxAdapter(
                          child: AnalyticsTotalTrendChartCard(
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
                      // Income category filter buttons: dots, borders, selected fill & checkmark (analytics_category_filter_bar.dart)
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                        sliver: SliverToBoxAdapter(
                          child: AnalyticsCategoryFilterBar(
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
                      // Selected income stream chart: amount color, normal/active bar colors & label colors (analytics_category_breakdown_chart_card.dart)
                      SliverPadding(
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                        sliver: SliverToBoxAdapter(
                          child: AnalyticsCategoryBreakdownChartCard(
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
                      // All Income Streams bottom list: dots, row selection tint & LKR value colors (analytics_category_list.dart)
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
                        sliver: SliverToBoxAdapter(
                          child: AnalyticsCategoryList(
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
