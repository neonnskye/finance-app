import 'dart:convert';

import 'package:drift/drift.dart';

import '../../domain/models/pending_sms_transaction.dart';
import '../../domain/models/sms_parsing_provenance.dart';
import '../../domain/models/transaction_record.dart';
import '../database/app_database.dart';

/// Persistence contract for parsed SMS transactions awaiting or resolved from
/// user review.
abstract interface class PendingSmsRepository {
  /// Returns pending transactions, optionally filtered by [status], newest
  /// first.
  Future<List<PendingSmsTransaction>> getPendingTransactions({
    PendingSmsStatus? status,
  });

  /// Returns a pending transaction by [id], or `null` if absent.
  Future<PendingSmsTransaction?> getById(String id);

  /// Inserts [pending] if no row exists with the same `exactFingerprint`.
  ///
  /// Returns `true` if inserted, or `false` if an exact-fingerprint duplicate
  /// already existed.
  Future<bool> insertIfAbsent(PendingSmsTransaction pending);

  /// Searches for a non-dismissed pending item or committed ledger transaction
  /// matching transaction properties within [window] of [occurredAt],
  /// excluding [excludeFingerprint].
  Future<PendingSmsTransaction?> findRecentSimilar({
    required String bankName,
    required String transactionType,
    required int amountMinor,
    required String currency,
    String? accountReference,
    String? matchedAccountId,
    required DateTime occurredAt,
    required String excludeFingerprint,
    Duration window = const Duration(minutes: 5),
  });

  /// Atomically marks a `'pending'` row as `'dismissed'`.
  ///
  /// Returns `true` if the row transitioned from `'pending'`, or `false` if it
  /// was missing or already resolved.
  Future<bool> markDismissed(String id, {DateTime? resolvedAt});

  /// Scrubs `raw_sms` to `null` for resolved rows whose `resolvedAt` is on or
  /// before [cutoff]. Returns the number of rows scrubbed.
  Future<int> scrubExpiredRawSms(DateTime cutoff);
}

/// Drift/SQLite implementation of [PendingSmsRepository].
class DriftPendingSmsRepository implements PendingSmsRepository {
  /// Creates a [DriftPendingSmsRepository].
  DriftPendingSmsRepository({required this._database});

  final AppDatabase _database;

  @override
  Future<List<PendingSmsTransaction>> getPendingTransactions({
    PendingSmsStatus? status,
  }) async {
    final SimpleSelectStatement<
      $PendingSmsTransactionsTable,
      PendingSmsTransactionEntry
    >
    query = _database.select(_database.pendingSmsTransactions);
    if (status != null) {
      query.where(
        (PendingSmsTransactions tbl) => tbl.status.equals(status.dbValue),
      );
    }
    query.orderBy([
      (PendingSmsTransactions tbl) => OrderingTerm.desc(tbl.occurredAt),
      (PendingSmsTransactions tbl) => OrderingTerm.desc(tbl.createdAt),
    ]);
    final List<PendingSmsTransactionEntry> rows = await query.get();
    return rows.map(_fromEntry).toList(growable: false);
  }

  @override
  Future<PendingSmsTransaction?> getById(String id) async {
    final PendingSmsTransactionEntry? row =
        await (_database.select(_database.pendingSmsTransactions)
              ..where((PendingSmsTransactions tbl) => tbl.id.equals(id)))
            .getSingleOrNull();
    return row == null ? null : _fromEntry(row);
  }

  @override
  Future<bool> insertIfAbsent(PendingSmsTransaction pending) async {
    return _database.transaction(() async {
      final PendingSmsTransactionEntry? existing =
          await (_database.select(_database.pendingSmsTransactions)..where(
                (PendingSmsTransactions tbl) =>
                    tbl.exactFingerprint.equals(pending.exactFingerprint) |
                    tbl.id.equals(pending.id),
              ))
              .getSingleOrNull();
      if (existing != null) {
        return false;
      }

      await _database
          .into(_database.pendingSmsTransactions)
          .insert(
            PendingSmsTransactionsCompanion.insert(
              id: pending.id,
              exactFingerprint: pending.exactFingerprint,
              notificationKey: pending.notificationKey,
              sender: pending.sender,
              bankFormat: pending.bankFormat,
              bankName: pending.bankName,
              transactionType: pending.transactionType,
              amountMinor: pending.amountMinor,
              currency: pending.currency.trim().toUpperCase(),
              accountReference: Value(pending.accountReference),
              availableBalanceMinor: Value(pending.availableBalanceMinor),
              description: pending.description,
              categoryName: Value(pending.categoryName),
              occurredAt: pending.occurredAt.millisecondsSinceEpoch,
              rawSms: Value(pending.rawSms),
              confidence: pending.confidence,
              validationErrorsJson: jsonEncode(pending.validationErrors),
              validationWarningsJson: jsonEncode(pending.validationWarnings),
              matchedAccountId: Value(pending.matchedAccountId),
              matchConfidence: pending.matchConfidence.dbValue,
              isPossibleDuplicate: Value(pending.isPossibleDuplicate),
              possibleDuplicateOfId: Value(pending.possibleDuplicateOfId),
              status: Value(pending.status.dbValue),
              parsingSource: Value(pending.parsingSource?.dbValue),
              templateId: Value(pending.templateId),
              templateVersion: Value(pending.templateVersion),
              notificationReceivedAt: Value(
                pending.notificationReceivedAt?.millisecondsSinceEpoch,
              ),
              createdAt: pending.createdAt.millisecondsSinceEpoch,
              resolvedAt: Value(pending.resolvedAt?.millisecondsSinceEpoch),
            ),
            mode: InsertMode.insertOrIgnore,
          );
      return true;
    });
  }

