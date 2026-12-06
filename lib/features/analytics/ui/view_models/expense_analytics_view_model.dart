import 'package:material_ui/material_ui.dart';

import '../../data/datasources/analytics_data_source.dart';
import '../../domain/models/analytics_period.dart';
import '../../domain/models/analytics_series.dart';
import '../../domain/models/analytics_transaction.dart';
import '../../domain/services/analytics_period_service.dart';
import '../providers/analytics_reference_date_provider.dart';

/// State holder for the Expense Analytics screen.
class ExpenseAnalyticsViewModel extends ChangeNotifier {
  /// Creates an [ExpenseAnalyticsViewModel].
  ExpenseAnalyticsViewModel({
    AnalyticsDataSource? dataSource,
    this.periodService = const AnalyticsPeriodService(),
    this.clock,
    AnalyticsPeriod initialPeriod = AnalyticsPeriod.monthly,
  }) : _dataSource = dataSource ?? const EmptyAnalyticsDataSource(),
       _selectedPeriod = initialPeriod;

  static const String _uncategorizedId = '_uncategorized_expense';
  static const int _uncategorizedColor = 0xFFFF5C6C;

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

  int _totalExpenseMinor = 0;
  List<AnalyticsPeriodBucket> _buckets = const [];
  List<AnalyticsTransaction> _expenseTransactions = const [];
  List<AnalyticsTimePoint> _totalTrendPoints = const [];
  List<AnalyticsBreakdownItem> _categories = const [];
  String? _selectedCategoryId;
  List<AnalyticsTimePoint> _selectedCategoryBarPoints = const [];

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

  /// Total expense across all categories for the active window.
  int get totalExpenseMinor => _totalExpenseMinor;

  /// Hero trend line series for total expenses.
  List<AnalyticsTimePoint> get totalTrendPoints =>
      List.unmodifiable(_totalTrendPoints);

  /// Expense categories sorted from highest to lowest spend.
  List<AnalyticsBreakdownItem> get categories => List.unmodifiable(_categories);

  /// Selected category ID, or `null` when viewing all categories.
  String? get selectedCategoryId => _selectedCategoryId;

  /// Title shown on the middle category spend bar chart card.
  String get selectedCategoryCardTitle {
    final String? id = _selectedCategoryId;
    if (id == null) {
      return 'All Categories - ${_selectedPeriod.unitLabel} Spend';
    }
    for (final AnalyticsBreakdownItem category in _categories) {
      if (category.id == id) {
        return '${category.name} - ${_selectedPeriod.unitLabel} Spend';
      }
    }
    return 'All Categories - ${_selectedPeriod.unitLabel} Spend';
  }

  /// Total spend for the selected category (or overall total when `null`).
  int get selectedCategoryTotalMinor {
    final String? id = _selectedCategoryId;
    if (id == null) {
      return _totalExpenseMinor;
    }
    for (final AnalyticsBreakdownItem category in _categories) {
      if (category.id == id) {
        return category.totalMinor;
      }
    }
    return 0;
  }

  /// Optional budget limit for the selected category, or `null` if unavailable.
  int? get selectedCategoryBudgetMinor {
    final String? id = _selectedCategoryId;
    if (id == null) {
      int sum = 0;
      bool hasAny = false;
      for (final AnalyticsBreakdownItem category in _categories) {
        final int? budget = category.budgetMinor;
        if (budget != null && budget > 0) {
          sum += budget;
          hasAny = true;
        }
      }
      return hasAny ? sum : null;
    }
    for (final AnalyticsBreakdownItem category in _categories) {
      if (category.id == id) {
        return category.budgetMinor;
      }
    }
    return null;
  }

  /// Period bar chart points for the selected category (peak bar highlighted).
  List<AnalyticsTimePoint> get selectedCategoryBarPoints =>
      List.unmodifiable(_selectedCategoryBarPoints);

  /// Whether any expense data exists in the active window.
  bool get hasExpenseData => _totalExpenseMinor > 0;

  /// Whether the selected category bar chart has non-zero points.
  bool get hasSelectedCategoryData => _selectedCategoryBarPoints.any(
    (AnalyticsTimePoint point) => point.amountMinor > 0,
  );

