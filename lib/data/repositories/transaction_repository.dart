import 'package:drift/drift.dart';

import '../../domain/models/account.dart';
import '../../domain/models/currency.dart';
import '../../domain/models/dashboard_transaction.dart';
import '../../domain/models/pending_sms_transaction.dart';
import '../../domain/models/sms_parsing_provenance.dart';
import '../../domain/models/transaction_record.dart';
import '../database/app_database.dart';
import 'account_repository.dart';
import 'pending_sms_repository.dart';

/// Persistence contract for permanent Dhare ledger transactions and atomic
/// account balance mutations.
abstract interface class TransactionRepository {
  /// Returns recorded transactions ordered newest-first.
  Future<List<TransactionRecord>> getTransactions({
    String? accountId,
    int? limit,
  });

  /// Returns a recorded transaction by [id], or `null` if absent.
  Future<TransactionRecord?> getById(String id);

  /// Atomically inserts [record] and updates the linked account's
  /// `balance_minor`, synchronized `balance` mirror, and `transactionCount`.
  Future<void> recordTransaction(TransactionRecord record);

  /// Atomically transitions a `'pending'` SMS row to [targetStatus], inserts
  /// [record], and updates the linked account's balance and transaction count.
  ///
  /// Returns `true` if committed, or `false` if the pending row was no longer
  /// `'pending'` (idempotent conflict guard).
  Future<bool> commitPendingSmsTransaction({
    required String pendingSmsId,
    required PendingSmsStatus targetStatus,
    required TransactionRecord record,
  });

  /// Atomically updates an existing transaction, reversing any prior balance
  /// delta on the old account and applying the new delta on the target account.
  Future<void> updateTransaction(TransactionRecord updated);

  /// Atomically deletes the transaction with [id] and reverses its balance
  /// delta on the linked account.
  Future<void> deleteTransaction(String id);

  /// Atomically records an explicit user-confirmed balance reconciliation
  /// adjustment against [accountId] to reach [targetBalanceMinor].
  ///
  /// Returns the created [TransactionRecord], or `null` if the account balance
  /// already equals [targetBalanceMinor].
  Future<TransactionRecord?> recordBalanceReconciliation({
    required String accountId,
    required int targetBalanceMinor,
    required String description,
    required DateTime occurredAt,
    required String transactionId,
  });
}

/// Drift/SQLite implementation of [TransactionRepository].
class DriftTransactionRepository implements TransactionRepository {
  /// Creates a [DriftTransactionRepository].
  DriftTransactionRepository({required this._database});

  final AppDatabase _database;

  @override
  Future<List<TransactionRecord>> getTransactions({
    String? accountId,
    int? limit,
  }) async {
    final SimpleSelectStatement<$TransactionEntriesTable, TransactionEntry>
    query = _database.select(_database.transactionEntries);
    if (accountId != null) {
      query.where((TransactionEntries tbl) => tbl.accountId.equals(accountId));
    }
    query.orderBy([
      (TransactionEntries tbl) => OrderingTerm.desc(tbl.occurredAt),
      (TransactionEntries tbl) => OrderingTerm.desc(tbl.createdAt),
    ]);
    if (limit != null) {
      query.limit(limit);
    }
    final List<TransactionEntry> rows = await query.get();
    return rows.map(_fromEntry).toList(growable: false);
  }

  @override
  Future<TransactionRecord?> getById(String id) async {
    final TransactionEntry? row = await (_database.select(
      _database.transactionEntries,
    )..where((TransactionEntries tbl) => tbl.id.equals(id))).getSingleOrNull();
    return row == null ? null : _fromEntry(row);
  }

  @override
  Future<void> recordTransaction(TransactionRecord record) async {
    await _database.transaction(() async {
      await _insertAndAdjustAccount(record);
    });
  }

