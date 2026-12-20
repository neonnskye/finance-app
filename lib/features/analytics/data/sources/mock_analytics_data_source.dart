import 'dart:convert';

import 'package:flutter/services.dart';

import '../models/account_model.dart';
import '../models/category_model.dart';
import '../models/expense_entry.dart';
import '../models/goal_model.dart';
import '../models/income_entry.dart';
import 'analytics_data_source.dart';

/// Function signature for loading a JSON asset string by path.
typedef AnalyticsJsonLoader = Future<String> Function(String assetPath);

/// Master toggle controlling whether [MockAnalyticsDataSource] merges a
/// separate synthetic goal-savings file (`goal_savings_synthetic.json`).
///
/// Disabled by default so no synthetic transactions are invented when the
/// dataset contains no savings rows.
const bool includeSyntheticGoalSavings = false;

/// Mock implementation of [AnalyticsDataSource] backed by `assets/mock/*.json`.
///
/// Parses each JSON file once and caches the parsed lists in memory.
class MockAnalyticsDataSource implements AnalyticsDataSource {
  /// Creates a [MockAnalyticsDataSource].
  ///
  /// Defaults to reading assets from [rootBundle]. Pass a custom [loadString]
  /// loader in pure Dart unit tests to read from disk without Flutter bindings.
  MockAnalyticsDataSource({
    AnalyticsJsonLoader? loadString,
    this.basePath = 'assets/mock',
    this.useSyntheticGoalSavings = includeSyntheticGoalSavings,
  }) : _loadString = loadString ?? rootBundle.loadString;

  final AnalyticsJsonLoader _loadString;

  /// Base asset directory containing the mock JSON files.
  final String basePath;

  /// Whether to load and merge `goal_savings_synthetic.json` (defaults to
  /// [includeSyntheticGoalSavings]).
  final bool useSyntheticGoalSavings;

  Future<void>? _initFuture;
  List<IncomeEntry> _income = const [];
  List<ExpenseEntry> _expenses = const [];
  List<GoalModel> _goals = const [];
  List<CategoryModel> _categories = const [];
  List<AccountModel> _accounts = const [];

  Future<void> _ensureLoaded() {
    return _initFuture ??= _loadAll();
  }

  Future<void> _loadAll() async {
    final List<String> rawFiles = await Future.wait<String>([
      _loadString('$basePath/income_entries.json'),
      _loadString('$basePath/expense_entries.json'),
      _loadString('$basePath/goals.json'),
      _loadString('$basePath/categories.json'),
      _loadString('$basePath/accounts.json'),
    ]);

    final List<IncomeEntry> parsedIncome = _decodeList(
      rawFiles[0],
      IncomeEntry.fromJson,
    )..sort(_compareIncomeAscending);

    final List<ExpenseEntry> parsedExpenses = _decodeList(
      rawFiles[1],
      ExpenseEntry.fromJson,
    );

    if (useSyntheticGoalSavings) {
      final String syntheticRaw = await _loadString(
        '$basePath/goal_savings_synthetic.json',
      );
      parsedExpenses.addAll(_decodeList(syntheticRaw, ExpenseEntry.fromJson));
    }
    parsedExpenses.sort(_compareExpenseAscending);

    _income = List.unmodifiable(parsedIncome);
    _expenses = List.unmodifiable(parsedExpenses);
    _goals = List.unmodifiable(_decodeList(rawFiles[2], GoalModel.fromJson));
    _categories = List.unmodifiable(
      _decodeList(rawFiles[3], CategoryModel.fromJson),
    );
    _accounts = List.unmodifiable(
      _decodeList(rawFiles[4], AccountModel.fromJson),
    );
  }

  @override
  Future<List<IncomeEntry>> getIncome(DateTime fromUtc, DateTime toUtc) async {
    await _ensureLoaded();
    final DateTime from = fromUtc.toUtc();
    final DateTime to = toUtc.toUtc();
    return _income
        .where(
          (IncomeEntry entry) =>
              !entry.receivedAt.isBefore(from) && entry.receivedAt.isBefore(to),
        )
        .toList(growable: false);
  }

  @override
  Future<List<ExpenseEntry>> getExpenses(
    DateTime fromUtc,
    DateTime toUtc,
  ) async {
    await _ensureLoaded();
    final DateTime from = fromUtc.toUtc();
    final DateTime to = toUtc.toUtc();
    return _expenses
        .where(
          (ExpenseEntry entry) =>
              !entry.spentAt.isBefore(from) && entry.spentAt.isBefore(to),
        )
        .toList(growable: false);
  }

  @override
  Future<List<GoalModel>> getGoals() async {
    await _ensureLoaded();
    return _goals;
  }

  @override
  Future<List<CategoryModel>> getCategories() async {
    await _ensureLoaded();
    return _categories;
  }

  @override
  Future<List<AccountModel>> getAccounts() async {
    await _ensureLoaded();
    return _accounts;
  }

  @override
  Future<DateTime?> getLatestTransactionDateUtc() async {
    await _ensureLoaded();
    DateTime? latest;
    if (_income.isNotEmpty) {
      latest = _income.last.receivedAt;
    }
    if (_expenses.isNotEmpty) {
      final DateTime lastExpense = _expenses.last.spentAt;
      if (latest == null || lastExpense.isAfter(latest)) {
        latest = lastExpense;
      }
    }
    return latest;
  }

  static List<T> _decodeList<T>(
    String rawJson,
    T Function(Map<String, Object?> json) fromJson,
  ) {
    final List<Object?> decoded = jsonDecode(rawJson) as List<Object?>;
    return decoded
        .map((Object? item) => fromJson(item! as Map<String, Object?>))
        .toList();
  }

  static int _compareIncomeAscending(IncomeEntry a, IncomeEntry b) {
    final int cmp = a.receivedAt.compareTo(b.receivedAt);
    return cmp != 0 ? cmp : a.id.compareTo(b.id);
  }

  static int _compareExpenseAscending(ExpenseEntry a, ExpenseEntry b) {
    final int cmp = a.spentAt.compareTo(b.spentAt);
    return cmp != 0 ? cmp : a.id.compareTo(b.id);
  }
}