  @override
  Future<PendingSmsTransaction?> findRecentSimilar({
    required String bankName,
    required String transactionType,
    required int amountMinor,
    required String currency,
    String? accountReference,
    String? matchedAccountId,
    required DateTime occurredAt,
    required String excludeFingerprint,
    Duration window = const Duration(minutes: 5),
  }) async {
    final int minTime = occurredAt.subtract(window).millisecondsSinceEpoch;
    final int maxTime = occurredAt.add(window).millisecondsSinceEpoch;
    final String normalizedCurrency = currency.trim().toUpperCase();

    final SimpleSelectStatement<
      $PendingSmsTransactionsTable,
      PendingSmsTransactionEntry
    >
    query = _database.select(_database.pendingSmsTransactions)
      ..where((PendingSmsTransactions tbl) {
        Expression<bool> predicate =
            tbl.bankName.equals(bankName) &
            tbl.transactionType.equals(transactionType) &
            tbl.amountMinor.equals(amountMinor) &
            tbl.currency.equals(normalizedCurrency) &
            tbl.occurredAt.isBetweenValues(minTime, maxTime) &
            tbl.exactFingerprint.equals(excludeFingerprint).not() &
            tbl.status.equals(PendingSmsStatus.dismissed.dbValue).not();
        if (accountReference == null) {
          predicate = predicate & tbl.accountReference.isNull();
        } else {
          predicate = predicate & tbl.accountReference.equals(accountReference);
        }
        return predicate;
      })
      ..orderBy([
        (PendingSmsTransactions tbl) => OrderingTerm.desc(tbl.occurredAt),
      ])
      ..limit(1);

    final PendingSmsTransactionEntry? match = await query.getSingleOrNull();
    if (match != null) {
      return _fromEntry(match);
    }

    final String trimmedAccountId = matchedAccountId?.trim() ?? '';
    final SimpleSelectStatement<$TransactionEntriesTable, TransactionEntry>
    ledgerQuery = _database.select(_database.transactionEntries)
      ..where((TransactionEntries tbl) {
        Expression<bool> predicate =
            tbl.transactionType.equals(transactionType) &
            tbl.amountMinor.equals(amountMinor) &
            tbl.currency.equals(normalizedCurrency) &
            tbl.occurredAt.isBetweenValues(minTime, maxTime) &
            (tbl.smsDedupKey.isNull() |
                tbl.smsDedupKey.equals(excludeFingerprint).not());
        if (trimmedAccountId.isNotEmpty) {
          predicate = predicate & tbl.accountId.equals(trimmedAccountId);
        } else {
          predicate = predicate & tbl.bankName.equals(bankName);
          if (accountReference != null) {
            predicate =
                predicate &
                (tbl.accountReference.isNull() |
                    tbl.accountReference.equals(accountReference));
          }
        }
        return predicate;
      })
      ..orderBy([(TransactionEntries tbl) => OrderingTerm.desc(tbl.occurredAt)])
      ..limit(1);

    final TransactionEntry? ledgerMatch = await ledgerQuery.getSingleOrNull();
    return ledgerMatch == null ? null : _fromTransactionEntry(ledgerMatch);
  }

  @override
  Future<bool> markDismissed(String id, {DateTime? resolvedAt}) async {
    final int resolvedMillis =
        (resolvedAt ?? DateTime.now()).millisecondsSinceEpoch;
    final int affected =
        await (_database.update(_database.pendingSmsTransactions)..where(
              (PendingSmsTransactions tbl) =>
                  tbl.id.equals(id) &
                  tbl.status.equals(PendingSmsStatus.pending.dbValue),
            ))
            .write(
              PendingSmsTransactionsCompanion(
                status: Value(PendingSmsStatus.dismissed.dbValue),
                resolvedAt: Value(resolvedMillis),
              ),
            );
    return affected == 1;
  }

