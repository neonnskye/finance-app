import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../ui/core/theme/app_theme.dart';
import '../../../../ui/core/widgets/app_bottom_nav_bar.dart';
import '../../data/repositories/analytics_repository.dart';
import '../../domain/analytics_constants.dart';
import '../../domain/models/analytics_series.dart';
import '../../domain/period.dart';
import '../../domain/prediction_calculator.dart';
import '../formatters/analytics_money_formatter.dart';
import '../providers/analytics_preferences_controller.dart';
import '../providers/analytics_provider.dart';
import 'theme/analytics_theme.dart';
import 'widgets/analytics_screen_header.dart';
import 'widgets/prediction_comparison_chart_card.dart';

/// Expenses Prediction Analysis screen powered by the two-phase hybrid
/// forecast ([SimulationPredictionCalculator] +
/// [ShrunkLinearRegressionCalculator]).
///
/// Displays clickable category pills (`All Outflows` + expense categories
/// colored with each category's user-chosen color), a hero forecast card, and
/// a comparison chart (`Past 5 Months vs. <Month> Forecast`) matching the
/// user's chosen chart style preference.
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
                final List<String> categories = _provider.predictionCategories;
                final String? selectedCat =
                    _provider.selectedPredictionCategory;
                final ExpensePrediction? prediction =
                    _provider.activeSimulationPrediction;
                final bool hasData = _provider.hasPredictionData;
                final List<AnalyticsTimePoint> actualPast5 =
                    _provider.predictionActualPast5Bars;
                final AnalyticsTimePoint? forecastBar =
                    _provider.predictionForecastBar;

                // Forecast accent color & actual past-months bar color
                final Color accentColor;
                final Color actualBarColor;
                if (selectedCat == null) {
                  accentColor = AnalyticsTheme.expenseRed;
                  actualBarColor = AnalyticsTheme.goalBlue;
                } else {
                  final int idx = categories.indexOf(selectedCat);
                  accentColor = _provider.categoryColorFor(
                    selectedCat,
                    fallbackIndex: idx < 0 ? 0 : idx,
                  );
                  actualBarColor = accentColor.withValues(alpha: 0.45);
                }

                return CustomScrollView(
                  slivers: [
                    // Top bar: back button & "Expenses Prediction Analysis" title (analytics_screen_header.dart)
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
                      sliver: SliverToBoxAdapter(
                        child: AnalyticsHeader(
                          title: 'Expenses Prediction Analysis',
                          onBackPressed: widget.onBackPressed,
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
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
                        sliver: SliverToBoxAdapter(
                          child: _PredictionCategoryPillBar(
                            categories: categories,
                            selectedCategory: selectedCat,
                            colorForCategory: (String cat, int index) =>
                                _provider.categoryColorFor(
                                  cat,
                                  fallbackIndex: index,
                                ),
                            onSelected: _provider.selectPredictionCategory,
                          ),
                        ),
                      ),
                      SliverPadding(
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                        sliver: SliverToBoxAdapter(
                          child: _ExpectedExpenseHeroCard(
                            prediction: prediction,
                            hasData: hasData,
                            currencyCode: currency,
                            accentColor: accentColor,
                          ),
                        ),
                      ),
                      // Comparison chart: Past 5 Months actual bar color & next month forecast bar color (prediction_comparison_chart_card.dart)
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
                        sliver: SliverToBoxAdapter(
                          child: PredictionComparisonChartCard(
                            title: _provider.predictionChartTitle,
                            actualBars: actualPast5,
                            forecastBar: forecastBar,
                            hasData: hasData,
                            chartStyle: analyticsPreferencesController
                                .preferences
                                .subCategoryChartStyle,
                            actualColor: actualBarColor,
                            forecastColor: accentColor,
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

class _PredictionCategoryPillBar extends StatelessWidget {
  const _PredictionCategoryPillBar({
    required this.categories,
    required this.selectedCategory,
    required this.colorForCategory,
    required this.onSelected,
  });

  final List<String> categories;
  final String? selectedCategory;
  final Color Function(String category, int index) colorForCategory;
  final ValueChanged<String?> onSelected;

  @override
  Widget build(BuildContext context) {
    final List<({String? id, String label, Color color})> items = [
      (id: null, label: 'All Outflows', color: AnalyticsTheme.expenseRed),
      for (int i = 0; i < categories.length; i++)
        if (categories[i].toLowerCase() !=
            AnalyticsConstants.hiddenCustomCategoryKey)
          (
            id: categories[i],
            label: AnalyticsProvider.formatCategoryName(categories[i]),
            color: colorForCategory(categories[i], i),
          ),
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (int i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(width: AppSpacing.sm),
            _PredictionPill(
              label: items[i].label,
              accentColor: items[i].color,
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
    required this.accentColor,
    required this.isAllOutflows,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final Color accentColor;
  final bool isAllOutflows;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // Category filter pill fill, border, dot, label size/color & selected checkmark
    final Color fillColor = selected ? accentColor : AnalyticsTheme.surface;
    final Color borderColor = selected
        ? accentColor
        : AnalyticsTheme.borderSubtle;
    final Color textColor = selected
        ? AnalyticsProvider.contrastForegroundFor(accentColor)
        : isAllOutflows
        ? AnalyticsTheme.textPrimary
        : AnalyticsTheme.textSecondary;

    return Material(
      color: fillColor,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.all(Radius.circular(999)),
        side: BorderSide(color: borderColor, width: 1.0),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!selected) ...[
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: accentColor,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 7),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  color: textColor,
                  fontWeight: selected || isAllOutflows
                      ? FontWeight.w700
                      : FontWeight.w600,
                ),
              ),
              if (selected) ...[
                const SizedBox(width: 6),
                Icon(Icons.check_rounded, size: 15, color: textColor),
              ],
            ],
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
    required this.accentColor,
  });

  final ExpensePrediction? prediction;
  final bool hasData;
  final String currencyCode;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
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

    // Expected Next Month Expense card surface, title size/color & big forecast amount (28pt)
    return DecoratedBox(
      decoration: AnalyticsTheme.insetBoxDecoration,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Expected Next Month Expense',
              style: TextStyle(
                fontSize: 14,
                color: AnalyticsTheme.textPrimary,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                primaryHeadline,
                style: TextStyle(
                  fontSize: 28,
                  color: accentColor,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                ),
              ),
            ),
            if (secondaryLine != null) ...[
              const SizedBox(height: 6),
              Text(secondaryLine, style: AnalyticsTheme.rowSubtitleStyle),
            ],
          ],
        ),
      ),
    );
  }
}
