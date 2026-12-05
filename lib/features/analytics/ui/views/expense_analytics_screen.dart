import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../ui/core/theme/app_theme.dart';
import '../../../../ui/core/widgets/app_bottom_nav_bar.dart';
import '../../data/datasources/analytics_data_source.dart';
import '../../domain/models/analytics_period.dart';
import '../../domain/models/analytics_series.dart';
import '../formatters/analytics_money_formatter.dart';
import '../view_models/expense_analytics_view_model.dart';
import 'widgets/analytics_area_line_chart_card.dart';
import 'widgets/analytics_colors.dart';
import 'widgets/analytics_distribution_list_card.dart';
import 'widgets/analytics_filter_pill_bar.dart';
import 'widgets/analytics_header.dart';
import 'widgets/analytics_single_bar_chart_card.dart';

/// Expense Analytics screen displaying total spending trends, category filter
/// pills, a per-category spend bar chart (with optional budget target), and a
/// categories distribution summary card.
class ExpenseAnalyticsScreen extends StatefulWidget {
  /// Creates an [ExpenseAnalyticsScreen].
  const ExpenseAnalyticsScreen({
    super.key,
    this.viewModel,
    this.dataSource,
    this.initialPeriod = AnalyticsPeriod.monthly,
    this.clock,
    this.onBackPressed,
    this.onNavTabSelected,
  });

  /// Optional externally managed view model.
  final ExpenseAnalyticsViewModel? viewModel;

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
  State<ExpenseAnalyticsScreen> createState() => _ExpenseAnalyticsScreenState();
}

class _ExpenseAnalyticsScreenState extends State<ExpenseAnalyticsScreen> {
  late final ExpenseAnalyticsViewModel _viewModel;
  late final bool _ownsViewModel;

  @override
  void initState() {
    super.initState();
    _ownsViewModel = widget.viewModel == null;
    _viewModel =
        widget.viewModel ??
        ExpenseAnalyticsViewModel(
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
            final List<AnalyticsBreakdownItem> categories =
                _viewModel.categories;
            final String currency = _viewModel.currencyCode;
            final int? budgetMinor = _viewModel.selectedCategoryBudgetMinor;
            final String? budgetLabel = budgetMinor != null && budgetMinor > 0
                ? 'Budget: ${AnalyticsMoneyFormatter.formatCompactWithCode(budgetMinor, currency)}'
                : null;

            final List<AnalyticsFilterOption> filterOptions = [
              AnalyticsFilterOption(
                id: null,
                label: 'All (${categories.length})',
              ),
              for (final AnalyticsBreakdownItem category in categories)
                AnalyticsFilterOption(id: category.id, label: category.name),
            ];

            final List<AnalyticsDistributionRow> distributionRows = [
              for (final AnalyticsBreakdownItem category in categories)
                AnalyticsDistributionRow(
                  id: category.id,
                  label: category.name,
                  valueText: AnalyticsMoneyFormatter.formatWithCode(
                    category.totalMinor,
                    currency,
                  ),
                  accentColor: Color(category.colorValue),
                  isSelected: _viewModel.selectedCategoryId == category.id,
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
                      title: 'Expense Analytics',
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
                        totalAmountMinor: _viewModel.totalExpenseMinor,
                        currencyCode: currency,
                        points: _viewModel.totalTrendPoints,
                        hasData: _viewModel.hasExpenseData,
                        accentColor: AnalyticsColors.expenseAccent,
                        surfaceColor: AnalyticsColors.expenseHeroSurface,
                        emptyMessage:
                            'No expenses recorded for this period yet.',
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
                        selectedId: _viewModel.selectedCategoryId,
                        selectedFillColor: AnalyticsColors.expenseAccent,
                        selectedForegroundColor: Colors.white,
                        onSelected: _viewModel.selectCategory,
                      ),
                    ),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                    ),
                    sliver: SliverToBoxAdapter(
                      child: AnalyticsSingleBarChartCard(
                        title: _viewModel.selectedCategoryCardTitle,
                        primaryAmountText:
                            AnalyticsMoneyFormatter.formatWithCode(
                              _viewModel.selectedCategoryTotalMinor,
                              currency,
                            ),
                        primaryAmountColor: AnalyticsColors.expenseAccent,
                        secondaryAmountText: budgetLabel,
                        points: _viewModel.selectedCategoryBarPoints,
                        hasData: _viewModel.hasSelectedCategoryData,
                        barColor: AnalyticsColors.expenseBarAmber,
                        highlightedBarColor: AnalyticsColors.expenseAccent,
                        highlightedValueLabelColor:
                            AnalyticsColors.expenseAccent,
                        highlightedAxisLabelColor: Theme.of(context)
                            .colorScheme
                            .onSurfaceVariant,
                        emptyMessage:
                            'No category spend available for this selection.',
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
                        title: 'Categories Distribution',
                        rows: distributionRows,
                        emptyMessage:
                            'No expense categories found in this period.',
                        onRowTap: _viewModel.selectCategory,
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