  @override
  Future<bool> commitPendingSmsTransaction({
    required String pendingSmsId,
    required PendingSmsStatus targetStatus,
    required TransactionRecord record,
  }) async {
    if (targetStatus == PendingSmsStatus.pending ||
        targetStatus == PendingSmsStatus.dismissed) {
      throw ArgumentError.value(
        targetStatus,
        'targetStatus',
        'targetStatus must be accepted, confirmed, or autoRecorded',
      );
    }

    return _database.transaction(() async {
      final PendingSmsTransactionEntry? existingPending =
          await (_database.select(_database.pendingSmsTransactions)..where(
                (PendingSmsTransactions tbl) =>
                    tbl.id.equals(pendingSmsId) &
                    tbl.status.equals(PendingSmsStatus.pending.dbValue),
              ))
              .getSingleOrNull();
      if (existingPending == null) {
        return false;
      }

      if (_isAutomatedAcceptanceOrAutoSync(
        targetStatus: targetStatus,
        source: record.source,
      )) {
        if (_isDisallowedAutomatedProvenance(
          rawDbParsingSource: existingPending.parsingSource,
          pendingTemplateId: existingPending.templateId,
          recordParsingSource: record.parsingSource,
          recordTemplateId: record.templateId,
        )) {
          return false;
        }
      }

      final int transitioned =
          await (_database.update(_database.pendingSmsTransactions)..where(
                (PendingSmsTransactions tbl) =>
                    tbl.id.equals(pendingSmsId) &
                    tbl.status.equals(PendingSmsStatus.pending.dbValue),
              ))
              .write(
                PendingSmsTransactionsCompanion(
                  status: Value(targetStatus.dbValue),
                  resolvedAt: Value(record.createdAt.millisecondsSinceEpoch),
                ),
              );

      if (transitioned != 1) {
        return false;
      }

      await _insertAndAdjustAccount(record);
      return true;
    });
  }

  static bool _isAutomatedAcceptanceOrAutoSync({
    required PendingSmsStatus targetStatus,
    required TransactionSource source,
  }) {
    return targetStatus == PendingSmsStatus.autoRecorded ||
        targetStatus == PendingSmsStatus.accepted ||
        source == TransactionSource.smsAuto ||
        source == TransactionSource.smsAccept;
  }

  static bool _isDisallowedAutomatedProvenance({
    required String? rawDbParsingSource,
    required String? pendingTemplateId,
    required SmsParsingSource? recordParsingSource,
    required String? recordTemplateId,
  }) {
    if (SmsParsingSource.hasCloudLlmTemplateMarker(pendingTemplateId) ||
        SmsParsingSource.hasCloudLlmTemplateMarker(recordTemplateId)) {
      return true;
    }
    if (recordParsingSource != null &&
        !recordParsingSource.isEligibleForQuickAccept) {
      return true;
    }
    if (rawDbParsingSource != null && rawDbParsingSource.trim().isNotEmpty) {
      final SmsParsingSource? parsed = SmsParsingSource.tryFromDbValue(
        rawDbParsingSource,
      );
      if (parsed == null || !parsed.isEligibleForQuickAccept) {
        return true;
      }
    }
    return false;
  }

  @override
  Future<void> updateTransaction(TransactionRecord updated) async {
    await _database.transaction(() async {
      final TransactionEntry? existingRow =
          await (_database.select(_database.transactionEntries)
                ..where((TransactionEntries tbl) => tbl.id.equals(updated.id)))
              .getSingleOrNull();
      if (existingRow == null) {
        throw StateError('Transaction "${updated.id}" does not exist.');
      }
      final TransactionRecord existing = _fromEntry(existingRow);

      await _applyAccountDelta(
        accountId: existing.accountId,
        expectedCurrencyCode: existing.currency,
        balanceDeltaMinor: -existing.signedBalanceDeltaMinor,
        countDelta: -1,
      );
      await _applyAccountDelta(
        accountId: updated.accountId,
        expectedCurrencyCode: updated.currency,
        balanceDeltaMinor: updated.signedBalanceDeltaMinor,
        countDelta: 1,
      );

      await (_database.update(_database.transactionEntries)
            ..where((TransactionEntries tbl) => tbl.id.equals(updated.id)))
          .write(_toCompanion(updated));
    });
  }

  @override
  Future<void> deleteTransaction(String id) async {
    await _database.transaction(() async {
      final TransactionEntry? existingRow =
          await (_database.select(_database.transactionEntries)
                ..where((TransactionEntries tbl) => tbl.id.equals(id)))
              .getSingleOrNull();
      if (existingRow == null) {
        return;
      }
      final TransactionRecord existing = _fromEntry(existingRow);

      await (_database.delete(
        _database.transactionEntries,
      )..where((TransactionEntries tbl) => tbl.id.equals(id))).go();

      await _applyAccountDelta(
        accountId: existing.accountId,
        expectedCurrencyCode: existing.currency,
        balanceDeltaMinor: -existing.signedBalanceDeltaMinor,
        countDelta: -1,
      );
    });
  }

