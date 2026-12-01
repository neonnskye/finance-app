import 'package:material_ui/material_ui.dart';
import 'package:sqflite/sqflite.dart';

import '../../domain/models/account.dart';
import '../../domain/models/currency.dart';
import '../database/app_database.dart';

abstract interface class AccountRepository {
  Future<List<Account>> getAccounts();
  Future<void> addAccount(Account account);
  Future<void> deleteAccount(String id);
}

class SqliteAccountRepository implements AccountRepository {
  SqliteAccountRepository({required this._database});

  final AppDatabase _database;

  @override
  Future<List<Account>> getAccounts() async {
    final Database db = await _database.database;
    final List<Map<String, Object?>> rows = await db.query(
      AppDatabase.accountsTable,
      orderBy: 'created_at ASC',
    );
    return rows.map(_fromRow).toList(growable: false);
  }

  @override
  Future<void> addAccount(Account account) async {
    final Database db = await _database.database;
    await db.transaction((Transaction txn) async {
      if (account.isPrimary) {
        await txn.update(AppDatabase.accountsTable, {'is_primary': 0});
      }
      await txn.insert(
        AppDatabase.accountsTable,
        _toRow(account),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    });
  }

  @override
  Future<void> deleteAccount(String id) async {
    final Database db = await _database.database;
    await db.delete(
      AppDatabase.accountsTable,
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Map<String, Object?> _toRow(Account account) {
    return {
      'id': account.id,
      'name': account.name,
      'subtitle': account.subtitle,
      'color': account.color.toARGB32(),
      'balance': account.balance,
      'currency': account.currency.name,
      'type': account.type.name,
      'transaction_count': account.transactionCount,
      'is_primary': account.isPrimary ? 1 : 0,
      'created_at': DateTime.now().millisecondsSinceEpoch,
    };
  }

  Account _fromRow(Map<String, Object?> row) {
    return Account(
      id: row['id']! as String,
      name: row['name']! as String,
      subtitle: row['subtitle'] as String?,
      color: Color(row['color']! as int),
      balance: (row['balance']! as num).toDouble(),
      currency: Currency.values.byName(row['currency']! as String),
      type: AccountType.values.byName(row['type']! as String),
      transactionCount: row['transaction_count']! as int,
      isPrimary: (row['is_primary']! as int) == 1,
    );
  }
}

class InMemoryAccountRepository implements AccountRepository {
  InMemoryAccountRepository({List<Account>? initialAccounts})
    : _accounts = List<Account>.of(initialAccounts ?? _defaultAccounts);

  static const List<Account> _defaultAccounts = [
    Account(
      id: 'acc_commercial',
      name: 'Commercial Bank',
      subtitle: 'Savings •••• 4821',
      color: Color(0xFF0077C8),
      balance: 8950,
      currency: Currency.lkr,
      transactionCount: 1,
    ),
    Account(
      id: 'acc_sampath',
      name: 'Sampath Bank',
      subtitle: 'Vishwa Everyday •••• 9014',
      color: Color(0xFFF59E0B),
      balance: 2400,
      currency: Currency.lkr,
      transactionCount: 1,
      isPrimary: true,
    ),
    Account(
      id: 'acc_paypal',
      name: 'PayPal',
      subtitle: 'Digital Wallet',
      color: Color(0xFF2563EB),
      balance: 1250.5,
      currency: Currency.usd,
      transactionCount: 3,
    ),
    Account(
      id: 'acc_cash',
      name: 'Cash on Hand',
      subtitle: 'Physical Wallet (Daily)',
      color: Color(0xFFB45309),
      balance: 1860,
      currency: Currency.lkr,
      type: AccountType.cash,
      transactionCount: 1,
    ),
  ];

  final List<Account> _accounts;

  @override
  Future<List<Account>> getAccounts() async => List.unmodifiable(_accounts);

  @override
  Future<void> addAccount(Account account) async {
    if (account.isPrimary) {
      for (int i = 0; i < _accounts.length; i++) {
        if (_accounts[i].isPrimary) {
          _accounts[i] = _accounts[i].copyWith(isPrimary: false);
        }
      }
    }
    _accounts.add(account);
  }

  @override
  Future<void> deleteAccount(String id) async {
    _accounts.removeWhere((Account account) => account.id == id);
  }
}
