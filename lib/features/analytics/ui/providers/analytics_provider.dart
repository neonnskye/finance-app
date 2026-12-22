import 'package:material_ui/material_ui.dart';

import '../../data/models/account_model.dart';
import '../../data/models/analytics_category_names.dart';
import '../../data/models/category_model.dart';
import '../../data/models/expense_entry.dart';
import '../../data/repositories/analytics_repository.dart';
import '../../data/sources/analytics_data_source.dart';
import '../../domain/analytics_constants.dart';
import '../../domain/anomaly_detector.dart';
import '../../domain/goal_savings_calculator.dart';
import '../../domain/grouping_calculator.dart';
import '../../domain/models/analytics_period.dart';
import '../../domain/models/analytics_series.dart';
import '../../domain/period.dart';
import '../../domain/prediction_calculator.dart';
import '../../domain/summary_calculator.dart';
import 'analytics_reference_date_provider.dart';

/// Selectable period item displayed in the Anomaly Analysis dropdown.
class AnomalyPeriodOption {
  /// Creates an [AnomalyPeriodOption].
  const AnomalyPeriodOption({
    required this.key,
    required this.dropdownLabel,
    required this.pillLabel,
    required this.shortLabel,
    required this.anomalyCount,
    this.dateHint,
  });

  /// Canonical period key (`'YYYY-MM'`, `'YYYY-MM-DD'`, or `'YYYY'`).
  final String key;

  /// Primary text shown in the dropdown menu (for example, `'October 2026'`,
  /// `'Week 5 (Nov)'`, or `'2026'`).
  final String dropdownLabel;

  /// Label rendered on the lime selector pill (for example,
  /// `'Month - October'`, `'Week - Week 5 (Nov)'`, or `'Year - 2026'`).
  final String pillLabel;

  /// Compact label (for example, `'Oct'`, `'Week 5 (Nov)'`, or `'2026'`).
  final String shortLabel;

  /// Number of active (non-dismissed) anomalies in this period.
  final int anomalyCount;

  /// Optional secondary hint (such as the week's date span `'23 Nov – 29 Nov'`).
  final String? dateHint;
}

/// Merchant-level aggregation of flagged anomaly transactions so repeated
/// transactions at the same merchant (for example, multiple Walmart purchases)
/// display their combined total and count cleanly.
class GroupedAnomalyMerchant {
  /// Creates an immutable [GroupedAnomalyMerchant].
  const GroupedAnomalyMerchant({
    required this.merchant,
    required this.categoryName,
    required this.totalAmount,
    required this.transactionCount,
    this.hasSingleTxSpike = false,
  });

  /// Merchant display name (for example, `'Walmart'`).
  final String merchant;

  /// Canonical expense category name (for example, `'transportation'`).
  final String categoryName;

  /// Combined amount across all contributing transactions for this merchant
  /// (cents).
  final int totalAmount;

  /// Number of individual transactions combined into [totalAmount].
  final int transactionCount;

  /// Whether at least one transaction at this merchant crossed the individual
  /// single-transaction Modified Z-Score spike threshold.
  final bool hasSingleTxSpike;
}

/// Shared state provider (matching the repo's `ChangeNotifier` architecture)
/// that connects [AnalyticsRepository] to the Analytics UI screens.
///
/// Swapping mock data for the real Drift database requires changing ONE line in
/// [AnalyticsDataSourceProvider].
class AnalyticsProvider extends ChangeNotifier {
  /// Creates an [AnalyticsProvider].
  AnalyticsProvider({
    AnalyticsRepository? repository,
    AnalyticsReferenceDateProvider? referenceDateProvider,
    PeriodType initialPeriod = PeriodType.month,
    DateTime? initialReferenceUtc,
    DateTime Function()? clock,
    String? currencyCode,
    int seriesLength = AnalyticsConstants.defaultSeriesLength,
  }) : assert(seriesLength >= 1, 'seriesLength must be at least 1'),
       seriesLength = seriesLength < 1 ? 1 : seriesLength,
       repository =
           repository ??
           AnalyticsRepository(
             dataSource: AnalyticsDataSourceProvider.instance,
           ),
       _referenceDateProvider =
           referenceDateProvider ?? analyticsReferenceDateProvider,
       _selectedPeriod = initialPeriod,
       _anomalyPeriod = initialPeriod,
       _clock = clock,
       _hasExplicitReferenceDate = initialReferenceUtc != null || clock != null,
       _explicitCurrencyCode = currencyCode?.trim().toUpperCase(),
       _resolvedCurrencyCode =
           currencyCode?.trim().toUpperCase() ??
           AnalyticsConstants.defaultFallbackCurrencyCode,
       _windowAnchorUtc =
           (initialReferenceUtc ??
                   (clock ??
                       (referenceDateProvider ?? analyticsReferenceDateProvider)
                           .currentSync)())
               .toUtc();

  /// Repository supplying calculated analytics data.
  final AnalyticsRepository repository;

  final AnalyticsReferenceDateProvider _referenceDateProvider;

  final DateTime Function()? _clock;
  final bool _hasExplicitReferenceDate;
  final String? _explicitCurrencyCode;
  String _resolvedCurrencyCode;

  /// Active display currency code resolved from the user's primary account in
  /// `account_entries` (or explicit override when supplied).
  String get currencyCode => _resolvedCurrencyCode;

  /// Number of periods displayed on charts.
  final int seriesLength;

  PeriodType _selectedPeriod;
  DateTime _windowAnchorUtc;
  String? _selectedPeriodKey;
  bool _hasExplicitBucketSelection = false;

  bool _isLoading = false;
  String? _errorMessage;
  bool _isDisposed = false;

  PeriodSummary _summary = PeriodSummary.empty;
  PeriodTrends? _trends;
  PredictionReport? _simulationPredictionReport;
  List<PeriodGroupedSummary> _predictionPast5Months =
      const <PeriodGroupedSummary>[];
  String? _selectedPredictionCategory;
  List<PeriodGroupedSummary> _periodSeries = const <PeriodGroupedSummary>[];
  List<CategoryTotal> _categoryBreakdown = const <CategoryTotal>[];
  List<IncomeMethodTotal> _incomeByMethod = const <IncomeMethodTotal>[];
  List<GoalProgress> _goalProgress = const <GoalProgress>[];
  Map<String, Color> _categoryColorByKey = const <String, Color>{};

  String? _selectedIncomeMethod;
  String? _selectedExpenseCategory;
  String? _selectedGoalId;

  List<SpendingAnomaly> _allAnomalies = const <SpendingAnomaly>[];
  PeriodType _anomalyPeriod;
  String? _selectedAnomalyPeriodKey;
  String? _selectedAnomalyCategory;
  List<PeriodGroupedSummary> _anomalyPeriodSeries =
      const <PeriodGroupedSummary>[];

  /// Active backend [PeriodType].
  PeriodType get selectedPeriod => _selectedPeriod;

  /// Active UI [AnalyticsPeriod] enum mapped from [selectedPeriod].
  AnalyticsPeriod get selectedUiPeriod => switch (_selectedPeriod) {
    PeriodType.week => AnalyticsPeriod.weekly,
    PeriodType.month => AnalyticsPeriod.monthly,
    PeriodType.year => AnalyticsPeriod.yearly,
  };

  /// Whether analytics data is currently loading.
  bool get isLoading => _isLoading;

  /// Error message if loading failed, or `null`.
  String? get errorMessage => _errorMessage;

  /// Currently active period key (`'YYYY-MM'`, `'YYYY-MM-DD'`, or `'YYYY'`).
  String get selectedPeriodKey =>
      _selectedPeriodKey ??
      PeriodHelper.keyForUtc(_windowAnchorUtc, _selectedPeriod);

  /// Active reference date (UTC) driving Weekly/Monthly/Yearly views, bar
  /// charts, trends, predictions, and anomaly windows.
  DateTime get referenceDateUtc => _windowAnchorUtc;

  /// Selected period summary (integer cents).
  PeriodSummary get summary => _summary;

  /// Period-over-period trends computed at [referenceDateUtc].
  PeriodTrends? get trends => _trends;

  /// Active finalized next-month expense prediction (Phase 2 Shrunk Linear
  /// Regression + Monte Carlo 90% range).
  PredictionReport? get predictionReport => _simulationPredictionReport;

  /// Next-month expense prediction (Monte Carlo simulation with 90% range)
  /// computed at [referenceDateUtc] across all completed prior months.
  PredictionReport? get simulationPredictionReport =>
      _simulationPredictionReport;

  /// Selected category on Expenses Prediction Analysis (`null` = All Outflows).
  String? get selectedPredictionCategory => _selectedPredictionCategory;

  /// Available category keys for Expenses Prediction Analysis, sorted by
  /// predicted spend descending.
  List<String> get predictionCategories {
    final PredictionReport? report = _simulationPredictionReport;
    if (report == null) {
      return const <String>[];
    }
    final List<MapEntry<String, ExpensePrediction>> entries =
        report.byCategory.entries.toList()..sort((a, b) {
          final int cmp = b.value.predictedAmount.compareTo(
            a.value.predictedAmount,
          );
          return cmp != 0 ? cmp : a.key.compareTo(b.key);
        });
    return List.unmodifiable(
      entries.map((MapEntry<String, ExpensePrediction> e) => e.key),
    );
  }