  /// Loads expense transactions, categories, and optional budgets.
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
      final List<AnalyticsCategory> allCategories = await _dataSource
          .getCategories();
      final Map<String, int> budgetsMinor = await _dataSource
          .getCategoryBudgetsMinor(currencyCode: currency);

      final Map<String, AnalyticsCategory> categoryMap = {
        for (final AnalyticsCategory category in allCategories)
          if (category.type == AnalyticsTransactionType.expense)
            category.id: category,
      };

      final List<AnalyticsTransaction> activeExpenses = transactions
          .where(
            (AnalyticsTransaction tx) =>
                tx.isActive &&
                tx.type == AnalyticsTransactionType.expense &&
                tx.currencyCode.toUpperCase() == currency.toUpperCase(),
          )
          .toList(growable: false);

      final Map<String, int> totalsByBucket = {
        for (final AnalyticsPeriodBucket b in nextBuckets) b.key: 0,
      };
      final Map<String, int> totalsByCategory = {};
      int overallTotal = 0;

      for (final AnalyticsTransaction tx in activeExpenses) {
        final String key = periodService.bucketKeyForUtcMs(
          utcMs: tx.occurredAtUtcMs,
          period: _selectedPeriod,
        );
        if (!totalsByBucket.containsKey(key)) {
          continue;
        }
        overallTotal += tx.amountMinor;
        totalsByBucket[key] = (totalsByBucket[key] ?? 0) + tx.amountMinor;
        final String categoryId = tx.categoryId ?? _uncategorizedId;
        totalsByCategory[categoryId] =
            (totalsByCategory[categoryId] ?? 0) + tx.amountMinor;
      }

      final List<AnalyticsBreakdownItem> categoryItems = [];
      for (final MapEntry<String, int> entry in totalsByCategory.entries) {
        final AnalyticsCategory? category = categoryMap[entry.key];
        categoryItems.add(
          AnalyticsBreakdownItem(
            id: entry.key,
            name: category?.name ?? 'Uncategorized',
            totalMinor: entry.value,
            colorValue: category?.colorValue ?? _uncategorizedColor,
            budgetMinor: budgetsMinor[entry.key],
          ),
        );
      }
      categoryItems.sort(
        (AnalyticsBreakdownItem a, AnalyticsBreakdownItem b) =>
            b.totalMinor.compareTo(a.totalMinor),
      );

      _currencyCode = currency.toUpperCase();
      _buckets = nextBuckets;
      _expenseTransactions = activeExpenses;
      _totalExpenseMinor = overallTotal;
      _categories = categoryItems;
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

      if (_selectedCategoryId != null &&
          !categoryItems.any(
            (AnalyticsBreakdownItem item) => item.id == _selectedCategoryId,
          )) {
        _selectedCategoryId = null;
      }

      _rebuildSelectedCategoryBars();
    } catch (error) {
      _errorMessage = 'Unable to load expense analytics.';
    } finally {
      _isLoading = false;
      _notifyIfActive();
    }
  }

  /// Selects a single expense category by [categoryId], or `null` for all.
  void selectCategory(String? categoryId) {
    if (_selectedCategoryId == categoryId) {
      return;
    }
    _selectedCategoryId = categoryId;
    _rebuildSelectedCategoryBars();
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

  void _rebuildSelectedCategoryBars() {
    if (_buckets.isEmpty) {
      _selectedCategoryBarPoints = const [];
      return;
    }

    final Map<String, int> totalsByBucket = {
      for (final AnalyticsPeriodBucket b in _buckets) b.key: 0,
    };

    for (final AnalyticsTransaction tx in _expenseTransactions) {
      final String categoryId = tx.categoryId ?? _uncategorizedId;
      if (_selectedCategoryId != null && categoryId != _selectedCategoryId) {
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

    int maxAmount = 0;
    for (final int value in totalsByBucket.values) {
      if (value > maxAmount) {
        maxAmount = value;
      }
    }

    _selectedCategoryBarPoints = _buckets
        .map((AnalyticsPeriodBucket b) {
          final int amount = totalsByBucket[b.key] ?? 0;
          return AnalyticsTimePoint(
            bucketKey: b.key,
            label: b.label,
            amountMinor: amount,
            isHighlighted: maxAmount > 0 && amount == maxAmount,
          );
        })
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
