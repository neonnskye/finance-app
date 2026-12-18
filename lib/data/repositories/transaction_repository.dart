import 'package:drift/drift.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/models/account.dart';
import '../../domain/models/currency.dart';
import '../../domain/models/dashboard_transaction.dart';
import '../../domain/models/expense_input.dart';
import '../database/app_database.dart';
import '../database/default_categories.dart';
import 'account_repository.dart';
import 'category_repository.dart';

abstract interface class TransactionRepository {
  Future<List<DashboardTransaction>> getTransactions();
  Future<void> addExpense(NewExpenseData expense);
  Future<void> deleteTransaction(String id);
}

class DriftTransactionRepository implements TransactionRepository {
  DriftTransactionRepository({required this._database});

  final AppDatabase _database;

  @override
  Future<List<DashboardTransaction>> getTransactions() async {
    final List<TransactionEntry> rows =
        await (_database.select(_database.transactionEntries)..orderBy([
              (TransactionEntries tbl) => OrderingTerm.desc(tbl.createdAt),
            ]))
            .get();
    final List<CategoryEntry> categoryRows = await _database
        .select(_database.categoryEntries)
        .get();
    final Map<String, TransactionCategory> categoriesById = {
      for (final CategoryEntry row in categoryRows)
        row.id: DriftCategoryRepository.fromEntry(row),
    };
    return rows
        .map(
          (TransactionEntry row) =>
              _fromEntry(row, categoriesById[row.category]),
        )
        .toList(growable: false);
  }

  @override
  Future<void> addExpense(NewExpenseData expense) async {
    await _database.transaction(() async {
      final AccountEntry? account =
          await (_database.select(_database.accountEntries)..where(
                (AccountEntries tbl) => tbl.id.equals(expense.accountId),
              ))
              .getSingleOrNull();

      if (account == null) {
        throw StateError(
          'Target account "${expense.accountId}" does not exist.',
        );
      }

      final Currency accountCurrency = Currency.values.byName(account.currency);
      if (accountCurrency != expense.currency) {
        throw CurrencyMismatchException(
          accountCurrency: accountCurrency,
          transactionCurrency: expense.currency,
        );
      }

      final String id = 'tx_${DateTime.now().microsecondsSinceEpoch}';

      await _database
          .into(_database.transactionEntries)
          .insert(
            TransactionEntriesCompanion.insert(
              id: id,
              merchant: expense.merchant,
              amount: expense.amountCents,
              currency: accountCurrency.name,
              category: expense.category.id,
              accountId: expense.accountId,
              type: Value(expense.type.name),
              createdAt: expense.createdAt.millisecondsSinceEpoch,
            ),
          );

      final int deltaCents = expense.type == TransactionType.income
          ? expense.amountCents
          : -expense.amountCents;

      await (_database.update(
        _database.accountEntries,
      )..where((AccountEntries tbl) => tbl.id.equals(expense.accountId))).write(
        AccountEntriesCompanion(
          balance: Value(account.balance + deltaCents),
          transactionCount: Value(account.transactionCount + 1),
        ),
      );
    });
  }

  @override
  Future<void> deleteTransaction(String id) async {
    await _database.transaction(() async {
      final TransactionEntry? tx =
          await (_database.select(_database.transactionEntries)
                ..where((TransactionEntries tbl) => tbl.id.equals(id)))
              .getSingleOrNull();

      if (tx == null) return;

      await (_database.delete(
        _database.transactionEntries,
      )..where((TransactionEntries tbl) => tbl.id.equals(id))).go();

      final AccountEntry? account =
          await (_database.select(_database.accountEntries)
                ..where((AccountEntries tbl) => tbl.id.equals(tx.accountId)))
              .getSingleOrNull();

      if (account != null) {
        final int deltaCents = tx.type == 'expense' ? tx.amount : -tx.amount;
        await (_database.update(
          _database.accountEntries,
        )..where((AccountEntries tbl) => tbl.id.equals(tx.accountId))).write(
          AccountEntriesCompanion(
            balance: Value(account.balance + deltaCents),
            transactionCount: Value(
              (account.transactionCount - 1).clamp(0, 1 << 30),
            ),
          ),
        );
      }
    });
  }

  DashboardTransaction _fromEntry(
    TransactionEntry entry,
    TransactionCategory? resolvedCategory,
  ) {
    final TransactionType txType = TransactionType.values.byName(entry.type);
    final TransactionCategory category =
        resolvedCategory ?? _fallbackCategory(entry.category, txType);
    final DateTime created = DateTime.fromMillisecondsSinceEpoch(
      entry.createdAt,
    );
    final String firstWord = entry.merchant.trim().split(RegExp(r'\s+')).first;

    return DashboardTransaction(
      id: entry.id,
      merchant: entry.merchant,
      timestampLabel: _formatTimestamp(created),
      amountCents: entry.amount,
      cashbackCents: txType == TransactionType.expense
          ? (entry.amount * 0.01).round()
          : 0,
      currency: Currency.values.byName(entry.currency),
      category: category,
      badgeColor: category.badgeBackground,
      badgeLabel: firstWord.isEmpty ? category.label : firstWord,
      accountId: entry.accountId,
      type: txType,
    );
  }

