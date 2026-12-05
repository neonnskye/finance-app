import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'app_database.g.dart';

class AccountEntries extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get subtitle => text().nullable()();
  IntColumn get color => integer()();
  RealColumn get balance => real()();
  TextColumn get currency => text()();
  TextColumn get type => text()();
  IntColumn get transactionCount => integer().withDefault(const Constant(0))();
  BoolColumn get isPrimary => boolean().withDefault(const Constant(false))();
  IntColumn get createdAt => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}
class TransactionEntries extends Table {
  // Primary Key (PK)
  TextColumn get id => text()();

  TextColumn get merchant => text()();
  RealColumn get amount => real()();
  TextColumn get currency => text()();
  TextColumn get category => text()();

  // Foreign Key (FK) -> references AccountEntries.id
  TextColumn get accountId => text().references(
    AccountEntries,
    #id,
    onDelete: KeyAction.cascade,
  )();

  TextColumn get type => text().withDefault(const Constant('expense'))();
  IntColumn get createdAt => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}
@DriftDatabase(tables: [AccountEntries, TransactionEntries])
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor, this.seedDefaults = true])
    : super(executor ?? _openConnection());

  final bool seedDefaults;

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    beforeOpen: (OpeningDetails details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
    onCreate: (Migrator m) async {
      await m.createAll();
      if (seedDefaults) {
        await _seedInitialAccounts();
      }
    },
    onUpgrade: (Migrator m, int from, int to) async {
      if (from < 2) {
        await m.createTable(transactionEntries);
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
          balance: 8950,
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
          balance: 2400,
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
          balance: 1250.5,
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
          balance: 1860,
          currency: 'lkr',
          type: 'cash',
          transactionCount: const Value(1),
          createdAt: now + 3,
        ),
      ]);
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
