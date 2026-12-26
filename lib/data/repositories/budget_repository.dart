import 'package:drift/drift.dart';

import '../../domain/models/currency.dart';
import '../../domain/models/monthly_budget_summary.dart';
import '../database/app_database.dart';

/// Repository abstraction for persisting and restoring per-month zero-based
/// budget plans (monthly income, variable category allocations, and fixed
/// monthly bills) keyed by `'YYYY-MM'`.
abstract interface class BudgetRepository {
  /// Loads the persisted budget plan for `(year, month)`, or returns `null`
  /// when no budget has been saved for that month yet.
  Future<MonthlyBudgetPlanSnapshot?> getMonthlyBudgetPlan({
    required int year,
    required int month,
  });

  /// Saves or updates the planned monthly income for `(year, month)`.
  Future<void> saveMonthlyIncome({
    required int year,
    required int month,
    required Currency currency,
    required int incomeMinor,
  });

  /// Inserts or updates a single variable category allocation for `(year, month)`.
  Future<void> upsertCategoryAllocation({
    required int year,
    required int month,
    required Currency currency,
    required String categoryId,
    required int assignedMinor,
  });

  /// Removes a single variable category allocation for `(year, month)`.
  Future<void> deleteCategoryAllocation({
    required int year,
    required int month,
    required String categoryId,
  });

  /// Inserts or updates a fixed monthly bill for `(year, month)`.
  Future<void> upsertFixedBill({
    required int year,
    required int month,
    required Currency currency,
    required FixedBillBudgetItem bill,
    int? sortOrder,
  });

  /// Deletes a fixed monthly bill for `(year, month)`.
  Future<void> deleteFixedBill({
    required int year,
    required int month,
    required String billId,
  });

  /// Atomically replaces and persists the complete plan for `plan.monthKey`
  /// (plan header, variable allocations, and fixed monthly bills) in a single
  /// transaction.
  Future<void> saveFullMonthlyPlan(MonthlyBudgetPlanSnapshot plan);

  /// Lists all canonical `'YYYY-MM'` month keys that have persisted budget
  /// plans, sorted ascending.
  Future<List<String>> listSavedMonthKeys();
}

