import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import '../../domain/models/category.dart';
import 'default_categories.dart';

part 'app_database.g.dart';

class AccountEntries extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get subtitle => text().nullable()();
  IntColumn get color => integer()();
  IntColumn get balance => integer()();
  TextColumn get currency => text()();
  TextColumn get type => text()();
  IntColumn get transactionCount => integer().withDefault(const Constant(0))();
  BoolColumn get isPrimary => boolean().withDefault(const Constant(false))();
  IntColumn get createdAt => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class TransactionEntries extends Table {
  TextColumn get id => text()();

  TextColumn get merchant => text()();
  IntColumn get amount => integer()();
  TextColumn get currency => text()();
  TextColumn get category => text()();

  TextColumn get accountId =>
      text().references(AccountEntries, #id, onDelete: KeyAction.cascade)();

  TextColumn get type => text().withDefault(const Constant('expense'))();
  IntColumn get createdAt => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class CategoryEntries extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get subtitle => text().withDefault(const Constant(''))();
  TextColumn get iconName => text()();
  TextColumn get colorHex => text()();
  TextColumn get badgeBackgroundHex => text().nullable()();
  TextColumn get iconColorHex => text().nullable()();
  TextColumn get type => text()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DriftDatabase(tables: [AccountEntries, TransactionEntries, CategoryEntries])
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor, this.seedDefaults = true])
    : super(executor ?? _openConnection());

  final bool seedDefaults;

  @override
  int get schemaVersion => 4;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    beforeOpen: (OpeningDetails details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
    onCreate: (Migrator m) async {
      await m.createAll();
      if (seedDefaults) {
        await _seedInitialAccounts();
        await _seedInitialCategories();
      }
    },
    onUpgrade: (Migrator m, int from, int to) async {
      if (from < 2) {
        await m.createTable(transactionEntries);
      }
      if (from < 3) {
        await m.createTable(categoryEntries);
        if (seedDefaults) {
          await _seedInitialCategories();
        }
      }
      if (from < 4) {
        await customStatement('PRAGMA foreign_keys = OFF');
        try {
          await m.alterTable(
            TableMigration(
              accountEntries,
              columnTransformer: {
                accountEntries.balance: const CustomExpression<int>(
                  'CAST(ROUND(balance * 100.0) AS INTEGER)',
                ),
              },
            ),
          );
          await m.alterTable(
            TableMigration(
              transactionEntries,
              columnTransformer: {
                transactionEntries.amount: const CustomExpression<int>(
                  'CAST(ROUND(amount * 100.0) AS INTEGER)',
                ),
              },
            ),
          );
        } finally {
          await customStatement('PRAGMA foreign_keys = ON');
        }
      }
    },
  );

  Future<void> _seedInitialAccounts() async {
    final int now = DateTime.now().millisecondsSinceEpoch;
    await batch((Batch batch) {
      batch.insertAll(accountEntries, [
        AccountEntriesCompanion.insert(
          id: 'acc_commercial',
          name: 'Commercial Bank',
          subtitle: const Value('Savings •••• 4821'),
          color: 0xFF0077C8,
          balance: 895000,
          currency: 'lkr',
          type: 'bank',
          transactionCount: const Value(1),
          createdAt: now,
        ),
        AccountEntriesCompanion.insert(
          id: 'acc_sampath',
          name: 'Sampath Bank',
          subtitle: const Value('Vishwa Everyday •••• 9014'),
          color: 0xFFF59E0B,
          balance: 240000,
          currency: 'lkr',
          type: 'bank',
          transactionCount: const Value(1),
          isPrimary: const Value(true),
          createdAt: now + 1,
        ),
        AccountEntriesCompanion.insert(
          id: 'acc_paypal',
          name: 'PayPal',
          subtitle: const Value('Digital Wallet'),
          color: 0xFF2563EB,
          balance: 125050,
          currency: 'usd',
          type: 'bank',
          transactionCount: const Value(3),
          createdAt: now + 2,
        ),
        AccountEntriesCompanion.insert(
          id: 'acc_cash',
          name: 'Cash on Hand',
          subtitle: const Value('Physical Wallet (Daily)'),
          color: 0xFFB45309,
          balance: 186000,
          currency: 'lkr',
          type: 'cash',
          transactionCount: const Value(1),
          createdAt: now + 3,
        ),
      ]);
    });
  }

  Future<void> _seedInitialCategories() async {
    await batch((Batch batch) {
      batch.insertAll(
        categoryEntries,
        defaultSeedCategories.map(
          (TransactionCategory category) => CategoryEntriesCompanion.insert(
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
        ),
        mode: InsertMode.insertOrIgnore,
      );
    });
  }

  static QueryExecutor _openConnection() {
    return driftDatabase(
      name: 'finance_app',
      web: DriftWebOptions(
        sqlite3Wasm: Uri.parse('sqlite3.wasm'),
        driftWorker: Uri.parse('drift_worker.js'),
      ),
    );
  }
}