  /// Active [ExpensePrediction] for [selectedPredictionCategory] (or overall
  /// `All Outflows` when `null`).
  ExpensePrediction? get activeSimulationPrediction {
    final PredictionReport? report = _simulationPredictionReport;
    if (report == null) {
      return null;
    }
    final String? cat = _selectedPredictionCategory;
    if (cat == null) {
      return report.overall;
    }
    return report.byCategory[cat];
  }

  /// Target month short label with forecast marker (for example, `'Dec*'`).
  String get predictionTargetMonthAxisLabel {
    final String key =
        _simulationPredictionReport?.targetMonthKey ??
        PeriodHelper.keyForUtc(_windowAnchorUtc, PeriodType.month);
    return '${PeriodHelper.labelForKey(key, PeriodType.month)}*';
  }

  /// Dynamic chart heading (for example, `'Past 5 Months vs. Dec Forecast'`).
  String get predictionChartTitle {
    final String key =
        _simulationPredictionReport?.targetMonthKey ??
        PeriodHelper.keyForUtc(_windowAnchorUtc, PeriodType.month);
    final String shortMonth = PeriodHelper.labelForKey(key, PeriodType.month);
    return 'Past 5 Months vs. $shortMonth Forecast';
  }

  /// Actual monthly expense totals for the last 5 completed months strictly
  /// before the target forecast month, filtered by [selectedPredictionCategory].
  List<AnalyticsTimePoint> get predictionActualPast5Bars {
    final String? cat = _selectedPredictionCategory;
    return _predictionPast5Months
        .map((PeriodGroupedSummary item) {
          final int amount = cat == null
              ? item.summary.totalExpenses
              : (item.expensesByCategory[cat] ?? 0);
          return AnalyticsTimePoint(
            bucketKey: item.periodKey,
            label: item.label,
            amountMinor: amount,
            isHighlighted: false,
          );
        })
        .toList(growable: false);
  }

  /// Forecasted 6th bar point (Monte Carlo expected average for the target
  /// month), or `null` when insufficient data exists.
  AnalyticsTimePoint? get predictionForecastBar {
    final ExpensePrediction? pred = activeSimulationPrediction;
    if (pred == null || pred.method == PredictionMethod.insufficientData) {
      return null;
    }
    return AnalyticsTimePoint(
      bucketKey: pred.targetMonthKey,
      label: predictionTargetMonthAxisLabel,
      amountMinor: pred.predictedAmount,
      isHighlighted: true,
    );
  }

  /// Whether Expenses Prediction has at least one completed historical month.
  bool get hasPredictionData {
    final ExpensePrediction? pred = activeSimulationPrediction;
    return pred != null &&
        pred.method != PredictionMethod.insufficientData &&
        pred.monthsUsed > 0;
  }

  /// Total goal savings across the active displayed [periodSeries] window
  /// (integer cents).
  int get goalSavingsWindowTotal => _periodSeries.fold<int>(
    0,
    (int sum, PeriodGroupedSummary item) => sum + item.summary.totalGoalSavings,
  );

  /// Whether the user has tapped a specific bar on the dashboard chart to
  /// inspect that single period instead of the active window totals.
  bool get hasExplicitBucketSelection => _hasExplicitBucketSelection;

  /// Income displayed on the Main Dashboard KPI card (integer cents).
  ///
  /// Matches the displayed window total by default (staying consistent with
  /// Income Analytics and showing Weekly/Monthly totals even during a partial
  /// current period), or switches to the single tapped bar when selected.
  int get dashboardIncomeAmount =>
      _hasExplicitBucketSelection ? _summary.totalIncome : incomeWindowTotal;

  /// Expenses displayed on the Main Dashboard KPI card (integer cents).
  int get dashboardExpenseAmount =>
      _hasExplicitBucketSelection ? _summary.totalExpenses : expenseWindowTotal;

  /// Goal savings displayed on the Main Dashboard KPI card (integer cents).
  int get dashboardGoalSavingsAmount => _hasExplicitBucketSelection
      ? _summary.totalGoalSavings
      : goalSavingsWindowTotal;

  /// Chronological series of the last [seriesLength] periods.
  List<PeriodGroupedSummary> get periodSeries =>
      List.unmodifiable(_periodSeries);

  /// Expense breakdown per category (excluding `goal_savings`) for the active
  /// period.
  List<CategoryTotal> get categoryBreakdown =>
      List.unmodifiable(_categoryBreakdown);

  /// Income breakdown per method for the active period.
  List<IncomeMethodTotal> get incomeByMethod =>
      List.unmodifiable(_incomeByMethod);

  /// Progress across all savings goals.
  List<GoalProgress> get goalProgress => List.unmodifiable(_goalProgress);

  /// Selected income method filter (`null` means All).
  String? get selectedIncomeMethod => _selectedIncomeMethod;

  /// Selected expense category filter (`null` means All).
  String? get selectedExpenseCategory => _selectedExpenseCategory;

  /// Selected savings goal ID filter (`null` means All).
  String? get selectedGoalId => _selectedGoalId;

  /// Header range text for the dashboard bar chart (for example, `'Jul – Dec'`
  /// or `'Oct – Dec'` in weekly view).
  String get chartRangeLabel {
    if (_periodSeries.isEmpty) {
      return '';
    }
    if (_selectedPeriod == PeriodType.week) {
      final String firstMonth = _weekMonthShort(_periodSeries.first.periodKey);
      final String lastMonth = _weekMonthShort(_periodSeries.last.periodKey);
      return firstMonth == lastMonth ? firstMonth : '$firstMonth – $lastMonth';
    }
    if (_periodSeries.length == 1) {
      return _periodSeries.first.label;
    }
    return '${_periodSeries.first.label} – ${_periodSeries.last.label}';
  }

  /// Period badge text displayed on detail screens (for example,
  /// `'Monthly : Dec 2026'`).
  String get periodBadgeLabel {
    final String key = selectedPeriodKey;
    return switch (_selectedPeriod) {
      PeriodType.month =>
        'Monthly : ${PeriodHelper.labelForKey(key, PeriodType.month)} ${key.substring(0, 4)}',
      PeriodType.week =>
        'Weekly : ${_weekMonthShort(key)} ${key.substring(0, 4)}',
      PeriodType.year => 'Yearly : $key',
    };
  }

  /// Grouped Income vs Expenses chart series for the dashboard.
  List<IncomeExpensePairPoint> get incomeVsExpenseSeries {
    final String activeKey = selectedPeriodKey;
    return <IncomeExpensePairPoint>[
      for (int i = 0; i < _periodSeries.length; i++)
        IncomeExpensePairPoint(
          bucketKey: _periodSeries[i].periodKey,
          label: _axisLabelForSeriesItem(i, _periodSeries[i]),
          incomeMinor: _periodSeries[i].summary.totalIncome,
          expenseMinor: _periodSeries[i].summary.totalExpenses,
          isHighlighted: _periodSeries[i].periodKey == activeKey,
        ),
    ];
  }

  /// Whether any non-zero income or expense bar exists in [periodSeries].
  bool get hasDashboardChartData => _periodSeries.any(
    (PeriodGroupedSummary item) =>
        item.summary.totalIncome > 0 || item.summary.totalExpenses > 0,
  );

  // ---- Income Analytics derived getters ----

  /// Total income across the active displayed [periodSeries] window (cents).
  int get incomeWindowTotal => _periodSeries.fold<int>(
    0,
    (int sum, PeriodGroupedSummary item) => sum + item.summary.totalIncome,
  );

  /// Aggregated income methods across the active displayed [periodSeries]
  /// window, sorted descending by total amount.
  List<IncomeMethodTotal> get incomeWindowByMethod {
    final Map<String, int> totals = <String, int>{};
    for (final PeriodGroupedSummary item in _periodSeries) {
      for (final MapEntry<String, int> entry in item.incomeByMethod.entries) {
        totals[entry.key] = (totals[entry.key] ?? 0) + entry.value;
      }
    }
    final List<IncomeMethodTotal> result = totals.entries
        .map(
          (MapEntry<String, int> e) =>
              IncomeMethodTotal(method: e.key, totalAmount: e.value),
        )
        .toList();
    result.sort((IncomeMethodTotal a, IncomeMethodTotal b) {
      final int cmp = b.totalAmount.compareTo(a.totalAmount);
      return cmp != 0 ? cmp : a.method.compareTo(b.method);
    });
    return List.unmodifiable(result);
  }

  /// Trend line points for total income across [periodSeries].
  List<AnalyticsTimePoint> get incomeTrendPoints {
    final String activeKey = selectedPeriodKey;
    return <AnalyticsTimePoint>[
      for (int i = 0; i < _periodSeries.length; i++)
        AnalyticsTimePoint(
          bucketKey: _periodSeries[i].periodKey,
          label: _axisLabelForSeriesItem(i, _periodSeries[i]),
          amountMinor: _periodSeries[i].summary.totalIncome,
          isHighlighted: _periodSeries[i].periodKey == activeKey,
        ),
    ];
  }

