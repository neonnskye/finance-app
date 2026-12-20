import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../ui/core/theme/app_theme.dart';
import '../../../../ui/core/widgets/app_bottom_nav_bar.dart';
import '../../data/repositories/analytics_repository.dart';
import '../../domain/period.dart';
import '../formatters/analytics_money_formatter.dart';
import '../providers/analytics_provider.dart';
import 'widgets/analytics_area_line_chart_card.dart';
import 'widgets/analytics_colors.dart';
import 'widgets/analytics_filter_pill_bar.dart';
import 'widgets/analytics_header.dart';
import 'widgets/analytics_single_bar_chart_card.dart';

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
    return Scaffold(
      bottomNavigationBar: AppBottomNavBar(
        selectedTab: AppNavTab.analytics,
        onTabSelected: widget.onNavTabSelected,
      ),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: _provider,
          builder: (BuildContext context, Widget? child) {
            final String currency = _provider.currencyCode;
            final List<String> categories = _provider.anomalyCategories;
            final List<GroupedAnomalyMerchant> groupedMerchants =
                _provider.groupedFlaggedMerchantsForSelection;

            final List<AnalyticsFilterOption> filterOptions = [
              AnalyticsFilterOption(
                id: null,
                label: 'All (${categories.length})',
              ),
              for (final String category in categories)
                AnalyticsFilterOption(
                  id: category,
                  label: AnalyticsProvider.formatCategoryName(category),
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
                        caption: 'TOTAL',
                        totalAmountMinor: _provider.anomalyHeroTotalAmount,
                        currencyCode: currency,
                        points: _provider.anomalyHeroTrendPoints,
                        hasData: _provider.hasAnomalyHeroTrendData,
                        accentColor: AnalyticsColors.expenseAccent,
                        surfaceColor: AnalyticsColors.expenseHeroSurface,
                        emptyMessage: 'No spending history available for anomaly analysis.',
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
                        selectedId: _provider.selectedAnomalyCategory,
                        selectedFillColor: AnalyticsColors.expenseAccent,
                        selectedForegroundColor: Colors.white,
                        onSelected: _provider.selectAnomalyCategory,
                      ),
                    ),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                    ),
                    sliver: SliverToBoxAdapter(
                      child: AnalyticsSingleBarChartCard(
                        title: _provider.anomalyCategoryCardTitle,
                        primaryAmountText:
                            AnalyticsMoneyFormatter.formatWithCode(
                              _provider.anomalyCategoryAnomalyTotal,
                              currency,
                            ),
                        primaryAmountColor: AnalyticsColors.expenseAccent,
                        points: _provider.anomalyCategoryBars,
                        hasData: _provider.hasAnomalyCategoryBars,
                        barColor: const Color(0xFF3A4048),
                        highlightedBarColor: AnalyticsColors.expenseAccent,
                        valueLabelColor: Theme.of(context)
                            .colorScheme
                            .onSurfaceVariant,
                        highlightedValueLabelColor:
                            AnalyticsColors.expenseAccent,
                        highlightedAxisLabelColor:
                            AnalyticsColors.expenseAccent,
                        legend: const _AnomalyBarLegend(),
                        onBarTapped: (String key) {
                          unawaited(_provider.selectAnomalyPeriodKey(key));
                        },
                        emptyMessage: _provider.selectedAnomalyCategory == null
                            ? 'No anomalies detected in this window.'
                            : 'No category history available for this window.',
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
                      child: _AnomaliesCard(
                        selectedPeriodLabel:
                            _provider.selectedAnomalyMonthShortLabel,
                        groupedMerchants: groupedMerchants,
                        currencyCode: currency,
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
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return PopupMenuButton<PeriodType>(
      tooltip: 'Select granularity',
      onSelected: onSelected,
      offset: const Offset(0, 40),
      color: colorScheme.surfaceContainerHigh,
      elevation: 8,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.all(Radius.circular(14)),
        side: BorderSide(color: colorScheme.outlineVariant),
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
                      style: textTheme.bodyMedium?.copyWith(
                        color: item.period == selectedPeriod
                            ? colorScheme.primary
                            : colorScheme.onSurface,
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
                      color: colorScheme.primary,
                    ),
                ],
              ),
            ),
        ];
      },
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colorScheme.primary,
          borderRadius: const BorderRadius.all(Radius.circular(10)),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: textTheme.labelMedium?.copyWith(
                  color: colorScheme.onPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 16,
                color: colorScheme.onPrimary,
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
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const _LegendChip(
          color: Color(0xFF3A4048),
          label: 'Normal',
          labelColor: null,
        ),
        const SizedBox(width: 8),
        _LegendChip(
          color: AnalyticsColors.expenseAccent,
          label: 'Anomaly',
          labelColor: colorScheme.onSurface,
          textStyle: textTheme.labelSmall,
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
    this.textStyle,
  });

  final Color color;
  final String label;
  final Color? labelColor;
  final TextStyle? textStyle;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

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
          style: (textStyle ?? textTheme.labelSmall)?.copyWith(
            fontSize: 10.5,
            color: labelColor ?? colorScheme.onSurfaceVariant,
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
    required this.currencyCode,
  });

  final String selectedPeriodLabel;
  final List<GroupedAnomalyMerchant> groupedMerchants;
  final String currencyCode;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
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

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHigh,
        borderRadius: const BorderRadius.all(Radius.circular(20)),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                heading,
                style: textTheme.headlineSmall?.copyWith(
                  color: colorScheme.onSurface,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(height: 14),
            if (groupedMerchants.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
                child: Center(
                  child: Text(
                    'No unusual transactions detected for this selection.',
                    textAlign: TextAlign.center,
                    style: textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              )
            else
              Column(
                children: [
                  for (int i = 0; i < groupedMerchants.length; i++) ...[
                    _GroupedMerchantTile(
                      item: groupedMerchants[i],
                      currencyCode: currencyCode,
                    ),
                    if (i < groupedMerchants.length - 1)
                      const SizedBox(height: AppSpacing.sm),
                  ],
                  const SizedBox(height: 12),
                  Divider(
                    height: 1,
                    color: colorScheme.outlineVariant.withValues(alpha: 0.5),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Total · $totalTxCount ${totalTxCount == 1 ? 'transaction' : 'transactions'}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.labelMedium?.copyWith(
                            color: colorScheme.onSurfaceVariant,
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
                        style: textTheme.titleSmall?.copyWith(
                          color: AnalyticsColors.expenseAccent,
                          fontWeight: FontWeight.w800,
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
  const _GroupedMerchantTile({required this.item, required this.currencyCode});

  final GroupedAnomalyMerchant item;
  final String currencyCode;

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
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final String txUnit = item.transactionCount == 1
        ? 'transaction'
        : 'transactions';
    final String spikeSuffix = item.hasSingleTxSpike ? ' · Unusual spike' : '';
    final String subtitle =
        '${AnalyticsProvider.formatCategoryName(item.categoryName)} · ${item.transactionCount} $txUnit$spikeSuffix';

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.65),
        borderRadius: const BorderRadius.all(Radius.circular(14)),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: colorScheme.surface,
                shape: BoxShape.circle,
                border: Border.all(color: colorScheme.outlineVariant),
              ),
              child: SizedBox(
                width: 34,
                height: 34,
                child: Icon(
                  _iconForCategory(item.categoryName),
                  size: 18,
                  color: AnalyticsColors.expenseAccent,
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
                    style: textTheme.bodyMedium?.copyWith(
                      color: colorScheme.onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.labelSmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Text(
              AnalyticsMoneyFormatter.formatWithCode(
                item.totalAmount,
                currencyCode,
              ),
              style: textTheme.titleSmall?.copyWith(
                color: AnalyticsColors.expenseAccent,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
