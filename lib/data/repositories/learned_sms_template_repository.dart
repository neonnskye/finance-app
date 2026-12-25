import 'package:drift/drift.dart';

import '../../domain/models/learned_sms_template.dart';
import '../../domain/models/sms_parsing_provenance.dart';
import '../database/app_database.dart';

/// Persistence contract for user-owned locally learned structural SMS templates.
///
/// Every implementation MUST enforce [ownerUserId] ownership isolation at the
/// storage/query boundary so one user can never read, match, or mutate another
/// user's templates.
abstract interface class LearnedSmsTemplateRepository {
  /// Authenticated owner user ID enforced on all queries and mutations.
  String get ownerUserId;

  /// Returns stored templates owned by [ownerUserId], filtered by optional
  /// [bankFormat] and [status].
  Future<List<LearnedSmsTemplate>> getTemplates({
    String? bankFormat,
    LearnedTemplateLifecycleStatus? status,
  });

  /// Returns only approved, `active` templates owned by [ownerUserId] and
  /// bound to a known trusted [bankFormat].
  ///
  /// Candidate, pending-approval, suspended, retired, cross-user, or
  /// `'unknown'`-bank templates are never returned for live transaction parsing.
  Future<List<LearnedSmsTemplate>> getActiveTemplatesForBank(String bankFormat);

  /// Returns a template owned by [ownerUserId] matching [id], or `null` if
  /// absent or owned by a different user.
  Future<LearnedSmsTemplate?> getById(String id);

  /// Returns a template owned by [ownerUserId] matching [templateFingerprint],
  /// or `null` if absent or owned by a different user.
  Future<LearnedSmsTemplate?> getByFingerprint(String templateFingerprint);

  /// Inserts a template owned by [ownerUserId] if its per-user fingerprint and
  /// `(ownerUserId, groupId, version)` do not already exist.
  ///
  /// Throws [ArgumentError] if [template.ownerUserId] is empty or does not
  /// match [ownerUserId], if [template.bankFormat] is empty/`'unknown'`, or if
  /// an unapproved template attempts to start in
  /// [LearnedTemplateLifecycleStatus.active] without an explicit `approvedAt`
  /// timestamp.
  Future<bool> insertIfAbsent(LearnedSmsTemplate template);

  /// Updates the lifecycle status and corresponding audit timestamps for [id].
  Future<bool> transitionLifecycle({
    required String id,
    required LearnedTemplateLifecycleStatus nextStatus,
    required DateTime timestamp,
    String? supersededTemplateId,
  });

  /// Updates match success/failure telemetry for template [id].
  Future<void> recordMatchOutcome({
    required String id,
    required bool succeeded,
    required DateTime timestamp,
  });

  /// Updates the serialized extraction/validation/suspension metadata JSON for [id].
  Future<bool> updateSpecJson({
    required String id,
    required String extractionSpecJson,
    required DateTime timestamp,
  });
}

