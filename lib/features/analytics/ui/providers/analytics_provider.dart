import 'package:material_ui/material_ui.dart';

import '../../data/models/analytics_category_names.dart';
import '../../data/models/expense_entry.dart';
import '../../data/repositories/analytics_repository.dart';
import '../../data/sources/analytics_data_source_provider.dart';
import '../../domain/anomaly_detector.dart';
import '../../domain/goal_savings_calculator.dart';
import '../../domain/grouping_calculator.dart';
import '../../domain/models/analytics_period.dart';
import '../../domain/models/analytics_series.dart';
import '../../domain/period.dart';
import '../../domain/summary_calculator.dart';

/// Shared state provider (matching the repo's `ChangeNotifier` architecture)
/// that connects [AnalyticsRepository] to the Analytics UI screens.
///
/// Swapping mock data for the real Drift database requires changing ONE line in
/// [AnalyticsDataSourceProvider].
class AnalyticsProvider extends ChangeNotifier {
  /// Creates an [AnalyticsProvider].
  AnalyticsProvider({
    AnalyticsRepository? repository,
    PeriodType initialPeriod = PeriodType.month,
    DateTime? initialReferenceUtc,
    DateTime Function()? clock,
    this.currencyCode = 'LKR',
    this.seriesLength = 6,
  }) : repository =
           repository ??
           AnalyticsRepository(
             dataSource: AnalyticsDataSourceProvider.instance,
           ),
       _selectedPeriod = initialPeriod,
       _clock = clock,
       _windowAnchorUtc = (initialReferenceUtc ?? (clock ?? DateTime.now)())
           .toUtc();

  /// Repository supplying calculated analytics data.
  final AnalyticsRepository repository;

  final DateTime Function()? _clock;

  /// Currency display code (money calculations remain integer cents).
  final String currencyCode;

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
  List<PeriodGroupedSummary> _periodSeries = const <PeriodGroupedSummary>[];
  List<CategoryTotal> _categoryBreakdown = const <CategoryTotal>[];
  List<IncomeMethodTotal> _incomeByMethod = const <IncomeMethodTotal>[];
  List<GoalProgress> _goalProgress = const <GoalProgress>[];

  String? _selectedIncomeMethod;
  String? _selectedExpenseCategory;
  String? _selectedGoalId;

  List<SpendingAnomaly> _allAnomalies = const <SpendingAnomaly>[];
  final Set<String> _dismissedAnomalyIds = <String>{};
  String? _selectedAnomalyMonthKey;
  String? _selectedAnomalyCategory;
  List<PeriodGroupedSummary> _anomalyMonthSeries =
      const <PeriodGroupedSummary>[];
  List<String> _availableAnomalyMonths = const <String>[];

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

  /// Selected period summary (integer cents).
  PeriodSummary get summary => _summary;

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

  /// All non-dismissed anomalies across the loaded history.
  List<SpendingAnomaly> get allAnomalies => List.unmodifiable(_allAnomalies);

  /// Dismissed anomaly IDs in the current session.
  Set<String> get dismissedAnomalyIds => Set.unmodifiable(_dismissedAnomalyIds);

  /// Active month key (`'YYYY-MM'`) being inspected on Anomaly Analysis.
  String get selectedAnomalyMonthKey =>
      _selectedAnomalyMonthKey ??
      PeriodHelper.keyForUtc(_windowAnchorUtc, PeriodType.month);

  /// Selected expense category key on Anomaly Analysis (`null` means All).
  String? get selectedAnomalyCategory => _selectedAnomalyCategory;

  /// All available month keys (`'YYYY-MM'`) in history, newest first.
  List<String> get availableAnomalyMonths =>
      List.unmodifiable(_availableAnomalyMonths);

  /// Dynamic header badge for Anomaly Analysis (for example, `'Monthly : 2026'`).
  String get anomalyPeriodBadgeLabel =>
      'Monthly : ${selectedAnomalyMonthKey.substring(0, 4)}';

  /// Dynamic month pill label (for example, `'Month - October'`).
  String get selectedAnomalyMonthPillLabel {
    final String key = selectedAnomalyMonthKey;
    final int monthIndex = int.parse(key.substring(5, 7)) - 1;
    return 'Month - ${_fullMonthNames[monthIndex]}';
  }

  /// Short month label for the selected anomaly month (for example, `'Oct'`).
  String get selectedAnomalyMonthShortLabel =>
      PeriodHelper.labelForKey(selectedAnomalyMonthKey, PeriodType.month);

