import 'package:drift/drift.dart';

import '../../domain/models/currency.dart';
import '../../domain/models/dashboard_transaction.dart';
import '../../domain/models/expense_input.dart';
import '../database/app_database.dart';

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
    return rows.map(_fromEntry).toList(growable: false);
  }

  @override
  Future<void> addExpense(NewExpenseData expense) async {
    await _database.transaction(() async {
      final String id = 'tx_${DateTime.now().microsecondsSinceEpoch}';

      await _database
          .into(_database.transactionEntries)
          .insert(
        TransactionEntriesCompanion.insert(
          id: id,
          merchant: expense.merchant,
          amount: expense.amount,
          currency: expense.currency.name,
          category: expense.category.name,
          accountId: expense.accountId,
          type: const Value('expense'),
          createdAt: expense.createdAt.millisecondsSinceEpoch,
        ),
      );

      final AccountEntry? account =
      await (_database.select(_database.accountEntries)
        ..where(
              (AccountEntries tbl) => tbl.id.equals(expense.accountId),
        ))
          .getSingleOrNull();

      if (account != null) {
        await (_database.update(_database.accountEntries)
          ..where(
                (AccountEntries tbl) => tbl.id.equals(expense.accountId),
          ))
            .write(
          AccountEntriesCompanion(
            balance: Value(account.balance - expense.amount),
            transactionCount: Value(account.transactionCount + 1),
          ),
        );
      }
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
        final double delta = tx.type == 'expense' ? tx.amount : -tx.amount;
        await (_database.update(_database.accountEntries)
          ..where((AccountEntries tbl) => tbl.id.equals(tx.accountId)))
            .write(
          AccountEntriesCompanion(
            balance: Value(account.balance + delta),
            transactionCount: Value(
              (account.transactionCount - 1).clamp(0, 1 << 30),
            ),
          ),
        );
      }
    });
  }

  DashboardTransaction _fromEntry(TransactionEntry entry) {
    final TransactionCategory category = TransactionCategory.values.byName(
      entry.category,
    );
    final DateTime created = DateTime.fromMillisecondsSinceEpoch(
      entry.createdAt,
    );
    final String firstWord = entry.merchant.trim().split(RegExp(r'\s+')).first;

    return DashboardTransaction(
      id: entry.id,
      merchant: entry.merchant,
      timestampLabel: _formatTimestamp(created),
      amount: entry.amount,
      cashbackAmount: (entry.amount * 0.01).roundToDouble(),
      currency: Currency.values.byName(entry.currency),
      category: category,
      badgeColor: category.badgeBackground,
      badgeLabel: firstWord.isEmpty ? category.label : firstWord,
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