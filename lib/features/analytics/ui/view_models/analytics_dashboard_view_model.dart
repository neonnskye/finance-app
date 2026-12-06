import 'package:material_ui/material_ui.dart';

import '../../data/datasources/analytics_data_source.dart';
import '../../domain/models/analytics_goal.dart';
import '../../domain/models/analytics_period.dart';
import '../../domain/models/analytics_series.dart';
import '../../domain/models/analytics_transaction.dart';
import '../../domain/services/analytics_period_service.dart';
import '../providers/analytics_reference_date_provider.dart';

/// State holder for the Financial Analytics Dashboard screen.
class AnalyticsDashboardViewModel extends ChangeNotifier {
  /// Creates an [AnalyticsDashboardViewModel].
  AnalyticsDashboardViewModel({
    AnalyticsDataSource? dataSource,
    this.periodService = const AnalyticsPeriodService(),
    this.clock,
    AnalyticsPeriod initialPeriod = AnalyticsPeriod.monthly,
  }) : _dataSource = dataSource ?? const EmptyAnalyticsDataSource(),
       _selectedPeriod = initialPeriod;

  final AnalyticsDataSource _dataSource;

  /// Period bucketing and timezone conversion service.
  final AnalyticsPeriodService periodService;

  /// Optional clock used for deterministic tests; defaults to
  /// [analyticsReferenceDateProvider].
  final DateTime Function()? clock;

  AnalyticsPeriod _selectedPeriod;
  String _currencyCode = 'LKR';
  bool _isLoading = false;
  String? _errorMessage;
  bool _isDisposed = false;

  AnalyticsDashboardSummary _summary = AnalyticsDashboardSummary.empty;
  List<AnalyticsPeriodBucket> _buckets = const [];
  List<IncomeExpensePairPoint> _incomeVsExpenseSeries = const [];
  String? _selectedBucketKey;

  /// Read-only data source shared with drill-down screens.
  AnalyticsDataSource get dataSource => _dataSource;

  /// Active period granularity (`weekly`, `monthly`, or `yearly`).
  AnalyticsPeriod get selectedPeriod => _selectedPeriod;

  /// Active ISO 4217 currency code.
  String get currencyCode => _currencyCode;

  /// Whether analytics data is currently loading.
  bool get isLoading => _isLoading;

  /// Error message if the most recent load failed.
  String? get errorMessage => _errorMessage;

  /// Aggregated KPI totals across the active window.
  AnalyticsDashboardSummary get summary => _summary;

  /// Period buckets for the active window.
  List<AnalyticsPeriodBucket> get buckets => List.unmodifiable(_buckets);

  /// Grouped Income vs Expenses chart series.
  List<IncomeExpensePairPoint> get incomeVsExpenseSeries =>
      List.unmodifiable(_incomeVsExpenseSeries);

  /// Currently selected or highlighted bucket key on the chart.
  String? get selectedBucketKey => _selectedBucketKey;

  /// Dynamic range label for the chart header (for example, `'May – Oct'`).
  String get chartRangeLabel => periodService.formatBucketRangeLabel(_buckets);

  /// Whether any non-zero income or expense data exists in the active chart.
  bool get hasChartData => _incomeVsExpenseSeries.any(
    (IncomeExpensePairPoint point) =>
        point.incomeMinor > 0 || point.expenseMinor > 0,
  );

  /// Loads dashboard totals and chart buckets for the active period.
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

      final List<AnalyticsTransaction> transactions = await _dataSource
          .getTransactions(
            startUtc: startUtc,
            endUtc: endUtc,
            currencyCode: currency,
          );
      final List<AnalyticsGoalContribution> contributions = await _dataSource
          .getGoalContributions(
            startUtc: startUtc,
            endUtc: endUtc,
            currencyCode: currency,
          );

      final Map<String, int> incomeByBucket = {
        for (final AnalyticsPeriodBucket b in nextBuckets) b.key: 0,
      };
      final Map<String, int> expenseByBucket = {
        for (final AnalyticsPeriodBucket b in nextBuckets) b.key: 0,
      };

      int totalIncome = 0;
      int totalExpense = 0;

      for (final AnalyticsTransaction tx in transactions) {
        if (!tx.isActive ||
            tx.currencyCode.toUpperCase() != currency.toUpperCase()) {
          continue;
        }
        final String key = periodService.bucketKeyForUtcMs(
          utcMs: tx.occurredAtUtcMs,
          period: _selectedPeriod,
        );
        if (!incomeByBucket.containsKey(key)) {
          continue;
        }
        if (tx.type == AnalyticsTransactionType.income) {
          totalIncome += tx.amountMinor;
          incomeByBucket[key] = (incomeByBucket[key] ?? 0) + tx.amountMinor;
        } else if (tx.type == AnalyticsTransactionType.expense) {
          totalExpense += tx.amountMinor;
          expenseByBucket[key] = (expenseByBucket[key] ?? 0) + tx.amountMinor;
        }
      }

      int totalGoalSavings = 0;
      for (final AnalyticsGoalContribution contribution in contributions) {
        if (contribution.currencyCode.toUpperCase() != currency.toUpperCase()) {
          continue;
        }
        totalGoalSavings += contribution.amountMinor;
      }

      final String activeBucketKey =
          _selectedBucketKey != null &&
              nextBuckets.any(
                (AnalyticsPeriodBucket b) => b.key == _selectedBucketKey,
              )
          ? _selectedBucketKey!
          : nextBuckets.last.key;

      _currencyCode = currency.toUpperCase();
      _buckets = nextBuckets;
      _selectedBucketKey = activeBucketKey;
      _summary = AnalyticsDashboardSummary(
        totalIncomeMinor: totalIncome,
        totalExpenseMinor: totalExpense,
        totalGoalSavingsMinor: totalGoalSavings,
      );
      _incomeVsExpenseSeries = nextBuckets
          .map(
            (AnalyticsPeriodBucket b) => IncomeExpensePairPoint(
              bucketKey: b.key,
              label: b.label,
              incomeMinor: incomeByBucket[b.key] ?? 0,
              expenseMinor: expenseByBucket[b.key] ?? 0,
              isHighlighted: b.key == activeBucketKey,
            ),
          )
          .toList(growable: false);
    } catch (error) {
      _errorMessage = 'Unable to load analytics data.';
    } finally {
      _isLoading = false;
      _notifyIfActive();
    }
  }

  /// Switches the active [period] and reloads analytics data.
  Future<void> selectPeriod(AnalyticsPeriod period) async {
    if (_selectedPeriod == period) {
      return;
    }
    _selectedPeriod = period;
    _selectedBucketKey = null;
    await load();
  }

  /// Highlights a specific period bucket on the Income vs Expenses chart.
  void selectBucket(String bucketKey) {
    if (_selectedBucketKey == bucketKey) {
      return;
    }
    _selectedBucketKey = bucketKey;
    _incomeVsExpenseSeries = _incomeVsExpenseSeries
        .map(
          (IncomeExpensePairPoint point) => IncomeExpensePairPoint(
            bucketKey: point.bucketKey,
            label: point.label,
            incomeMinor: point.incomeMinor,
            expenseMinor: point.expenseMinor,
            isHighlighted: point.bucketKey == bucketKey,
          ),
        )
        .toList(growable: false);
    _notifyIfActive();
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
