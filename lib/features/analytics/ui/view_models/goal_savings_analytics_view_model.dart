import 'package:material_ui/material_ui.dart';

import '../../data/datasources/analytics_data_source.dart';
import '../../domain/models/analytics_goal.dart';
import '../../domain/models/analytics_period.dart';
import '../../domain/models/analytics_series.dart';
import '../../domain/services/analytics_period_service.dart';
import '../providers/analytics_reference_date_provider.dart';

/// State holder for the Goal Savings Analytics screen.
class GoalSavingsAnalyticsViewModel extends ChangeNotifier {
  /// Creates a [GoalSavingsAnalyticsViewModel].
  GoalSavingsAnalyticsViewModel({
    AnalyticsDataSource? dataSource,
    this.periodService = const AnalyticsPeriodService(),
    this.clock,
    AnalyticsPeriod initialPeriod = AnalyticsPeriod.monthly,
  }) : _dataSource = dataSource ?? const EmptyAnalyticsDataSource(),
       _selectedPeriod = initialPeriod;

  final AnalyticsDataSource _dataSource;

  /// Period bucketing and timezone conversion service.
  final AnalyticsPeriodService periodService;

  /// Optional clock for deterministic tests.
  final DateTime Function()? clock;

  AnalyticsPeriod _selectedPeriod;
  String _currencyCode = 'LKR';
  bool _isLoading = false;
  String? _errorMessage;
  bool _isDisposed = false;

  int _totalSavedMinor = 0;
  List<AnalyticsPeriodBucket> _buckets = const [];
  List<AnalyticsGoal> _goals = const [];
  List<AnalyticsGoalContribution> _contributions = const [];
  List<AnalyticsTimePoint> _totalTrendPoints = const [];
  String? _selectedGoalId;
  List<AnalyticsTimePoint> _selectedGoalBarPoints = const [];

  /// Active period granularity.
  AnalyticsPeriod get selectedPeriod => _selectedPeriod;

  /// Active currency code.
  String get currencyCode => _currencyCode;

  /// Whether data is currently loading.
  bool get isLoading => _isLoading;

  /// Error message if loading failed.
  String? get errorMessage => _errorMessage;

  /// Dynamic header period badge label (for example, `'Monthly : 2026'`).
  String get periodBadgeLabel => periodService.formatPeriodBadge(
    period: _selectedPeriod,
    referenceLocal: (clock ?? analyticsReferenceDateProvider.currentSync)(),
  );

  /// Total saved across all active savings goals.
  int get totalSavedMinor => _totalSavedMinor;

  /// Hero area/line trend series for total goal contributions across periods.
  List<AnalyticsTimePoint> get totalTrendPoints =>
      List.unmodifiable(_totalTrendPoints);

  /// All active savings goals in the primary currency.
  List<AnalyticsGoal> get goals => List.unmodifiable(_goals);

  /// Selected goal UUID, or `null` when viewing all goals combined.
  String? get selectedGoalId => _selectedGoalId;

  /// Currently selected [AnalyticsGoal], or `null` when viewing all goals.
  AnalyticsGoal? get selectedGoal {
    final String? id = _selectedGoalId;
    if (id == null) {
      return null;
    }
    for (final AnalyticsGoal goal in _goals) {
      if (goal.id == id) {
        return goal;
      }
    }
    return null;
  }

  /// Display title for the middle goal breakdown card.
  String get selectedGoalTitle => selectedGoal?.name ?? 'All Savings Goals';

  /// Current saved amount for the selected goal (or all goals combined).
  int get selectedGoalCurrentMinor =>
      selectedGoal?.currentMinor ?? _totalSavedMinor;

  /// Target amount for the selected goal (or combined target across all goals).
  int get selectedGoalTargetMinor {
    final AnalyticsGoal? goal = selectedGoal;
    if (goal != null) {
      return goal.targetMinor;
    }
    int totalTarget = 0;
    for (final AnalyticsGoal item in _goals) {
      totalTarget += item.targetMinor;
    }
    return totalTarget;
  }

  /// Completion progress ratio in `0.0..1.0` for the selected goal or all goals.
  double get selectedGoalProgressRatio {
    final int target = selectedGoalTargetMinor;
    if (target <= 0) {
      return 0.0;
    }
    return (selectedGoalCurrentMinor / target).clamp(0.0, 1.0);
  }

  /// Contribution bar chart points for the selected goal (latest highlighted).
  List<AnalyticsTimePoint> get selectedGoalBarPoints =>
      List.unmodifiable(_selectedGoalBarPoints);

  /// Goals shown in the bottom card (excludes the selected goal when one is
  /// actively focused, matching the "Other Active Savings Targets" layout).
  List<AnalyticsGoal> get otherActiveGoals {
    final String? id = _selectedGoalId;
    if (id == null) {
      return List.unmodifiable(_goals);
    }
    return _goals
        .where((AnalyticsGoal goal) => goal.id != id)
        .toList(growable: false);
  }

  /// Section title for the bottom targets card.
  String get targetsSectionTitle => _selectedGoalId == null
      ? 'Active Savings Targets'
      : 'Other Active Savings Targets';

  /// Whether any savings goals or contributions exist.
  bool get hasGoalData =>
      _goals.isNotEmpty ||
      _totalTrendPoints.any((AnalyticsTimePoint p) => p.amountMinor > 0);

