import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../ui/core/theme/app_theme.dart';
import '../../../../ui/core/widgets/app_bottom_nav_bar.dart';
import '../../data/repositories/analytics_repository.dart';
import '../../domain/models/analytics_series.dart';
import '../../domain/period.dart';
import '../../domain/prediction_calculator.dart';
import '../formatters/analytics_money_formatter.dart';
import '../providers/analytics_provider.dart';
import 'widgets/analytics_colors.dart';
import 'widgets/analytics_header.dart';

/// Expenses Prediction Analysis screen powered by the two-phase hybrid
/// forecast ([SimulationPredictionCalculator] +
/// [ShrunkLinearRegressionCalculator]).
///
/// Displays clickable category pills (`All Outflows` + expense categories), a
/// hero forecast card highlighting the finalized predicted expense amount, and
/// a comparison bar chart (`Past 5 Months vs. <Month> Forecast`) showing the
/// last 5 completed months in bright sky-blue alongside the coral-red
/// forecasted month.
///
/// Contains zero hardcoded amounts, categories, or months; all data flows
/// through [AnalyticsProvider].
class ExpensePredictionScreen extends StatefulWidget {
  /// Creates an [ExpensePredictionScreen].
  const ExpensePredictionScreen({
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
  State<ExpensePredictionScreen> createState() =>
      _ExpensePredictionScreenState();
}

class _ExpensePredictionScreenState extends State<ExpensePredictionScreen> {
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
            final List<String> categories = _provider.predictionCategories;
            final ExpensePrediction? prediction =
                _provider.activeSimulationPrediction;
            final bool hasData = _provider.hasPredictionData;
            final List<AnalyticsTimePoint> actualPast5 =
                _provider.predictionActualPast5Bars;
            final AnalyticsTimePoint? forecastBar =
                _provider.predictionForecastBar;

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
                      title: 'Expenses Prediction Analysis',
                      onBackPressed: widget.onBackPressed,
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
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.md,
                      0,
                      AppSpacing.md,
                      AppSpacing.md,
                    ),
                    sliver: SliverToBoxAdapter(
                      child: _PredictionCategoryPillBar(
                        categories: categories,
                        selectedCategory: _provider.selectedPredictionCategory,
                        onSelected: _provider.selectPredictionCategory,
                      ),
                    ),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                    ),
                    sliver: SliverToBoxAdapter(
                      child: _ExpectedExpenseHeroCard(
                        prediction: prediction,
                        hasData: hasData,
                        currencyCode: currency,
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
                      child: _PredictionComparisonChartCard(
                        title: _provider.predictionChartTitle,
                        actualBars: actualPast5,
                        forecastBar: forecastBar,
                        hasData: hasData,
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

class _PredictionCategoryPillBar extends StatelessWidget {
  const _PredictionCategoryPillBar({
    required this.categories,
    required this.selectedCategory,
    required this.onSelected,
  });

  final List<String> categories;
  final String? selectedCategory;
  final ValueChanged<String?> onSelected;

  @override
  Widget build(BuildContext context) {
    final List<({String? id, String label})> items = [
      (id: null, label: 'All Outflows'),
      for (final String category in categories)
        if (category.toLowerCase() != 'custom')
          (id: category, label: AnalyticsProvider.formatCategoryName(category)),
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (int i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(width: AppSpacing.sm),
            _PredictionPill(
              label: items[i].label,
              isAllOutflows: items[i].id == null,
              selected: items[i].id == selectedCategory,
              onTap: () => onSelected(items[i].id),
            ),
          ],
        ],
      ),
    );
  }
}

class _PredictionPill extends StatelessWidget {
  const _PredictionPill({
    required this.label,
    required this.isAllOutflows,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool isAllOutflows;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    final Color fillColor = selected
        ? AnalyticsColors.expenseAccent
        : colorScheme.surfaceContainerHigh;
    final Color borderColor = selected || isAllOutflows
        ? AnalyticsColors.expenseAccent
        : colorScheme.outlineVariant;
    final Color textColor = selected
        ? AnalyticsColors.onVibrantDark
        : isAllOutflows
        ? AnalyticsColors.expenseAccent
        : colorScheme.onSurfaceVariant;

    return Material(
      color: fillColor,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.all(Radius.circular(999)),
        side: BorderSide(color: borderColor, width: isAllOutflows ? 1.4 : 1.0),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
          child: Text(
            label,
            style: textTheme.labelLarge?.copyWith(
              color: textColor,
              fontWeight: selected || isAllOutflows
                  ? FontWeight.w700
                  : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}

class _ExpectedExpenseHeroCard extends StatelessWidget {
  const _ExpectedExpenseHeroCard({
    required this.prediction,
    required this.hasData,
    required this.currencyCode,
  });

  final ExpensePrediction? prediction;
  final bool hasData;
  final String currencyCode;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final ExpensePrediction? pred = prediction;

    final String primaryHeadline;
    final String? secondaryLine;

    if (!hasData || pred == null) {
      primaryHeadline = AnalyticsMoneyFormatter.formatWithCode(0, currencyCode);
      secondaryLine =
          'Not enough completed monthly history to forecast next month yet.';
    } else {
      primaryHeadline = AnalyticsMoneyFormatter.formatWithCode(
        pred.predictedAmount,
        currencyCode,
      );
      secondaryLine = null;
    }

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
            Text(
              'Expected Next Month Expense',
              style: textTheme.titleSmall?.copyWith(
                color: colorScheme.onSurface,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                primaryHeadline,
                style: textTheme.headlineMedium?.copyWith(
                  color: AnalyticsColors.expenseAccent,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.4,
                ),
              ),
            ),
            if (secondaryLine != null) ...[
              const SizedBox(height: 6),
              Text(
                secondaryLine,
                style: textTheme.labelSmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PredictionComparisonChartCard extends StatelessWidget {
  const _PredictionComparisonChartCard({
    required this.title,
    required this.actualBars,
    required this.forecastBar,
    required this.hasData,
  });

  final String title;
  final List<AnalyticsTimePoint> actualBars;
  final AnalyticsTimePoint? forecastBar;
  final bool hasData;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    final List<AnalyticsTimePoint> combined = <AnalyticsTimePoint>[
      ...actualBars,
      ?forecastBar,
    ];

    int maxMinor = 0;
    for (final AnalyticsTimePoint point in combined) {
      if (point.amountMinor > maxMinor) {
        maxMinor = point.amountMinor;
      }
    }

    final bool showChart = hasData && combined.isNotEmpty && maxMinor > 0;
    final int topTick = _niceScaleTop(maxMinor);
    final int midTick = (topTick * 2 / 3).round();
    final int lowTick = (topTick / 3).round();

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
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.titleSmall?.copyWith(
                      color: colorScheme.onSurface,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                const _LegendDot(
                  color: AnalyticsColors.goalAccent,
                  label: 'Actual',
                ),
                const SizedBox(width: 10),
                const _LegendDot(
                  color: AnalyticsColors.expenseAccent,
                  label: 'Est.',
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            if (!showChart)
              SizedBox(
                height: 150,
                child: Center(
                  child: Text(
                    'No historical monthly expenses available to chart yet.',
                    textAlign: TextAlign.center,
                    style: textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              )
            else
              SizedBox(
                height: 186,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(bottom: 24, right: 6),
                      child: SizedBox(
                        width: 34,
                        height: 132,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            _YAxisTick(
                              label: AnalyticsMoneyFormatter.formatCompact(
                                topTick,
                              ),
                            ),
                            _YAxisTick(
                              label: AnalyticsMoneyFormatter.formatCompact(
                                midTick,
                              ),
                            ),
                            _YAxisTick(
                              label: AnalyticsMoneyFormatter.formatCompact(
                                lowTick,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Expanded(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          for (final AnalyticsTimePoint point in combined)
                            Expanded(
                              child: _ForecastBarColumn(
                                point: point,
                                scaleTopMinor: topTick,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  static int _niceScaleTop(int maxMinor) {
    if (maxMinor <= 0) {
      return 100000;
    }
    final double raw = maxMinor * 1.15;
    final double magnitude = math
        .pow(10, (math.log(raw) / math.ln10).floor())
        .toDouble();
    final double step = magnitude / 2;
    return (raw / step).ceil() * step.round();
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: textTheme.labelSmall?.copyWith(
            color: label == 'Est.'
                ? AnalyticsColors.expenseAccent
                : colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _YAxisTick extends StatelessWidget {
  const _YAxisTick({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        label,
        maxLines: 1,
        style: textTheme.labelSmall?.copyWith(
          fontSize: 10,
          color: colorScheme.onSurfaceVariant,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}

class _ForecastBarColumn extends StatelessWidget {
  const _ForecastBarColumn({required this.point, required this.scaleTopMinor});

  final AnalyticsTimePoint point;
  final int scaleTopMinor;

  static const double _maxBarHeight = 112;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final bool isForecast = point.isHighlighted;
    final Color barColor = isForecast
        ? AnalyticsColors.expenseAccent
        : AnalyticsColors.goalAccent;

    final double height = point.amountMinor <= 0 || scaleTopMinor <= 0
        ? 4
        : math.max(
            10,
            (point.amountMinor / scaleTopMinor).clamp(0.0, 1.0) * _maxBarHeight,
          );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          if (point.amountMinor > 0)
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                point.amountMinor >= 100000000
                    ? AnalyticsMoneyFormatter.formatCompact(point.amountMinor)
                    : AnalyticsMoneyFormatter.formatAmount(point.amountMinor),
                maxLines: 1,
                style: textTheme.labelSmall?.copyWith(
                  fontSize: 10,
                  color: isForecast
                      ? AnalyticsColors.expenseAccent
                      : Colors.white,
                  fontWeight: FontWeight.w700,
                ),
              ),
            )
          else
            const SizedBox(height: 14),
          const SizedBox(height: 6),
          Container(
            width: 26,
            height: height,
            decoration: BoxDecoration(
              color: barColor,
              borderRadius: const BorderRadius.all(Radius.circular(6)),
            ),
          ),
          const SizedBox(height: 6),
          Divider(
            height: 1,
            thickness: 1,
            color: colorScheme.outlineVariant.withValues(alpha: 0.35),
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              point.label,
              maxLines: 1,
              style: textTheme.labelSmall?.copyWith(
                color: isForecast
                    ? AnalyticsColors.expenseAccent
                    : colorScheme.onSurfaceVariant,
                fontWeight: isForecast ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
