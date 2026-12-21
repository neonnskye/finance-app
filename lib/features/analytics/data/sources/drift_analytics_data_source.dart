import 'package:drift/drift.dart';

import '../../../../data/database/app_database.dart';
import '../../../../domain/models/transaction_record.dart';
import '../../domain/analytics_constants.dart';
import '../models/account_model.dart';
import '../models/category_model.dart';
import '../models/expense_entry.dart';
import '../models/goal_model.dart';
import '../models/income_entry.dart';
import 'analytics_data_source.dart';

/// Drift/SQLite implementation of [AnalyticsDataSource] backed by the shared
/// [AppDatabase] tables (`transaction_entries`, `category_entries`,
/// `account_entries`).
///
/// All monetary values remain exact integer minor units (`amountMinor`).
/// Internal account transfers (`category == 'transfers'`) are excluded from
/// both income and expense analytics.
class DriftAnalyticsDataSource implements AnalyticsDataSource {
  /// Creates a [DriftAnalyticsDataSource] reading from [database].
  const DriftAnalyticsDataSource({required this.database});

  final AppDatabase database;

  static const String _transfersCategoryId =
      AnalyticsConstants.transfersCategoryId;

  @override
  Future<List<IncomeEntry>> getIncome(DateTime fromUtc, DateTime toUtc) async {
    final int fromMs = fromUtc.toUtc().millisecondsSinceEpoch;
    final int toMs = toUtc.toUtc().millisecondsSinceEpoch;

    final List<CategoryEntry> categoryRows = await database
        .select(database.categoryEntries)
        .get();
    final Map<String, String> categoryNameById = <String, String>{
      for (final CategoryEntry c in categoryRows)
        c.id: c.name.trim().toLowerCase(),
    };

    final SimpleSelectStatement<$TransactionEntriesTable, TransactionEntry>
    query = database.select(database.transactionEntries)
      ..where(
        (TransactionEntries tbl) =>
            tbl.transactionType.equals(TransactionDirection.credit.dbValue) &
            tbl.category.equals(_transfersCategoryId).not() &
            tbl.occurredAt.isBiggerOrEqualValue(fromMs) &
            tbl.occurredAt.isSmallerThanValue(toMs),
      )
      ..orderBy([
        (TransactionEntries tbl) => OrderingTerm.asc(tbl.occurredAt),
        (TransactionEntries tbl) => OrderingTerm.asc(tbl.createdAt),
      ]);

    final List<TransactionEntry> rows = await query.get();
    return rows
        .map((TransactionEntry row) {
          final String rawCategory = row.category.trim();
          final String resolvedMethod =
              categoryNameById[rawCategory] ??
              (rawCategory.isEmpty ? 'other' : rawCategory.toLowerCase());
          final String trimmedDescription = row.description.trim();
          return IncomeEntry(
            id: row.id,
            accountId: row.accountId,
            method: resolvedMethod,
            amount: row.amountMinor,
            receivedAt: DateTime.fromMillisecondsSinceEpoch(
              row.occurredAt,
              isUtc: true,
            ),
            note: trimmedDescription.isEmpty ? null : trimmedDescription,
          );
        })
        .toList(growable: false);
  }