  /// Whether any income data exists in the active period series.
  bool get hasIncomeTrendData => _periodSeries.any(
    (PeriodGroupedSummary item) => item.summary.totalIncome > 0,
  );

  /// Display title for the selected income method card.
  String get selectedIncomeMethodLabel {
    final String? method = _selectedIncomeMethod;
    return method == null ? 'All Income' : formatLabel(method);
  }

  /// Window income total for [selectedIncomeMethod] (or all methods).
  int get selectedIncomeMethodTotal {
    final String? method = _selectedIncomeMethod;
    if (method == null) {
      return incomeWindowTotal;
    }
    for (final IncomeMethodTotal item in incomeWindowByMethod) {
      if (item.method == method) {
        return item.totalAmount;
      }
    }
    return 0;
  }

  /// Bar chart points for [selectedIncomeMethod] across [periodSeries].
  List<AnalyticsTimePoint> get selectedIncomeMethodBars {
    final String activeKey = selectedPeriodKey;
    final String? method = _selectedIncomeMethod;
    return <AnalyticsTimePoint>[
      for (int i = 0; i < _periodSeries.length; i++)
        AnalyticsTimePoint(
          bucketKey: _periodSeries[i].periodKey,
          label: _axisLabelForSeriesItem(i, _periodSeries[i]),
          amountMinor: method == null
              ? _periodSeries[i].summary.totalIncome
              : (_periodSeries[i].incomeByMethod[method] ?? 0),
          isHighlighted: _periodSeries[i].periodKey == activeKey,
        ),
    ];
  }

  /// Whether [selectedIncomeMethodBars] has any non-zero bar.
  bool get hasSelectedIncomeBars => selectedIncomeMethodBars.any(
    (AnalyticsTimePoint point) => point.amountMinor > 0,
  );

  // ---- Expense Analytics derived getters ----

  /// Total expenses (excluding `goal_savings`) across [periodSeries] (cents).
  int get expenseWindowTotal => _periodSeries.fold<int>(
    0,
    (int sum, PeriodGroupedSummary item) => sum + item.summary.totalExpenses,
  );

  /// Aggregated expense categories (excluding `goal_savings`) across
  /// [periodSeries], sorted descending by total amount.
  List<CategoryTotal> get expenseWindowByCategory {
    final Map<String, int> totals = <String, int>{};
    for (final PeriodGroupedSummary item in _periodSeries) {
      for (final MapEntry<String, int> entry
          in item.expensesByCategory.entries) {
        totals[entry.key] = (totals[entry.key] ?? 0) + entry.value;
      }
    }
    final List<CategoryTotal> result = totals.entries
        .map(
          (MapEntry<String, int> e) => CategoryTotal(
            categoryId: e.key,
            categoryName: e.key,
            totalAmount: e.value,
          ),
        )
        .toList();
    result.sort((CategoryTotal a, CategoryTotal b) {
      final int cmp = b.totalAmount.compareTo(a.totalAmount);
      return cmp != 0 ? cmp : a.categoryName.compareTo(b.categoryName);
    });
    return List.unmodifiable(result);
  }

  /// Trend line points for total expenses (excluding `goal_savings`).
  List<AnalyticsTimePoint> get expenseTrendPoints {
    final String activeKey = selectedPeriodKey;
    return <AnalyticsTimePoint>[
      for (int i = 0; i < _periodSeries.length; i++)
        AnalyticsTimePoint(
          bucketKey: _periodSeries[i].periodKey,
          label: _axisLabelForSeriesItem(i, _periodSeries[i]),
          amountMinor: _periodSeries[i].summary.totalExpenses,
          isHighlighted: _periodSeries[i].periodKey == activeKey,
        ),
    ];
  }

  /// Whether any expense data exists in [periodSeries].
  bool get hasExpenseTrendData => _periodSeries.any(
    (PeriodGroupedSummary item) => item.summary.totalExpenses > 0,
  );

  /// Title for the middle expense category bar chart card.
  String get selectedExpenseCategoryTitle {
    final String? category = _selectedExpenseCategory;
    final String unit = selectedUiPeriod.unitLabel;
    if (category == null) {
      return 'All Categories - $unit Spend';
    }
    return '${formatCategoryName(category)} - $unit Spend';
  }

  /// Window spend for [selectedExpenseCategory] (or all categories).
  int get selectedExpenseCategoryTotal {
    final String? category = _selectedExpenseCategory;
    if (category == null) {
      return expenseWindowTotal;
    }
    for (final CategoryTotal item in expenseWindowByCategory) {
      if (item.categoryName == category) {
        return item.totalAmount;
      }
    }
    return 0;
  }

  /// Bar chart points for [selectedExpenseCategory] across [periodSeries],
  /// highlighting the highest-spend period.
  List<AnalyticsTimePoint> get selectedExpenseCategoryBars {
    final String? category = _selectedExpenseCategory;
    int maxAmount = 0;
    final List<({String key, String label, int amount})> raw = [];

    for (int i = 0; i < _periodSeries.length; i++) {
      final PeriodGroupedSummary item = _periodSeries[i];
      final int value = category == null
          ? item.summary.totalExpenses
          : (item.expensesByCategory[category] ?? 0);
      if (value > maxAmount) {
        maxAmount = value;
      }
      raw.add((
        key: item.periodKey,
        label: _axisLabelForSeriesItem(i, item),
        amount: value,
      ));
    }

    return raw
        .map(
          (({String key, String label, int amount}) entry) =>
              AnalyticsTimePoint(
                bucketKey: entry.key,
                label: entry.label,
                amountMinor: entry.amount,
                isHighlighted: maxAmount > 0 && entry.amount == maxAmount,
              ),
        )
        .toList(growable: false);
  }

  /// Whether [selectedExpenseCategoryBars] has any non-zero bar.
  bool get hasSelectedExpenseBars => selectedExpenseCategoryBars.any(
    (AnalyticsTimePoint point) => point.amountMinor > 0,
  );

  // ---- Goal Savings Analytics derived getters ----

  /// Total contributed across all savings goals (integer cents).
  int get totalGoalsContributed => _goalProgress.fold<int>(
    0,
    (int sum, GoalProgress item) => sum + item.totalContributed,
  );

  /// Trend line points for `goal_savings` contributions across [periodSeries].
  List<AnalyticsTimePoint> get goalSavingsTrendPoints {
    final String activeKey = selectedPeriodKey;
    return <AnalyticsTimePoint>[
      for (int i = 0; i < _periodSeries.length; i++)
        AnalyticsTimePoint(
          bucketKey: _periodSeries[i].periodKey,
          label: _axisLabelForSeriesItem(i, _periodSeries[i]),
          amountMinor: _periodSeries[i].summary.totalGoalSavings,
          isHighlighted: _periodSeries[i].periodKey == activeKey,
        ),
    ];
  }

  /// Whether any goal contribution data exists in [periodSeries].
  bool get hasGoalTrendData => _periodSeries.any(
    (PeriodGroupedSummary item) => item.summary.totalGoalSavings > 0,
  );

  /// Selected [GoalProgress], or `null` when viewing all goals.
  GoalProgress? get selectedGoalProgress {
    final String? id = _selectedGoalId;
    if (id == null) {
      return null;
    }
    for (final GoalProgress item in _goalProgress) {
      if (item.goal.id == id) {
        return item;
      }
    }
    return null;
  }

  /// Card title for the selected goal breakdown card.
  String get selectedGoalTitle =>
      selectedGoalProgress?.goal.name ?? 'All Savings Goals';

  /// Total contributed for the selected goal (or all goals combined).
  int get selectedGoalCurrentAmount =>
      selectedGoalProgress?.totalContributed ?? totalGoalsContributed;

  /// Target amount for the selected goal (or combined targets across all goals).
  int get selectedGoalTargetAmount {
    final GoalProgress? selected = selectedGoalProgress;
    if (selected != null) {
      return selected.goal.targetAmount;
    }
    return _goalProgress.fold<int>(
      0,
      (int sum, GoalProgress item) => sum + item.goal.targetAmount,
    );
  }

  /// Progress fraction in `0.0..1.0` for the selected goal (or all goals).
  double get selectedGoalProgressRatio {
    final int target = selectedGoalTargetAmount;
    if (target <= 0) {
      return 0.0;
    }
    return (selectedGoalCurrentAmount / target).clamp(0.0, 1.0);
  }

  /// Contribution bar chart points for the selected goal across the last
  /// [seriesLength] months (latest highlighted).
  List<AnalyticsTimePoint> get selectedGoalBars {
    final GoalProgress? selected = selectedGoalProgress;
    if (selected == null) {
      return goalSavingsTrendPoints;
    }

    final List<PeriodRange> monthWindow = PeriodHelper.lastNMonths(
      _windowAnchorUtc,
      seriesLength,
    );
    final Map<String, int> byMonth = {
      for (final GoalMonthlyContribution c in selected.monthlyContributions)
        c.monthKey: c.amount,
    };

    return monthWindow
        .map(
          (PeriodRange r) => AnalyticsTimePoint(
            bucketKey: r.key,
            label: r.label,
            amountMinor: byMonth[r.key] ?? 0,
            isHighlighted: r.key == monthWindow.last.key,
          ),
        )
        .toList(growable: false);
  }

