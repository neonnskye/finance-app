import 'dart:async';

import 'package:drift/drift.dart';

import '../../domain/models/category.dart';
import '../database/app_database.dart';
import '../database/default_categories.dart';

abstract interface class CategoryRepository {
  Future<List<TransactionCategory>> getCategories();
  Stream<List<TransactionCategory>> watchCategories();
  Future<void> addCategory(TransactionCategory category);
  Future<void> deleteCategory(String id);
}

class DriftCategoryRepository implements CategoryRepository {
  DriftCategoryRepository({required this._database});

  final AppDatabase _database;

  SimpleSelectStatement<$CategoryEntriesTable, CategoryEntry> _orderedQuery() {
    return _database.select(_database.categoryEntries)..orderBy([
      (CategoryEntries tbl) => OrderingTerm.asc(tbl.sortOrder),
      (CategoryEntries tbl) => OrderingTerm.asc(tbl.name),
    ]);
  }

  @override
  Future<List<TransactionCategory>> getCategories() async {
    final List<CategoryEntry> rows = await _orderedQuery().get();
    return rows.map(_fromEntry).toList(growable: false);
  }

  @override
  Stream<List<TransactionCategory>> watchCategories() {
    return _orderedQuery().watch().map(
      (List<CategoryEntry> rows) =>
          rows.map(_fromEntry).toList(growable: false),
    );
  }

  @override
  Future<void> addCategory(TransactionCategory category) async {
    await _database
        .into(_database.categoryEntries)
        .insertOnConflictUpdate(
          CategoryEntriesCompanion.insert(
            id: category.id,
            name: category.name,
            subtitle: Value(category.subtitle),
            iconName: category.iconName,
            colorHex: category.colorHex,
            badgeBackgroundHex: Value(category.badgeBackgroundHex),
            iconColorHex: Value(category.iconColorHex),
            type: category.type.name,
            sortOrder: Value(category.sortOrder),
          ),
        );
  }

  @override
  Future<void> deleteCategory(String id) async {
    await (_database.delete(
      _database.categoryEntries,
    )..where((CategoryEntries tbl) => tbl.id.equals(id))).go();
  }

  static TransactionCategory fromEntry(CategoryEntry entry) {
    return TransactionCategory(
      id: entry.id,
      name: entry.name,
      subtitle: entry.subtitle,
      iconName: entry.iconName,
      colorHex: entry.colorHex,
      badgeBackgroundHex: entry.badgeBackgroundHex,
      iconColorHex: entry.iconColorHex,
      type: TransactionType.values.byName(entry.type),
      sortOrder: entry.sortOrder,
    );
  }

  TransactionCategory _fromEntry(CategoryEntry entry) => fromEntry(entry);
}

class InMemoryCategoryRepository implements CategoryRepository {
  InMemoryCategoryRepository({List<TransactionCategory>? initialCategories})
    : _categories = List<TransactionCategory>.of(
        initialCategories ?? defaultSeedCategories,
      );

  final List<TransactionCategory> _categories;
  final StreamController<List<TransactionCategory>> _controller =
      StreamController<List<TransactionCategory>>.broadcast();

  @override
  Future<List<TransactionCategory>> getCategories() async =>
      List<TransactionCategory>.unmodifiable(_categories);

  @override
  Stream<List<TransactionCategory>> watchCategories() async* {
    yield List<TransactionCategory>.unmodifiable(_categories);
    yield* _controller.stream;
  }

  @override
  Future<void> addCategory(TransactionCategory category) async {
    final int index = _categories.indexWhere(
      (TransactionCategory c) => c.id == category.id,
    );
    if (index >= 0) {
      _categories[index] = category;
    } else {
      _categories.add(category);
    }
    _controller.add(List<TransactionCategory>.unmodifiable(_categories));
  }

  @override
  Future<void> deleteCategory(String id) async {
    _categories.removeWhere((TransactionCategory c) => c.id == id);
    _controller.add(List<TransactionCategory>.unmodifiable(_categories));
  }

  void dispose() {
    unawaited(_controller.close());
  }
}