  @override
  Future<int> scrubExpiredRawSms(DateTime cutoff) async {
    final int cutoffMillis = cutoff.millisecondsSinceEpoch;
    return (_database.update(_database.pendingSmsTransactions)..where(
          (PendingSmsTransactions tbl) =>
              tbl.status.equals(PendingSmsStatus.pending.dbValue).not() &
              tbl.resolvedAt.isNotNull() &
              tbl.resolvedAt.isSmallerOrEqualValue(cutoffMillis) &
              tbl.rawSms.isNotNull(),
        ))
        .write(const PendingSmsTransactionsCompanion(rawSms: Value(null)));
  }

  PendingSmsTransaction _fromEntry(PendingSmsTransactionEntry entry) {
    return PendingSmsTransaction(
      id: entry.id,
      exactFingerprint: entry.exactFingerprint,
      notificationKey: entry.notificationKey,
      sender: entry.sender,
      bankFormat: entry.bankFormat,
      bankName: entry.bankName,
      transactionType: entry.transactionType,
      amountMinor: entry.amountMinor,
      currency: entry.currency,
      accountReference: entry.accountReference,
      availableBalanceMinor: entry.availableBalanceMinor,
      description: entry.description,
      categoryName: entry.categoryName,
      occurredAt: DateTime.fromMillisecondsSinceEpoch(entry.occurredAt),
      rawSms: entry.rawSms,
      confidence: entry.confidence,
      validationErrors: _decodeStringList(entry.validationErrorsJson),
      validationWarnings: _decodeStringList(entry.validationWarningsJson),
      matchedAccountId: entry.matchedAccountId,
      matchConfidence: AccountMatchConfidence.fromDbValue(
        entry.matchConfidence,
      ),
      isPossibleDuplicate: entry.isPossibleDuplicate,
      possibleDuplicateOfId: entry.possibleDuplicateOfId,
      status: PendingSmsStatus.fromDbValue(entry.status),
      parsingSource: SmsParsingSource.tryFromDbValue(entry.parsingSource),
      templateId: entry.templateId,
      templateVersion: entry.templateVersion,
      notificationReceivedAt: entry.notificationReceivedAt == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(entry.notificationReceivedAt!),
      createdAt: DateTime.fromMillisecondsSinceEpoch(entry.createdAt),
      resolvedAt: entry.resolvedAt == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(entry.resolvedAt!),
    );
  }

  PendingSmsTransaction _fromTransactionEntry(TransactionEntry entry) {
    return PendingSmsTransaction(
      id: entry.id,
      exactFingerprint: entry.smsDedupKey ?? entry.id,
      notificationKey: '',
      sender: entry.bankName,
      bankFormat: '',
      bankName: entry.bankName,
      transactionType: entry.transactionType,
      amountMinor: entry.amountMinor,
      currency: entry.currency,
      accountReference: entry.accountReference,
      availableBalanceMinor: entry.availableBalanceMinor,
      description: entry.description,
      categoryName: entry.category,
      occurredAt: DateTime.fromMillisecondsSinceEpoch(entry.occurredAt),
      confidence: 1.0,
      matchedAccountId: entry.accountId,
      status: PendingSmsStatus.confirmed,
      parsingSource: SmsParsingSource.tryFromDbValue(entry.parsingSource),
      templateId: entry.templateId,
      templateVersion: entry.templateVersion,
      notificationReceivedAt: entry.notificationReceivedAt == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(entry.notificationReceivedAt!),
      createdAt: DateTime.fromMillisecondsSinceEpoch(entry.createdAt),
      resolvedAt: DateTime.fromMillisecondsSinceEpoch(entry.updatedAt),
    );
  }

  static List<String> _decodeStringList(String rawJson) {
    final Object? decoded = jsonDecode(rawJson);
    if (decoded is List<Object?>) {
      return decoded.whereType<String>().toList(growable: false);
    }
    return const [];
  }
}

/// In-memory [PendingSmsRepository] for unit tests.
class InMemoryPendingSmsRepository implements PendingSmsRepository {
  /// Creates an [InMemoryPendingSmsRepository].
  InMemoryPendingSmsRepository({
    List<PendingSmsTransaction>? initial,
    this._transactionsProvider,
  }) : _items = List<PendingSmsTransaction>.of(initial ?? const []);

  final List<PendingSmsTransaction> _items;
  List<TransactionRecord> Function()? _transactionsProvider;

  /// Binds a live reader over [TransactionRecord] entries so duplicate checks
  /// inspect committed manual and synced transactions in memory.
  void attachTransactionsProvider(List<TransactionRecord> Function() provider) {
    _transactionsProvider = provider;
  }

  /// Direct access for paired in-memory repositories in tests.
  List<PendingSmsTransaction> get rawItems => _items;

