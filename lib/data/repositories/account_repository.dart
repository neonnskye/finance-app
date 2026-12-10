import 'package:drift/drift.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/models/account.dart';
import '../../domain/models/currency.dart';
import '../database/app_database.dart';

abstract interface class AccountRepository {
  Future<List<Account>> getAccounts();
  Future<void> addAccount(Account account);
  Future<void> updateAccount(Account account);
  Future<void> deleteAccount(String id);
}

class DriftAccountRepository implements AccountRepository {
  DriftAccountRepository({required this._database});

  final AppDatabase _database;

  @override
  Future<List<Account>> getAccounts() async {
    final List<AccountEntry> rows =
        await (_database.select(_database.accountEntries)..orderBy([
              (AccountEntries tbl) => OrderingTerm.asc(tbl.createdAt),
            ]))
            .get();
    return rows.map(_fromEntry).toList(growable: false);
  }

  @override
  Future<void> addAccount(Account account) async {
    await _database.transaction(() async {
      if (account.isPrimary) {
        await _database
            .update(_database.accountEntries)
            .write(const AccountEntriesCompanion(isPrimary: Value(false)));
      }
      await _database
          .into(_database.accountEntries)
          .insertOnConflictUpdate(
            AccountEntriesCompanion.insert(
              id: account.id,
              name: account.name,
              subtitle: Value(account.subtitle),
              color: account.color.toARGB32(),
              balance: account.balance,
              currency: account.currency.name,
              type: account.type.name,
              transactionCount: Value(account.transactionCount),
              isPrimary: Value(account.isPrimary),
              createdAt: DateTime.now().millisecondsSinceEpoch,
            ),
          );
    });
  }

  @override
  Future<void> updateAccount(Account account) async {
    await _database.transaction(() async {
      if (account.isPrimary) {
        await _database
            .update(_database.accountEntries)
            .write(const AccountEntriesCompanion(isPrimary: Value(false)));
      }
      await (_database.update(
        _database.accountEntries,
      )..where((AccountEntries tbl) => tbl.id.equals(account.id))).write(
        AccountEntriesCompanion(
          name: Value(account.name),
          subtitle: Value(account.subtitle),
          color: Value(account.color.toARGB32()),
          balance: Value(account.balance),
          currency: Value(account.currency.name),
          type: Value(account.type.name),
          transactionCount: Value(account.transactionCount),
          isPrimary: Value(account.isPrimary),
        ),
      );
    });
  }

  @override
  Future<void> deleteAccount(String id) async {
    await (_database.delete(
      _database.accountEntries,
    )..where((AccountEntries tbl) => tbl.id.equals(id))).go();
  }

  Account _fromEntry(AccountEntry entry) {
    return Account(
      id: entry.id,
      name: entry.name,
      subtitle: entry.subtitle,
      color: Color(entry.color),
      balance: entry.balance,
      currency: Currency.values.byName(entry.currency),
      type: AccountType.values.byName(entry.type),
      transactionCount: entry.transactionCount,
      isPrimary: entry.isPrimary,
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
      color: Color(0xFF2563EB),
      balance: 8950,
      currency: Currency.lkr,
      transactionCount: 1,
    ),
    Account(
      id: 'acc_sampath',
      name: 'Sampath Bank',
      subtitle: 'Vishwa Everyday •••• 9014',
      color: Color(0xFFD97706),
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
      color: Color(0xFFEA580C),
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
  Future<void> updateAccount(Account account) async {
    if (account.isPrimary) {
      for (int i = 0; i < _accounts.length; i++) {
        if (_accounts[i].isPrimary && _accounts[i].id != account.id) {
          _accounts[i] = _accounts[i].copyWith(isPrimary: false);
        }
      }
    }
    final int index = _accounts.indexWhere(
      (Account existing) => existing.id == account.id,
    );
    if (index != -1) {
      _accounts[index] = account;
    }
  }

  @override
  Future<void> deleteAccount(String id) async {
    _accounts.removeWhere((Account account) => account.id == id);
  }
}