/// Drift/SQLite implementation of [LearnedSmsTemplateRepository] with
/// database-enforced [ownerUserId] isolation.
class DriftLearnedSmsTemplateRepository
    implements LearnedSmsTemplateRepository {
  /// Creates a [DriftLearnedSmsTemplateRepository] scoped strictly to
  /// [ownerUserId].
  DriftLearnedSmsTemplateRepository({
    required this._database,
    String ownerUserId = LearnedSmsTemplate.defaultLocalOwnerUserId,
  }) : ownerUserId = _normalizeOwnerUserId(ownerUserId);

  final AppDatabase _database;

  @override
  final String ownerUserId;

  static String _normalizeOwnerUserId(String raw) {
    final String trimmed = raw.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError.value(
        raw,
        'ownerUserId',
        'ownerUserId must be non-empty to enforce template ownership isolation.',
      );
    }
    return trimmed;
  }

  @override
  Future<List<LearnedSmsTemplate>> getTemplates({
    String? bankFormat,
    LearnedTemplateLifecycleStatus? status,
  }) async {
    final SimpleSelectStatement<
      $LearnedSmsTemplatesTable,
      LearnedSmsTemplateEntry
    >
    query = _database.select(_database.learnedSmsTemplates);

    final String trimmedBank = bankFormat?.trim() ?? '';
    query.where((LearnedSmsTemplates tbl) {
      Expression<bool> predicate = tbl.ownerUserId.equals(ownerUserId);
      if (trimmedBank.isNotEmpty) {
        predicate = predicate & tbl.bankFormat.equals(trimmedBank);
      }
      if (status != null) {
        predicate = predicate & tbl.lifecycleStatus.equals(status.dbValue);
      }
      return predicate;
    });

    query.orderBy([
      (LearnedSmsTemplates tbl) => OrderingTerm.desc(tbl.templateVersion),
      (LearnedSmsTemplates tbl) => OrderingTerm.desc(tbl.updatedAt),
    ]);
    final List<LearnedSmsTemplateEntry> rows = await query.get();
    return rows.map(_fromEntry).toList(growable: false);
  }

  @override
  Future<List<LearnedSmsTemplate>> getActiveTemplatesForBank(
    String bankFormat,
  ) async {
    final String trimmedBank = bankFormat.trim();
    if (trimmedBank.isEmpty || trimmedBank == 'unknown') {
      return const [];
    }
    final List<LearnedSmsTemplateEntry> rows =
        await (_database.select(_database.learnedSmsTemplates)
              ..where(
                (LearnedSmsTemplates tbl) =>
                    tbl.ownerUserId.equals(ownerUserId) &
                    tbl.bankFormat.equals(trimmedBank) &
                    tbl.lifecycleStatus.equals(
                      LearnedTemplateLifecycleStatus.active.dbValue,
                    ) &
                    tbl.approvedAt.isNotNull(),
              )
              ..orderBy([
                (LearnedSmsTemplates tbl) =>
                    OrderingTerm.desc(tbl.templateVersion),
                (LearnedSmsTemplates tbl) => OrderingTerm.desc(tbl.approvedAt),
              ]))
            .get();
    return rows
        .map(_fromEntry)
        .where(
          (LearnedSmsTemplate t) =>
              t.ownerUserId == ownerUserId && t.isUsableForLiveParsing,
        )
        .toList(growable: false);
  }

  @override
  Future<LearnedSmsTemplate?> getById(String id) async {
    final LearnedSmsTemplateEntry? row =
        await (_database.select(_database.learnedSmsTemplates)..where(
              (LearnedSmsTemplates tbl) =>
                  tbl.id.equals(id) & tbl.ownerUserId.equals(ownerUserId),
            ))
            .getSingleOrNull();
    return row == null ? null : _fromEntry(row);
  }

  @override
  Future<LearnedSmsTemplate?> getByFingerprint(
    String templateFingerprint,
  ) async {
    final LearnedSmsTemplateEntry? row =
        await (_database.select(_database.learnedSmsTemplates)..where(
              (LearnedSmsTemplates tbl) =>
                  tbl.ownerUserId.equals(ownerUserId) &
                  tbl.templateFingerprint.equals(templateFingerprint),
            ))
            .getSingleOrNull();
    return row == null ? null : _fromEntry(row);
  }

  @override
  Future<bool> insertIfAbsent(LearnedSmsTemplate template) async {
    _validateInsertContract(template, expectedOwnerUserId: ownerUserId);
    return _database.transaction(() async {
      final LearnedSmsTemplateEntry? existing =
          await (_database.select(_database.learnedSmsTemplates)..where(
                (LearnedSmsTemplates tbl) =>
                    tbl.id.equals(template.id) |
                    (tbl.ownerUserId.equals(ownerUserId) &
                        (tbl.templateFingerprint.equals(
                              template.templateFingerprint,
                            ) |
                            (tbl.templateGroupId.equals(
                                  template.templateGroupId,
                                ) &
                                tbl.templateVersion.equals(
                                  template.templateVersion,
                                )))),
              ))
              .getSingleOrNull();
      if (existing != null) {
        return false;
      }

      await _database
          .into(_database.learnedSmsTemplates)
          .insert(
            LearnedSmsTemplatesCompanion.insert(
              id: template.id,
              ownerUserId: Value(ownerUserId),
              associatedAccountId: Value(template.associatedAccountId),
              templateFingerprint: template.templateFingerprint,
              bankFormat: template.bankFormat.trim(),
              extractionSpecJson: template.extractionSpecJson,
              structuralPreview: template.structuralPreview,
              templateVersion: Value(template.templateVersion),
              templateGroupId: template.templateGroupId,
              supersededTemplateId: Value(template.supersededTemplateId),
              lifecycleStatus: Value(template.lifecycleStatus.dbValue),
              source: Value(template.source.dbValue),
              successCount: Value(template.successCount),
              failureCount: Value(template.failureCount),
              consecutiveFailureCount: Value(template.consecutiveFailureCount),
              createdAt: template.createdAt.millisecondsSinceEpoch,
              updatedAt: template.updatedAt.millisecondsSinceEpoch,
              approvedAt: Value(template.approvedAt?.millisecondsSinceEpoch),
              suspendedAt: Value(template.suspendedAt?.millisecondsSinceEpoch),
              retiredAt: Value(template.retiredAt?.millisecondsSinceEpoch),
            ),
            mode: InsertMode.insertOrIgnore,
          );
      return true;
    });
  }

  @override
  Future<bool> transitionLifecycle({
    required String id,
    required LearnedTemplateLifecycleStatus nextStatus,
    required DateTime timestamp,
    String? supersededTemplateId,
  }) async {
    final int tsMillis = timestamp.millisecondsSinceEpoch;
    final LearnedSmsTemplatesCompanion companion = switch (nextStatus) {
      LearnedTemplateLifecycleStatus.candidate => LearnedSmsTemplatesCompanion(
        lifecycleStatus: Value(nextStatus.dbValue),
        updatedAt: Value(tsMillis),
        approvedAt: const Value(null),
      ),
      LearnedTemplateLifecycleStatus.pendingApproval =>
        LearnedSmsTemplatesCompanion(
          lifecycleStatus: Value(nextStatus.dbValue),
          updatedAt: Value(tsMillis),
          approvedAt: const Value(null),
        ),
      LearnedTemplateLifecycleStatus.active => LearnedSmsTemplatesCompanion(
        lifecycleStatus: Value(nextStatus.dbValue),
        updatedAt: Value(tsMillis),
        approvedAt: Value(tsMillis),
        suspendedAt: const Value(null),
        consecutiveFailureCount: const Value(0),
        supersededTemplateId: supersededTemplateId == null
            ? const Value.absent()
            : Value(supersededTemplateId),
      ),
      LearnedTemplateLifecycleStatus.suspended => LearnedSmsTemplatesCompanion(
        lifecycleStatus: Value(nextStatus.dbValue),
        updatedAt: Value(tsMillis),
        suspendedAt: Value(tsMillis),
      ),
      LearnedTemplateLifecycleStatus.retired => LearnedSmsTemplatesCompanion(
        lifecycleStatus: Value(nextStatus.dbValue),
        updatedAt: Value(tsMillis),
        retiredAt: Value(tsMillis),
      ),
    };

    final int updated =
        await (_database.update(_database.learnedSmsTemplates)..where(
              (LearnedSmsTemplates tbl) =>
                  tbl.id.equals(id) & tbl.ownerUserId.equals(ownerUserId),
            ))
            .write(companion);
    return updated == 1;
  }

  @override
  Future<void> recordMatchOutcome({
    required String id,
    required bool succeeded,
    required DateTime timestamp,
  }) async {
    await _database.transaction(() async {
      final LearnedSmsTemplateEntry? row =
          await (_database.select(_database.learnedSmsTemplates)..where(
                (LearnedSmsTemplates tbl) =>
                    tbl.id.equals(id) & tbl.ownerUserId.equals(ownerUserId),
              ))
              .getSingleOrNull();
      if (row == null) {
        return;
      }
      final LearnedSmsTemplatesCompanion companion = succeeded
          ? LearnedSmsTemplatesCompanion(
              successCount: Value(row.successCount + 1),
              consecutiveFailureCount: const Value(0),
              updatedAt: Value(timestamp.millisecondsSinceEpoch),
            )
          : LearnedSmsTemplatesCompanion(
              failureCount: Value(row.failureCount + 1),
              consecutiveFailureCount: Value(row.consecutiveFailureCount + 1),
              updatedAt: Value(timestamp.millisecondsSinceEpoch),
            );
      await (_database.update(_database.learnedSmsTemplates)..where(
            (LearnedSmsTemplates tbl) =>
                tbl.id.equals(id) & tbl.ownerUserId.equals(ownerUserId),
          ))
          .write(companion);
    });
  }

  @override
  Future<bool> updateSpecJson({
    required String id,
    required String extractionSpecJson,
    required DateTime timestamp,
  }) async {
    final int updated =
        await (_database.update(_database.learnedSmsTemplates)..where(
              (LearnedSmsTemplates tbl) =>
                  tbl.id.equals(id) & tbl.ownerUserId.equals(ownerUserId),
            ))
            .write(
              LearnedSmsTemplatesCompanion(
                extractionSpecJson: Value(extractionSpecJson),
                updatedAt: Value(timestamp.millisecondsSinceEpoch),
              ),
            );
    return updated == 1;
  }

  static void _validateInsertContract(
    LearnedSmsTemplate template, {
    required String expectedOwnerUserId,
  }) {
    final String templateOwner = template.ownerUserId.trim();
    if (templateOwner.isEmpty) {
      throw ArgumentError.value(
        template.ownerUserId,
        'template.ownerUserId',
        'Learned templates must declare a non-empty ownerUserId.',
      );
    }
    if (templateOwner != expectedOwnerUserId) {
      throw ArgumentError.value(
        template.ownerUserId,
        'template.ownerUserId',
        'Cross-user template write rejected: expected owner "$expectedOwnerUserId" '
            'but received "$templateOwner".',
      );
    }
    final String bank = template.bankFormat.trim();
    if (bank.isEmpty || bank == 'unknown') {
      throw ArgumentError.value(
        template.bankFormat,
        'template.bankFormat',
        'Learned templates must be bound to a verified bank format, never unknown.',
      );
    }
    if (template.lifecycleStatus == LearnedTemplateLifecycleStatus.active &&
        template.approvedAt == null) {
      throw ArgumentError.value(
        template.approvedAt,
        'template.approvedAt',
        'Active templates require an explicit approvedAt timestamp.',
      );
    }
  }

  LearnedSmsTemplate _fromEntry(LearnedSmsTemplateEntry entry) {
    return LearnedSmsTemplate(
      id: entry.id,
      ownerUserId: entry.ownerUserId,
      associatedAccountId: entry.associatedAccountId,
      templateFingerprint: entry.templateFingerprint,
      bankFormat: entry.bankFormat,
      extractionSpecJson: entry.extractionSpecJson,
      structuralPreview: entry.structuralPreview,
      templateVersion: entry.templateVersion,
      templateGroupId: entry.templateGroupId,
      supersededTemplateId: entry.supersededTemplateId,
      lifecycleStatus: LearnedTemplateLifecycleStatus.fromDbValue(
        entry.lifecycleStatus,
      ),
      source:
          SmsParsingSource.tryFromDbValue(entry.source) ??
          SmsParsingSource.learnedTemplate,
      successCount: entry.successCount,
      failureCount: entry.failureCount,
      consecutiveFailureCount: entry.consecutiveFailureCount,
      createdAt: DateTime.fromMillisecondsSinceEpoch(entry.createdAt),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(entry.updatedAt),
      approvedAt: entry.approvedAt == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(entry.approvedAt!),
      suspendedAt: entry.suspendedAt == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(entry.suspendedAt!),
      retiredAt: entry.retiredAt == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(entry.retiredAt!),
    );
  }
}

