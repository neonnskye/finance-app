import 'dart:async';

import 'package:drift/drift.dart';

import '../../domain/models/category.dart';
import '../database/app_database.dart';
import '../database/default_categories.dart';

abstract interface class CategoryRepository {
  Future<List<CategoryItem>> getCategories();
  Stream<List<CategoryItem>> watchCategories();
  Future<void> addCategory(CategoryItem category);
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
  Future<List<CategoryItem>> getCategories() async {
    final List<CategoryEntry> rows = await _orderedQuery().get();
    return rows.map(_fromEntry).toList(growable: false);
  }

  @override
  Stream<List<CategoryItem>> watchCategories() {
    return _orderedQuery().watch().map(
      (List<CategoryEntry> rows) =>
          rows.map(_fromEntry).toList(growable: false),
    );
  }

  @override
  Future<void> addCategory(CategoryItem category) async {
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

  static CategoryItem fromEntry(CategoryEntry entry) {
    return CategoryItem(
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

  CategoryItem _fromEntry(CategoryEntry entry) => fromEntry(entry);
}

class InMemoryCategoryRepository implements CategoryRepository {
  InMemoryCategoryRepository({List<CategoryItem>? initialCategories})
    : _categories = List<CategoryItem>.of(
        initialCategories ?? defaultSeedCategories,
      );

  final List<CategoryItem> _categories;
  final StreamController<List<CategoryItem>> _controller =
      StreamController<List<CategoryItem>>.broadcast();

  @override
  Future<List<CategoryItem>> getCategories() async =>
      List<CategoryItem>.unmodifiable(_categories);

  @override
  Stream<List<CategoryItem>> watchCategories() async* {
    yield List<CategoryItem>.unmodifiable(_categories);
    yield* _controller.stream;
  }

  @override
  Future<void> addCategory(CategoryItem category) async {
    final int index = _categories.indexWhere(
      (CategoryItem c) => c.id == category.id,
    );
    if (index >= 0) {
      _categories[index] = category;
    } else {
      _categories.add(category);
    }
    _controller.add(List<CategoryItem>.unmodifiable(_categories));
  }

  @override
  Future<void> deleteCategory(String id) async {
    _categories.removeWhere((CategoryItem c) => c.id == id);
    _controller.add(List<CategoryItem>.unmodifiable(_categories));
  }

  void dispose() {
    unawaited(_controller.close());
  }
}
