import 'package:drift/drift.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/models/account.dart';
import '../../domain/models/currency.dart';
import '../database/app_database.dart';

/// Persistence contract for Dhare bank accounts and cash wallets.
abstract interface class AccountRepository {
  /// Loads all saved accounts ordered by creation timestamp.
  Future<List<Account>> getAccounts();

  /// Loads a single account by [id], or returns `null` if not found.
  Future<Account?> getAccountById(String id);

  /// Inserts or updates [account].
  Future<void> addAccount(Account account);

  /// Updates an existing [account].
  Future<void> updateAccount(Account account);

  /// Deletes the account with [id].
  Future<void> deleteAccount(String id);
}

/// Drift/SQLite implementation of [AccountRepository] using `balance_minor` as
/// the single source of truth while keeping legacy `balance` synchronized.
class DriftAccountRepository implements AccountRepository {
  /// Creates a [DriftAccountRepository].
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
  Future<Account?> getAccountById(String id) async {
    final AccountEntry? row = await (_database.select(
      _database.accountEntries,
    )..where((AccountEntries tbl) => tbl.id.equals(id))).getSingleOrNull();
    return row == null ? null : _fromEntry(row);
  }

  @override
  Future<void> addAccount(Account account) async {
    final int balanceMinor = account.balanceMinor;
    final double mirrorBalance = account.currency.toMajorDouble(balanceMinor);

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
              balance: mirrorBalance,
              balanceMinor: Value(balanceMinor),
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
    final int balanceMinor = account.balanceMinor;
    final double mirrorBalance = account.currency.toMajorDouble(balanceMinor);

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
          balance: Value(mirrorBalance),
          balanceMinor: Value(balanceMinor),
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
    final Currency currency = Currency.values.byName(entry.currency);
    return Account(
      id: entry.id,
      name: entry.name,
      subtitle: entry.subtitle,
      color: Color(entry.color),
      balanceMinor: entry.balanceMinor,
      currency: currency,
      type: AccountType.values.byName(entry.type),
      transactionCount: entry.transactionCount,
      isPrimary: entry.isPrimary,
    );
  }
}

/// In-memory [AccountRepository] for widget tests and previews.
class InMemoryAccountRepository implements AccountRepository {
  /// Creates an [InMemoryAccountRepository].
  InMemoryAccountRepository({List<Account>? initialAccounts})
    : _accounts = List<Account>.of(initialAccounts ?? _defaultAccounts);

  static const List<Account> _defaultAccounts = [
    Account(
      id: 'acc_commercial',
      name: 'Commercial Bank',
      subtitle: 'Savings •••• 4821',
      color: Color(0xFF2563EB),
      balanceMinor: 895000,
      currency: Currency.lkr,
      transactionCount: 1,
    ),
    Account(
      id: 'acc_sampath',
      name: 'Sampath Bank',
      subtitle: 'Vishwa Everyday •••• 9014',
      color: Color(0xFFD97706),
      balanceMinor: 240000,
      currency: Currency.lkr,
      transactionCount: 1,
      isPrimary: true,
    ),
    Account(
      id: 'acc_paypal',
      name: 'PayPal',
      subtitle: 'Digital Wallet',
      color: Color(0xFF2563EB),
      balanceMinor: 125050,
      currency: Currency.usd,
      transactionCount: 3,
    ),
    Account(
      id: 'acc_cash',
      name: 'Cash on Hand',
      subtitle: 'Physical Wallet (Daily)',
      color: Color(0xFFEA580C),
      balanceMinor: 186000,
      currency: Currency.lkr,
      type: AccountType.cash,
      transactionCount: 1,
    ),
  ];

  final List<Account> _accounts;

  /// Direct mutable list access for paired in-memory repositories in tests.
  List<Account> get rawAccounts => _accounts;

  @override
  Future<List<Account>> getAccounts() async => List.unmodifiable(_accounts);

  @override
  Future<Account?> getAccountById(String id) async {
    for (final Account account in _accounts) {
      if (account.id == id) {
        return account;
      }
    }
    return null;
  }

  @override
  Future<void> addAccount(Account account) async {
    final Account normalized = account.copyWith(
      balanceMinor: account.balanceMinor,
    );
    if (normalized.isPrimary) {
      for (int i = 0; i < _accounts.length; i++) {
        if (_accounts[i].isPrimary) {
          _accounts[i] = _accounts[i].copyWith(isPrimary: false);
        }
      }
    }
    final int existingIndex = _accounts.indexWhere(
      (Account existing) => existing.id == normalized.id,
    );
    if (existingIndex >= 0) {
      _accounts[existingIndex] = normalized;
    } else {
      _accounts.add(normalized);
    }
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
