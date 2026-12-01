import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'platform_database_factory.dart';

class AppDatabase {
  AppDatabase({
    DatabaseFactory? factory,
    this._databasePath,
    this.seedDefaults = true,
  }) : _factory = factory ?? resolvePlatformDatabaseFactory();

  static const String _databaseName = 'finance_app.db';
  static const int _databaseVersion = 1;
  static const String accountsTable = 'accounts';

  final DatabaseFactory _factory;
  final String? _databasePath;
  final bool seedDefaults;

  Database? _database;

  Future<Database> get database async {
    final Database? existing = _database;
    if (existing != null && existing.isOpen) {
      return existing;
    }

    final String path =
        _databasePath ??
        p.join(await _factory.getDatabasesPath(), _databaseName);
    _database = await _factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: _databaseVersion,
        onCreate: _onCreate,
      ),
    );
    return _database!;
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE $accountsTable (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        subtitle TEXT,
        color INTEGER NOT NULL,
        balance REAL NOT NULL,
        currency TEXT NOT NULL,
        type TEXT NOT NULL,
        transaction_count INTEGER NOT NULL DEFAULT 0,
        is_primary INTEGER NOT NULL DEFAULT 0,
        created_at INTEGER NOT NULL
      )
    ''');

    if (seedDefaults) {
      final Batch batch = db.batch();
      final int now = DateTime.now().millisecondsSinceEpoch;
      final List<Map<String, Object?>> seeds = [
        {
          'id': 'acc_commercial',
          'name': 'Commercial Bank',
          'subtitle': 'Savings •••• 4821',
          'color': 0xFF0077C8,
          'balance': 8950.0,
          'currency': 'lkr',
          'type': 'bank',
          'transaction_count': 1,
          'is_primary': 0,
          'created_at': now,
        },
        {
          'id': 'acc_sampath',
          'name': 'Sampath Bank',
          'subtitle': 'Vishwa Everyday •••• 9014',
          'color': 0xFFF59E0B,
          'balance': 2400.0,
          'currency': 'lkr',
          'type': 'bank',
          'transaction_count': 1,
          'is_primary': 1,
          'created_at': now + 1,
        },
        {
          'id': 'acc_paypal',
          'name': 'PayPal',
          'subtitle': 'Digital Wallet',
          'color': 0xFF2563EB,
          'balance': 1250.5,
          'currency': 'usd',
          'type': 'bank',
          'transaction_count': 3,
          'is_primary': 0,
          'created_at': now + 2,
        },
        {
          'id': 'acc_cash',
          'name': 'Cash on Hand',
          'subtitle': 'Physical Wallet (Daily)',
          'color': 0xFFB45309,
          'balance': 1860.0,
          'currency': 'lkr',
          'type': 'cash',
          'transaction_count': 1,
          'is_primary': 0,
          'created_at': now + 3,
        },
      ];
      for (final Map<String, Object?> row in seeds) {
        batch.insert(accountsTable, row);
      }
      await batch.commit(noResult: true);
    }
  }

  Future<void> close() async {
    final Database? existing = _database;
    if (existing != null && existing.isOpen) {
      await existing.close();
      _database = null;
    }
  }
}
