import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../ui/core/theme/app_theme.dart';
import '../../../../ui/core/widgets/app_bottom_nav_bar.dart';
import '../../data/repositories/analytics_repository.dart';
import '../../domain/period.dart';
import '../formatters/analytics_money_formatter.dart';
import '../providers/analytics_preferences_controller.dart';
import '../providers/analytics_provider.dart';
import 'theme/analytics_theme.dart';
import 'widgets/analytics_category_breakdown_chart_card.dart';
import 'widgets/analytics_category_filter_bar.dart';
import 'widgets/analytics_screen_header.dart';
import 'widgets/analytics_total_trend_chart_card.dart';

/// Spending Anomaly Analysis screen.
///
/// Displays:
/// - Top `TOTAL` area chart showing anomalous spend summed over the latest 6
///   periods (`Weekly` / `Monthly` / `Yearly`).
/// - Dynamic category filter pills (`All (N)` + categories).
/// - Category anomaly bar chart showing **only that category's anomaly total**
///   as the headline, with red bars strictly marking periods that triggered a
///   growing-history Modified Z-Score (MAD) anomaly and normal bars left
///   uncolored gray. Tapping any bar loads its caused transactions below.
/// - Clean flat list of merchant-grouped transactions (showing each merchant's
///   combined total and transaction count).
class AnomalyAnalysisScreen extends StatefulWidget {
  /// Creates an [AnomalyAnalysisScreen].
  const AnomalyAnalysisScreen({
    super.key,
    this.provider,
    this.repository,
    this.clock,
    this.onBackPressed,
    this.onNavTabSelected,
  });

  /// Optional externally managed [AnalyticsProvider].
  final AnalyticsProvider? provider;

  /// Optional [AnalyticsRepository] used when creating an internal provider.
  final AnalyticsRepository? repository;

  /// Optional clock used when creating an internal provider.
  final DateTime Function()? clock;

  /// Optional back button handler.
  final VoidCallback? onBackPressed;

  /// Optional bottom navigation bar handler.
  final ValueChanged<AppNavTab>? onNavTabSelected;

  @override
  State<AnomalyAnalysisScreen> createState() => _AnomalyAnalysisScreenState();
}

class _AnomalyAnalysisScreenState extends State<AnomalyAnalysisScreen> {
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
          initialPeriod: PeriodType.month,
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
                final String currency = _provider.currencyCode;
                final List<String> categories = _provider.anomalyCategories;
                final List<GroupedAnomalyMerchant> groupedMerchants =
                    _provider.groupedFlaggedMerchantsForSelection;
                final String? selectedCategory =
                    _provider.selectedAnomalyCategory;

                final Color selectedCategoryColor = selectedCategory == null
                    ? AnalyticsTheme.expenseRed
                    : _provider.categoryColorFor(
                        selectedCategory,
                        fallbackIndex: !categories.contains(selectedCategory)
                            ? 0
                            : categories.indexOf(selectedCategory),
                      );

                final List<AnalyticsFilterOption> filterOptions = [
                  AnalyticsFilterOption(
                    id: null,
                    label: 'All (${categories.length})',
                  ),
                  for (int i = 0; i < categories.length; i++)
                    AnalyticsFilterOption(
                      id: categories[i],
                      label: AnalyticsProvider.formatCategoryName(
                        categories[i],
                      ),
                      color: _provider.categoryColorFor(
                        categories[i],
                        fallbackIndex: i,
                      ),
                    ),
                ];