  /// Whether [selectedGoalBars] has any non-zero bar.
  bool get hasSelectedGoalBars =>
      selectedGoalBars.any((AnalyticsTimePoint point) => point.amountMinor > 0);

  /// Goals displayed in the bottom targets card.
  List<GoalProgress> get otherGoalTargets {
    final String? id = _selectedGoalId;
    if (id == null) {
      return List.unmodifiable(_goalProgress);
    }
    return _goalProgress
        .where((GoalProgress item) => item.goal.id != id)
        .toList(growable: false);
  }

  /// Title for the bottom savings targets card.
  String get goalTargetsSectionTitle => _selectedGoalId == null
      ? 'Active Savings Targets'
      : 'Other Active Savings Targets';

  // ---- Anomaly Analysis derived getters ----

  static const List<String> _fullMonthNames = <String>[
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  /// All detected anomalies across the loaded history.
  List<SpendingAnomaly> get allAnomalies => List.unmodifiable(_allAnomalies);

  /// Active granularity (`week`, `month`, or `year`) on Anomaly Analysis.
  PeriodType get anomalyPeriod => _anomalyPeriod;

  /// Active canonical period key (`'YYYY-MM'`, `'YYYY-MM-DD'`, or `'YYYY'`)
  /// being inspected on Anomaly Analysis.
  String get selectedAnomalyPeriodKey =>
      _selectedAnomalyPeriodKey ??
      PeriodHelper.keyForUtc(_windowAnchorUtc, _anomalyPeriod);

  /// Active month key (`'YYYY-MM'`) when inspecting monthly anomalies.
  String get selectedAnomalyMonthKey => selectedAnomalyPeriodKey;

  /// Selected expense category key on Anomaly Analysis (`null` means All).
  String? get selectedAnomalyCategory => _selectedAnomalyCategory;

  /// Selectable periods for the active [anomalyPeriod], ordered newest first
  /// for the dropdown menu.
  ///
  /// Monthly mode includes at least the last 12 months plus any earlier
  /// anomalous months; Weekly and Yearly modes include the nearest
  /// [seriesLength] periods plus any earlier periods containing anomalies.
  List<AnomalyPeriodOption> get availableAnomalyPeriodOptions {
    final List<PeriodRange> ranges = _anomalyPeriodRanges();
    final Map<String, int> recentWeekIndices = _anomalyPeriod == PeriodType.week
        ? <String, int>{
            for (final (int idx, PeriodRange r) in PeriodHelper.lastNPeriods(
              PeriodType.week,
              _windowAnchorUtc,
              seriesLength,
            ).indexed)
              r.key: idx,
          }
        : const <String, int>{};
    final List<AnomalyPeriodOption> options = <AnomalyPeriodOption>[];
    for (int i = ranges.length - 1; i >= 0; i--) {
      final PeriodRange range = ranges[i];
      options.add(
        _buildAnomalyPeriodOption(
          range,
          i,
          recentWeekIndex: recentWeekIndices[range.key],
        ),
      );
    }
    return List.unmodifiable(options);
  }

  /// Keys of the nearest [seriesLength] periods in [availableAnomalyPeriodOptions],
  /// newest first.
  List<String> get availableAnomalyMonths => availableAnomalyPeriodOptions
      .map((AnomalyPeriodOption o) => o.key)
      .toList(growable: false);

  /// Dynamic header badge for Anomaly Analysis (for example, `'Monthly : 2026'`,
  /// `'Weekly : 2026'`, or `'Yearly : 2026'`).
  String get anomalyPeriodBadgeLabel {
    final String key = selectedAnomalyPeriodKey;
    final String year = key.substring(0, 4);
    return switch (_anomalyPeriod) {
      PeriodType.month => 'Monthly : $year',
      PeriodType.week => 'Weekly : $year',
      PeriodType.year => 'Yearly : $year',
    };
  }

  /// Dynamic selector pill label above the anomaly section (for example,
  /// `'Month - October'`, `'Week - Week 5 (Nov)'`, or `'Year - 2026'`).
  String get selectedAnomalyPeriodPillLabel {
    final String key = selectedAnomalyPeriodKey;
    for (final AnomalyPeriodOption option in availableAnomalyPeriodOptions) {
      if (option.key == key) {
        return option.pillLabel;
      }
    }
    return switch (_anomalyPeriod) {
      PeriodType.month =>
        'Month - ${_fullMonthNames[int.parse(key.substring(5, 7)) - 1]}',
      PeriodType.week =>
        'Week - ${PeriodHelper.labelForKey(key, PeriodType.week)}',
      PeriodType.year => 'Year - $key',
    };
  }

  /// Backwards-compatible alias for [selectedAnomalyPeriodPillLabel].
  String get selectedAnomalyMonthPillLabel => selectedAnomalyPeriodPillLabel;

  /// Short label for the selected anomaly period (for example, `'Oct'`,
  /// `'Week 5 (Nov)'`, or `'2026'`).
  String get selectedAnomalyMonthShortLabel {
    final String key = selectedAnomalyPeriodKey;
    for (final AnomalyPeriodOption option in availableAnomalyPeriodOptions) {
      if (option.key == key) {
        return option.shortLabel;
      }
    }
    return PeriodHelper.labelForKey(key, _anomalyPeriod);
  }

  /// Number of non-dismissed flagged anomaly transactions detected in
  /// [periodKey] under the active [anomalyPeriod].
  int anomalyCountForPeriodKey(String periodKey) {
    return _flaggedTransactionsForPeriod(_anomalyPeriod, periodKey).length;
  }

  /// Number of non-dismissed flagged anomaly transactions detected in
  /// [monthKey].
  int anomalyCountForMonth(String monthKey) =>
      anomalyCountForPeriodKey(monthKey);

  /// Anomalies matching [selectedAnomalyPeriodKey], [anomalyPeriod], and
  /// optional [selectedAnomalyCategory].
  List<SpendingAnomaly> get activeAnomaliesForSelection => _anomaliesForPeriod(
    _anomalyPeriod,
    selectedAnomalyPeriodKey,
    category: _selectedAnomalyCategory,
  );

  /// Flattened flagged transactions for [selectedAnomalyPeriodKey],
  /// [anomalyPeriod], and optional [selectedAnomalyCategory], sorted highest
  /// amount first.
  List<({SpendingAnomaly anomaly, ExpenseEntry transaction})>
  get flaggedTransactionsForSelection => _flaggedTransactionsForPeriod(
    _anomalyPeriod,
    selectedAnomalyPeriodKey,
    category: _selectedAnomalyCategory,
  );

  /// Unusual merchant breakdowns for the active selection, sorted highest
  /// unusual amount first.
  ///
  /// The sum of [GroupedAnomalyMerchant.totalAmount] across all returned rows
  /// reconciles 100% cent-for-cent with the selected period's unusual excess
  /// (`actual - expected`) shown in the stacked red bar cap, category card
  /// headline, and top `TOTAL` trend chart.
  List<GroupedAnomalyMerchant> get groupedFlaggedMerchantsForSelection {
    final Map<
      String,
      ({String merchant, String category, int total, int count, bool hasSpike})
    >
    grouped = {};

    for (final SpendingAnomaly anomaly in activeAnomaliesForSelection) {
      if (anomaly.merchantBreakdowns.isNotEmpty) {
        for (final AnomalyMerchantDriver driver in anomaly.merchantBreakdowns) {
          final String key = '${anomaly.categoryName}::${driver.merchant}';
          final existing = grouped[key];
          if (existing == null) {
            grouped[key] = (
              merchant: driver.merchant,
              category: anomaly.categoryName,
              total: driver.unusualAmount,
              count: driver.transactionCount,
              hasSpike: driver.hasSingleTxSpike,
            );
          } else {
            grouped[key] = (
              merchant: existing.merchant,
              category: existing.category,
              total: existing.total + driver.unusualAmount,
              count: existing.count + driver.transactionCount,
              hasSpike: existing.hasSpike || driver.hasSingleTxSpike,
            );
          }
        }
        continue;
      }

      // Fallback for manually constructed SpendingAnomaly instances without
      // precomputed merchantBreakdowns.
      for (final ExpenseEntry tx in anomaly.displayTransactions) {
        final String key = '${anomaly.categoryName}::${tx.merchant}';
        final bool txIsSpike = anomaly.singleTransactionOutlierIds.contains(
          tx.id,
        );
        final existing = grouped[key];
        if (existing == null) {
          grouped[key] = (
            merchant: tx.merchant,
            category: anomaly.categoryName,
            total: tx.amount,
            count: 1,
            hasSpike: txIsSpike,
          );
        } else {
          grouped[key] = (
            merchant: existing.merchant,
            category: existing.category,
            total: existing.total + tx.amount,
            count: existing.count + 1,
            hasSpike: existing.hasSpike || txIsSpike,
          );
        }
      }
    }

    final List<GroupedAnomalyMerchant> result = grouped.values
        .map(
          (e) => GroupedAnomalyMerchant(
            merchant: e.merchant,
            categoryName: e.category,
            totalAmount: e.total,
            transactionCount: e.count,
            hasSingleTxSpike: e.hasSpike,
          ),
        )
        .toList();
    result.sort((GroupedAnomalyMerchant a, GroupedAnomalyMerchant b) {
      final int cmp = b.totalAmount.compareTo(a.totalAmount);
      return cmp != 0 ? cmp : a.merchant.compareTo(b.merchant);
    });
    return List.unmodifiable(result);
  }

  /// Dynamic category keys present in the 6-period anomaly chart window.
  List<String> get anomalyCategories {
    final Map<String, int> totals = <String, int>{};
    for (final PeriodGroupedSummary item in _anomalyPeriodSeries) {
      for (final MapEntry<String, int> entry
          in item.expensesByCategory.entries) {
        totals[entry.key] = (totals[entry.key] ?? 0) + entry.value;
      }
    }
    final List<String> keys = totals.keys.toList()
      ..sort((String a, String b) => totals[b]!.compareTo(totals[a]!));
    return List.unmodifiable(keys);
  }

  /// Hero area/line trend points across the 6-period window for [anomalyPeriod],
  /// plotting total anomalous spending detected in each period (cents).
  List<AnalyticsTimePoint> get anomalyHeroTrendPoints {
    return <AnalyticsTimePoint>[
      for (int i = 0; i < _anomalyPeriodSeries.length; i++)
        AnalyticsTimePoint(
          bucketKey: _anomalyPeriodSeries[i].periodKey,
          label: _axisLabelForGranularity(
            _anomalyPeriod,
            i,
            _anomalyPeriodSeries[i],
          ),
          amountMinor: _anomalyAmountForPeriod(
            _anomalyPeriod,
            _anomalyPeriodSeries[i].periodKey,
          ),
          isHighlighted: _anomaliesForPeriod(
            _anomalyPeriod,
            _anomalyPeriodSeries[i].periodKey,
          ).isNotEmpty,
        ),
    ];
  }

  /// Whether any anomalies exist in the 6-period hero window.
  bool get hasAnomalyHeroTrendData => anomalyHeroTrendPoints.any(
    (AnalyticsTimePoint point) => point.amountMinor > 0,
  );

  /// Total anomalous spending summed across the latest 6-period window (cents).
  int get anomalyHeroTotalAmount => anomalyHeroTrendPoints.fold<int>(
    0,
    (int sum, AnalyticsTimePoint point) => sum + point.amountMinor,
  );

  /// Title for the category anomaly bar chart card.
  String get anomalyCategoryCardTitle {
    final String? category = _selectedAnomalyCategory;
    final String unit = switch (_anomalyPeriod) {
      PeriodType.week => 'Weekly',
      PeriodType.month => 'Monthly',
      PeriodType.year => 'Yearly',
    };
    if (category == null) {
      return 'All Categories - $unit Anomalies';
    }
    return '${formatCategoryName(category)} - $unit Anomalies';
  }

  /// Total anomalous spending across the 6-period window for
  /// [selectedAnomalyCategory] (or all categories when `null`), in integer
  /// cents. Returns `0` when the category has no anomalies in the visible
  /// 6-period window.
  int get anomalyCategoryAnomalyTotal {
    final String? category = _selectedAnomalyCategory;
    int sum = 0;
    for (final PeriodGroupedSummary item in _anomalyPeriodSeries) {
      sum += _anomalyAmountForPeriod(
        _anomalyPeriod,
        item.periodKey,
        category: category,
      );
    }
    return sum;
  }

  /// Total spend across the 6-period window for [selectedAnomalyCategory] (or
  /// all categories), in integer cents.
  int get anomalyCategoryWindowTotal {
    final String? category = _selectedAnomalyCategory;
    int sum = 0;
    for (final PeriodGroupedSummary item in _anomalyPeriodSeries) {
      sum += category == null
          ? item.summary.totalExpenses
          : (item.expensesByCategory[category] ?? 0);
    }
    return sum;
  }

  /// Bar chart points across the 6-period anomaly window for
  /// [selectedAnomalyCategory] (or all categories).
  ///
  /// In a single-category view:
  /// - Normal periods render as solid gray bars plotting that period's spend.
  /// - Anomalous periods render as stacked bars with total height equal to
  ///   actual period spend (`amountMinor`): gray bottom (`baseAmountMinor` =
  ///   normal spend `actual - unusual`) and red top (`highlightedAmountMinor` =
  ///   unusual transactions total matching [anomalyCategoryAnomalyTotal],
  ///   [anomalyHeroTrendPoints], and [groupedFlaggedMerchantsForSelection]).
  List<AnalyticsTimePoint> get anomalyCategoryBars {
    final String? category = _selectedAnomalyCategory;
    return <AnalyticsTimePoint>[
      for (int i = 0; i < _anomalyPeriodSeries.length; i++)
        () {
          final PeriodGroupedSummary item = _anomalyPeriodSeries[i];
          final List<SpendingAnomaly> periodAnomalies = _anomaliesForPeriod(
            _anomalyPeriod,
            item.periodKey,
            category: category,
          );
          final bool hasAnomaly = periodAnomalies.isNotEmpty;
          if (category == null) {
            return AnalyticsTimePoint(
              bucketKey: item.periodKey,
              label: _axisLabelForGranularity(_anomalyPeriod, i, item),
              amountMinor: _anomalyAmountForPeriod(
                _anomalyPeriod,
                item.periodKey,
              ),
              isHighlighted: hasAnomaly,
            );
          }
          final int periodTotal = item.expensesByCategory[category] ?? 0;
          final int unusualMinor = hasAnomaly
              ? _anomalyAmountForPeriod(
                  _anomalyPeriod,
                  item.periodKey,
                  category: category,
                ).clamp(0, periodTotal)
              : 0;
          final int? baseMinor = hasAnomaly
              ? (periodTotal - unusualMinor).clamp(0, periodTotal)
              : null;
          return AnalyticsTimePoint(
            bucketKey: item.periodKey,
            label: _axisLabelForGranularity(_anomalyPeriod, i, item),
            amountMinor: periodTotal,
            isHighlighted: hasAnomaly,
            baseAmountMinor: baseMinor,
          );
        }(),
    ];
  }

  /// Labels of other periods (different from [selectedAnomalyPeriodKey]) that
  /// currently have non-dismissed anomalies.
  List<String> get otherAnomalyPeriodLabels {
    final String activeKey = selectedAnomalyPeriodKey;
    return availableAnomalyPeriodOptions
        .where(
          (AnomalyPeriodOption o) => o.key != activeKey && o.anomalyCount > 0,
        )
        .map((AnomalyPeriodOption o) => o.dropdownLabel)
        .toList(growable: false);
  }

  /// Whether [anomalyCategoryBars] contains any non-zero bar.
  bool get hasAnomalyCategoryBars => anomalyCategoryBars.any(
    (AnalyticsTimePoint point) => point.amountMinor > 0,
  );

  /// Baseline normal spend (integer cents) for the active anomaly selection.
  int get anomalyNormalSpend {
    final List<SpendingAnomaly> active = activeAnomaliesForSelection;
    if (active.isNotEmpty) {
      return active.fold<int>(
        0,
        (int sum, SpendingAnomaly a) => sum + a.normalAmount,
      );
    }
    final String activeKey = selectedAnomalyPeriodKey;
    final String? category = _selectedAnomalyCategory;
    int sum = 0;
    int count = 0;
    for (final PeriodGroupedSummary item in _anomalyPeriodSeries) {
      if (item.periodKey == activeKey) {
        continue;
      }
      sum += category == null
          ? item.summary.totalExpenses
          : (item.expensesByCategory[category] ?? 0);
      count += 1;
    }
    return count == 0 ? 0 : (sum / count).round();
  }

  /// Actual spend (integer cents) for the active anomaly selection.
  int get anomalyActualSpend {
    final List<SpendingAnomaly> active = activeAnomaliesForSelection;
    if (active.isNotEmpty) {
      return active.fold<int>(
        0,
        (int sum, SpendingAnomaly a) => sum + a.displayAmount,
      );
    }
    final String activeKey = selectedAnomalyPeriodKey;
    final String? category = _selectedAnomalyCategory;
    for (final PeriodGroupedSummary item in _anomalyPeriodSeries) {
      if (item.periodKey == activeKey) {
        return category == null
            ? item.summary.totalExpenses
            : (item.expensesByCategory[category] ?? 0);
      }
    }
    return 0;
  }

  /// Spike badge amount (integer cents): sum of flagged transactions if any,
  /// otherwise sum of positive excess (`actual - expected`).
  int get anomalySpikeAmount {
    final List<({SpendingAnomaly anomaly, ExpenseEntry transaction})> flagged =
        flaggedTransactionsForSelection;
    if (flagged.isNotEmpty) {
      return flagged.fold<int>(
        0,
        (int sum, ({SpendingAnomaly anomaly, ExpenseEntry transaction}) row) =>
            sum + row.transaction.amount,
      );
    }
    int excess = 0;
    for (final SpendingAnomaly a in activeAnomaliesForSelection) {
      if (a.difference > 0) {
        excess += a.difference;
      }
    }
    return excess;
  }

  // ---- Actions ----

  /// Loads summary, period series, category/method breakdowns, and goals from
  /// [repository].
  Future<void> load() async {
    _isLoading = true;
    _errorMessage = null;
    _notifyIfActive();

    try {
      if (!_hasExplicitReferenceDate) {
        _windowAnchorUtc = await _referenceDateProvider.resolve(
          dataSource: repository.dataSource,
        );
      }

      final List<PeriodGroupedSummary> series = await repository
          .getPeriodSeries(
            _selectedPeriod,
            seriesLength,
            referenceDate: _windowAnchorUtc,
          );

      final String activeKey;
      if (_selectedPeriodKey != null &&
          series.any(
            (PeriodGroupedSummary item) => item.periodKey == _selectedPeriodKey,
          )) {
        activeKey = _selectedPeriodKey!;
      } else if (series.isNotEmpty) {
        activeKey = series.last.periodKey;
      } else {
        activeKey = PeriodHelper.keyForUtc(_windowAnchorUtc, _selectedPeriod);
      }

      final DateTime activeRefUtc = _referenceUtcForKey(
        activeKey,
        _selectedPeriod,
      );

      final PeriodSummary nextSummary = await repository.getSummary(
        _selectedPeriod,
        activeRefUtc,
      );
      final PeriodTrends nextTrends = await repository.getTrends(
        _selectedPeriod,
        activeRefUtc,
      );
      final PredictionReport nextSimulationPrediction = await repository
          .getFinalizedPrediction(_windowAnchorUtc);
      final List<PeriodRange> past5Ranges = PeriodHelper.lastNMonths(
        _windowAnchorUtc,
        AnalyticsConstants.predictionHistoryMonths,
        includeReferenceMonth: false,
      );
      final List<PeriodGroupedSummary> nextPast5 = past5Ranges.isEmpty
          ? const <PeriodGroupedSummary>[]
          : await repository.getMonthlySeries(
              AnalyticsConstants.predictionHistoryMonths,
              referenceDate: past5Ranges.last.startUtc,
            );
      final List<CategoryTotal> nextCategories = await repository
          .getCategoryBreakdown(_selectedPeriod, activeRefUtc);
      final List<CategoryModel> categoryCatalog = await repository.dataSource
          .getCategories();
      final List<AccountModel> accounts = await repository.dataSource
          .getAccounts();
      final List<IncomeMethodTotal> nextMethods = await repository
          .getIncomeByMethod(_selectedPeriod, activeRefUtc);
      final List<GoalProgress> nextGoals = await repository.getGoalProgress();
      final List<SpendingAnomaly> nextAnomalies = await repository.getAnomalies(
        periodType: _anomalyPeriod,
      );
      final List<PeriodGroupedSummary> nextAnomalySeries = await repository
          .getPeriodSeries(
            _anomalyPeriod,
            seriesLength,
            referenceDate: _windowAnchorUtc,
          );

      if (_explicitCurrencyCode == null || _explicitCurrencyCode.isEmpty) {
        _resolvedCurrencyCode = AccountModel.resolvePrimaryCurrencyCode(
          accounts,
          fallback: _resolvedCurrencyCode,
        );
      }

      _periodSeries = series;
      _selectedPeriodKey = activeKey;
      _summary = nextSummary;
      _trends = nextTrends;
      _simulationPredictionReport = nextSimulationPrediction;
      _predictionPast5Months = nextPast5;
      _categoryBreakdown = nextCategories;
      _categoryColorByKey = _buildCategoryColorMap(categoryCatalog);
      _incomeByMethod = nextMethods;
      _goalProgress = nextGoals;
      _allAnomalies = nextAnomalies;
      _anomalyPeriodSeries = nextAnomalySeries;

      final List<String> availableAnomalyCats = anomalyCategories;
      if (_selectedAnomalyCategory == null ||
          !availableAnomalyCats.contains(_selectedAnomalyCategory)) {
        _selectedAnomalyCategory = _resolveDefaultAnomalyCategory(
          _anomalyPeriod,
          nextAnomalySeries,
          availableAnomalyCats,
        );
      }

      _selectedAnomalyPeriodKey = _resolveDefaultAnomalyPeriodKey(
        _anomalyPeriod,
        nextAnomalySeries,
        preferredKey: _selectedAnomalyPeriodKey,
        category: _selectedAnomalyCategory,
      );

      final List<IncomeMethodTotal> availableMethods = incomeWindowByMethod;
      if (_selectedIncomeMethod == null ||
          !availableMethods.any(
            (IncomeMethodTotal m) => m.method == _selectedIncomeMethod,
          )) {
        _selectedIncomeMethod = availableMethods.isNotEmpty
            ? availableMethods.first.method
            : null;
      }

      final List<CategoryTotal> availableExpenseCats = expenseWindowByCategory;
      if (_selectedExpenseCategory == null ||
          !availableExpenseCats.any(
            (CategoryTotal c) => c.categoryName == _selectedExpenseCategory,
          )) {
        _selectedExpenseCategory = availableExpenseCats.isNotEmpty
            ? availableExpenseCats.first.categoryName
            : null;
      }

      if (_selectedGoalId == null ||
          !nextGoals.any((GoalProgress g) => g.goal.id == _selectedGoalId)) {
        _selectedGoalId = nextGoals.isNotEmpty ? nextGoals.first.goal.id : null;
      }
      if (_selectedPredictionCategory != null &&
          !nextSimulationPrediction.byCategory.containsKey(
            _selectedPredictionCategory,
          )) {
        _selectedPredictionCategory = null;
      }
    } catch (_) {
      _errorMessage = 'Unable to load analytics data.';
    } finally {
      _isLoading = false;
      _notifyIfActive();
    }
  }

  /// Switches the active granularity using the UI [AnalyticsPeriod] enum.
  Future<void> selectUiPeriod(AnalyticsPeriod uiPeriod) async {
    final PeriodType next = switch (uiPeriod) {
      AnalyticsPeriod.weekly => PeriodType.week,
      AnalyticsPeriod.monthly => PeriodType.month,
      AnalyticsPeriod.yearly => PeriodType.year,
    };
    await selectPeriod(next);
  }

  /// Switches the active granularity and reloads from [repository].
  Future<void> selectPeriod(PeriodType period) async {
    if (_selectedPeriod == period) {
      return;
    }
    _selectedPeriod = period;
    _selectedPeriodKey = null;
    _hasExplicitBucketSelection = false;
    _anomalyPeriod = period;
    _selectedAnomalyCategory = null;
    _selectedAnomalyPeriodKey = null;
    if (_clock != null) {
      _windowAnchorUtc = _clock().toUtc();
    }
    await load();
  }

  /// Cycles through `week`, `month`, and `year`.
  Future<void> cyclePeriod() async {
    const List<PeriodType> order = PeriodType.values;
    final int nextIndex = (order.indexOf(_selectedPeriod) + 1) % order.length;
    await selectPeriod(order[nextIndex]);
  }

  /// Selects a specific bucket from the chart and refreshes KPI & breakdown
  /// summaries for that period. Tapping the already-selected bucket toggles
  /// back to the full displayed window totals.
  Future<void> selectPeriodKey(String periodKey) async {
    if (_hasExplicitBucketSelection && _selectedPeriodKey == periodKey) {
      _hasExplicitBucketSelection = false;
      _notifyIfActive();
      return;
    }
    _selectedPeriodKey = periodKey;
    _hasExplicitBucketSelection = true;
    await load();
  }

  /// Filters Income Analytics to [method] (ignores `null`, since `All (N)` is
  /// an indicator pill only).
  void selectIncomeMethod(String? method) {
    if (method == null || _selectedIncomeMethod == method) {
      return;
    }
    _selectedIncomeMethod = method;
    _notifyIfActive();
  }

  /// Filters Expense Analytics to [categoryName] (ignores `null`, since
  /// `All (N)` is an indicator pill only).
  void selectExpenseCategory(String? categoryName) {
    if (categoryName == null || _selectedExpenseCategory == categoryName) {
      return;
    }
    _selectedExpenseCategory = categoryName;
    _notifyIfActive();
  }

  /// Filters Goal Savings Analytics to [goalId] (ignores `null`, since
  /// `All (N)` is an indicator pill only).
  void selectGoal(String? goalId) {
    if (goalId == null || _selectedGoalId == goalId) {
      return;
    }
    _selectedGoalId = goalId;
    _notifyIfActive();
  }

  /// Switches the Anomaly Analysis top-level granularity (`week`, `month`, or
  /// `year`), recomputes period-specific anomalies, and reloads the nearest
  /// [seriesLength] periods for the charts.
  Future<void> selectAnomalyPeriod(PeriodType period) async {
    if (_anomalyPeriod == period && _anomalyPeriodSeries.isNotEmpty) {
      return;
    }
    _anomalyPeriod = period;
    _errorMessage = null;
    try {
      _allAnomalies = await repository.getAnomalies(periodType: _anomalyPeriod);
      _anomalyPeriodSeries = await repository.getPeriodSeries(
        _anomalyPeriod,
        seriesLength,
        referenceDate: _windowAnchorUtc,
      );
      _selectedAnomalyCategory = _resolveDefaultAnomalyCategory(
        _anomalyPeriod,
        _anomalyPeriodSeries,
        anomalyCategories,
      );
      _selectedAnomalyPeriodKey = _resolveDefaultAnomalyPeriodKey(
        _anomalyPeriod,
        _anomalyPeriodSeries,
        category: _selectedAnomalyCategory,
      );
    } catch (_) {
      _errorMessage = 'Unable to load anomaly data for the selected period.';
    }
    _notifyIfActive();
  }

  /// Selects a specific period key (for example, by tapping a bar on the
  /// Anomaly Analysis chart), preserving the active category filter.
  Future<void> selectAnomalyPeriodKey(String periodKey) async {
    if (periodKey.trim().isEmpty || _selectedAnomalyPeriodKey == periodKey) {
      return;
    }
    _selectedAnomalyPeriodKey = periodKey;
    final bool inCurrentWindow = _anomalyPeriodSeries.any(
      (PeriodGroupedSummary item) => item.periodKey == periodKey,
    );
    if (!inCurrentWindow) {
      try {
        final DateTime refUtc = _referenceUtcForKey(periodKey, _anomalyPeriod);
        _anomalyPeriodSeries = await repository.getPeriodSeries(
          _anomalyPeriod,
          seriesLength,
          referenceDate: refUtc,
        );
      } catch (_) {
        _errorMessage = 'Unable to load anomaly history for that period.';
      }
    }
    _notifyIfActive();
  }

  /// Selects a specific month (`'YYYY-MM'`) on Anomaly Analysis.
  Future<void> selectAnomalyMonth(String monthKey) async {
    if (monthKey.trim().isEmpty) {
      return;
    }
    if (_anomalyPeriod != PeriodType.month) {
      _anomalyPeriod = PeriodType.month;
      try {
        _allAnomalies = await repository.getAnomalies(
          periodType: PeriodType.month,
        );
      } catch (_) {
        _errorMessage = 'Unable to load monthly anomaly data.';
      }
    }
    await selectAnomalyPeriodKey(monthKey);
  }

  /// Filters Expenses Prediction Analysis to [categoryName], or `null` for
  /// `All Outflows` (overall total forecast).
  void selectPredictionCategory(String? categoryName) {
    if (_selectedPredictionCategory == categoryName) {
      return;
    }
    _selectedPredictionCategory = categoryName;
    _notifyIfActive();
  }

  /// Filters Anomaly Analysis to [categoryName].
  ///
  /// Ignores `null` (`All (N)` is an indicator pill only) and ignores tapping
  /// the already-selected category so the category bar chart always focuses on
  /// a specific category rather than duplicating the hero `TOTAL` chart.
  /// Automatically highlights the latest anomalous bar for the selected
  /// category inside the visible 6-period chart when one exists.
  void selectAnomalyCategory(String? categoryName) {
    if (categoryName == null || _selectedAnomalyCategory == categoryName) {
      return;
    }
    _selectedAnomalyCategory = categoryName;
    final String? latestAnomalousInWindow = _latestAnomalousKeyInWindow(
      _anomalyPeriod,
      _anomalyPeriodSeries,
      category: _selectedAnomalyCategory,
    );
    if (latestAnomalousInWindow != null) {
      _selectedAnomalyPeriodKey = latestAnomalousInWindow;
    }
    _notifyIfActive();
  }

  /// Formats a category key (for example, `'transportation'`) into a display
  /// label (`'Transportation'`).
  static String formatCategoryName(String rawName) {
    final AnalyticsCategoryName? known = AnalyticsCategoryName.tryParse(
      rawName,
    );
    if (known != null) {
      return known.displayLabel;
    }
    return formatLabel(rawName);
  }

  /// Converts a snake_case or lowercase key into Title Case for display.
  static String formatLabel(String raw) {
    final String trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return 'Other';
    }
    return trimmed
        .split(RegExp(r'[_\s]+'))
        .where((String part) => part.isNotEmpty)
        .map(
          (String part) =>
              '${part[0].toUpperCase()}${part.substring(1).toLowerCase()}',
        )
        .join(' ');
  }