  @override
  Future<List<PendingSmsTransaction>> getPendingTransactions({
    PendingSmsStatus? status,
  }) async {
    final Iterable<PendingSmsTransaction> filtered = status == null
        ? _items
        : _items.where((PendingSmsTransaction item) => item.status == status);
    final List<PendingSmsTransaction> sorted = filtered.toList(growable: false)
      ..sort(
        (PendingSmsTransaction a, PendingSmsTransaction b) =>
            b.occurredAt.compareTo(a.occurredAt),
      );
    return List.unmodifiable(sorted);
  }

  @override
  Future<PendingSmsTransaction?> getById(String id) async {
    for (final PendingSmsTransaction item in _items) {
      if (item.id == id) {
        return item;
      }
    }
    return null;
  }

  @override
  Future<bool> insertIfAbsent(PendingSmsTransaction pending) async {
    final bool exists = _items.any(
      (PendingSmsTransaction item) =>
          item.exactFingerprint == pending.exactFingerprint ||
          item.id == pending.id,
    );
    if (exists) {
      return false;
    }
    _items.add(pending);
    return true;
  }

  @override
  Future<PendingSmsTransaction?> findRecentSimilar({
    required String bankName,
    required String transactionType,
    required int amountMinor,
    required String currency,
    String? accountReference,
    String? matchedAccountId,
    required DateTime occurredAt,
    required String excludeFingerprint,
    Duration window = const Duration(minutes: 5),
  }) async {
    final DateTime minTime = occurredAt.subtract(window);
    final DateTime maxTime = occurredAt.add(window);
    final String normalizedCurrency = currency.trim().toUpperCase();

    for (final PendingSmsTransaction item in _items) {
      if (item.status != PendingSmsStatus.dismissed &&
          item.exactFingerprint != excludeFingerprint &&
          item.bankName == bankName &&
          item.transactionType == transactionType &&
          item.amountMinor == amountMinor &&
          item.currency == normalizedCurrency &&
          item.accountReference == accountReference &&
          !item.occurredAt.isBefore(minTime) &&
          !item.occurredAt.isAfter(maxTime)) {
        return item;
      }
    }

    final List<TransactionRecord>? ledger = _transactionsProvider?.call();
    if (ledger == null || ledger.isEmpty) {
      return null;
    }

    final String trimmedAccountId = matchedAccountId?.trim() ?? '';
    for (final TransactionRecord tx in ledger) {
      if (tx.smsDedupKey == excludeFingerprint ||
          tx.transactionType.dbValue != transactionType ||
          tx.amountMinor != amountMinor ||
          tx.currency.trim().toUpperCase() != normalizedCurrency ||
          tx.occurredAt.isBefore(minTime) ||
          tx.occurredAt.isAfter(maxTime)) {
        continue;
      }
      final bool accountMatches;
      if (trimmedAccountId.isNotEmpty) {
        accountMatches = tx.accountId == trimmedAccountId;
      } else {
        accountMatches =
            tx.bankName == bankName &&
            (accountReference == null ||
                tx.accountReference == null ||
                tx.accountReference == accountReference);
      }
      if (accountMatches) {
        return PendingSmsTransaction(
          id: tx.id,
          exactFingerprint: tx.smsDedupKey ?? tx.id,
          notificationKey: '',
          sender: tx.bankName,
          bankFormat: '',
          bankName: tx.bankName,
          transactionType: tx.transactionType.dbValue,
          amountMinor: tx.amountMinor,
          currency: tx.currency,
          accountReference: tx.accountReference,
          availableBalanceMinor: tx.availableBalanceMinor,
          description: tx.description,
          occurredAt: tx.occurredAt,
          confidence: 1.0,
          matchedAccountId: tx.accountId,
          status: PendingSmsStatus.confirmed,
          createdAt: tx.createdAt,
          resolvedAt: tx.updatedAt,
        );
      }
    }
    return null;
  }

  @override
  Future<bool> markDismissed(String id, {DateTime? resolvedAt}) async {
    final int index = _items.indexWhere(
      (PendingSmsTransaction item) =>
          item.id == id && item.status == PendingSmsStatus.pending,
    );
    if (index < 0) {
      return false;
    }
    _items[index] = _items[index].copyWith(
      status: PendingSmsStatus.dismissed,
      resolvedAt: resolvedAt ?? DateTime.now(),
    );
    return true;
  }

  @override
  Future<int> scrubExpiredRawSms(DateTime cutoff) async {
    int count = 0;
    for (int i = 0; i < _items.length; i++) {
      final PendingSmsTransaction item = _items[i];
      if (item.status != PendingSmsStatus.pending &&
          item.resolvedAt != null &&
          !item.resolvedAt!.isAfter(cutoff) &&
          item.rawSms != null) {
        _items[i] = item.copyWith(clearRawSms: true);
        count += 1;
      }
    }
    return count;
  }
}