                return CustomScrollView(
                  slivers: [
                    // Top bar: back button, "Anomaly Analysis" title & Weekly/Monthly/Yearly dropdown (analytics_screen_header.dart)
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
                      sliver: SliverToBoxAdapter(
                        child: AnalyticsHeader(
                          title: 'Anomaly Analysis',
                          onBackPressed: widget.onBackPressed,
                          trailing: _AnomalyGranularityDropdown(
                            label: _provider.anomalyPeriodBadgeLabel,
                            selectedPeriod: _provider.anomalyPeriod,
                            onSelected: (PeriodType period) {
                              unawaited(_provider.selectAnomalyPeriod(period));
                            },
                          ),
                        ),
                      ),
                    ),
                    if (_provider.isLoading)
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
                      // Top TOTAL unusual spend card: red amount, chart accent & card surface color (analytics_total_trend_chart_card.dart)
                      SliverPadding(
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                        sliver: SliverToBoxAdapter(
                          child: AnalyticsTotalTrendChartCard(
                            caption: 'TOTAL',
                            totalAmountMinor: _provider.anomalyHeroTotalAmount,
                            currencyCode: currency,
                            points: _provider.anomalyHeroTrendPoints,
                            hasData: _provider.hasAnomalyHeroTrendData,
                            accentColor: AnalyticsTheme.expenseRed,
                            surfaceColor: AnalyticsTheme.surface,
                            chartStyle: analyticsPreferencesController
                                .preferences
                                .subOverallChartStyle,
                            emptyMessage: 'No spending history available for anomaly analysis.',
                          ),
                        ),
                      ),
                      // Anomaly category filter buttons: dots, borders, selected fill & checkmark (analytics_category_filter_bar.dart)
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                        sliver: SliverToBoxAdapter(
                          child: AnalyticsCategoryFilterBar(
                            options: filterOptions,
                            selectedId: selectedCategory,
                            selectedFillColor: selectedCategoryColor,
                            selectedForegroundColor:
                                AnalyticsProvider.contrastForegroundFor(
                                  selectedCategoryColor,
                                ),
                            onSelected: _provider.selectAnomalyCategory,
                          ),
                        ),
                      ),
                      // Category anomaly chart: gray Normal bar, red Anomaly bar, value & active period label colors (analytics_category_breakdown_chart_card.dart)
                      SliverPadding(
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                        sliver: SliverToBoxAdapter(
                          child: AnalyticsCategoryBreakdownChartCard(
                            title: _provider.anomalyCategoryCardTitle,
                            primaryAmountText:
                                AnalyticsMoneyFormatter.formatWithCode(
                                  _provider.anomalyCategoryAnomalyTotal,
                                  currency,
                                ),
                            primaryAmountColor: AnalyticsTheme.expenseRed,
                            chartStyle: analyticsPreferencesController
                                .preferences
                                .subCategoryChartStyle,
                            points: _provider.anomalyCategoryBars,
                            hasData: _provider.hasAnomalyCategoryBars,
                            barColor: AnalyticsTheme.barNeutral,
                            highlightedBarColor: AnalyticsTheme.expenseRed,
                            valueLabelColor: AnalyticsTheme.textSecondary,
                            highlightedValueLabelColor:
                                AnalyticsTheme.expenseRed,
                            highlightedAxisLabelColor:
                                AnalyticsTheme.expenseRed,
                            legend: const _AnomalyBarLegend(),
                            onBarTapped: (String key) {
                              unawaited(_provider.selectAnomalyPeriodKey(key));
                            },
                            emptyMessage:
                                _provider.selectedAnomalyCategory == null
                                ? 'No anomalies detected in this window.'
                                : 'No category history available for this window.',
                          ),
                        ),
                      ),
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
                        sliver: SliverToBoxAdapter(
                          child: _AnomaliesCard(
                            selectedPeriodLabel:
                                _provider.selectedAnomalyMonthShortLabel,
                            groupedMerchants: groupedMerchants,
                            normalSpendMinor: _provider.anomalyNormalSpend,
                            currencyCode: currency,
                            colorForCategory: (String category) =>
                                _provider.categoryColorFor(category),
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

class _AnomalyGranularityDropdown extends StatelessWidget {
  const _AnomalyGranularityDropdown({
    required this.label,
    required this.selectedPeriod,
    required this.onSelected,
  });

  final String label;
  final PeriodType selectedPeriod;
  final ValueChanged<PeriodType> onSelected;

  static const List<({PeriodType period, String title})> _items = [
    (period: PeriodType.week, title: 'Weekly'),
    (period: PeriodType.month, title: 'Monthly'),
    (period: PeriodType.year, title: 'Yearly'),
  ];

  @override
  Widget build(BuildContext context) {
    // Weekly / Monthly / Yearly dropdown menu surface, border, selected item & checkmark colors
    return PopupMenuButton<PeriodType>(
      tooltip: 'Select granularity',
      onSelected: onSelected,
      offset: const Offset(0, 40),
      color: AnalyticsTheme.surface,
      elevation: 8,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(14)),
        side: BorderSide(color: AnalyticsTheme.borderSubtle),
      ),
      itemBuilder: (BuildContext menuContext) {
        return <PopupMenuEntry<PeriodType>>[
          for (final ({PeriodType period, String title}) item in _items)
            PopupMenuItem<PeriodType>(
              value: item.period,
              height: 44,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      item.title,
                      style: TextStyle(
                        fontSize: 13.5,
                        color: item.period == selectedPeriod
                            ? AnalyticsTheme.primaryLime
                            : AnalyticsTheme.textPrimary,
                        fontWeight: item.period == selectedPeriod
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                  ),
                  if (item.period == selectedPeriod)
                    Icon(
                      Icons.check_rounded,
                      size: 18,
                      color: AnalyticsTheme.primaryLime,
                    ),
                ],
              ),
            ),
        ];
      },
      // Header dropdown pill: background, border, period text & down arrow color
      child: DecoratedBox(
        decoration: AnalyticsTheme.headerActionPillDecoration,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  color: AnalyticsTheme.primaryLime,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 16,
                color: AnalyticsTheme.primaryLime,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AnomalyBarLegend extends StatelessWidget {
  const _AnomalyBarLegend();

  @override
  Widget build(BuildContext context) {
    // Normal (gray) and Anomaly (red) legend dots & text colors
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _LegendChip(
          color: AnalyticsTheme.barNeutral,
          label: 'Normal',
          labelColor: AnalyticsTheme.textSecondary,
        ),
        SizedBox(width: 8),
        _LegendChip(
          color: AnalyticsTheme.expenseRed,
          label: 'Anomaly',
          labelColor: AnalyticsTheme.textPrimary,
        ),
      ],
    );
  }
}

class _LegendChip extends StatelessWidget {
  const _LegendChip({
    required this.color,
    required this.label,
    required this.labelColor,
  });