/// Drift/SQLite implementation of [BudgetRepository].
class DriftBudgetRepository implements BudgetRepository {
  /// Creates a [DriftBudgetRepository] backed by [database].
  DriftBudgetRepository({required this._database, DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final AppDatabase _database;
  final DateTime Function() _clock;

  @override
  Future<MonthlyBudgetPlanSnapshot?> getMonthlyBudgetPlan({
    required int year,
    required int month,
  }) async {
    final String monthKey = formatBudgetMonthKey(year, month);
    final MonthlyBudgetPlanEntry? planRow =
        await (_database.select(
              _database.monthlyBudgetPlans,
            )..where((MonthlyBudgetPlans tbl) => tbl.monthKey.equals(monthKey)))
            .getSingleOrNull();
    if (planRow == null) {
      return null;
    }

    final List<MonthlyCategoryAllocationEntry> allocationRows =
        await (_database.select(_database.monthlyCategoryAllocations)..where(
              (MonthlyCategoryAllocations tbl) => tbl.monthKey.equals(monthKey),
            ))
            .get();

    final List<MonthlyFixedBillEntry> billRows =
        await (_database.select(_database.monthlyFixedBills)
              ..where((MonthlyFixedBills tbl) => tbl.monthKey.equals(monthKey))
              ..orderBy(<OrderingTerm Function(MonthlyFixedBills)>[
                (MonthlyFixedBills tbl) => OrderingTerm.asc(tbl.sortOrder),
                (MonthlyFixedBills tbl) => OrderingTerm.asc(tbl.createdAt),
              ]))
            .get();

    return MonthlyBudgetPlanSnapshot(
      year: planRow.year,
      month: planRow.month,
      currency: Currency.tryFromCode(planRow.currencyCode) ?? Currency.lkr,
      monthlyIncomeMinor: planRow.monthlyIncomeMinor,
      categoryAllocationsMinor: <String, int>{
        for (final MonthlyCategoryAllocationEntry row in allocationRows)
          row.categoryId: row.assignedMinor,
      },
      fixedBills: billRows.map(_fixedBillFromEntry).toList(growable: false),
    );
  }

  @override
  Future<void> saveMonthlyIncome({
    required int year,
    required int month,
    required Currency currency,
    required int incomeMinor,
  }) async {
    _validateNonNegativeMinor(incomeMinor, 'incomeMinor');
    final String monthKey = formatBudgetMonthKey(year, month);
    final int nowMs = _clock().millisecondsSinceEpoch;

    await _database.transaction(() async {
      await _ensureMonthPlanRow(
        monthKey: monthKey,
        year: year,
        month: month,
        currency: currency,
        monthlyIncomeMinor: incomeMinor,
        nowMs: nowMs,
        updateIncome: true,
      );
    });
  }

  @override
  Future<void> upsertCategoryAllocation({
    required int year,
    required int month,
    required Currency currency,
    required String categoryId,
    required int assignedMinor,
  }) async {
    _validateNonEmptyId(categoryId, 'categoryId');
    _validateNonNegativeMinor(assignedMinor, 'assignedMinor');
    final String monthKey = formatBudgetMonthKey(year, month);
    final int nowMs = _clock().millisecondsSinceEpoch;

    await _database.transaction(() async {
      await _ensureMonthPlanRow(
        monthKey: monthKey,
        year: year,
        month: month,
        currency: currency,
        nowMs: nowMs,
      );
      await _database
          .into(_database.monthlyCategoryAllocations)
          .insertOnConflictUpdate(
            MonthlyCategoryAllocationsCompanion.insert(
              monthKey: monthKey,
              categoryId: categoryId,
              assignedMinor: Value(assignedMinor),
              updatedAt: nowMs,
            ),
          );
    });
  }

  @override
  Future<void> deleteCategoryAllocation({
    required int year,
    required int month,
    required String categoryId,
  }) async {
    final String monthKey = formatBudgetMonthKey(year, month);
    await (_database.delete(_database.monthlyCategoryAllocations)..where(
          (MonthlyCategoryAllocations tbl) =>
              tbl.monthKey.equals(monthKey) & tbl.categoryId.equals(categoryId),
        ))
        .go();
  }

  @override
  Future<void> upsertFixedBill({
    required int year,
    required int month,
    required Currency currency,
    required FixedBillBudgetItem bill,
    int? sortOrder,
  }) async {
    _validateFixedBill(bill);
    final String monthKey = formatBudgetMonthKey(year, month);
    final int nowMs = _clock().millisecondsSinceEpoch;

    await _database.transaction(() async {
      await _ensureMonthPlanRow(
        monthKey: monthKey,
        year: year,
        month: month,
        currency: currency,
        nowMs: nowMs,
      );

      final MonthlyFixedBillEntry? existing =
          await (_database.select(_database.monthlyFixedBills)..where(
                (MonthlyFixedBills tbl) =>
                    tbl.monthKey.equals(monthKey) & tbl.id.equals(bill.id),
              ))
              .getSingleOrNull();

      int resolvedSortOrder = sortOrder ?? existing?.sortOrder ?? 0;
      if (sortOrder == null && existing == null) {
        final List<MonthlyFixedBillEntry> monthBills =
            await (_database.select(_database.monthlyFixedBills)..where(
                  (MonthlyFixedBills tbl) => tbl.monthKey.equals(monthKey),
                ))
                .get();
        resolvedSortOrder =
            monthBills.fold<int>(
              -1,
              (int maxOrder, MonthlyFixedBillEntry item) =>
                  item.sortOrder > maxOrder ? item.sortOrder : maxOrder,
            ) +
            1;
      }

      await _database
          .into(_database.monthlyFixedBills)
          .insertOnConflictUpdate(
            MonthlyFixedBillsCompanion.insert(
              monthKey: monthKey,
              id: bill.id,
              name: bill.name,
              billerName: Value(bill.billerName),
              dueDayOfMonth: Value(bill.dueDayOfMonth),
              categoryLabel: Value(bill.categoryLabel),
              iconName: bill.iconName,
              colorHex: bill.colorHex,
              badgeBackgroundHex: bill.badgeBackgroundHex,
              iconColorHex: bill.iconColorHex,
              amountMinor: Value(bill.amountMinor),
              sortOrder: Value(resolvedSortOrder),
              createdAt: existing?.createdAt ?? nowMs,
              updatedAt: nowMs,
            ),
          );
    });
  }

  @override
  Future<void> deleteFixedBill({
    required int year,
    required int month,
    required String billId,
  }) async {
    final String monthKey = formatBudgetMonthKey(year, month);
    await (_database.delete(_database.monthlyFixedBills)..where(
          (MonthlyFixedBills tbl) =>
              tbl.monthKey.equals(monthKey) & tbl.id.equals(billId),
        ))
        .go();
  }

  @override
  Future<void> saveFullMonthlyPlan(MonthlyBudgetPlanSnapshot plan) async {
    _validatePlanSnapshot(plan);
    final String monthKey = plan.monthKey;
    final int nowMs = _clock().millisecondsSinceEpoch;

    await _database.transaction(() async {
      await _ensureMonthPlanRow(
        monthKey: monthKey,
        year: plan.year,
        month: plan.month,
        currency: plan.currency,
        monthlyIncomeMinor: plan.monthlyIncomeMinor,
        nowMs: nowMs,
        updateIncome: true,
      );

      await (_database.delete(_database.monthlyCategoryAllocations)..where(
            (MonthlyCategoryAllocations tbl) => tbl.monthKey.equals(monthKey),
          ))
          .go();

      for (final MapEntry<String, int> entry
          in plan.categoryAllocationsMinor.entries) {
        await _database
            .into(_database.monthlyCategoryAllocations)
            .insertOnConflictUpdate(
              MonthlyCategoryAllocationsCompanion.insert(
                monthKey: monthKey,
                categoryId: entry.key,
                assignedMinor: Value(entry.value),
                updatedAt: nowMs,
              ),
            );
      }

      await (_database.delete(
        _database.monthlyFixedBills,
      )..where((MonthlyFixedBills tbl) => tbl.monthKey.equals(monthKey))).go();

      for (int i = 0; i < plan.fixedBills.length; i++) {
        final FixedBillBudgetItem bill = plan.fixedBills[i];
        await _database
            .into(_database.monthlyFixedBills)
            .insertOnConflictUpdate(
              MonthlyFixedBillsCompanion.insert(
                monthKey: monthKey,
                id: bill.id,
                name: bill.name,
                billerName: Value(bill.billerName),
                dueDayOfMonth: Value(bill.dueDayOfMonth),
                categoryLabel: Value(bill.categoryLabel),
                iconName: bill.iconName,
                colorHex: bill.colorHex,
                badgeBackgroundHex: bill.badgeBackgroundHex,
                iconColorHex: bill.iconColorHex,
                amountMinor: Value(bill.amountMinor),
                sortOrder: Value(i),
                createdAt: nowMs + i,
                updatedAt: nowMs,
              ),
            );
      }
    });
  }

  @override
  Future<List<String>> listSavedMonthKeys() async {
    final List<MonthlyBudgetPlanEntry> rows =
        await (_database.select(_database.monthlyBudgetPlans)
              ..orderBy(<OrderingTerm Function(MonthlyBudgetPlans)>[
                (MonthlyBudgetPlans tbl) => OrderingTerm.asc(tbl.monthKey),
              ]))
            .get();
    return rows
        .map((MonthlyBudgetPlanEntry row) => row.monthKey)
        .toList(growable: false);
  }

  Future<void> _ensureMonthPlanRow({
    required String monthKey,
    required int year,
    required int month,
    required Currency currency,
    required int nowMs,
    int? monthlyIncomeMinor,
    bool updateIncome = false,
  }) async {
    final MonthlyBudgetPlanEntry? existing =
        await (_database.select(
              _database.monthlyBudgetPlans,
            )..where((MonthlyBudgetPlans tbl) => tbl.monthKey.equals(monthKey)))
            .getSingleOrNull();

    if (existing == null) {
      await _database
          .into(_database.monthlyBudgetPlans)
          .insert(
            MonthlyBudgetPlansCompanion.insert(
              monthKey: monthKey,
              year: year,
              month: month,
              currencyCode: Value(currency.code),
              monthlyIncomeMinor: Value(monthlyIncomeMinor),
              createdAt: nowMs,
              updatedAt: nowMs,
            ),
          );
      return;
    }

    await (_database.update(
      _database.monthlyBudgetPlans,
    )..where((MonthlyBudgetPlans tbl) => tbl.monthKey.equals(monthKey))).write(
      MonthlyBudgetPlansCompanion(
        currencyCode: Value(currency.code),
        monthlyIncomeMinor: updateIncome
            ? Value(monthlyIncomeMinor)
            : const Value<int?>.absent(),
        updatedAt: Value(nowMs),
      ),
    );
  }

  static FixedBillBudgetItem _fixedBillFromEntry(MonthlyFixedBillEntry row) {
    return FixedBillBudgetItem(
      id: row.id,
      name: row.name,
      billerName: row.billerName,
      dueDayOfMonth: row.dueDayOfMonth,
      categoryLabel: row.categoryLabel,
      iconName: row.iconName,
      colorHex: row.colorHex,
      badgeBackgroundHex: row.badgeBackgroundHex,
      iconColorHex: row.iconColorHex,
      amountMinor: row.amountMinor,
    );
  }
}

/// In-memory [BudgetRepository] implementation mirroring [DriftBudgetRepository]
/// semantics (per-month isolation, duplicate prevention, and persistence across
/// ViewModel recreation) for fast unit and widget tests.
class InMemoryBudgetRepository implements BudgetRepository {
  /// Creates an [InMemoryBudgetRepository], optionally pre-populated with
  /// [initialPlans].
  InMemoryBudgetRepository({List<MonthlyBudgetPlanSnapshot>? initialPlans}) {
    if (initialPlans != null) {
      for (final MonthlyBudgetPlanSnapshot plan in initialPlans) {
        _plans[plan.monthKey] = _MutableMonthPlan.fromSnapshot(plan);
      }
    }
  }

  final Map<String, _MutableMonthPlan> _plans = <String, _MutableMonthPlan>{};

  @override
  Future<MonthlyBudgetPlanSnapshot?> getMonthlyBudgetPlan({
    required int year,
    required int month,
  }) async {
    final String key = formatBudgetMonthKey(year, month);
    return _plans[key]?.toSnapshot();
  }

  @override
  Future<void> saveMonthlyIncome({
    required int year,
    required int month,
    required Currency currency,
    required int incomeMinor,
  }) async {
    _validateNonNegativeMinor(incomeMinor, 'incomeMinor');
    final _MutableMonthPlan plan = _getOrCreate(year, month, currency);
    plan.currency = currency;
    plan.monthlyIncomeMinor = incomeMinor;
  }

  @override
  Future<void> upsertCategoryAllocation({
    required int year,
    required int month,
    required Currency currency,
    required String categoryId,
    required int assignedMinor,
  }) async {
    _validateNonEmptyId(categoryId, 'categoryId');
    _validateNonNegativeMinor(assignedMinor, 'assignedMinor');
    final _MutableMonthPlan plan = _getOrCreate(year, month, currency);
    plan.currency = currency;
    plan.categoryAllocationsMinor[categoryId] = assignedMinor;
  }

  @override
  Future<void> deleteCategoryAllocation({
    required int year,
    required int month,
    required String categoryId,
  }) async {
    final String key = formatBudgetMonthKey(year, month);
    _plans[key]?.categoryAllocationsMinor.remove(categoryId);
  }

  @override
  Future<void> upsertFixedBill({
    required int year,
    required int month,
    required Currency currency,
    required FixedBillBudgetItem bill,
    int? sortOrder,
  }) async {
    _validateFixedBill(bill);
    final _MutableMonthPlan plan = _getOrCreate(year, month, currency);
    plan.currency = currency;
    final int existingIndex = plan.fixedBills.indexWhere(
      (FixedBillBudgetItem b) => b.id == bill.id,
    );
    if (existingIndex >= 0) {
      plan.fixedBills[existingIndex] = bill;
    } else {
      plan.fixedBills.add(bill);
    }
  }

  @override
  Future<void> deleteFixedBill({
    required int year,
    required int month,
    required String billId,
  }) async {
    final String key = formatBudgetMonthKey(year, month);
    _plans[key]?.fixedBills.removeWhere(
      (FixedBillBudgetItem b) => b.id == billId,
    );
  }

  @override
  Future<void> saveFullMonthlyPlan(MonthlyBudgetPlanSnapshot plan) async {
    _validatePlanSnapshot(plan);
    _plans[plan.monthKey] = _MutableMonthPlan.fromSnapshot(plan);
  }

  @override
  Future<List<String>> listSavedMonthKeys() async {
    final List<String> keys = _plans.keys.toList()..sort();
    return List<String>.unmodifiable(keys);
  }

  _MutableMonthPlan _getOrCreate(int year, int month, Currency currency) {
    final String key = formatBudgetMonthKey(year, month);
    return _plans.putIfAbsent(
      key,
      () => _MutableMonthPlan(year: year, month: month, currency: currency),
    );
  }
}

class _MutableMonthPlan {
  _MutableMonthPlan({
    required this.year,
    required this.month,
    required this.currency,
    this.monthlyIncomeMinor,
    Map<String, int>? categoryAllocationsMinor,
    List<FixedBillBudgetItem>? fixedBills,
  }) : categoryAllocationsMinor = Map<String, int>.of(
         categoryAllocationsMinor ?? const <String, int>{},
       ),
       fixedBills = List<FixedBillBudgetItem>.of(
         fixedBills ?? const <FixedBillBudgetItem>[],
       );

  factory _MutableMonthPlan.fromSnapshot(MonthlyBudgetPlanSnapshot snapshot) {
    return _MutableMonthPlan(
      year: snapshot.year,
      month: snapshot.month,
      currency: snapshot.currency,
      monthlyIncomeMinor: snapshot.monthlyIncomeMinor,
      categoryAllocationsMinor: snapshot.categoryAllocationsMinor,
      fixedBills: snapshot.fixedBills,
    );
  }

  final int year;
  final int month;
  Currency currency;
  int? monthlyIncomeMinor;
  final Map<String, int> categoryAllocationsMinor;
  final List<FixedBillBudgetItem> fixedBills;

  MonthlyBudgetPlanSnapshot toSnapshot() {
    return MonthlyBudgetPlanSnapshot(
      year: year,
      month: month,
      currency: currency,
      monthlyIncomeMinor: monthlyIncomeMinor,
      categoryAllocationsMinor: categoryAllocationsMinor,
      fixedBills: fixedBills,
    );
  }
}

void _validateNonNegativeMinor(int amountMinor, String name) {
  if (amountMinor < 0) {
    throw ArgumentError.value(
      amountMinor,
      name,
      'Monetary minor units must be non-negative.',
    );
  }
}

void _validateNonEmptyId(String value, String name) {
  if (value.trim().isEmpty) {
    throw ArgumentError.value(value, name, '$name must not be empty.');
  }
}

void _validateFixedBill(FixedBillBudgetItem bill) {
  _validateNonEmptyId(bill.id, 'bill.id');
  _validateNonEmptyId(bill.name, 'bill.name');
  _validateNonNegativeMinor(bill.amountMinor, 'bill.amountMinor');
  final int dueDay = bill.dueDayOfMonth;
  if (dueDay < FixedBillPresets.minDueDayOfMonth ||
      dueDay > FixedBillPresets.maxDueDayOfMonth) {
    throw RangeError.range(
      dueDay,
      FixedBillPresets.minDueDayOfMonth,
      FixedBillPresets.maxDueDayOfMonth,
      'bill.dueDayOfMonth',
    );
  }
}

void _validatePlanSnapshot(MonthlyBudgetPlanSnapshot plan) {
  formatBudgetMonthKey(plan.year, plan.month);
  if (plan.monthlyIncomeMinor != null) {
    _validateNonNegativeMinor(plan.monthlyIncomeMinor!, 'monthlyIncomeMinor');
  }
  for (final MapEntry<String, int> entry
      in plan.categoryAllocationsMinor.entries) {
    _validateNonEmptyId(entry.key, 'categoryId');
    _validateNonNegativeMinor(entry.value, 'assignedMinor');
  }
  for (final FixedBillBudgetItem bill in plan.fixedBills) {
    _validateFixedBill(bill);
  }
}