  /// Consistent accent color palette for dynamic stream, category, and goal rows.
  static Color colorForKey(String key, int index) {
    return switch (key.toLowerCase()) {
      'salary' => const Color(0xFF95EE22),
      'freelance' => const Color(0xFFA855F7),
      'interest' || 'dividends' => const Color(0xFF38BDF8),
      'gift' || 'rewards' => const Color(0xFFF59E0B),
      'rental' => const Color(0xFF22C55E),
      'custom' => const Color(0xFFF4F6F8),
      'shopping' => const Color(0xFFEC4899),
      'grocery' || 'groceries' => const Color(0xFFFF5C6C),
      'food' || 'dining' => const Color(0xFFF59E0B),
      'utilities' || 'bills' => const Color(0xFF38BDF8),
      'transportation' || 'transport' => const Color(0xFFA855F7),
      'education' => const Color(0xFFFBBF24),
      _ => _fallbackPalette[index % _fallbackPalette.length],
    };
  }

  /// Distinct user-chosen category colors loaded from `category_entries`
  /// (padded with vibrant distinct defaults so Total / Overall pie charts can
  /// distinguish every period slice cleanly).
  List<Color> get categoryColorPalette {
    final List<Color> distinct = <Color>[];
    final Set<int> seen = <int>{};
    for (final Color color in _categoryColorByKey.values) {
      if (seen.add(color.toARGB32())) {
        distinct.add(color);
      }
    }
    const List<Color> fallbacks = <Color>[
      Color(0xFF95EE22),
      Color(0xFF2563EB),
      Color(0xFFE11D48),
      Color(0xFFFBBF24),
      Color(0xFF22C55E),
      Color(0xFFA855F7),
      Color(0xFF38BDF8),
      Color(0xFFF97316),
    ];
    for (final Color color in fallbacks) {
      if (distinct.length >= 8) {
        break;
      }
      if (seen.add(color.toARGB32())) {
        distinct.add(color);
      }
    }
    return List<Color>.unmodifiable(distinct);
  }