  final Color color;
  final String label;
  final Color labelColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            color: labelColor,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _AnomaliesCard extends StatelessWidget {
  const _AnomaliesCard({
    required this.selectedPeriodLabel,
    required this.groupedMerchants,
    required this.normalSpendMinor,
    required this.currencyCode,
    required this.colorForCategory,
  });

  final String selectedPeriodLabel;
  final List<GroupedAnomalyMerchant> groupedMerchants;
  final int normalSpendMinor;
  final String currencyCode;
  final Color Function(String category) colorForCategory;

  @override
  Widget build(BuildContext context) {
    final int merchantCount = groupedMerchants.length;
    final String heading = merchantCount == 0
        ? 'No Anomalies'
        : '$merchantCount ${merchantCount == 1 ? 'Anomaly' : 'Anomalies'} · $selectedPeriodLabel';
    final int combinedTotal = groupedMerchants.fold<int>(
      0,
      (int sum, GroupedAnomalyMerchant m) => sum + m.totalAmount,
    );
    final int totalTxCount = groupedMerchants.fold<int>(
      0,
      (int sum, GroupedAnomalyMerchant m) => sum + m.transactionCount,
    );

    // Anomalies list card surface, border & heading ("N Anomalies · Month") font size/color
    return DecoratedBox(
      decoration: AnalyticsTheme.insetBoxDecoration,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                heading,
                style: TextStyle(
                  fontSize: 18,
                  color: AnalyticsTheme.textPrimary,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(height: 14),
            if (groupedMerchants.isEmpty)
              Padding(
                padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
                child: Center(
                  child: Text(
                    'No unusual transactions detected for this selection.',
                    textAlign: TextAlign.center,
                    style: AnalyticsTheme.rowSubtitleStyle,
                  ),
                ),
              )
            else
              Column(
                children: [
                  for (int i = 0; i < groupedMerchants.length; i++) ...[
                    if (i > 0)
                      Divider(
                        height: 1,
                        thickness: 1,
                        indent: 52,
                        color: AnalyticsTheme.dividerHairline,
                      ),
                    _GroupedMerchantTile(
                      item: groupedMerchants[i],
                      currencyCode: currencyCode,
                      badgeColor: colorForCategory(
                        groupedMerchants[i].categoryName,
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  Divider(height: 1, color: AnalyticsTheme.dividerHairline),
                  const SizedBox(height: 10),
                  // Normal Spend & red Anomaly Total footer summary rows (font sizes & colors)
                  if (normalSpendMinor > 0) ...[
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Normal Spend',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: AnalyticsTheme.textSecondary,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Text(
                          AnalyticsMoneyFormatter.formatWithCode(
                            normalSpendMinor,
                            currencyCode,
                          ),
                          style: TextStyle(
                            fontSize: 13.5,
                            color: AnalyticsTheme.textSecondary,
                            fontWeight: FontWeight.w700,
                            fontFeatures: <FontFeature>[
                              FontFeature.tabularFigures(),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                  ],
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Anomaly Total · $totalTxCount ${totalTxCount == 1 ? 'transaction' : 'transactions'}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: AnalyticsTheme.textSecondary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Text(
                        AnalyticsMoneyFormatter.formatWithCode(
                          combinedTotal,
                          currencyCode,
                        ),
                        style: TextStyle(
                          fontSize: 15,
                          color: AnalyticsTheme.expenseRed,
                          fontWeight: FontWeight.w800,
                          fontFeatures: <FontFeature>[
                            FontFeature.tabularFigures(),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _GroupedMerchantTile extends StatelessWidget {
  const _GroupedMerchantTile({
    required this.item,
    required this.currencyCode,
    required this.badgeColor,
  });

  final GroupedAnomalyMerchant item;
  final String currencyCode;
  final Color badgeColor;

  IconData _iconForCategory(String categoryName) {
    return switch (categoryName.toLowerCase()) {
      'utilities' || 'bills' => Icons.bolt_rounded,
      'food' || 'dining' => Icons.restaurant_rounded,
      'grocery' || 'groceries' => Icons.shopping_cart_rounded,
      'shopping' => Icons.shopping_bag_rounded,
      'transportation' || 'transport' => Icons.directions_car_rounded,
      'education' => Icons.school_rounded,
      _ => Icons.receipt_long_rounded,
    };
  }

  @override
  Widget build(BuildContext context) {
    final String txUnit = item.transactionCount == 1
        ? 'transaction'
        : 'transactions';
    final String spikeSuffix = item.hasSingleTxSpike ? ' · Unusual spike' : '';
    final String subtitle =
        '${AnalyticsProvider.formatCategoryName(item.categoryName)} · ${item.transactionCount} $txUnit$spikeSuffix';

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 11),
      child: Row(
        children: [
          // Merchant category icon badge background & white icon
          DecoratedBox(
            decoration: BoxDecoration(
              color: badgeColor,
              borderRadius: const BorderRadius.all(
                Radius.circular(AnalyticsTheme.badgeRadius),
              ),
            ),
            child: SizedBox(
              width: 40,
              height: 40,
              child: Icon(
                _iconForCategory(item.categoryName),
                size: 19,
                color: Colors.white,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  item.merchant,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AnalyticsTheme.rowTitleStyle,
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AnalyticsTheme.rowSubtitleStyle,
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          // Merchant unusual spend amount (red font size & color)
          Text(
            AnalyticsMoneyFormatter.formatWithCode(
              item.totalAmount,
              currencyCode,
            ),
            style: TextStyle(
              fontSize: 14,
              color: AnalyticsTheme.expenseRed,
              fontWeight: FontWeight.w800,
              fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
