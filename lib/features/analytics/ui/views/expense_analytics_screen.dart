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
  final ExpenseAnalyticsViewModel? viewModel;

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
  State<ExpenseAnalyticsScreen> createState() => _ExpenseAnalyticsScreenState();
}

class _ExpenseAnalyticsScreenState extends State<ExpenseAnalyticsScreen> {
  AnalyticsProvider? _provider;
  bool _ownsProvider = false;
  ExpenseAnalyticsViewModel? _legacyViewModel;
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
          ExpenseAnalyticsViewModel(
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
            final int totalExpenseMinor;
            final List<AnalyticsTimePoint> totalTrendPoints;
            final bool hasExpenseData;
            final List<AnalyticsFilterOption> filterOptions;
            final String? selectedId;
            final ValueChanged<String?> onSelectCategory;
            final String selectedCardTitle;
            final int selectedTotalMinor;
            final String? budgetLabel;
            final List<AnalyticsTimePoint> selectedBarPoints;
            final bool hasSelectedBars;
            final List<AnalyticsDistributionRow> distributionRows;

            if (_useLegacyViewModel) {
              final ExpenseAnalyticsViewModel vm = _legacyViewModel!;
              final List<AnalyticsBreakdownItem> categories = vm.categories;
              final int? budgetMinor = vm.selectedCategoryBudgetMinor;
              isLoading = vm.isLoading;
              currency = vm.currencyCode;
              periodBadgeLabel = vm.periodBadgeLabel;
              onCyclePeriod = () => unawaited(vm.cyclePeriod());
              totalExpenseMinor = vm.totalExpenseMinor;
              totalTrendPoints = vm.totalTrendPoints;
              hasExpenseData = vm.hasExpenseData;
              selectedId = vm.selectedCategoryId;
              onSelectCategory = vm.selectCategory;
              selectedCardTitle = vm.selectedCategoryCardTitle;
              selectedTotalMinor = vm.selectedCategoryTotalMinor;
              budgetLabel = budgetMinor != null && budgetMinor > 0
                  ? 'Budget: ${AnalyticsMoneyFormatter.formatCompactWithCode(budgetMinor, currency)}'
                  : null;
              selectedBarPoints = vm.selectedCategoryBarPoints;
              hasSelectedBars = vm.hasSelectedCategoryData;
              filterOptions = [
                AnalyticsFilterOption(
                  id: null,
                  label: 'All (${categories.length})',
                ),
                for (final AnalyticsBreakdownItem category in categories)
                  AnalyticsFilterOption(id: category.id, label: category.name),
              ];
              distributionRows = [
                for (final AnalyticsBreakdownItem category in categories)
                  AnalyticsDistributionRow(
                    id: category.id,
                    label: category.name,
                    valueText: AnalyticsMoneyFormatter.formatWithCode(
                      category.totalMinor,
                      currency,
                    ),
                    accentColor: Color(category.colorValue),
                    isSelected: vm.selectedCategoryId == category.id,
                  ),
              ];
            } else {
              final AnalyticsProvider p = _provider!;
              final List<CategoryTotal> categories = p.expenseWindowByCategory;
              isLoading = p.isLoading;
              currency = p.currencyCode;
              periodBadgeLabel = p.periodBadgeLabel;
              onCyclePeriod = () => unawaited(p.cyclePeriod());
              totalExpenseMinor = p.expenseWindowTotal;
              totalTrendPoints = p.expenseTrendPoints;
              hasExpenseData = p.hasExpenseTrendData;
              selectedId = p.selectedExpenseCategory;
              onSelectCategory = p.selectExpenseCategory;
              selectedCardTitle = p.selectedExpenseCategoryTitle;
              selectedTotalMinor = p.selectedExpenseCategoryTotal;
              budgetLabel = null;
              selectedBarPoints = p.selectedExpenseCategoryBars;
              hasSelectedBars = p.hasSelectedExpenseBars;
              filterOptions = [
                AnalyticsFilterOption(
                  id: null,
                  label: 'All (${categories.length})',
                ),
                for (final CategoryTotal category in categories)
                  AnalyticsFilterOption(
                    id: category.categoryName,
                    label: AnalyticsProvider.formatCategoryName(
                      category.categoryName,
                    ),
                  ),
              ];
              distributionRows = [
                for (int i = 0; i < categories.length; i++)
                  AnalyticsDistributionRow(
                    id: categories[i].categoryName,
                    label: AnalyticsProvider.formatCategoryName(
                      categories[i].categoryName,
                    ),
                    valueText: AnalyticsMoneyFormatter.formatWithCode(
                      categories[i].totalAmount,
                      currency,
                    ),
                    accentColor: AnalyticsProvider.colorForKey(
                      categories[i].categoryName,
                      i,
                    ),
                    isSelected:
                        p.selectedExpenseCategory == categories[i].categoryName,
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
                      title: 'Expense Analytics',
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
                        totalAmountMinor: totalExpenseMinor,
                        currencyCode: currency,
                        points: totalTrendPoints,
                        hasData: hasExpenseData,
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
                        selectedId: selectedId,
                        selectedFillColor: AnalyticsColors.expenseAccent,
                        selectedForegroundColor: Colors.white,
                        onSelected: onSelectCategory,
                      ),
                    ),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                    ),
                    sliver: SliverToBoxAdapter(
                      child: AnalyticsSingleBarChartCard(
                        title: selectedCardTitle,
                        primaryAmountText:
                            AnalyticsMoneyFormatter.formatWithCode(
                              selectedTotalMinor,
                              currency,
                            ),
                        primaryAmountColor: AnalyticsColors.expenseAccent,
                        secondaryAmountText: budgetLabel,
                        points: selectedBarPoints,
                        hasData: hasSelectedBars,
                        barColor: AnalyticsColors.expenseBarAmber,
                        highlightedBarColor: AnalyticsColors.expenseAccent,
                        valueLabelColor: Colors.white,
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
                        onRowTap: onSelectCategory,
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