  @override
  Future<List<ExpenseEntry>> getExpenses(
    DateTime fromUtc,
    DateTime toUtc,
  ) async {
    final int fromMs = fromUtc.toUtc().millisecondsSinceEpoch;
    final int toMs = toUtc.toUtc().millisecondsSinceEpoch;

    final SimpleSelectStatement<$TransactionEntriesTable, TransactionEntry>
    query = database.select(database.transactionEntries)
      ..where(
        (TransactionEntries tbl) =>
            tbl.transactionType.equals(TransactionDirection.debit.dbValue) &
            tbl.category.equals(_transfersCategoryId).not() &
            tbl.occurredAt.isBiggerOrEqualValue(fromMs) &
            tbl.occurredAt.isSmallerThanValue(toMs),
      )
      ..orderBy([
        (TransactionEntries tbl) => OrderingTerm.asc(tbl.occurredAt),
        (TransactionEntries tbl) => OrderingTerm.asc(tbl.createdAt),
      ]);

    final List<TransactionEntry> rows = await query.get();
    return rows
        .map((TransactionEntry row) {
          final String trimmedDescription = row.description.trim();
          final String trimmedBank = row.bankName.trim();
          final String merchant = trimmedDescription.isNotEmpty
              ? trimmedDescription
              : (trimmedBank.isNotEmpty ? trimmedBank : 'Expense');
          return ExpenseEntry(
            id: row.id,
            accountId: row.accountId,
            categoryId: row.category.trim(),
            merchant: merchant,
            amount: row.amountMinor,
            spentAt: DateTime.fromMillisecondsSinceEpoch(
              row.occurredAt,
              isUtc: true,
            ),
            note: trimmedBank.isEmpty ? null : trimmedBank,
          );
        })
        .toList(growable: false);
  }

  @override
  Future<List<GoalModel>> getGoals() async {
    // Goals persistence table is not yet present in AppDatabase; return an
    // empty list so Goal Savings Analytics renders its clean empty state until
    // the Goals module adds its Drift table.
    return const <GoalModel>[];
  }

  @override
  Future<List<CategoryModel>> getCategories() async {
    final List<CategoryEntry> rows =
        await (database.select(database.categoryEntries)..orderBy([
              (CategoryEntries tbl) => OrderingTerm.asc(tbl.sortOrder),
              (CategoryEntries tbl) => OrderingTerm.asc(tbl.name),
            ]))
            .get();
    return rows
        .map((CategoryEntry row) {
          final String trimmedHex = row.colorHex.trim();
          final String? fallbackIconHex = row.iconColorHex?.trim();
          final String? resolvedHex = trimmedHex.isNotEmpty
              ? trimmedHex
              : (fallbackIconHex != null && fallbackIconHex.isNotEmpty
                    ? fallbackIconHex
                    : null);
          return CategoryModel(
            id: row.id,
            name: row.name.trim().toLowerCase(),
            colorHex: resolvedHex,
          );
        })
        .toList(growable: false);
  }

  @override
  Future<List<AccountModel>> getAccounts() async {
    final List<AccountEntry> rows =
        await (database.select(database.accountEntries)..orderBy([
              (AccountEntries tbl) => OrderingTerm.asc(tbl.createdAt),
            ]))
            .get();
    return rows.map(_accountFromRow).toList(growable: false);
  }

  /// Reactive stream of accounts from `account_entries` so Analytics screens
  /// automatically reflect accounts added, edited, or removed in the Accounts
  /// module without modifying the Accounts module.
  Stream<List<AccountModel>> watchAccounts() {
    return (database.select(database.accountEntries)
          ..orderBy([(AccountEntries tbl) => OrderingTerm.asc(tbl.createdAt)]))
        .watch()
        .map(
          (List<AccountEntry> rows) =>
              rows.map(_accountFromRow).toList(growable: false),
        );
  }

  static AccountModel _accountFromRow(AccountEntry row) {
    final String normalizedCurrency = row.currency.trim().toUpperCase();
    return AccountModel(
      id: row.id,
      name: row.name,
      type: row.type,
      currencyCode: normalizedCurrency.isEmpty ? null : normalizedCurrency,
      isPrimary: row.isPrimary,
    );
  }

  @override
  Future<DateTime?> getLatestTransactionDateUtc() async {
    final SimpleSelectStatement<$TransactionEntriesTable, TransactionEntry>
    query = database.select(database.transactionEntries)
      ..where(
        (TransactionEntries tbl) =>
            tbl.category.equals(_transfersCategoryId).not(),
      )
      ..orderBy([(TransactionEntries tbl) => OrderingTerm.desc(tbl.occurredAt)])
      ..limit(1);
    final TransactionEntry? latest = await query.getSingleOrNull();
    if (latest == null) {
      return null;
    }
    return DateTime.fromMillisecondsSinceEpoch(latest.occurredAt, isUtc: true);
  }
}