  /// Resolves the user-chosen category color persisted in `category_entries`
  /// (`CategoryModel.colorHex`), falling back to [colorForKey] when no custom
  /// color is stored for [key].
  Color categoryColorFor(String key, {int fallbackIndex = 0, Color? fallback}) {
    final String normalized = key.trim().toLowerCase();
    final Color? direct = _categoryColorByKey[normalized];
    if (direct != null) {
      return direct;
    }
    final String? alias = switch (normalized) {
      'transportation' => 'transport',
      'transport' => 'transportation',
      'utilities' => 'bills',
      'bills' => 'utilities',
      'grocery' => 'groceries',
      'groceries' => 'grocery',
      'food' => 'dining',
      'dining' => 'food',
      'interest' => 'dividends',
      'dividends' => 'interest',
      'gift' => 'rewards',
      'rewards' => 'gift',
      _ => null,
    };
    if (alias != null) {
      final Color? aliased = _categoryColorByKey[alias];
      if (aliased != null) {
        return aliased;
      }
    }
    return fallback ?? colorForKey(key, fallbackIndex);
  }

  /// Returns a crisp dark or white foreground color with strong contrast
  /// against [fill].
  static Color contrastForegroundFor(Color fill) {
    return fill.computeLuminance() > 0.45
        ? const Color(0xFF0A0B0A)
        : Colors.white;
  }