  /// Number of non-dismissed anomalies detected in [monthKey].
  int anomalyCountForMonth(String monthKey) {
    int count = 0;
    for (final SpendingAnomaly anomaly in _allAnomalies) {
      if (anomaly.monthKey == monthKey) {
        count += 1;
      }
    }
    return count;
  }

  /// Anomalies matching [selectedAnomalyMonthKey] and optional
  /// [selectedAnomalyCategory].
  List<SpendingAnomaly> get activeAnomaliesForSelection {
    final String monthKey = selectedAnomalyMonthKey;
    final String? category = _selectedAnomalyCategory;
    return _allAnomalies
        .where(
          (SpendingAnomaly a) =>
              a.monthKey == monthKey &&
              (category == null || a.categoryName == category),
        )
        .toList(growable: false);
  }

  /// Flattened flagged transactions for [activeAnomaliesForSelection], sorted
  /// highest amount first.
  List<({SpendingAnomaly anomaly, ExpenseEntry transaction})>
  get flaggedTransactionsForSelection {
    final List<({SpendingAnomaly anomaly, ExpenseEntry transaction})> rows = [];
    for (final SpendingAnomaly anomaly in activeAnomaliesForSelection) {
      for (final ExpenseEntry tx in anomaly.flaggedTransactions) {
        rows.add((anomaly: anomaly, transaction: tx));
      }
    }
    rows.sort((a, b) => b.transaction.amount.compareTo(a.transaction.amount));
    return List.unmodifiable(rows);
  }

  /// Dynamic category keys present in the 6-month anomaly chart window.
  List<String> get anomalyCategories {
    final Map<String, int> totals = <String, int>{};
    for (final PeriodGroupedSummary item in _anomalyMonthSeries) {
      for (final MapEntry<String, int> entry
          in item.expensesByCategory.entries) {
        totals[entry.key] = (totals[entry.key] ?? 0) + entry.value;
      }
    }
    final List<String> keys = totals.keys.toList()
      ..sort((String a, String b) => totals[b]!.compareTo(totals[a]!));
    return List.unmodifiable(keys);
  }

  /// Hero area/line trend points across the 6-month window ending at
  /// [selectedAnomalyMonthKey].
  List<AnalyticsTimePoint> get anomalyHeroTrendPoints {
    final String monthKey = selectedAnomalyMonthKey;
    return _anomalyMonthSeries
        .map(
          (PeriodGroupedSummary item) => AnalyticsTimePoint(
            bucketKey: item.periodKey,
            label: item.label,
            amountMinor: item.summary.totalExpenses,
            isHighlighted: item.periodKey == monthKey,
          ),
        )
        .toList(growable: false);
  }

  /// Whether the anomaly hero trend chart has any non-zero data.
  bool get hasAnomalyHeroTrendData => _anomalyMonthSeries.any(
    (PeriodGroupedSummary item) => item.summary.totalExpenses > 0,
  );

  /// Total spend shown in the hero card for [selectedAnomalyMonthKey] (cents).
  int get anomalyHeroTotalAmount {
    final String monthKey = selectedAnomalyMonthKey;
    for (final PeriodGroupedSummary item in _anomalyMonthSeries) {
      if (item.periodKey == monthKey) {
        return item.summary.totalExpenses;
      }
    }
    return 0;
  }

  /// Title for the category anomaly bar chart card.
  String get anomalyCategoryCardTitle {
    final String? category = _selectedAnomalyCategory;
    if (category == null) {
      return 'All Categories - Anomaly';
    }
    return '${formatCategoryName(category)} - Anomaly';
  }

  /// Total spend across the 6-month window for [selectedAnomalyCategory] (or
  /// all categories), in integer cents.
  int get anomalyCategoryWindowTotal {
    final String? category = _selectedAnomalyCategory;
    int sum = 0;
    for (final PeriodGroupedSummary item in _anomalyMonthSeries) {
      sum += category == null
          ? item.summary.totalExpenses
          : (item.expensesByCategory[category] ?? 0);
    }
    return sum;
  }

  /// Bar chart points across the 6-month anomaly window for
  /// [selectedAnomalyCategory] (or all categories).
  List<AnalyticsTimePoint> get anomalyCategoryBars {
    final String monthKey = selectedAnomalyMonthKey;
    final String? category = _selectedAnomalyCategory;
    return _anomalyMonthSeries
        .map((PeriodGroupedSummary item) {
          final int amount = category == null
              ? item.summary.totalExpenses
              : (item.expensesByCategory[category] ?? 0);
          return AnalyticsTimePoint(
            bucketKey: item.periodKey,
            label: item.label,
            amountMinor: amount,
            isHighlighted: item.periodKey == monthKey,
          );
        })
        .toList(growable: false);
  }