  /// Whether the hero trend chart has non-zero contribution values.
  bool get hasTrendData =>
      _totalTrendPoints.any((AnalyticsTimePoint p) => p.amountMinor > 0);

  /// Whether the selected goal bar chart has non-zero contribution values.
  bool get hasSelectedGoalBarData =>
      _selectedGoalBarPoints.any((AnalyticsTimePoint p) => p.amountMinor > 0);

  /// Loads active goals and contributions for the active window.
  Future<void> load() async {
    _isLoading = true;
    _errorMessage = null;
    _notifyIfActive();

    try {
      final DateTime nowLocal =
          (clock ?? analyticsReferenceDateProvider.currentSync)();
      final List<AnalyticsPeriodBucket> nextBuckets = periodService
          .buildBuckets(period: _selectedPeriod, referenceLocal: nowLocal);
      final String currency = await _dataSource.getPrimaryCurrencyCode();
      final DateTime startUtc = nextBuckets.first.startLocal.toUtc();
      final DateTime endUtc = nextBuckets.last.endLocal.toUtc();

      final List<AnalyticsGoal> fetchedGoals = await _dataSource.getGoals(
        currencyCode: currency,
      );
      final List<AnalyticsGoalContribution> fetchedContributions =
          await _dataSource.getGoalContributions(
            startUtc: startUtc,
            endUtc: endUtc,
            currencyCode: currency,
          );

      final List<AnalyticsGoal> currencyGoals = fetchedGoals
          .where(
            (AnalyticsGoal g) =>
                g.currencyCode.toUpperCase() == currency.toUpperCase(),
          )
          .toList(growable: false);
      final List<AnalyticsGoalContribution> currencyContributions =
          fetchedContributions
              .where(
                (AnalyticsGoalContribution c) =>
                    c.currencyCode.toUpperCase() == currency.toUpperCase(),
              )
              .toList(growable: false);

      int totalSaved = 0;
      for (final AnalyticsGoal goal in currencyGoals) {
        totalSaved += goal.currentMinor;
      }

      final Map<String, int> totalsByBucket = {
        for (final AnalyticsPeriodBucket b in nextBuckets) b.key: 0,
      };
      for (final AnalyticsGoalContribution contribution
          in currencyContributions) {
        final String key = periodService.bucketKeyForUtcMs(
          utcMs: contribution.contributedAtUtcMs,
          period: _selectedPeriod,
        );
        if (!totalsByBucket.containsKey(key)) {
          continue;
        }
        totalsByBucket[key] =
            (totalsByBucket[key] ?? 0) + contribution.amountMinor;
      }

      _currencyCode = currency.toUpperCase();
      _buckets = nextBuckets;
      _goals = currencyGoals;
      _contributions = currencyContributions;
      _totalSavedMinor = totalSaved;
      _totalTrendPoints = nextBuckets
          .map(
            (AnalyticsPeriodBucket b) => AnalyticsTimePoint(
              bucketKey: b.key,
              label: b.label,
              amountMinor: totalsByBucket[b.key] ?? 0,
              isHighlighted: b.isCurrent,
            ),
          )
          .toList(growable: false);

      if (_selectedGoalId != null &&
          !currencyGoals.any((AnalyticsGoal g) => g.id == _selectedGoalId)) {
        _selectedGoalId = null;
      }

      _rebuildSelectedGoalBars();
    } catch (error) {
      _errorMessage = 'Unable to load goal savings analytics.';
    } finally {
      _isLoading = false;
      _notifyIfActive();
    }
  }

  /// Selects a specific goal by [goalId], or `null` to inspect all goals.
  void selectGoal(String? goalId) {
    if (_selectedGoalId == goalId) {
      return;
    }
    _selectedGoalId = goalId;
    _rebuildSelectedGoalBars();
    _notifyIfActive();
  }

  /// Cycles through `weekly`, `monthly`, and `yearly` periods.
  Future<void> cyclePeriod() async {
    final List<AnalyticsPeriod> values = AnalyticsPeriod.values;
    final int nextIndex = (values.indexOf(_selectedPeriod) + 1) % values.length;
    _selectedPeriod = values[nextIndex];
    await load();
  }

  /// Updates the active period explicitly and reloads data.
  Future<void> selectPeriod(AnalyticsPeriod period) async {
    if (_selectedPeriod == period) {
      return;
    }
    _selectedPeriod = period;
    await load();
  }

  void _rebuildSelectedGoalBars() {
    if (_buckets.isEmpty) {
      _selectedGoalBarPoints = const [];
      return;
    }

    final Map<String, int> totalsByBucket = {
      for (final AnalyticsPeriodBucket b in _buckets) b.key: 0,
    };

    for (final AnalyticsGoalContribution contribution in _contributions) {
      if (_selectedGoalId != null && contribution.goalId != _selectedGoalId) {
        continue;
      }
      final String key = periodService.bucketKeyForUtcMs(
        utcMs: contribution.contributedAtUtcMs,
        period: _selectedPeriod,
      );
      if (!totalsByBucket.containsKey(key)) {
        continue;
      }
      totalsByBucket[key] =
          (totalsByBucket[key] ?? 0) + contribution.amountMinor;
    }

    _selectedGoalBarPoints = _buckets
        .map(
          (AnalyticsPeriodBucket b) => AnalyticsTimePoint(
            bucketKey: b.key,
            label: b.label,
            amountMinor: totalsByBucket[b.key] ?? 0,
            isHighlighted: b.isCurrent,
          ),
        )
        .toList(growable: false);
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