  @override
  Future<TransactionRecord?> recordBalanceReconciliation({
    required String accountId,
    required int targetBalanceMinor,
    required String description,
    required DateTime occurredAt,
    required String transactionId,
  }) async {
    return _database.transaction(() async {
      final AccountEntry? account =
          await (_database.select(_database.accountEntries)
                ..where((AccountEntries tbl) => tbl.id.equals(accountId)))
              .getSingleOrNull();
      if (account == null) {
        throw StateError('Account "$accountId" does not exist.');
      }

      final int deltaMinor = targetBalanceMinor - account.balanceMinor;
      if (deltaMinor == 0) {
        return null;
      }

      final Currency currency = Currency.values.byName(account.currency);
      final TransactionRecord adjustment = TransactionRecord(
        id: transactionId,
        accountId: accountId,
        transactionType: deltaMinor > 0
            ? TransactionDirection.credit
            : TransactionDirection.debit,
        amountMinor: deltaMinor.abs(),
        currency: currency.code,
        bankName: account.name,
        description: description,
        category: TransactionCategory.bills,
        occurredAt: occurredAt,
        source: TransactionSource.manual,
        createdAt: occurredAt,
        updatedAt: occurredAt,
      );

      await _insertAndAdjustAccount(adjustment);
      return adjustment;
    });
  }

  Future<void> _insertAndAdjustAccount(TransactionRecord record) async {
    await _database
        .into(_database.transactionEntries)
        .insert(_toCompanion(record));
    await _applyAccountDelta(
      accountId: record.accountId,
      expectedCurrencyCode: record.currency,
      balanceDeltaMinor: record.signedBalanceDeltaMinor,
      countDelta: 1,
    );
  }

  Future<void> _applyAccountDelta({
    required String accountId,
    required String expectedCurrencyCode,
    required int balanceDeltaMinor,
    required int countDelta,
  }) async {
    final AccountEntry? account =
        await (_database.select(_database.accountEntries)
              ..where((AccountEntries tbl) => tbl.id.equals(accountId)))
            .getSingleOrNull();
    if (account == null) {
      throw StateError('Account "$accountId" does not exist.');
    }

    final Currency accountCurrency = Currency.values.byName(account.currency);
    if (accountCurrency.code != expectedCurrencyCode.trim().toUpperCase()) {
      throw ArgumentError(
        'Currency mismatch: transaction is $expectedCurrencyCode but account '
        '"${account.name}" is ${accountCurrency.code}.',
      );
    }

    final int nextBalanceMinor = account.balanceMinor + balanceDeltaMinor;
    final double nextMirrorBalance = accountCurrency.toMajorDouble(
      nextBalanceMinor,
    );
    final int nextCount = (account.transactionCount + countDelta).clamp(
      0,
      1 << 30,
    );

    await (_database.update(
      _database.accountEntries,
    )..where((AccountEntries tbl) => tbl.id.equals(accountId))).write(
      AccountEntriesCompanion(
        balanceMinor: Value(nextBalanceMinor),
        balance: Value(nextMirrorBalance),
        transactionCount: Value(nextCount),
      ),
    );
  }

  TransactionEntriesCompanion _toCompanion(TransactionRecord record) {
    return TransactionEntriesCompanion.insert(
      id: record.id,
      accountId: record.accountId,
      transactionType: record.transactionType.dbValue,
      amountMinor: record.amountMinor,
      currency: record.currency.trim().toUpperCase(),
      bankName: record.bankName,
      accountReference: Value(record.accountReference),
      availableBalanceMinor: Value(record.availableBalanceMinor),
      description: record.description,
      category: Value(record.effectiveCategoryId),
      occurredAt: record.occurredAt.millisecondsSinceEpoch,
      source: record.source.dbValue,
      pendingSmsId: Value(record.pendingSmsId),
      smsDedupKey: Value(record.smsDedupKey),
      parsingSource: Value(record.parsingSource?.dbValue),
      templateId: Value(record.templateId),
      templateVersion: Value(record.templateVersion),
      notificationReceivedAt: Value(
        record.notificationReceivedAt?.millisecondsSinceEpoch,
      ),
      createdAt: record.createdAt.millisecondsSinceEpoch,
      updatedAt: record.updatedAt.millisecondsSinceEpoch,
    );
  }

