import 'package:material_ui/material_ui.dart';

import '../../data/datasources/analytics_data_source.dart';
import '../../domain/models/analytics_period.dart';
import '../../domain/models/analytics_series.dart';
import '../../domain/models/analytics_transaction.dart';
import '../../domain/services/analytics_period_service.dart';
import '../providers/analytics_reference_date_provider.dart';

/// State holder for the Income Analytics screen.
class IncomeAnalyticsViewModel extends ChangeNotifier {
  /// Creates an [IncomeAnalyticsViewModel].
  IncomeAnalyticsViewModel({
    AnalyticsDataSource? dataSource,
    this.periodService = const AnalyticsPeriodService(),
    this.clock,
    AnalyticsPeriod initialPeriod = AnalyticsPeriod.monthly,
  }) : _dataSource = dataSource ?? const EmptyAnalyticsDataSource(),
       _selectedPeriod = initialPeriod;

  static const String _uncategorizedId = '_uncategorized_income';
  static const int _uncategorizedColor = 0xFF95EE22;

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

  int _totalIncomeMinor = 0;
  List<AnalyticsPeriodBucket> _buckets = const [];
  List<AnalyticsTransaction> _incomeTransactions = const [];
  List<AnalyticsTimePoint> _totalTrendPoints = const [];
  List<AnalyticsBreakdownItem> _streams = const [];
  String? _selectedStreamId;
  List<AnalyticsTimePoint> _selectedStreamBarPoints = const [];

  /// Active period granularity.
  AnalyticsPeriod get selectedPeriod => _selectedPeriod;

  /// Active currency code.
  String get currencyCode => _currencyCode;

  /// Whether data is currently loading.
  bool get isLoading => _isLoading;

  /// Error message if loading failed.
  String? get errorMessage => _errorMessage;

  /// Formatted period badge shown in the top right (for example,
  /// `'Monthly : 2026'`).
  String get periodBadgeLabel => periodService.formatPeriodBadge(
    period: _selectedPeriod,
    referenceLocal: (clock ?? analyticsReferenceDateProvider.currentSync)(),
  );

  /// Total income across all streams for the active window.
  int get totalIncomeMinor => _totalIncomeMinor;

  /// Hero trend line series for total income.
  List<AnalyticsTimePoint> get totalTrendPoints =>
      List.unmodifiable(_totalTrendPoints);

  /// All income streams sorted from largest to smallest total.
  List<AnalyticsBreakdownItem> get streams => List.unmodifiable(_streams);

  /// Selected stream ID, or `null` when viewing all streams.
  String? get selectedStreamId => _selectedStreamId;

  /// Display title for the middle breakdown card.
  String get selectedStreamName {
    final String? id = _selectedStreamId;
    if (id == null) {
      return 'All Income';
    }
    for (final AnalyticsBreakdownItem stream in _streams) {
      if (stream.id == id) {
        return stream.name;
      }
    }
    return 'All Income';
  }

  /// Total income for the selected stream (or all streams when `null`).
  int get selectedStreamTotalMinor {
    final String? id = _selectedStreamId;
    if (id == null) {
      return _totalIncomeMinor;
    }
    for (final AnalyticsBreakdownItem stream in _streams) {
      if (stream.id == id) {
        return stream.totalMinor;
      }
    }
    return 0;
  }

  /// Period bar chart points for the selected stream.
  List<AnalyticsTimePoint> get selectedStreamBarPoints =>
      List.unmodifiable(_selectedStreamBarPoints);

  /// Whether any income data exists in the active window.
  bool get hasIncomeData => _totalIncomeMinor > 0;

  /// Whether the selected stream has non-zero bar chart data.
  bool get hasSelectedStreamData => _selectedStreamBarPoints.any(
    (AnalyticsTimePoint point) => point.amountMinor > 0,
  );

  /// Loads income transactions and categories for the active window.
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
      final List<AnalyticsCategory> categories = await _dataSource
          .getCategories();

      final Map<String, AnalyticsCategory> categoryMap = {
        for (final AnalyticsCategory category in categories)
          if (category.type == AnalyticsTransactionType.income)
            category.id: category,
      };

      final List<AnalyticsTransaction> activeIncome = transactions
          .where(
            (AnalyticsTransaction tx) =>
                tx.isActive &&
                tx.type == AnalyticsTransactionType.income &&
                tx.currencyCode.toUpperCase() == currency.toUpperCase(),
          )
          .toList(growable: false);

      final Map<String, int> totalsByBucket = {
        for (final AnalyticsPeriodBucket b in nextBuckets) b.key: 0,
      };
      final Map<String, int> totalsByStream = {};
      int overallTotal = 0;

      for (final AnalyticsTransaction tx in activeIncome) {
        final String key = periodService.bucketKeyForUtcMs(
          utcMs: tx.occurredAtUtcMs,
          period: _selectedPeriod,
        );
        if (!totalsByBucket.containsKey(key)) {
          continue;
        }
        overallTotal += tx.amountMinor;
        totalsByBucket[key] = (totalsByBucket[key] ?? 0) + tx.amountMinor;
        final String streamId = tx.categoryId ?? _uncategorizedId;
        totalsByStream[streamId] =
            (totalsByStream[streamId] ?? 0) + tx.amountMinor;
      }

      final List<AnalyticsBreakdownItem> streamItems = [];
      for (final MapEntry<String, int> entry in totalsByStream.entries) {
        final AnalyticsCategory? category = categoryMap[entry.key];
        streamItems.add(
          AnalyticsBreakdownItem(
            id: entry.key,
            name: category?.name ?? 'Other Income',
            totalMinor: entry.value,
            colorValue: category?.colorValue ?? _uncategorizedColor,
          ),
        );
      }
      streamItems.sort(
        (AnalyticsBreakdownItem a, AnalyticsBreakdownItem b) =>
            b.totalMinor.compareTo(a.totalMinor),
      );

      _currencyCode = currency.toUpperCase();
      _buckets = nextBuckets;
      _incomeTransactions = activeIncome;
      _totalIncomeMinor = overallTotal;
      _streams = streamItems;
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

      if (_selectedStreamId != null &&
          !streamItems.any(
            (AnalyticsBreakdownItem item) => item.id == _selectedStreamId,
          )) {
        _selectedStreamId = null;
      }

      _rebuildSelectedStreamBars();
    } catch (error) {
      _errorMessage = 'Unable to load income analytics.';
    } finally {
      _isLoading = false;
      _notifyIfActive();
    }
  }

  /// Selects a single income stream by [streamId], or `null` for all streams.
  void selectStream(String? streamId) {
    if (_selectedStreamId == streamId) {
      return;
    }
    _selectedStreamId = streamId;
    _rebuildSelectedStreamBars();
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

  void _rebuildSelectedStreamBars() {
    if (_buckets.isEmpty) {
      _selectedStreamBarPoints = const [];
      return;
    }

    final Map<String, int> totalsByBucket = {
      for (final AnalyticsPeriodBucket b in _buckets) b.key: 0,
    };

    for (final AnalyticsTransaction tx in _incomeTransactions) {
      final String streamId = tx.categoryId ?? _uncategorizedId;
      if (_selectedStreamId != null && streamId != _selectedStreamId) {
        continue;
      }
      final String key = periodService.bucketKeyForUtcMs(
        utcMs: tx.occurredAtUtcMs,
        period: _selectedPeriod,
      );
      if (!totalsByBucket.containsKey(key)) {
        continue;
      }
      totalsByBucket[key] = (totalsByBucket[key] ?? 0) + tx.amountMinor;
    }

    _selectedStreamBarPoints = _buckets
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
