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
/// Displays a 6-month expense trend hero card, dynamic category filter pills,
/// a per-category monthly bar chart, a selectable month pill, an anomaly
/// summary comparison card (`6-Mo Normal` vs actual spend), and a list of
/// flagged transactions with dismiss/restore controls.
///
/// Contains zero hardcoded amounts, categories, months, or transactions; all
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

  Future<void> _openMonthPicker() async {
    final List<String> months = _provider.availableAnomalyMonths;
    if (months.isEmpty) {
      return;
    }

    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final String? chosen = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: colorScheme.surfaceContainerHigh,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (BuildContext sheetContext) {
        return _AnomalyMonthPickerSheet(
          months: months,
          selectedMonthKey: _provider.selectedAnomalyMonthKey,
          anomalyCountForMonth: _provider.anomalyCountForMonth,
        );
      },
    );

    if (!mounted || chosen == null) {
      return;
    }
    await _provider.selectAnomalyMonth(chosen);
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
            final List<SpendingAnomaly> activeAnomalies =
                _provider.activeAnomaliesForSelection;
            final List<({SpendingAnomaly anomaly, ExpenseEntry transaction})>
            flaggedRows = _provider.flaggedTransactionsForSelection;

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
                      periodBadgeLabel: _provider.anomalyPeriodBadgeLabel,
                      onPeriodBadgePressed: _openMonthPicker,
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
                        selectedForegroundColor: AnalyticsColors.onVibrantDark,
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
                        barColor: AnalyticsColors.goalAccent,
                        highlightedBarColor: AnalyticsColors.goalAccent,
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
                        child: _MonthSelectorPill(
                          label: _provider.selectedAnomalyMonthPillLabel,
                          enabled: _provider.availableAnomalyMonths.isNotEmpty,
                          onTap: _openMonthPicker,
                        ),
                      ),
                    ),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                    ),
                    sliver: SliverToBoxAdapter(
                      child: _AnomalySummaryCard(
                        anomalyCount: activeAnomalies.length,
                        spikeAmountMinor: _provider.anomalySpikeAmount,
                        normalSpendMinor: _provider.anomalyNormalSpend,
                        actualSpendMinor: _provider.anomalyActualSpend,
                        monthShortLabel:
                            _provider.selectedAnomalyMonthShortLabel,
                        currencyCode: currency,
                      ),
                    ),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.md,
                      12,
                      AppSpacing.md,
                      AppSpacing.lg,
                    ),
                    sliver: SliverToBoxAdapter(
                      child: _FlaggedTransactionsCard(
                        flaggedRows: flaggedRows,
                        currencyCode: currency,
                        canDismiss: activeAnomalies.isNotEmpty,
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

class _MonthSelectorPill extends StatelessWidget {
  const _MonthSelectorPill({
    required this.label,
    required this.enabled,
    required this.onTap,
  });

  final String label;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Material(
      color: colorScheme.primary,
      borderRadius: const BorderRadius.all(Radius.circular(10)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: enabled ? onTap : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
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

class _AnomalySummaryCard extends StatelessWidget {
  const _AnomalySummaryCard({
    required this.anomalyCount,
    required this.spikeAmountMinor,
    required this.normalSpendMinor,
    required this.actualSpendMinor,
    required this.monthShortLabel,
    required this.currencyCode,
  });

  final int anomalyCount;
  final int spikeAmountMinor;
  final int normalSpendMinor;
  final int actualSpendMinor;
  final String monthShortLabel;
  final String currencyCode;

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
                if (anomalyCount > 0 && spikeAmountMinor > 0) ...[
                  const SizedBox(width: AppSpacing.sm),
                  DecoratedBox(
                    decoration: const BoxDecoration(
                      color: AnalyticsColors.expenseKpiFill,
                      borderRadius: BorderRadius.all(Radius.circular(10)),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      child: Text(
                        '${AnalyticsMoneyFormatter.formatWithCode(spikeAmountMinor, currencyCode)} Spike',
                        style: textTheme.labelMedium?.copyWith(
                          color: AnalyticsColors.onVibrantDark,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 14),
            DecoratedBox(
              decoration: BoxDecoration(
                color: colorScheme.surface,
                borderRadius: const BorderRadius.all(Radius.circular(14)),
                border: Border.all(color: colorScheme.outlineVariant),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                child: IntrinsicHeight(
                  child: Row(
                    children: [
                      Expanded(
                        child: _ComparisonColumn(
                          label: '6-Mo Normal',
                          valueText: AnalyticsMoneyFormatter.formatWithCode(
                            normalSpendMinor,
                            currencyCode,
                          ),
                          valueColor: AnalyticsColors.goalAccent,
                        ),
                      ),
                      VerticalDivider(
                        width: 24,
                        thickness: 1,
                        color: colorScheme.outlineVariant,
                      ),
                      Expanded(
                        child: _ComparisonColumn(
                          label: '$monthShortLabel Actual Spend',
                          valueText: AnalyticsMoneyFormatter.formatWithCode(
                            actualSpendMinor,
                            currencyCode,
                          ),
                          valueColor: colorScheme.onSurface,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ComparisonColumn extends StatelessWidget {
  const _ComparisonColumn({
    required this.label,
    required this.valueText,
    required this.valueColor,
  });

  final String label;
  final String valueText;
  final Color valueColor;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: textTheme.labelSmall?.copyWith(
            color: colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            valueText,
            style: textTheme.titleMedium?.copyWith(
              color: valueColor,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ],
    );
  }
}

class _FlaggedTransactionsCard extends StatelessWidget {
  const _FlaggedTransactionsCard({
    required this.flaggedRows,
    required this.currencyCode,
    required this.canDismiss,
    required this.hasDismissed,
    required this.onDismiss,
    required this.onRestoreDismissed,
  });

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
                  child: Text(
                    'Flagged Transactions',
                    style: textTheme.titleSmall?.copyWith(
                      color: colorScheme.onSurface,
                      fontWeight: FontWeight.w700,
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
            const SizedBox(height: 12),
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

class _AnomalyMonthPickerSheet extends StatelessWidget {
  const _AnomalyMonthPickerSheet({
    required this.months,
    required this.selectedMonthKey,
    required this.anomalyCountForMonth,
  });

  final List<String> months;
  final String selectedMonthKey;
  final int Function(String monthKey) anomalyCountForMonth;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Select Month',
              style: textTheme.titleMedium?.copyWith(
                color: colorScheme.onSurface,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 340),
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: months.length,
                separatorBuilder: (BuildContext context, int index) =>
                    const SizedBox(height: 6),
                itemBuilder: (BuildContext context, int index) {
                  final String key = months[index];
                  final bool selected = key == selectedMonthKey;
                  final int count = anomalyCountForMonth(key);
                  final String label =
                      '${PeriodHelper.labelForKey(key, PeriodType.month)} ${key.substring(0, 4)}';

                  return Material(
                    color: selected
                        ? colorScheme.primary.withValues(alpha: 0.16)
                        : colorScheme.surface,
                    borderRadius: const BorderRadius.all(Radius.circular(12)),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => Navigator.of(context).pop(key),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                label,
                                style: textTheme.bodyMedium?.copyWith(
                                  color: selected
                                      ? colorScheme.primary
                                      : colorScheme.onSurface,
                                  fontWeight: selected
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                ),
                              ),
                            ),
                            if (count > 0)
                              DecoratedBox(
                                decoration: const BoxDecoration(
                                  color: AnalyticsColors.expenseKpiFill,
                                  borderRadius: BorderRadius.all(
                                    Radius.circular(999),
                                  ),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 3,
                                  ),
                                  child: Text(
                                    '$count ${count == 1 ? 'anomaly' : 'anomalies'}',
                                    style: textTheme.labelSmall?.copyWith(
                                      color: AnalyticsColors.onVibrantDark,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
