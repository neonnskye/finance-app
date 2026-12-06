import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../ui/core/theme/app_theme.dart';
import '../../../../ui/core/widgets/app_bottom_nav_bar.dart';
import '../../data/models/expense_entry.dart';
import '../../data/repositories/analytics_repository.dart';
import '../../domain/anomaly_detector.dart';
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
/// Displays a 6-period expense trend hero card, dynamic category filter pills,
/// a per-category bar chart, a top granularity selector (`Weekly` / `Monthly` /
/// `Yearly`), a themed bottom period dropdown listing the nearest 6 months,
/// weeks, or years, and a unified anomaly card showing flagged transactions
/// with dismiss/restore controls.
///
/// Contains zero hardcoded amounts, categories, periods, or transactions; all
/// values flow from [AnalyticsProvider] and [AnomalyDetector].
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
            final List<({SpendingAnomaly anomaly, ExpenseEntry transaction})>
            flaggedRows = _provider.flaggedTransactionsForSelection;
            final List<AnomalyPeriodOption> periodOptions =
                _provider.availableAnomalyPeriodOptions;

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
                              _provider.anomalyCategoryWindowTotal,
                              currency,
                            ),
                        primaryAmountColor: AnalyticsColors.expenseAccent,
                        points: _provider.anomalyCategoryBars,
                        hasData: _provider.hasAnomalyCategoryBars,
                        barColor: AnalyticsColors.expenseAccent,
                        highlightedBarColor: AnalyticsColors.expenseAccent,
                        valueLabelColor: Colors.white,
                        highlightedValueLabelColor: Colors.white,
                        highlightedAxisLabelColor: Theme.of(context)
                            .colorScheme
                            .onSurface,
                        emptyMessage:
                            'No category history available for this window.',
                      ),
                    ),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.md,
                      AppSpacing.md,
                      AppSpacing.md,
                      AppSpacing.sm,
                    ),
                    sliver: SliverToBoxAdapter(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: _AnomalyPeriodDropdown(
                          pillLabel: _provider.selectedAnomalyPeriodPillLabel,
                          selectedKey: _provider.selectedAnomalyPeriodKey,
                          options: periodOptions,
                          onSelected: (String key) {
                            unawaited(_provider.selectAnomalyPeriodKey(key));
                          },
                        ),
                      ),
                    ),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.md,
                      0,
                      AppSpacing.md,
                      AppSpacing.lg,
                    ),
                    sliver: SliverToBoxAdapter(
                      child: _AnomaliesCard(
                        anomalyCount: flaggedRows.length,
                        flaggedRows: flaggedRows,
                        currencyCode: currency,
                        canDismiss: flaggedRows.isNotEmpty,
                        hasDismissed: _provider.dismissedAnomalyIds.isNotEmpty,
                        onDismiss: () {
                          unawaited(_provider.dismissActiveAnomalies());
                        },
                        onRestoreDismissed: () {
                          unawaited(_provider.restoreDismissedAnomalies());
                        },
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

class _AnomalyPeriodDropdown extends StatelessWidget {
  const _AnomalyPeriodDropdown({
    required this.pillLabel,
    required this.selectedKey,
    required this.options,
    required this.onSelected,
  });

  final String pillLabel;
  final String selectedKey;
  final List<AnomalyPeriodOption> options;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final bool enabled = options.isNotEmpty;

    return PopupMenuButton<String>(
      enabled: enabled,
      tooltip: 'Select period',
      onSelected: onSelected,
      offset: const Offset(0, 42),
      constraints: const BoxConstraints(minWidth: 210, maxWidth: 280),
      color: colorScheme.surfaceContainerHigh,
      elevation: 8,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.all(Radius.circular(14)),
        side: BorderSide(color: colorScheme.outlineVariant),
      ),
      itemBuilder: (BuildContext menuContext) {
        return <PopupMenuEntry<String>>[
          for (final AnomalyPeriodOption option in options)
            PopupMenuItem<String>(
              value: option.key,
              height: option.dateHint != null ? 54 : 44,
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          option.dropdownLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.bodyMedium?.copyWith(
                            color: option.key == selectedKey
                                ? colorScheme.primary
                                : colorScheme.onSurface,
                            fontWeight: option.key == selectedKey
                                ? FontWeight.w700
                                : FontWeight.w500,
                          ),
                        ),
                        if (option.dateHint != null)
                          Text(
                            option.dateHint!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.labelSmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (option.anomalyCount > 0) ...[
                    const SizedBox(width: 8),
                    DecoratedBox(
                      decoration: const BoxDecoration(
                        color: AnalyticsColors.expenseKpiFill,
                        borderRadius: BorderRadius.all(Radius.circular(8)),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        child: Text(
                          '${option.anomalyCount}',
                          style: textTheme.labelSmall?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                  if (option.key == selectedKey) ...[
                    const SizedBox(width: 6),
                    Icon(
                      Icons.check_rounded,
                      size: 18,
                      color: colorScheme.primary,
                    ),
                  ],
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
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                pillLabel,
                style: textTheme.labelLarge?.copyWith(
                  color: colorScheme.onPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (enabled) ...[
                const SizedBox(width: 4),
                Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 18,
                  color: colorScheme.onPrimary,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _AnomaliesCard extends StatelessWidget {
  const _AnomaliesCard({
    required this.anomalyCount,
    required this.flaggedRows,
    required this.currencyCode,
    required this.canDismiss,
    required this.hasDismissed,
    required this.onDismiss,
    required this.onRestoreDismissed,
  });

  final int anomalyCount;
  final List<({SpendingAnomaly anomaly, ExpenseEntry transaction})> flaggedRows;
  final String currencyCode;
  final bool canDismiss;
  final bool hasDismissed;
  final VoidCallback onDismiss;
  final VoidCallback onRestoreDismissed;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final String heading = anomalyCount == 0
        ? 'No Anomalies'
        : '$anomalyCount ${anomalyCount == 1 ? 'Anomaly' : 'Anomalies'}';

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
            Row(
              children: [
                Expanded(
                  child: FittedBox(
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
                ),
                if (canDismiss)
                  Material(
                    color: colorScheme.primary,
                    borderRadius: const BorderRadius.all(Radius.circular(10)),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: onDismiss,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 6,
                        ),
                        child: Text(
                          'Dismiss',
                          style: textTheme.labelMedium?.copyWith(
                            color: colorScheme.onPrimary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  )
                else if (hasDismissed)
                  TextButton(
                    onPressed: onRestoreDismissed,
                    child: const Text('Restore dismissed'),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            if (flaggedRows.isEmpty)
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
                  for (int i = 0; i < flaggedRows.length; i++) ...[
                    _FlaggedTransactionTile(
                      anomaly: flaggedRows[i].anomaly,
                      transaction: flaggedRows[i].transaction,
                      currencyCode: currencyCode,
                    ),
                    if (i < flaggedRows.length - 1)
                      const SizedBox(height: AppSpacing.sm),
                  ],
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _FlaggedTransactionTile extends StatelessWidget {
  const _FlaggedTransactionTile({
    required this.anomaly,
    required this.transaction,
    required this.currencyCode,
  });

  final SpendingAnomaly anomaly;
  final ExpenseEntry transaction;
  final String currencyCode;

  IconData _iconForCategory(String categoryName) {
    return switch (categoryName.toLowerCase()) {
      'utilities' => Icons.bolt_rounded,
      'food' => Icons.restaurant_rounded,
      'grocery' => Icons.shopping_cart_rounded,
      'shopping' => Icons.shopping_bag_rounded,
      'transportation' => Icons.directions_car_rounded,
      _ => Icons.receipt_long_rounded,
    };
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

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
                  _iconForCategory(anomaly.categoryName),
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
                    transaction.merchant,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodyMedium?.copyWith(
                      color: colorScheme.onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    AnalyticsProvider.formatCategoryName(anomaly.categoryName),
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
                transaction.amount,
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