  static Map<String, Color> _buildCategoryColorMap(
    List<CategoryModel> categories,
  ) {
    final Map<String, Color> colors = <String, Color>{};
    for (final CategoryModel category in categories) {
      final Color? parsed = _parseHexColor(category.colorHex);
      if (parsed == null) {
        continue;
      }
      final String idKey = category.id.trim().toLowerCase();
      final String nameKey = category.name.trim().toLowerCase();
      if (idKey.isNotEmpty) {
        colors[idKey] = parsed;
      }
      if (nameKey.isNotEmpty) {
        colors[nameKey] = parsed;
      }
    }
    return Map<String, Color>.unmodifiable(colors);
  }

  static Color? _parseHexColor(String? rawHex) {
    if (rawHex == null) {
      return null;
    }
    String hex = rawHex.trim().replaceFirst('#', '');
    if (hex.length == 6) {
      hex = 'FF$hex';
    }
    if (hex.length != 8) {
      return null;
    }
    final int? parsed = int.tryParse(hex, radix: 16);
    return parsed == null ? null : Color(parsed);
  }

  static const List<Color> _fallbackPalette = <Color>[
    Color(0xFF38BDF8),
    Color(0xFFF59E0B),
    Color(0xFFA855F7),
    Color(0xFF95EE22),
    Color(0xFFFF5C6C),
  ];