  TransactionRecord _fromEntry(TransactionEntry entry) {
    return TransactionRecord(
      id: entry.id,
      accountId: entry.accountId,
      transactionType: TransactionDirection.fromDbValue(entry.transactionType),
      amountMinor: entry.amountMinor,
      currency: entry.currency,
      bankName: entry.bankName,
      accountReference: entry.accountReference,
      availableBalanceMinor: entry.availableBalanceMinor,
      description: entry.description,
      category:
          TransactionCategory.values.asNameMap()[entry.category] ??
          TransactionCategory.bills,
      categoryId: entry.category,
      occurredAt: DateTime.fromMillisecondsSinceEpoch(entry.occurredAt),
      source: TransactionSource.fromDbValue(entry.source),
      pendingSmsId: entry.pendingSmsId,
      smsDedupKey: entry.smsDedupKey,
      parsingSource: SmsParsingSource.tryFromDbValue(entry.parsingSource),
      templateId: entry.templateId,
      templateVersion: entry.templateVersion,
      notificationReceivedAt: entry.notificationReceivedAt == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(entry.notificationReceivedAt!),
      createdAt: DateTime.fromMillisecondsSinceEpoch(entry.createdAt),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(entry.updatedAt),
    );
  }
}

/// In-memory [TransactionRepository] for unit tests.
class InMemoryTransactionRepository implements TransactionRepository {
  /// Creates an [InMemoryTransactionRepository].
  InMemoryTransactionRepository({
    required this.accountRepository,
    required this.pendingSmsRepository,
    List<TransactionRecord>? initialTransactions,
  }) : _transactions = List<TransactionRecord>.of(
         initialTransactions ?? const [],
       ) {
    pendingSmsRepository.attachTransactionsProvider(() => _transactions);
  }

  final InMemoryAccountRepository accountRepository;
  final InMemoryPendingSmsRepository pendingSmsRepository;
  final List<TransactionRecord> _transactions;

  @override
  Future<List<TransactionRecord>> getTransactions({
    String? accountId,
    int? limit,
  }) async {
    Iterable<TransactionRecord> items = accountId == null
        ? _transactions
        : _transactions.where(
            (TransactionRecord t) => t.accountId == accountId,
          );
    final List<TransactionRecord> sorted = items.toList(growable: false)
      ..sort(
        (TransactionRecord a, TransactionRecord b) =>
            b.occurredAt.compareTo(a.occurredAt),
      );
    if (limit != null && sorted.length > limit) {
      return List.unmodifiable(sorted.take(limit));
    }
    return List.unmodifiable(sorted);
  }

  @override
  Future<TransactionRecord?> getById(String id) async {
    for (final TransactionRecord tx in _transactions) {
      if (tx.id == id) {
        return tx;
      }
    }
    return null;
  }

  @override
  Future<void> recordTransaction(TransactionRecord record) async {
    _assertNoDuplicateKeys(record);
    _applyAccountDelta(
      accountId: record.accountId,
      expectedCurrencyCode: record.currency,
      balanceDeltaMinor: record.signedBalanceDeltaMinor,
      countDelta: 1,
    );
    _transactions.add(record);
  }

  @override
  Future<bool> commitPendingSmsTransaction({
    required String pendingSmsId,
    required PendingSmsStatus targetStatus,
    required TransactionRecord record,
  }) async {
    if (targetStatus == PendingSmsStatus.pending ||
        targetStatus == PendingSmsStatus.dismissed) {
      throw ArgumentError.value(targetStatus, 'targetStatus');
    }

    final int pendingIndex = pendingSmsRepository.rawItems.indexWhere(
      (PendingSmsTransaction p) =>
          p.id == pendingSmsId && p.status == PendingSmsStatus.pending,
    );
    if (pendingIndex < 0) {
      return false;
    }

    final PendingSmsTransaction existingPending =
        pendingSmsRepository.rawItems[pendingIndex];
    if (DriftTransactionRepository._isAutomatedAcceptanceOrAutoSync(
      targetStatus: targetStatus,
      source: record.source,
    )) {
      if (DriftTransactionRepository._isDisallowedAutomatedProvenance(
        rawDbParsingSource: existingPending.parsingSource?.dbValue,
        pendingTemplateId: existingPending.templateId,
        recordParsingSource: record.parsingSource,
        recordTemplateId: record.templateId,
      )) {
        return false;
      }
    }

    _assertNoDuplicateKeys(record);
    _applyAccountDelta(
      accountId: record.accountId,
      expectedCurrencyCode: record.currency,
      balanceDeltaMinor: record.signedBalanceDeltaMinor,
      countDelta: 1,
    );
    pendingSmsRepository.rawItems[pendingIndex] = pendingSmsRepository
        .rawItems[pendingIndex]
        .copyWith(status: targetStatus, resolvedAt: record.createdAt);
    _transactions.add(record);
    return true;
  }