/// Shared backing store for testing multi-user template isolation across
/// multiple [InMemoryLearnedSmsTemplateRepository] instances.
class SharedInMemoryTemplateStore {
  /// Creates an empty [SharedInMemoryTemplateStore].
  SharedInMemoryTemplateStore([List<LearnedSmsTemplate>? initial])
    : _items = List<LearnedSmsTemplate>.of(initial ?? const []);

  final List<LearnedSmsTemplate> _items;

  /// Direct read-only inspection helper for tests.
  List<LearnedSmsTemplate> get allItems => List.unmodifiable(_items);
}

/// In-memory [LearnedSmsTemplateRepository] for unit tests, enforcing the same
/// [ownerUserId] ownership isolation contract as [DriftLearnedSmsTemplateRepository].
class InMemoryLearnedSmsTemplateRepository
    implements LearnedSmsTemplateRepository {
  /// Creates an [InMemoryLearnedSmsTemplateRepository] scoped to [ownerUserId].
  InMemoryLearnedSmsTemplateRepository({
    List<LearnedSmsTemplate>? initial,
    String ownerUserId = LearnedSmsTemplate.defaultLocalOwnerUserId,
  }) : ownerUserId = DriftLearnedSmsTemplateRepository._normalizeOwnerUserId(
         ownerUserId,
       ),
       _items = List<LearnedSmsTemplate>.of(initial ?? const []);

  /// Creates an [InMemoryLearnedSmsTemplateRepository] backed by a shared
  /// multi-user [store] while strictly enforcing [ownerUserId] isolation.
  InMemoryLearnedSmsTemplateRepository.sharedStore({
    required SharedInMemoryTemplateStore store,
    required String ownerUserId,
  }) : ownerUserId = DriftLearnedSmsTemplateRepository._normalizeOwnerUserId(
         ownerUserId,
       ),
       _items = store._items;

  @override
  final String ownerUserId;

  final List<LearnedSmsTemplate> _items;

  /// Direct inspection helper for tests (scoped to [ownerUserId]).
  List<LearnedSmsTemplate> get rawItems => List.unmodifiable(
    _items.where((LearnedSmsTemplate item) => item.ownerUserId == ownerUserId),
  );

  @override
  Future<List<LearnedSmsTemplate>> getTemplates({
    String? bankFormat,
    LearnedTemplateLifecycleStatus? status,
  }) async {
    final String trimmedBank = bankFormat?.trim() ?? '';
    final List<LearnedSmsTemplate> filtered =
        _items
            .where((LearnedSmsTemplate item) {
              if (item.ownerUserId != ownerUserId) {
                return false;
              }
              if (trimmedBank.isNotEmpty && item.bankFormat != trimmedBank) {
                return false;
              }
              if (status != null && item.lifecycleStatus != status) {
                return false;
              }
              return true;
            })
            .toList(growable: false)
          ..sort((LearnedSmsTemplate a, LearnedSmsTemplate b) {
            final int byVersion = b.templateVersion.compareTo(
              a.templateVersion,
            );
            return byVersion != 0
                ? byVersion
                : b.updatedAt.compareTo(a.updatedAt);
          });
    return List.unmodifiable(filtered);
  }

  @override
  Future<List<LearnedSmsTemplate>> getActiveTemplatesForBank(
    String bankFormat,
  ) async {
    final String trimmedBank = bankFormat.trim();
    if (trimmedBank.isEmpty || trimmedBank == 'unknown') {
      return const [];
    }
    return getTemplates(
      bankFormat: trimmedBank,
      status: LearnedTemplateLifecycleStatus.active,
    ).then(
      (List<LearnedSmsTemplate> items) => items
          .where(
            (LearnedSmsTemplate t) =>
                t.ownerUserId == ownerUserId && t.isUsableForLiveParsing,
          )
          .toList(growable: false),
    );
  }

  @override
  Future<LearnedSmsTemplate?> getById(String id) async {
    for (final LearnedSmsTemplate item in _items) {
      if (item.id == id && item.ownerUserId == ownerUserId) {
        return item;
      }
    }
    return null;
  }

  @override
  Future<LearnedSmsTemplate?> getByFingerprint(
    String templateFingerprint,
  ) async {
    for (final LearnedSmsTemplate item in _items) {
      if (item.ownerUserId == ownerUserId &&
          item.templateFingerprint == templateFingerprint) {
        return item;
      }
    }
    return null;
  }

  @override
  Future<bool> insertIfAbsent(LearnedSmsTemplate template) async {
    DriftLearnedSmsTemplateRepository._validateInsertContract(
      template,
      expectedOwnerUserId: ownerUserId,
    );
    final bool duplicate = _items.any(
      (LearnedSmsTemplate item) =>
          item.id == template.id ||
          (item.ownerUserId == ownerUserId &&
              (item.templateFingerprint == template.templateFingerprint ||
                  (item.templateGroupId == template.templateGroupId &&
                      item.templateVersion == template.templateVersion))),
    );
    if (duplicate) {
      return false;
    }
    _items.add(template);
    return true;
  }

  @override
  Future<bool> transitionLifecycle({
    required String id,
    required LearnedTemplateLifecycleStatus nextStatus,
    required DateTime timestamp,
    String? supersededTemplateId,
  }) async {
    final int index = _items.indexWhere(
      (LearnedSmsTemplate item) =>
          item.id == id && item.ownerUserId == ownerUserId,
    );
    if (index < 0) {
      return false;
    }
    final LearnedSmsTemplate existing = _items[index];
    _items[index] = switch (nextStatus) {
      LearnedTemplateLifecycleStatus.candidate => existing.copyWith(
        lifecycleStatus: nextStatus,
        updatedAt: timestamp,
        clearApprovedAt: true,
      ),
      LearnedTemplateLifecycleStatus.pendingApproval => existing.copyWith(
        lifecycleStatus: nextStatus,
        updatedAt: timestamp,
        clearApprovedAt: true,
      ),
      LearnedTemplateLifecycleStatus.active => existing.copyWith(
        lifecycleStatus: nextStatus,
        updatedAt: timestamp,
        approvedAt: timestamp,
        clearSuspendedAt: true,
        consecutiveFailureCount: 0,
        supersededTemplateId: supersededTemplateId,
      ),
      LearnedTemplateLifecycleStatus.suspended => existing.copyWith(
        lifecycleStatus: nextStatus,
        updatedAt: timestamp,
        suspendedAt: timestamp,
      ),
      LearnedTemplateLifecycleStatus.retired => existing.copyWith(
        lifecycleStatus: nextStatus,
        updatedAt: timestamp,
        retiredAt: timestamp,
      ),
    };
    return true;
  }

  @override
  Future<void> recordMatchOutcome({
    required String id,
    required bool succeeded,
    required DateTime timestamp,
  }) async {
    final int index = _items.indexWhere(
      (LearnedSmsTemplate item) =>
          item.id == id && item.ownerUserId == ownerUserId,
    );
    if (index < 0) {
      return;
    }
    final LearnedSmsTemplate existing = _items[index];
    _items[index] = succeeded
        ? existing.copyWith(
            successCount: existing.successCount + 1,
            consecutiveFailureCount: 0,
            updatedAt: timestamp,
          )
        : existing.copyWith(
            failureCount: existing.failureCount + 1,
            consecutiveFailureCount: existing.consecutiveFailureCount + 1,
            updatedAt: timestamp,
          );
  }

  @override
  Future<bool> updateSpecJson({
    required String id,
    required String extractionSpecJson,
    required DateTime timestamp,
  }) async {
    final int index = _items.indexWhere(
      (LearnedSmsTemplate item) =>
          item.id == id && item.ownerUserId == ownerUserId,
    );
    if (index < 0) {
      return false;
    }
    _items[index] = _items[index].copyWith(
      extractionSpecJson: extractionSpecJson,
      updatedAt: timestamp,
    );
    return true;
  }
}