  String _axisLabelForSeriesItem(int index, PeriodGroupedSummary item) {
    return _axisLabelForGranularity(_selectedPeriod, index, item);
  }

  static String _axisLabelForGranularity(
    PeriodType granularity,
    int index,
    PeriodGroupedSummary item,
  ) {
    if (granularity == PeriodType.week) {
      return 'Week ${index + 1}\n(${_weekMonthShort(item.periodKey)})';
    }
    return item.label;
  }

  int _anomalyAmountForPeriod(
    PeriodType type,
    String periodKey, {
    String? category,
  }) {
    int sum = 0;
    for (final SpendingAnomaly anomaly in _anomaliesForPeriod(
      type,
      periodKey,
      category: category,
    )) {
      sum += anomaly.displayAmount;
    }
    return sum;
  }

  String? _latestAnomalousKeyInWindow(
    PeriodType type,
    List<PeriodGroupedSummary> series, {
    String? category,
  }) {
    for (int i = series.length - 1; i >= 0; i--) {
      final String key = series[i].periodKey;
      if (_anomaliesForPeriod(type, key, category: category).isNotEmpty) {
        return key;
      }
    }
    return null;
  }

  List<PeriodRange> _anomalyPeriodRanges() {
    final int baseCount = _anomalyPeriod == PeriodType.month
        ? 12
        : seriesLength;
    final List<PeriodRange> baseRanges = PeriodHelper.lastNPeriods(
      _anomalyPeriod,
      _windowAnchorUtc,
      baseCount,
    );
    final Map<String, PeriodRange> byKey = <String, PeriodRange>{
      for (final PeriodRange range in baseRanges) range.key: range,
    };

    // Ensure every period containing a detected anomaly is selectable in the
    // dropdown (never hidden behind a 6-period cutoff).
    for (final SpendingAnomaly anomaly in _allAnomalies) {
      if (anomaly.periodType != _anomalyPeriod) {
        continue;
      }
      switch (_anomalyPeriod) {
        case PeriodType.month:
          byKey.putIfAbsent(
            anomaly.periodKey,
            () => PeriodHelper.parseMonthKey(anomaly.periodKey),
          );
        case PeriodType.year:
          final String yearKey = anomaly.periodKey.substring(0, 4);
          byKey.putIfAbsent(
            yearKey,
            () => PeriodHelper.yearRange(int.parse(yearKey)),
          );
        case PeriodType.week:
          final List<String> parts = anomaly.periodKey.split('-');
          byKey.putIfAbsent(
            anomaly.periodKey,
            () => PeriodHelper.weekRangeFromMonday(
              int.parse(parts[0]),
              int.parse(parts[1]),
              int.parse(parts[2]),
            ),
          );
      }
    }

    final List<PeriodRange> sorted = byKey.values.toList()
      ..sort((PeriodRange a, PeriodRange b) => a.key.compareTo(b.key));
    return sorted;
  }

  AnomalyPeriodOption _buildAnomalyPeriodOption(
    PeriodRange range,
    int chronologicalIndex, {
    int? recentWeekIndex,
  }) {
    final int count = _flaggedTransactionsForPeriod(
      range.type,
      range.key,
    ).length;
    switch (range.type) {
      case PeriodType.month:
        final int monthIndex = int.parse(range.key.substring(5, 7)) - 1;
        final String fullMonth = _fullMonthNames[monthIndex];
        final String year = range.key.substring(0, 4);
        return AnomalyPeriodOption(
          key: range.key,
          dropdownLabel: '$fullMonth $year',
          pillLabel: 'Month - $fullMonth',
          shortLabel: range.label,
          anomalyCount: count,
        );
      case PeriodType.week:
        final String weekMonth = _weekMonthShort(range.key);
        final DateTime endDay = DateTime.utc(
          range.endColomboExclusive.year,
          range.endColomboExclusive.month,
          range.endColomboExclusive.day - 1,
        );
        final String endMonth = PeriodHelper.labelForKey(
          '${endDay.year.toString().padLeft(4, '0')}-'
          '${endDay.month.toString().padLeft(2, '0')}',
          PeriodType.month,
        );
        final String dateSpan = '${range.label} – ${endDay.day} $endMonth';
        final String weekTitle = recentWeekIndex != null
            ? 'Week ${recentWeekIndex + 1} ($weekMonth)'
            : dateSpan;
        return AnomalyPeriodOption(
          key: range.key,
          dropdownLabel: weekTitle,
          pillLabel: 'Week - $weekTitle',
          shortLabel: weekTitle,
          anomalyCount: count,
          dateHint: recentWeekIndex != null ? dateSpan : null,
        );
      case PeriodType.year:
        return AnomalyPeriodOption(
          key: range.key,
          dropdownLabel: range.key,
          pillLabel: 'Year - ${range.key}',
          shortLabel: range.key,
          anomalyCount: count,
        );
    }
  }

  String? _resolveDefaultAnomalyCategory(
    PeriodType type,
    List<PeriodGroupedSummary> series,
    List<String> availableCategories,
  ) {
    if (availableCategories.isEmpty) {
      return null;
    }
    for (final String category in availableCategories) {
      if (_latestAnomalousKeyInWindow(type, series, category: category) !=
          null) {
        return category;
      }
    }
    return availableCategories.first;
  }

  String _resolveDefaultAnomalyPeriodKey(
    PeriodType type,
    List<PeriodGroupedSummary> series, {
    String? preferredKey,
    String? category,
  }) {
    final String? latestAnomalous = _latestAnomalousKeyInWindow(
      type,
      series,
      category: category,
    );
    if (preferredKey != null &&
        series.any(
          (PeriodGroupedSummary item) => item.periodKey == preferredKey,
        ) &&
        (latestAnomalous == null ||
            _anomaliesForPeriod(
              type,
              preferredKey,
              category: category,
            ).isNotEmpty)) {
      return preferredKey;
    }
    if (latestAnomalous != null) {
      return latestAnomalous;
    }
    if (series.isNotEmpty) {
      return series.last.periodKey;
    }
    return PeriodHelper.keyForUtc(_windowAnchorUtc, type);
  }

  List<({SpendingAnomaly anomaly, ExpenseEntry transaction})>
  _flaggedTransactionsForPeriod(
    PeriodType type,
    String periodKey, {
    String? category,
  }) {
    final List<({SpendingAnomaly anomaly, ExpenseEntry transaction})> rows = [];
    for (final SpendingAnomaly anomaly in _anomaliesForPeriod(
      type,
      periodKey,
      category: category,
    )) {
      for (final ExpenseEntry tx in anomaly.displayTransactions) {
        rows.add((anomaly: anomaly, transaction: tx));
      }
    }
    rows.sort((a, b) => b.transaction.amount.compareTo(a.transaction.amount));
    return List.unmodifiable(rows);
  }

  List<SpendingAnomaly> _anomaliesForPeriod(
    PeriodType type,
    String periodKey, {
    String? category,
  }) {
    return _allAnomalies
        .where((SpendingAnomaly anomaly) {
          if (anomaly.periodType != type || anomaly.periodKey != periodKey) {
            return false;
          }
          if (category != null && anomaly.categoryName != category) {
            return false;
          }
          return true;
        })
        .toList(growable: false);
  }

  /// Resolves the short month name (for example, `'Nov'`) that a Monday-based
  /// week (`'YYYY-MM-DD'`) belongs to using the ISO majority-day (Thursday) rule.
  static String _weekMonthShort(String weekMondayKey) {
    final List<String> parts = weekMondayKey.split('-');
    final DateTime thursday = DateTime.utc(
      int.parse(parts[0]),
      int.parse(parts[1]),
      int.parse(parts[2]) + 3,
    );
    final String monthKey =
        '${thursday.year.toString().padLeft(4, '0')}-'
        '${thursday.month.toString().padLeft(2, '0')}';
    return PeriodHelper.labelForKey(monthKey, PeriodType.month);
  }

  static DateTime _referenceUtcForKey(String key, PeriodType type) {
    final String trimmed = key.trim();
    switch (type) {
      case PeriodType.month:
        return PeriodHelper.parseMonthKey(trimmed).startUtc;
      case PeriodType.year:
        final int? year = int.tryParse(trimmed);
        if (year == null) {
          throw FormatException('Invalid year period key: "$key"');
        }
        return PeriodHelper.yearRange(year).startUtc;
      case PeriodType.week:
        final List<String> parts = trimmed.split('-');
        if (parts.length < 3) {
          throw FormatException('Invalid week period key: "$key"');
        }
        final int? year = int.tryParse(parts[0]);
        final int? month = int.tryParse(parts[1]);
        final int? day = int.tryParse(parts[2]);
        if (year == null || month == null || day == null) {
          throw FormatException('Invalid week period key: "$key"');
        }
        return PeriodHelper.weekRangeFromMonday(year, month, day).startUtc;
    }
  }

  void _notifyIfActive() {
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }
}