  TransactionCategory _fallbackCategory(String id, TransactionType txType) {
    final String trimmed = id.trim();
    final String displayName = trimmed.isEmpty
        ? 'Other'
        : '${trimmed[0].toUpperCase()}${trimmed.substring(1)}';
    return TransactionCategory(
      id: id,
      name: displayName,
      iconName: 'category',
      colorHex: '#64748B',
      badgeBackgroundHex: '#E2E8F0',
      iconColorHex: '#334155',
      type: txType,
    );
  }

  String _formatTimestamp(DateTime dt) {
    final DateTime now = DateTime.now();
    final DateTime today = DateTime(now.year, now.month, now.day);
    final DateTime dateOnly = DateTime(dt.year, dt.month, dt.day);

    final int hour12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final String minute = dt.minute.toString().padLeft(2, '0');
    final String period = dt.hour >= 12 ? 'PM' : 'AM';
    final String timeStr = '$hour12:$minute $period';

    if (dateOnly == today) {
      return timeStr;
    }
    if (dateOnly == today.subtract(const Duration(days: 1))) {
      return 'Yesterday, $timeStr';
    }
    return '${dt.month}/${dt.day}, $timeStr';
  }
}

class InMemoryTransactionRepository implements TransactionRepository {
  InMemoryTransactionRepository({
    List<DashboardTransaction>? initialTransactions,
    this._accountRepository,
  }) : _transactions = List<DashboardTransaction>.of(
         initialTransactions ?? _defaultTransactions,
       );

  final AccountRepository? _accountRepository;

  static TransactionCategory _seedById(String id) =>
      defaultSeedCategories.firstWhere((TransactionCategory c) => c.id == id);

  static final List<DashboardTransaction> _defaultTransactions = [
    DashboardTransaction(
      id: 'tx_keells',
      merchant: 'Keells Super',
      timestampLabel: '9:10 AM',
      amountCents: 690000,
      cashbackCents: 6900,
      currency: Currency.lkr,
      category: _seedById('groceries'),
      badgeColor: const Color(0xFF43A047),
      badgeLabel: 'Keells',
      accountId: 'acc_commercial',
    ),
    DashboardTransaction(
      id: 'tx_pizzahut',
      merchant: 'Pizza Hut Sri Lanka',
      timestampLabel: '8:20 PM',
      amountCents: 315000,
      cashbackCents: 3100,
      currency: Currency.lkr,
      category: _seedById('dining'),
      badgeColor: const Color(0xFFD32F2F),
      badgeLabel: 'Pizza',
      accountId: 'acc_sampath',
    ),
    DashboardTransaction(
      id: 'tx_dialog',
      merchant: 'Dialog Axiata',
      timestampLabel: 'Yesterday, 6:45 PM',
      amountCents: 345000,
      cashbackCents: 3500,
      currency: Currency.lkr,
      category: _seedById('bills'),
      badgeColor: const Color(0xFFFFFFFF),
      badgeLabel: 'Dialog',
      accountId: 'acc_cash',
      highlightCashback: true,
    ),
  ];

  final List<DashboardTransaction> _transactions;

  @override
  Future<List<DashboardTransaction>> getTransactions() async =>
      List.unmodifiable(_transactions);

  @override
  Future<void> addExpense(NewExpenseData expense) async {
    if (_accountRepository != null) {
      final List<Account> accounts = await _accountRepository.getAccounts();
      final Account? account = accounts.cast<Account?>().firstWhere(
        (Account? a) => a?.id == expense.accountId,
        orElse: () => null,
      );
      if (account == null) {
        throw StateError(
          'Target account "${expense.accountId}" does not exist.',
        );
      }
      if (account.currency != expense.currency) {
        throw CurrencyMismatchException(
          accountCurrency: account.currency,
          transactionCurrency: expense.currency,
        );
      }
    }
    final String firstWord = expense.merchant
        .trim()
        .split(RegExp(r'\s+'))
        .first;
    _transactions.insert(
      0,
      DashboardTransaction(
        id: 'tx_${DateTime.now().microsecondsSinceEpoch}',
        merchant: expense.merchant,
        timestampLabel: 'Just now',
        amountCents: expense.amountCents,
        cashbackCents: expense.type == TransactionType.expense
            ? (expense.amountCents * 0.01).round()
            : 0,
        currency: expense.currency,
        category: expense.category,
        badgeColor: expense.category.badgeBackground,
        badgeLabel: firstWord.isEmpty ? expense.category.label : firstWord,
        accountId: expense.accountId,
        type: expense.type,
      ),
    );
  }

  @override
  Future<void> deleteTransaction(String id) async {
    _transactions.removeWhere((DashboardTransaction tx) => tx.id == id);
  }
}