  @override
  Future<void> updateTransaction(TransactionRecord updated) async {
    final int index = _transactions.indexWhere(
      (TransactionRecord t) => t.id == updated.id,
    );
    if (index < 0) {
      throw StateError('Transaction "${updated.id}" does not exist.');
    }
    final TransactionRecord existing = _transactions[index];
    _applyAccountDelta(
      accountId: existing.accountId,
      expectedCurrencyCode: existing.currency,
      balanceDeltaMinor: -existing.signedBalanceDeltaMinor,
      countDelta: -1,
    );
    _applyAccountDelta(
      accountId: updated.accountId,
      expectedCurrencyCode: updated.currency,
      balanceDeltaMinor: updated.signedBalanceDeltaMinor,
      countDelta: 1,
    );
    _transactions[index] = updated;
  }

  @override
  Future<void> deleteTransaction(String id) async {
    final int index = _transactions.indexWhere(
      (TransactionRecord t) => t.id == id,
    );
    if (index < 0) {
      return;
    }
    final TransactionRecord existing = _transactions[index];
    _applyAccountDelta(
      accountId: existing.accountId,
      expectedCurrencyCode: existing.currency,
      balanceDeltaMinor: -existing.signedBalanceDeltaMinor,
      countDelta: -1,
    );
    _transactions.removeAt(index);
  }

  @override
  Future<TransactionRecord?> recordBalanceReconciliation({
    required String accountId,
    required int targetBalanceMinor,
    required String description,
    required DateTime occurredAt,
    required String transactionId,
  }) async {
    final Account? account = await accountRepository.getAccountById(accountId);
    if (account == null) {
      throw StateError('Account "$accountId" does not exist.');
    }
    final int deltaMinor = targetBalanceMinor - account.balanceMinor;
    if (deltaMinor == 0) {
      return null;
    }
    final TransactionRecord adjustment = TransactionRecord(
      id: transactionId,
      accountId: accountId,
      transactionType: deltaMinor > 0
          ? TransactionDirection.credit
          : TransactionDirection.debit,
      amountMinor: deltaMinor.abs(),
      currency: account.currency.code,
      bankName: account.name,
      description: description,
      category: TransactionCategory.bills,
      occurredAt: occurredAt,
      source: TransactionSource.manual,
      createdAt: occurredAt,
      updatedAt: occurredAt,
    );
    await recordTransaction(adjustment);
    return adjustment;
  }

  void _assertNoDuplicateKeys(TransactionRecord record) {
    final bool dup = _transactions.any(
      (TransactionRecord existing) =>
          existing.id == record.id ||
          (record.pendingSmsId != null &&
              existing.pendingSmsId == record.pendingSmsId) ||
          (record.smsDedupKey != null &&
              existing.smsDedupKey == record.smsDedupKey),
    );
    if (dup) {
      throw StateError('Duplicate transaction constraint violated.');
    }
  }

  void _applyAccountDelta({
    required String accountId,
    required String expectedCurrencyCode,
    required int balanceDeltaMinor,
    required int countDelta,
  }) {
    final List<Account> accounts = accountRepository.rawAccounts;
    final int index = accounts.indexWhere((Account a) => a.id == accountId);
    if (index < 0) {
      throw StateError('Account "$accountId" does not exist.');
    }
    final Account current = accounts[index];
    if (current.currency.code != expectedCurrencyCode.trim().toUpperCase()) {
      throw ArgumentError('Currency mismatch for account "$accountId".');
    }
    accounts[index] = current.copyWith(
      balanceMinor: current.balanceMinor + balanceDeltaMinor,
      transactionCount: (current.transactionCount + countDelta).clamp(
        0,
        1 << 30,
      ),
    );
  }
}