  /// Whether [anomalyCategoryBars] contains any non-zero bar.
  bool get hasAnomalyCategoryBars => anomalyCategoryBars.any(
    (AnalyticsTimePoint point) => point.amountMinor > 0,
  );

  /// Baseline 6-month normal spend (integer cents) for the active anomaly
  /// selection.
  int get anomalyNormalSpend {
    final List<SpendingAnomaly> active = activeAnomaliesForSelection;
    if (active.isNotEmpty) {
      return active.fold<int>(
        0,
        (int sum, SpendingAnomaly a) => sum + a.expected,
      );
    }
    // Fallback when no anomalies were flagged: average of prior months in series.
    final String monthKey = selectedAnomalyMonthKey;
    final String? category = _selectedAnomalyCategory;
    int sum = 0;
    int count = 0;
    for (final PeriodGroupedSummary item in _anomalyMonthSeries) {
      if (item.periodKey == monthKey) {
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
        (int sum, SpendingAnomaly a) => sum + a.actual,
      );
    }
    final String monthKey = selectedAnomalyMonthKey;
    final String? category = _selectedAnomalyCategory;
    for (final PeriodGroupedSummary item in _anomalyMonthSeries) {
      if (item.periodKey == monthKey) {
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
      final List<CategoryTotal> nextCategories = await repository
          .getCategoryBreakdown(_selectedPeriod, activeRefUtc);
      final List<IncomeMethodTotal> nextMethods = await repository
          .getIncomeByMethod(_selectedPeriod, activeRefUtc);
      final List<GoalProgress> nextGoals = await repository.getGoalProgress();
      final List<SpendingAnomaly> nextAnomalies = await repository.getAnomalies(
        dismissedIds: _dismissedAnomalyIds,
      );
      final List<PeriodGroupedSummary> fullYearHistory = await repository
          .getMonthlySeries(18, referenceDate: _windowAnchorUtc);
      final List<String> nonEmptyMonths =
          fullYearHistory
              .where(
                (PeriodGroupedSummary item) =>
                    item.summary.totalIncome > 0 ||
                    item.summary.totalExpenses > 0 ||
                    item.summary.totalGoalSavings > 0,
              )
              .map((PeriodGroupedSummary item) => item.periodKey)
              .toList()
            ..sort((String a, String b) => b.compareTo(a));

      String nextAnomalyMonth;
      if (_selectedAnomalyMonthKey != null &&
          (nonEmptyMonths.isEmpty ||
              nonEmptyMonths.contains(_selectedAnomalyMonthKey))) {
        nextAnomalyMonth = _selectedAnomalyMonthKey!;
      } else if (_selectedPeriod == PeriodType.month &&
          nextAnomalies.any((SpendingAnomaly a) => a.monthKey == activeKey)) {
        nextAnomalyMonth = activeKey;
      } else if (nextAnomalies.isNotEmpty) {
        nextAnomalyMonth = nextAnomalies.last.monthKey;
      } else if (nonEmptyMonths.isNotEmpty) {
        nextAnomalyMonth = nonEmptyMonths.first;
      } else {
        nextAnomalyMonth = PeriodHelper.keyForUtc(
          _windowAnchorUtc,
          PeriodType.month,
        );
      }

      final DateTime anomalyRefUtc = PeriodHelper.parseMonthKey(
        nextAnomalyMonth,
      ).startUtc;
      final List<PeriodGroupedSummary> nextAnomalySeries = await repository
          .getMonthlySeries(seriesLength, referenceDate: anomalyRefUtc);

      _periodSeries = series;
      _selectedPeriodKey = activeKey;
      _summary = nextSummary;
      _categoryBreakdown = nextCategories;
      _incomeByMethod = nextMethods;
      _goalProgress = nextGoals;
      _allAnomalies = nextAnomalies;
      _availableAnomalyMonths = nonEmptyMonths;
      _selectedAnomalyMonthKey = nextAnomalyMonth;
      _anomalyMonthSeries = nextAnomalySeries;

      if (_selectedIncomeMethod != null &&
          !incomeWindowByMethod.any(
            (IncomeMethodTotal m) => m.method == _selectedIncomeMethod,
          )) {
        _selectedIncomeMethod = null;
      }
      if (_selectedExpenseCategory != null &&
          !expenseWindowByCategory.any(
            (CategoryTotal c) => c.categoryName == _selectedExpenseCategory,
          )) {
        _selectedExpenseCategory = null;
      }
      if (_selectedGoalId != null &&
          !nextGoals.any((GoalProgress g) => g.goal.id == _selectedGoalId)) {
        _selectedGoalId = null;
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

  /// Filters Income Analytics to [method], or `null` for all methods.
  void selectIncomeMethod(String? method) {
    if (_selectedIncomeMethod == method) {
      return;
    }
    _selectedIncomeMethod = method;
    _notifyIfActive();
  }

  /// Filters Expense Analytics to [categoryName], or `null` for all categories.
  void selectExpenseCategory(String? categoryName) {
    if (_selectedExpenseCategory == categoryName) {
      return;
    }
    _selectedExpenseCategory = categoryName;
    _notifyIfActive();
  }

  /// Filters Goal Savings Analytics to [goalId], or `null` for all goals.
  void selectGoal(String? goalId) {
    if (_selectedGoalId == goalId) {
      return;
    }
    _selectedGoalId = goalId;
    _notifyIfActive();
  }

  /// Selects a specific month (`'YYYY-MM'`) on Anomaly Analysis and reloads
  /// its 6-month baseline series.
  Future<void> selectAnomalyMonth(String monthKey) async {
    if (_selectedAnomalyMonthKey == monthKey) {
      return;
    }
    _selectedAnomalyMonthKey = monthKey;
    _selectedAnomalyCategory = null;
    final DateTime refUtc = PeriodHelper.parseMonthKey(monthKey).startUtc;
    _anomalyMonthSeries = await repository.getMonthlySeries(
      seriesLength,
      referenceDate: refUtc,
    );
    _notifyIfActive();
  }

  /// Filters Anomaly Analysis to [categoryName], or `null` for all categories.
  void selectAnomalyCategory(String? categoryName) {
    if (_selectedAnomalyCategory == categoryName) {
      return;
    }
    _selectedAnomalyCategory = categoryName;
    _notifyIfActive();
  }

  /// Dismisses all currently visible anomalies and recomputes via
  /// [AnalyticsRepository.getAnomalies].
  Future<void> dismissActiveAnomalies() async {
    final List<SpendingAnomaly> active = activeAnomaliesForSelection;
    if (active.isEmpty) {
      return;
    }
    for (final SpendingAnomaly anomaly in active) {
      _dismissedAnomalyIds.add(anomaly.id);
    }
    _allAnomalies = await repository.getAnomalies(
      dismissedIds: _dismissedAnomalyIds,
    );
    _notifyIfActive();
  }

  /// Restores all dismissed anomalies for the current session.
  Future<void> restoreDismissedAnomalies() async {
    if (_dismissedAnomalyIds.isEmpty) {
      return;
    }
    _dismissedAnomalyIds.clear();
    _allAnomalies = await repository.getAnomalies(
      dismissedIds: _dismissedAnomalyIds,
    );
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
      'interest' => const Color(0xFF38BDF8),
      'gift' => const Color(0xFFF59E0B),
      'custom' => const Color(0xFFF4F6F8),
      'grocery' => const Color(0xFFFF5C6C),
      'food' => const Color(0xFFF59E0B),
      'utilities' => const Color(0xFF38BDF8),
      'transportation' => const Color(0xFFA855F7),
      _ => _fallbackPalette[index % _fallbackPalette.length],
    };
  }

  static const List<Color> _fallbackPalette = <Color>[
    Color(0xFF38BDF8),
    Color(0xFFF59E0B),
    Color(0xFFA855F7),
    Color(0xFF95EE22),
    Color(0xFFFF5C6C),
  ];

  String _axisLabelForSeriesItem(int index, PeriodGroupedSummary item) {
    if (_selectedPeriod == PeriodType.week) {
      return 'Week ${index + 1}\n(${_weekMonthShort(item.periodKey)})';
    }
    return item.label;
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
    switch (type) {
      case PeriodType.month:
        return PeriodHelper.parseMonthKey(key).startUtc;
      case PeriodType.year:
        return PeriodHelper.yearRange(int.parse(key)).startUtc;
      case PeriodType.week:
        final List<String> parts = key.split('-');
        return PeriodHelper.weekRangeFromMonday(
          int.parse(parts[0]),
          int.parse(parts[1]),
          int.parse(parts[2]),
        ).startUtc;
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
