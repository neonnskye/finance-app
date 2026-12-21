import 'package:drift/drift.dart';

import '../../domain/models/sms_account_mapping.dart';
import '../database/app_database.dart';

/// Persistence contract for bank-SMS-to-Dhare-account mappings.
abstract interface class SmsAccountMappingRepository {
  /// Returns all configured mappings ordered by creation timestamp.
  Future<List<SmsAccountMapping>> getMappings();

  /// Returns active mappings for [bankFormat].
  Future<List<SmsAccountMapping>> getActiveMappingsForBank(String bankFormat);

  /// Inserts or updates a mapping keyed by `(bankFormat, accountReference)`.
  Future<void> upsertMapping(SmsAccountMapping mapping);

  /// Deletes the mapping with [id].
  Future<void> deleteMapping(String id);
}

/// Drift/SQLite implementation of [SmsAccountMappingRepository].
class DriftSmsAccountMappingRepository implements SmsAccountMappingRepository {
  /// Creates a [DriftSmsAccountMappingRepository].
  DriftSmsAccountMappingRepository({required this._database});

  final AppDatabase _database;

  @override
  Future<List<SmsAccountMapping>> getMappings() async {
    final List<SmsAccountMappingEntry> rows =
        await (_database.select(_database.smsAccountMappings)..orderBy([
              (SmsAccountMappings tbl) => OrderingTerm.asc(tbl.createdAt),
            ]))
            .get();
    return rows.map(_fromEntry).toList(growable: false);
  }

  @override
  Future<List<SmsAccountMapping>> getActiveMappingsForBank(
    String bankFormat,
  ) async {
    final List<SmsAccountMappingEntry> rows =
        await (_database.select(_database.smsAccountMappings)
              ..where(
                (SmsAccountMappings tbl) =>
                    tbl.bankFormat.equals(bankFormat) &
                    tbl.isActive.equals(true),
              )
              ..orderBy([
                (SmsAccountMappings tbl) => OrderingTerm.asc(tbl.createdAt),
              ]))
            .get();
    return rows.map(_fromEntry).toList(growable: false);
  }

  @override
  Future<void> upsertMapping(SmsAccountMapping mapping) async {
    final String normalizedRef = SmsAccountMapping.normalizeAccountReference(
      mapping.accountReferenceNormalized,
    );
    final String? trimmedAccountId = mapping.accountId?.trim();
    final String? normalizedAccountId =
        trimmedAccountId == null || trimmedAccountId.isEmpty
        ? null
        : trimmedAccountId;
    final String? normalizedTargetType =
        SmsAccountMapping.normalizeTargetAccountType(mapping.targetAccountType);

    await _database.transaction(() async {
      final SmsAccountMappingEntry? existingByPair =
          await (_database.select(_database.smsAccountMappings)..where(
                (SmsAccountMappings tbl) =>
                    tbl.bankFormat.equals(mapping.bankFormat) &
                    tbl.accountReferenceNormalized.equals(normalizedRef),
              ))
              .getSingleOrNull();

      if (existingByPair != null) {
        await (_database.update(_database.smsAccountMappings)..where(
              (SmsAccountMappings tbl) => tbl.id.equals(existingByPair.id),
            ))
            .write(
              SmsAccountMappingsCompanion(
                accountId: Value(normalizedAccountId),
                targetAccountType: Value(normalizedTargetType),
                allowAutoSync: Value(mapping.allowAutoSync),
                isActive: Value(mapping.isActive),
              ),
            );
        return;
      }

      await _database
          .into(_database.smsAccountMappings)
          .insertOnConflictUpdate(
            SmsAccountMappingsCompanion.insert(
              id: mapping.id,
              bankFormat: mapping.bankFormat,
              accountReferenceNormalized: Value(normalizedRef),
              accountId: Value(normalizedAccountId),
              targetAccountType: Value(normalizedTargetType),
              allowAutoSync: Value(mapping.allowAutoSync),
              isActive: Value(mapping.isActive),
              createdAt: mapping.createdAt.millisecondsSinceEpoch,
            ),
          );
    });
  }

  @override
  Future<void> deleteMapping(String id) async {
    await (_database.delete(
      _database.smsAccountMappings,
    )..where((SmsAccountMappings tbl) => tbl.id.equals(id))).go();
  }

  SmsAccountMapping _fromEntry(SmsAccountMappingEntry entry) {
    return SmsAccountMapping(
      id: entry.id,
      bankFormat: entry.bankFormat,
      accountReferenceNormalized: entry.accountReferenceNormalized,
      accountId: entry.accountId,
      targetAccountType: entry.targetAccountType,
      allowAutoSync: entry.allowAutoSync,
      isActive: entry.isActive,
      createdAt: DateTime.fromMillisecondsSinceEpoch(entry.createdAt),
    );
  }
}

/// In-memory [SmsAccountMappingRepository] for unit tests.
class InMemorySmsAccountMappingRepository
    implements SmsAccountMappingRepository {
  /// Creates an [InMemorySmsAccountMappingRepository].
  InMemorySmsAccountMappingRepository({List<SmsAccountMapping>? initial})
    : _mappings = List<SmsAccountMapping>.of(initial ?? const []);

  final List<SmsAccountMapping> _mappings;

  @override
  Future<List<SmsAccountMapping>> getMappings() async =>
      List.unmodifiable(_mappings);

  @override
  Future<List<SmsAccountMapping>> getActiveMappingsForBank(
    String bankFormat,
  ) async {
    return _mappings
        .where(
          (SmsAccountMapping m) => m.bankFormat == bankFormat && m.isActive,
        )
        .toList(growable: false);
  }

  @override
  Future<void> upsertMapping(SmsAccountMapping mapping) async {
    final String normalizedRef = SmsAccountMapping.normalizeAccountReference(
      mapping.accountReferenceNormalized,
    );
    final String? trimmedAccountId = mapping.accountId?.trim();
    final String? normalizedAccountId =
        trimmedAccountId == null || trimmedAccountId.isEmpty
        ? null
        : trimmedAccountId;
    final String? normalizedTargetType =
        SmsAccountMapping.normalizeTargetAccountType(mapping.targetAccountType);
    final SmsAccountMapping normalized = mapping.copyWith(
      accountReferenceNormalized: normalizedRef,
      accountId: normalizedAccountId,
      clearAccountId: normalizedAccountId == null,
      targetAccountType: normalizedTargetType,
      clearTargetAccountType: normalizedTargetType == null,
    );
    final int pairIndex = _mappings.indexWhere(
      (SmsAccountMapping existing) =>
          existing.bankFormat == normalized.bankFormat &&
          existing.accountReferenceNormalized == normalizedRef,
    );
    if (pairIndex >= 0) {
      _mappings[pairIndex] = _mappings[pairIndex].copyWith(
        accountId: normalized.accountId,
        clearAccountId: normalizedAccountId == null,
        targetAccountType: normalized.targetAccountType,
        clearTargetAccountType: normalizedTargetType == null,
        allowAutoSync: normalized.allowAutoSync,
        isActive: normalized.isActive,
      );
      return;
    }

    final int idIndex = _mappings.indexWhere(
      (SmsAccountMapping existing) => existing.id == normalized.id,
    );
    if (idIndex >= 0) {
      _mappings[idIndex] = normalized;
    } else {
      _mappings.add(normalized);
    }
  }

  @override
  Future<void> deleteMapping(String id) async {
    _mappings.removeWhere((SmsAccountMapping m) => m.id == id);
  }
}
