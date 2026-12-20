import 'package:drift/drift.dart';

import '../../domain/models/deferred_sms_interpretation.dart';
import '../database/app_database.dart';

/// Snapshot of eligible, future-scheduled, and leased deferred SMS records
/// used to drive Android WorkManager background retry scheduling.
class DeferredSmsScheduleSummary {
  /// Creates a [DeferredSmsScheduleSummary].
  const DeferredSmsScheduleSummary({
    required this.dueNowCount,
    required this.scheduledFutureCount,
    required this.activeProcessingCount,
    required this.staleProcessingCount,
    this.earliestEligibleRetryAt,
    this.earliestActiveLeaseExpiryAt,
  });

  /// Number of non-expired `queued`/`deferred` rows due at or before `now`.
  final int dueNowCount;

  /// Number of non-expired `queued`/`deferred` rows scheduled after `now`.
  final int scheduledFutureCount;

  /// Number of non-expired `processing` rows currently held by a valid lease.
  final int activeProcessingCount;

  /// Number of non-expired `processing` rows whose lease has already expired.
  final int staleProcessingCount;

  /// Earliest retry timestamp among eligible (`queued`, `deferred`, or stale
  /// `processing`) non-expired rows, or `null` when none exist.
  final DateTime? earliestEligibleRetryAt;

  /// Earliest lease-expiration timestamp among currently active `processing`
  /// rows, used to schedule crash recovery if a worker dies mid-lease.
  final DateTime? earliestActiveLeaseExpiryAt;

  /// Whether at least one deferred record is immediately runnable or has a
  /// stale processing lease ready for reclamation.
  bool get hasDueWork => dueNowCount > 0 || staleProcessingCount > 0;

  /// Whether any eligible deferred work exists now or in the future.
  bool get hasEligibleWork =>
      dueNowCount > 0 || scheduledFutureCount > 0 || staleProcessingCount > 0;

  /// Whether any deferred record is actively processing under a valid lease.
  bool get hasActiveProcessingLease => activeProcessingCount > 0;

  /// Earliest timestamp at which background work should wake up to process or
  /// recover deferred records, or `null` when no background retry is needed
  /// (all remaining records are `resolved`, `discarded`, `failed`, or
  /// `uncertain`).
  DateTime? get nextWakeAt =>
      earliestEligibleRetryAt ?? earliestActiveLeaseExpiryAt;
}

/// Persistence contract for durably deferred/quarantined SMS interpretations.
abstract interface class DeferredSmsRepository {
  /// Inserts [record] if no entry with the same `idempotencyFingerprint` or `id`
  /// exists.
  ///
  /// Returns `true` if inserted, or `false` if already present (idempotent).
  Future<bool> enqueueIfAbsent(DeferredSmsInterpretation record);

  /// Returns a deferred record by [id], or `null` if absent.
  Future<DeferredSmsInterpretation?> getById(String id);

  /// Returns a deferred record by unique [idempotencyFingerprint], or `null`.
  Future<DeferredSmsInterpretation?> getByFingerprint(
    String idempotencyFingerprint,
  );

  /// Lists deferred records, optionally filtered by [status], newest first.
  Future<List<DeferredSmsInterpretation>> getRecords({
    DeferredSmsProcessingStatus? status,
  });

  /// Reclaims abandoned `'processing'` records whose lock timestamp is older
  /// than [staleAfter] relative to [now], transitioning them back to `'deferred'`.
  Future<int> reclaimStaleProcessing({
    required DateTime now,
    Duration staleAfter = const Duration(minutes: 2),
  });

  /// Atomically reclaims stale locks and claims up to [limit] runnable
  /// (`queued` / `deferred`) non-expired records due at [now] under
  /// [processingToken].
  Future<List<DeferredSmsInterpretation>> claimEligibleBatch({
    required String processingToken,
    required DateTime now,
    int limit = 20,
    Duration staleAfter = const Duration(minutes: 2),
  });

  /// Releases [processingToken] and returns row [id] to `'deferred'` with
  /// incremented `retryCount` and scheduled [nextRetryAt].
  Future<bool> markDeferredForRetry({
    required String id,
    required String processingToken,
    required DateTime nextRetryAt,
    required DateTime updatedAt,
    String? error,
    String? deferralReason,
  });

  /// Releases [processingToken] and transitions row [id] to `'failed'`.
  ///
  /// Scrubs both `originalBody` and `normalizedBody` by default when
  /// [scrubContent] is `true` (automatically `false` only when
  /// [deferralReason] is `llm_idempotency_uncertain` unless explicitly
  /// overridden) so terminal failure rows retain only non-sensitive diagnostic
  /// metadata.
  Future<bool> markFailed({
    required String id,
    required String processingToken,
    required DateTime updatedAt,
    required String error,
    String? deferralReason,
    bool? scrubContent,
  });

  /// Transitions row [id] (held by [processingToken]) to `'resolved'` and
  /// scrubs both `originalBody` and `normalizedBody` by default.
  Future<bool> markResolved({
    required String id,
    required String processingToken,
    required DateTime resolvedAt,
    bool scrubOriginalBody = true,
  });

  /// Transitions row [id] (held by [processingToken]) to `'discarded'` and
  /// scrubs both `originalBody` and `normalizedBody` by default.
  Future<bool> markDiscarded({
    required String id,
    required String processingToken,
    required DateTime resolvedAt,
    String? reason,
    bool scrubOriginalBody = true,
  });

  /// Explicitly re-queues an eligible `'failed'` or `'deferred'` record for
  /// manual user-triggered retry without mutating its `idempotencyFingerprint`.
  ///
  /// Fail-closed: returns `false` if the record is uncertain
  /// (`llm_idempotency_uncertain`), has scrubbed content, is expired, is
  /// actively processing under a lease, is terminal, or originates from an
  /// untrusted/unconfigured/conflicting sender.
  Future<bool> requeueForManualRetry({
    required String id,
    required DateTime now,
  });

  /// Explicitly dismisses/discards a non-terminal deferred record outside an
  /// active worker lease and scrubs both `originalBody` and `normalizedBody`.
  ///
  /// Returns `false` if the record is missing, already terminal, or actively
  /// processing under a valid lease.
  Future<bool> dismissManually({
    required String id,
    required DateTime resolvedAt,
    String reason = 'dismissed_by_user',
    Duration staleLeaseDuration = const Duration(minutes: 2),
  });

  /// Enforces retention and privacy scrubbing across deferred SMS rows without
  /// touching rows actively processing under a valid lease:
  ///
  /// 1. Expires overdue non-leased `queued`, `deferred`, and stale `processing`
  ///    rows (`expiresAt <= now` or older than [rawSmsRetention] when positive)
  ///    to `discarded` and clears both `originalBody` and `normalizedBody`.
  /// 2. Scrubs both `originalBody` and `normalizedBody` on any `resolved`,
  ///    `discarded`, non-uncertain `failed`, or retention-expired `uncertain`
  ///    rows.
  /// 3. Purges scrubbed terminal rows (`resolved`, `discarded`, `failed`) once
  ///    their metadata retention window (`min(resolvedRetention, rawSmsRetention)`)
  ///    has elapsed.
  Future<int> cleanupExpiredAndResolved({
    required DateTime now,
    Duration resolvedRetention = const Duration(days: 7),
    Duration rawSmsRetention = const Duration(days: 30),
    Duration staleLeaseDuration = const Duration(minutes: 2),
  });

  /// Evaluates non-expired deferred records to determine whether deferred work
  /// is due, the earliest eligible `nextRetryAt`, and whether records are
  /// currently processing under a valid or stale lease.
  ///
  /// Excludes `failed`, `discarded`, `resolved`, and uncertain
  /// (`llm_idempotency_uncertain`) records from automatic scheduling.
  Future<DeferredSmsScheduleSummary> getRetryScheduleSummary({
    required DateTime now,
    Duration staleAfter = const Duration(minutes: 2),
  });
}

/// Drift/SQLite implementation of [DeferredSmsRepository].
class DriftDeferredSmsRepository implements DeferredSmsRepository {
  /// Creates a [DriftDeferredSmsRepository].
  DriftDeferredSmsRepository({required this._database});

  final AppDatabase _database;

  @override
  Future<bool> enqueueIfAbsent(DeferredSmsInterpretation record) async {
    return _database.transaction(() async {
      final DeferredSmsInterpretationEntry? existing =
          await (_database.select(_database.deferredSmsInterpretations)..where(
                (DeferredSmsInterpretations tbl) =>
                    tbl.idempotencyFingerprint.equals(
                      record.idempotencyFingerprint,
                    ) |
                    tbl.id.equals(record.id),
              ))
              .getSingleOrNull();
      if (existing != null) {
        return false;
      }

      await _database
          .into(_database.deferredSmsInterpretations)
          .insert(
            DeferredSmsInterpretationsCompanion.insert(
              id: record.id,
              idempotencyFingerprint: record.idempotencyFingerprint,
              originalSender: record.originalSender,
              normalizedSender: record.normalizedSender,
              originalBody: Value(record.originalBody),
              normalizedBody: record.normalizedBody,
              notificationReceivedAt:
                  record.notificationReceivedAt.millisecondsSinceEpoch,
              bankFormat: Value(_sanitizeBankFormat(record.bankFormat)),
              senderTrustStatus: record.senderTrustStatus,
              processingStatus: Value(record.processingStatus.dbValue),
              deferralReason: record.deferralReason,
              retryCount: Value(record.retryCount),
              lastAttemptedAt: Value(
                record.lastAttemptedAt?.millisecondsSinceEpoch,
              ),
              nextRetryAt: Value(record.nextRetryAt?.millisecondsSinceEpoch),
              processingToken: Value(record.processingToken),
              processingStartedAt: Value(
                record.processingStartedAt?.millisecondsSinceEpoch,
              ),
              lastError: Value(record.lastError),
              createdAt: record.createdAt.millisecondsSinceEpoch,
              updatedAt: record.updatedAt.millisecondsSinceEpoch,
              resolvedAt: Value(record.resolvedAt?.millisecondsSinceEpoch),
              expiresAt: record.expiresAt.millisecondsSinceEpoch,
            ),
            mode: InsertMode.insertOrIgnore,
          );
      return true;
    });
  }

  @override
  Future<DeferredSmsInterpretation?> getById(String id) async {
    final DeferredSmsInterpretationEntry? row =
        await (_database.select(_database.deferredSmsInterpretations)
              ..where((DeferredSmsInterpretations tbl) => tbl.id.equals(id)))
            .getSingleOrNull();
    return row == null ? null : _fromEntry(row);
  }

  @override
  Future<DeferredSmsInterpretation?> getByFingerprint(
    String idempotencyFingerprint,
  ) async {
    final DeferredSmsInterpretationEntry? row =
        await (_database.select(_database.deferredSmsInterpretations)..where(
              (DeferredSmsInterpretations tbl) =>
                  tbl.idempotencyFingerprint.equals(idempotencyFingerprint),
            ))
            .getSingleOrNull();
    return row == null ? null : _fromEntry(row);
  }

  @override
  Future<List<DeferredSmsInterpretation>> getRecords({
    DeferredSmsProcessingStatus? status,
  }) async {
    final SimpleSelectStatement<
      $DeferredSmsInterpretationsTable,
      DeferredSmsInterpretationEntry
    >
    query = _database.select(_database.deferredSmsInterpretations);
    if (status != null) {
      query.where(
        (DeferredSmsInterpretations tbl) =>
            tbl.processingStatus.equals(status.dbValue),
      );
    }
    query.orderBy([
      (DeferredSmsInterpretations tbl) => OrderingTerm.desc(tbl.createdAt),
    ]);
    final List<DeferredSmsInterpretationEntry> rows = await query.get();
    return rows.map(_fromEntry).toList(growable: false);
  }

  @override
  Future<int> reclaimStaleProcessing({
    required DateTime now,
    Duration staleAfter = const Duration(minutes: 2),
  }) async {
    final int cutoffMillis = now.subtract(staleAfter).millisecondsSinceEpoch;
    final int nowMillis = now.millisecondsSinceEpoch;
    return (_database.update(_database.deferredSmsInterpretations)..where(
          (DeferredSmsInterpretations tbl) =>
              tbl.processingStatus.equals(
                DeferredSmsProcessingStatus.processing.dbValue,
              ) &
              (tbl.processingStartedAt.isNull() |
                  tbl.processingStartedAt.isSmallerOrEqualValue(cutoffMillis)),
        ))
        .write(
          DeferredSmsInterpretationsCompanion(
            processingStatus: Value(
              DeferredSmsProcessingStatus.deferred.dbValue,
            ),
            processingToken: const Value(null),
            processingStartedAt: const Value(null),
            nextRetryAt: Value(nowMillis),
            updatedAt: Value(nowMillis),
            lastError: const Value(
              'Recovered stale deferred processing lease.',
            ),
          ),
        );
  }

  @override
  Future<List<DeferredSmsInterpretation>> claimEligibleBatch({
    required String processingToken,
    required DateTime now,
    int limit = 20,
    Duration staleAfter = const Duration(minutes: 2),
  }) async {
    final String trimmedToken = processingToken.trim();
    if (trimmedToken.isEmpty) {
      throw ArgumentError.value(
        processingToken,
        'processingToken',
        'processingToken must not be empty.',
      );
    }

    return _database.transaction(() async {
      await reclaimStaleProcessing(now: now, staleAfter: staleAfter);
      final int nowMillis = now.millisecondsSinceEpoch;
      final int safeLimit = limit.clamp(1, 100);

      final List<DeferredSmsInterpretationEntry> candidates =
          await (_database.select(_database.deferredSmsInterpretations)
                ..where(
                  (DeferredSmsInterpretations tbl) =>
                      (tbl.processingStatus.equals(
                            DeferredSmsProcessingStatus.queued.dbValue,
                          ) |
                          tbl.processingStatus.equals(
                            DeferredSmsProcessingStatus.deferred.dbValue,
                          )) &
                      (tbl.nextRetryAt.isNull() |
                          tbl.nextRetryAt.isSmallerOrEqualValue(nowMillis)) &
                      tbl.expiresAt.isBiggerThanValue(nowMillis),
                )
                ..orderBy([
                  (DeferredSmsInterpretations tbl) =>
                      OrderingTerm.asc(tbl.createdAt),
                ])
                ..limit(safeLimit))
              .get();

      final List<DeferredSmsInterpretation> claimed =
          <DeferredSmsInterpretation>[];
      for (final DeferredSmsInterpretationEntry row in candidates) {
        final int updated =
            await (_database.update(_database.deferredSmsInterpretations)
                  ..where(
                    (DeferredSmsInterpretations tbl) =>
                        tbl.id.equals(row.id) &
                        (tbl.processingStatus.equals(
                              DeferredSmsProcessingStatus.queued.dbValue,
                            ) |
                            tbl.processingStatus.equals(
                              DeferredSmsProcessingStatus.deferred.dbValue,
                            )),
                  ))
                .write(
                  DeferredSmsInterpretationsCompanion(
                    processingStatus: Value(
                      DeferredSmsProcessingStatus.processing.dbValue,
                    ),
                    processingToken: Value(trimmedToken),
                    processingStartedAt: Value(nowMillis),
                    lastAttemptedAt: Value(nowMillis),
                    updatedAt: Value(nowMillis),
                  ),
                );
        if (updated == 1) {
          claimed.add(
            _fromEntry(row).copyWith(
              processingStatus: DeferredSmsProcessingStatus.processing,
              processingToken: trimmedToken,
              processingStartedAt: now,
              lastAttemptedAt: now,
              updatedAt: now,
            ),
          );
        }
      }
      return List<DeferredSmsInterpretation>.unmodifiable(claimed);
    });
  }

  @override
  Future<bool> markDeferredForRetry({
    required String id,
    required String processingToken,
    required DateTime nextRetryAt,
    required DateTime updatedAt,
    String? error,
    String? deferralReason,
  }) async {
    return _database.transaction(() async {
      final DeferredSmsInterpretationEntry? current =
          await (_database.select(_database.deferredSmsInterpretations)..where(
                (DeferredSmsInterpretations tbl) =>
                    tbl.id.equals(id) &
                    tbl.processingStatus.equals(
                      DeferredSmsProcessingStatus.processing.dbValue,
                    ) &
                    tbl.processingToken.equals(processingToken.trim()),
              ))
              .getSingleOrNull();
      if (current == null) {
        return false;
      }

      final int affected =
          await (_database.update(_database.deferredSmsInterpretations)..where(
                (DeferredSmsInterpretations tbl) =>
                    tbl.id.equals(id) &
                    tbl.processingToken.equals(processingToken.trim()),
              ))
              .write(
                DeferredSmsInterpretationsCompanion(
                  processingStatus: Value(
                    DeferredSmsProcessingStatus.deferred.dbValue,
                  ),
                  retryCount: Value(current.retryCount + 1),
                  nextRetryAt: Value(nextRetryAt.millisecondsSinceEpoch),
                  updatedAt: Value(updatedAt.millisecondsSinceEpoch),
                  processingToken: const Value(null),
                  processingStartedAt: const Value(null),
                  lastError: error == null
                      ? const Value.absent()
                      : Value(error),
                  deferralReason: deferralReason == null
                      ? const Value.absent()
                      : Value(deferralReason),
                ),
              );
      return affected == 1;
    });
  }

  @override
  Future<bool> markFailed({
    required String id,
    required String processingToken,
    required DateTime updatedAt,
    required String error,
    String? deferralReason,
    bool? scrubContent,
  }) async {
    return _database.transaction(() async {
      final DeferredSmsInterpretationEntry? current =
          await (_database.select(_database.deferredSmsInterpretations)..where(
                (DeferredSmsInterpretations tbl) =>
                    tbl.id.equals(id) &
                    tbl.processingStatus.equals(
                      DeferredSmsProcessingStatus.processing.dbValue,
                    ) &
                    tbl.processingToken.equals(processingToken.trim()),
              ))
              .getSingleOrNull();
      if (current == null) {
        return false;
      }

      final String effectiveReason = deferralReason ?? current.deferralReason;
      final bool isUncertain =
          effectiveReason ==
          DeferredSmsInterpretation.uncertainIdempotencyReason;
      final bool shouldScrub = scrubContent ?? !isUncertain;
      final int updatedMillis = updatedAt.millisecondsSinceEpoch;

      final int affected =
          await (_database.update(_database.deferredSmsInterpretations)..where(
                (DeferredSmsInterpretations tbl) =>
                    tbl.id.equals(id) &
                    tbl.processingToken.equals(processingToken.trim()),
              ))
              .write(
                DeferredSmsInterpretationsCompanion(
                  processingStatus: Value(
                    DeferredSmsProcessingStatus.failed.dbValue,
                  ),
                  retryCount: Value(current.retryCount + 1),
                  nextRetryAt: const Value(null),
                  updatedAt: Value(updatedMillis),
                  resolvedAt: isUncertain
                      ? const Value.absent()
                      : Value(updatedMillis),
                  processingToken: const Value(null),
                  processingStartedAt: const Value(null),
                  lastError: Value(error),
                  deferralReason: deferralReason == null
                      ? const Value.absent()
                      : Value(deferralReason),
                  originalBody: shouldScrub
                      ? const Value(null)
                      : const Value.absent(),
                  normalizedBody: shouldScrub
                      ? const Value('')
                      : const Value.absent(),
                ),
              );
      return affected == 1;
    });
  }

  @override
  Future<bool> markResolved({
    required String id,
    required String processingToken,
    required DateTime resolvedAt,
    bool scrubOriginalBody = true,
  }) async {
    final int resolvedMillis = resolvedAt.millisecondsSinceEpoch;
    final int affected =
        await (_database.update(_database.deferredSmsInterpretations)..where(
              (DeferredSmsInterpretations tbl) =>
                  tbl.id.equals(id) &
                  tbl.processingStatus.equals(
                    DeferredSmsProcessingStatus.processing.dbValue,
                  ) &
                  tbl.processingToken.equals(processingToken.trim()),
            ))
            .write(
              DeferredSmsInterpretationsCompanion(
                processingStatus: Value(
                  DeferredSmsProcessingStatus.resolved.dbValue,
                ),
                resolvedAt: Value(resolvedMillis),
                updatedAt: Value(resolvedMillis),
                processingToken: const Value(null),
                processingStartedAt: const Value(null),
                nextRetryAt: const Value(null),
                originalBody: scrubOriginalBody
                    ? const Value(null)
                    : const Value.absent(),
                normalizedBody: scrubOriginalBody
                    ? const Value('')
                    : const Value.absent(),
              ),
            );
    return affected == 1;
  }

  @override
  Future<bool> markDiscarded({
    required String id,
    required String processingToken,
    required DateTime resolvedAt,
    String? reason,
    bool scrubOriginalBody = true,
  }) async {
    final int resolvedMillis = resolvedAt.millisecondsSinceEpoch;
    final int affected =
        await (_database.update(_database.deferredSmsInterpretations)..where(
              (DeferredSmsInterpretations tbl) =>
                  tbl.id.equals(id) &
                  tbl.processingStatus.equals(
                    DeferredSmsProcessingStatus.processing.dbValue,
                  ) &
                  tbl.processingToken.equals(processingToken.trim()),
            ))
            .write(
              DeferredSmsInterpretationsCompanion(
                processingStatus: Value(
                  DeferredSmsProcessingStatus.discarded.dbValue,
                ),
                resolvedAt: Value(resolvedMillis),
                updatedAt: Value(resolvedMillis),
                processingToken: const Value(null),
                processingStartedAt: const Value(null),
                nextRetryAt: const Value(null),
                deferralReason: reason == null
                    ? const Value.absent()
                    : Value(reason),
                originalBody: scrubOriginalBody
                    ? const Value(null)
                    : const Value.absent(),
                normalizedBody: scrubOriginalBody
                    ? const Value('')
                    : const Value.absent(),
              ),
            );
    return affected == 1;
  }

  @override
  Future<bool> requeueForManualRetry({
    required String id,
    required DateTime now,
  }) async {
    return _database.transaction(() async {
      final DeferredSmsInterpretationEntry? row =
          await (_database.select(_database.deferredSmsInterpretations)
                ..where((DeferredSmsInterpretations tbl) => tbl.id.equals(id)))
              .getSingleOrNull();
      if (row == null) {
        return false;
      }
      final DeferredSmsInterpretation record = _fromEntry(row);
      if (!record.isEligibleForManualRetry(now: now)) {
        return false;
      }

      final int nowMillis = now.millisecondsSinceEpoch;
      final int affected =
          await (_database.update(_database.deferredSmsInterpretations)..where(
                (DeferredSmsInterpretations tbl) =>
                    tbl.id.equals(id) &
                    tbl.processingStatus.equals(row.processingStatus),
              ))
              .write(
                DeferredSmsInterpretationsCompanion(
                  processingStatus: Value(
                    DeferredSmsProcessingStatus.deferred.dbValue,
                  ),
                  retryCount: const Value(0),
                  nextRetryAt: Value(nowMillis),
                  updatedAt: Value(nowMillis),
                  resolvedAt: const Value(null),
                  processingToken: const Value(null),
                  processingStartedAt: const Value(null),
                  lastError: const Value(null),
                ),
              );
      return affected == 1;
    });
  }

  @override
  Future<bool> dismissManually({
    required String id,
    required DateTime resolvedAt,
    String reason = 'dismissed_by_user',
    Duration staleLeaseDuration = const Duration(minutes: 2),
  }) async {
    return _database.transaction(() async {
      final DeferredSmsInterpretationEntry? row =
          await (_database.select(_database.deferredSmsInterpretations)
                ..where((DeferredSmsInterpretations tbl) => tbl.id.equals(id)))
              .getSingleOrNull();
      if (row == null) {
        return false;
      }
      final DeferredSmsInterpretation record = _fromEntry(row);
      if (!record.canDismissManually(
        now: resolvedAt,
        staleLeaseDuration: staleLeaseDuration,
      )) {
        return false;
      }

      final int resolvedMillis = resolvedAt.millisecondsSinceEpoch;
      final int affected =
          await (_database.update(_database.deferredSmsInterpretations)..where(
                (DeferredSmsInterpretations tbl) =>
                    tbl.id.equals(id) &
                    tbl.processingStatus.equals(row.processingStatus),
              ))
              .write(
                DeferredSmsInterpretationsCompanion(
                  processingStatus: Value(
                    DeferredSmsProcessingStatus.discarded.dbValue,
                  ),
                  deferralReason: Value(reason),
                  resolvedAt: Value(resolvedMillis),
                  updatedAt: Value(resolvedMillis),
                  processingToken: const Value(null),
                  processingStartedAt: const Value(null),
                  nextRetryAt: const Value(null),
                  originalBody: const Value(null),
                  normalizedBody: const Value(''),
                ),
              );
      return affected == 1;
    });
  }

  @override
  Future<int> cleanupExpiredAndResolved({
    required DateTime now,
    Duration resolvedRetention = const Duration(days: 7),
    Duration rawSmsRetention = const Duration(days: 30),
    Duration staleLeaseDuration = const Duration(minutes: 2),
  }) async {
    final Duration safeRawRetention = rawSmsRetention.isNegative
        ? Duration.zero
        : rawSmsRetention;
    final Duration safeResolvedRetention = resolvedRetention.isNegative
        ? Duration.zero
        : resolvedRetention;
    final Duration effectiveMetadataRetention =
        safeRawRetention < safeResolvedRetention
        ? safeRawRetention
        : safeResolvedRetention;

    final int nowMillis = now.millisecondsSinceEpoch;
    final int staleCutoffMillis = now
        .subtract(staleLeaseDuration)
        .millisecondsSinceEpoch;
    final int rawRetentionCutoffMillis = now
        .subtract(safeRawRetention)
        .millisecondsSinceEpoch;
    final int purgeCutoffMillis = now
        .subtract(effectiveMetadataRetention)
        .millisecondsSinceEpoch;

    return _database.transaction(() async {
      // 1. Expire overdue non-leased queued/deferred/stale-processing rows.
      // Active valid processing leases are explicitly protected!
      final int expired =
          await (_database.update(_database.deferredSmsInterpretations)
                ..where((DeferredSmsInterpretations tbl) {
                  final Expression<bool> isActiveValidLease =
                      tbl.processingStatus.equals(
                        DeferredSmsProcessingStatus.processing.dbValue,
                      ) &
                      tbl.processingStartedAt.isNotNull() &
                      tbl.processingStartedAt.isBiggerThanValue(
                        staleCutoffMillis,
                      );
                  final Expression<bool> isNonTerminal =
                      tbl.processingStatus.equals(
                        DeferredSmsProcessingStatus.queued.dbValue,
                      ) |
                      tbl.processingStatus.equals(
                        DeferredSmsProcessingStatus.deferred.dbValue,
                      ) |
                      tbl.processingStatus.equals(
                        DeferredSmsProcessingStatus.processing.dbValue,
                      );
                  Expression<bool> isOverdue = tbl.expiresAt
                      .isSmallerOrEqualValue(nowMillis);
                  if (safeRawRetention > Duration.zero) {
                    isOverdue =
                        isOverdue |
                        tbl.createdAt.isSmallerOrEqualValue(
                          rawRetentionCutoffMillis,
                        );
                  }
                  return isNonTerminal & isActiveValidLease.not() & isOverdue;
                }))
              .write(
                DeferredSmsInterpretationsCompanion(
                  processingStatus: Value(
                    DeferredSmsProcessingStatus.discarded.dbValue,
                  ),
                  deferralReason: const Value('expired'),
                  resolvedAt: Value(nowMillis),
                  updatedAt: Value(nowMillis),
                  processingToken: const Value(null),
                  processingStartedAt: const Value(null),
                  nextRetryAt: const Value(null),
                  originalBody: const Value(null),
                  normalizedBody: const Value(''),
                ),
              );

      // 2. Scrub any resolved, discarded, or non-recoverable failed rows that
      // still contain SMS content (e.g. legacy rows created before B4.3C).
      // Recoverable trusted-sender failures (`llm_auth_failed`, etc.) and
      // `llm_idempotency_uncertain` rows retain content strictly within
      // `rawSmsRetention` and are scrubbed in Step 3 below.
      final int scrubbedTerminal =
          await (_database.update(_database.deferredSmsInterpretations)..where((
                DeferredSmsInterpretations tbl,
              ) {
                final Expression<bool> isNonRecoverableFailed =
                    tbl.processingStatus.equals(
                      DeferredSmsProcessingStatus.failed.dbValue,
                    ) &
                    tbl.deferralReason
                        .equals(
                          DeferredSmsInterpretation.uncertainIdempotencyReason,
                        )
                        .not() &
                    (tbl.senderTrustStatus.equals('verified').not() |
                        tbl.bankFormat.isNull() |
                        tbl.bankFormat.equals('') |
                        tbl.bankFormat.equals('unknown') |
                        tbl.deferralReason.isIn(
                          DeferredSmsInterpretation
                              .nonRecoverableFailureReasons,
                        ));
                return (tbl.processingStatus.equals(
                          DeferredSmsProcessingStatus.resolved.dbValue,
                        ) |
                        tbl.processingStatus.equals(
                          DeferredSmsProcessingStatus.discarded.dbValue,
                        ) |
                        isNonRecoverableFailed) &
                    (tbl.originalBody.isNotNull() |
                        tbl.normalizedBody.equals('').not());
              }))
              .write(
                DeferredSmsInterpretationsCompanion(
                  originalBody: const Value(null),
                  normalizedBody: const Value(''),
                  updatedAt: Value(nowMillis),
                ),
              );

      // 3. Scrub uncertain idempotency rows and any recoverable failed rows
      // once their configured raw SMS retention window elapses (or immediately
      // when rawSmsRetention == 0), preserving non-sensitive audit metadata
      // until purge.
      final int scrubbedUncertain =
          await (_database.update(_database.deferredSmsInterpretations)
                ..where((DeferredSmsInterpretations tbl) {
                  final Expression<bool> isFailedWithContent =
                      tbl.processingStatus.equals(
                        DeferredSmsProcessingStatus.failed.dbValue,
                      ) &
                      (tbl.originalBody.isNotNull() |
                          tbl.normalizedBody.equals('').not());
                  final Expression<bool> retentionElapsed =
                      safeRawRetention == Duration.zero
                      ? const Constant(true)
                      : (tbl.expiresAt.isSmallerOrEqualValue(nowMillis) |
                            tbl.createdAt.isSmallerOrEqualValue(
                              rawRetentionCutoffMillis,
                            ));
                  return isFailedWithContent & retentionElapsed;
                }))
              .write(
                DeferredSmsInterpretationsCompanion(
                  originalBody: const Value(null),
                  normalizedBody: const Value(''),
                  resolvedAt: Value(nowMillis),
                  updatedAt: Value(nowMillis),
                ),
              );

      // 4. Purge scrubbed terminal metadata rows (`resolved`, `discarded`,
      // `failed`) whose retention period has elapsed. Uncertain rows are only
      // purged after their content has been scrubbed and retention elapsed.
      final int purged =
          await (_database.delete(_database.deferredSmsInterpretations)..where((
                DeferredSmsInterpretations tbl,
              ) {
                final Expression<bool> isTerminal =
                    tbl.processingStatus.equals(
                      DeferredSmsProcessingStatus.resolved.dbValue,
                    ) |
                    tbl.processingStatus.equals(
                      DeferredSmsProcessingStatus.discarded.dbValue,
                    ) |
                    tbl.processingStatus.equals(
                      DeferredSmsProcessingStatus.failed.dbValue,
                    );
                final Expression<bool> isScrubbed =
                    tbl.originalBody.isNull() & tbl.normalizedBody.equals('');
                final Expression<bool> isAgedOut =
                    (tbl.resolvedAt.isNotNull() &
                        tbl.resolvedAt.isSmallerOrEqualValue(
                          purgeCutoffMillis,
                        )) |
                    (tbl.resolvedAt.isNull() &
                        tbl.updatedAt.isSmallerOrEqualValue(purgeCutoffMillis));
                return isTerminal & isScrubbed & isAgedOut;
              }))
              .go();

      return expired + scrubbedTerminal + scrubbedUncertain + purged;
    });
  }

  @override
  Future<DeferredSmsScheduleSummary> getRetryScheduleSummary({
    required DateTime now,
    Duration staleAfter = const Duration(minutes: 2),
  }) async {
    final int nowMillis = now.millisecondsSinceEpoch;
    final List<DeferredSmsInterpretationEntry> rows =
        await (_database.select(_database.deferredSmsInterpretations)..where(
              (DeferredSmsInterpretations tbl) =>
                  (tbl.processingStatus.equals(
                        DeferredSmsProcessingStatus.queued.dbValue,
                      ) |
                      tbl.processingStatus.equals(
                        DeferredSmsProcessingStatus.deferred.dbValue,
                      ) |
                      tbl.processingStatus.equals(
                        DeferredSmsProcessingStatus.processing.dbValue,
                      )) &
                  tbl.expiresAt.isBiggerThanValue(nowMillis),
            ))
            .get();
    return _summarizeRetrySchedule(
      records: rows.map(_fromEntry),
      now: now,
      staleAfter: staleAfter,
    );
  }

  static DeferredSmsScheduleSummary _summarizeRetrySchedule({
    required Iterable<DeferredSmsInterpretation> records,
    required DateTime now,
    required Duration staleAfter,
  }) {
    final DateTime staleCutoff = now.subtract(staleAfter);
    int dueNowCount = 0;
    int scheduledFutureCount = 0;
    int activeProcessingCount = 0;
    int staleProcessingCount = 0;
    DateTime? earliestEligible;
    DateTime? earliestActiveLeaseExpiry;

    void recordEligible(DateTime candidate) {
      if (earliestEligible == null || candidate.isBefore(earliestEligible!)) {
        earliestEligible = candidate;
      }
    }

    for (final DeferredSmsInterpretation item in records) {
      if (!item.expiresAt.isAfter(now)) {
        continue;
      }
      if (item.isUncertain ||
          item.processingStatus == DeferredSmsProcessingStatus.failed ||
          item.processingStatus == DeferredSmsProcessingStatus.resolved ||
          item.processingStatus == DeferredSmsProcessingStatus.discarded) {
        continue;
      }

      switch (item.processingStatus) {
        case DeferredSmsProcessingStatus.queued:
        case DeferredSmsProcessingStatus.deferred:
          final DateTime? retryAt = item.nextRetryAt;
          if (retryAt == null || !retryAt.isAfter(now)) {
            dueNowCount += 1;
            recordEligible(retryAt ?? now);
          } else {
            scheduledFutureCount += 1;
            recordEligible(retryAt);
          }
        case DeferredSmsProcessingStatus.processing:
          final DateTime? startedAt = item.processingStartedAt;
          if (startedAt == null || !startedAt.isAfter(staleCutoff)) {
            staleProcessingCount += 1;
            recordEligible(now);
          } else {
            activeProcessingCount += 1;
            final DateTime leaseExpiry = startedAt.add(staleAfter);
            if (earliestActiveLeaseExpiry == null ||
                leaseExpiry.isBefore(earliestActiveLeaseExpiry)) {
              earliestActiveLeaseExpiry = leaseExpiry;
            }
          }
        case DeferredSmsProcessingStatus.resolved:
        case DeferredSmsProcessingStatus.discarded:
        case DeferredSmsProcessingStatus.failed:
          break;
      }
    }

    return DeferredSmsScheduleSummary(
      dueNowCount: dueNowCount,
      scheduledFutureCount: scheduledFutureCount,
      activeProcessingCount: activeProcessingCount,
      staleProcessingCount: staleProcessingCount,
      earliestEligibleRetryAt: earliestEligible,
      earliestActiveLeaseExpiryAt: earliestActiveLeaseExpiry,
    );
  }

  static String? _sanitizeBankFormat(String? bankFormat) {
    final String trimmed = bankFormat?.trim() ?? '';
    if (trimmed.isEmpty || trimmed == 'unknown') {
      return null;
    }
    return trimmed;
  }

  DeferredSmsInterpretation _fromEntry(DeferredSmsInterpretationEntry entry) {
    return DeferredSmsInterpretation(
      id: entry.id,
      idempotencyFingerprint: entry.idempotencyFingerprint,
      originalSender: entry.originalSender,
      normalizedSender: entry.normalizedSender,
      originalBody: entry.originalBody,
      normalizedBody: entry.normalizedBody,
      notificationReceivedAt: DateTime.fromMillisecondsSinceEpoch(
        entry.notificationReceivedAt,
      ),
      bankFormat: _sanitizeBankFormat(entry.bankFormat),
      senderTrustStatus: entry.senderTrustStatus,
      processingStatus: DeferredSmsProcessingStatus.fromDbValue(
        entry.processingStatus,
      ),
      deferralReason: entry.deferralReason,
      retryCount: entry.retryCount,
      lastAttemptedAt: entry.lastAttemptedAt == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(entry.lastAttemptedAt!),
      nextRetryAt: entry.nextRetryAt == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(entry.nextRetryAt!),
      processingToken: entry.processingToken,
      processingStartedAt: entry.processingStartedAt == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(entry.processingStartedAt!),
      lastError: entry.lastError,
      createdAt: DateTime.fromMillisecondsSinceEpoch(entry.createdAt),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(entry.updatedAt),
      resolvedAt: entry.resolvedAt == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(entry.resolvedAt!),
      expiresAt: DateTime.fromMillisecondsSinceEpoch(entry.expiresAt),
    );
  }
}

/// In-memory [DeferredSmsRepository] for unit tests.
class InMemoryDeferredSmsRepository implements DeferredSmsRepository {
  /// Creates an [InMemoryDeferredSmsRepository].
  InMemoryDeferredSmsRepository({List<DeferredSmsInterpretation>? initial})
    : _items = List<DeferredSmsInterpretation>.of(initial ?? const []);

  final List<DeferredSmsInterpretation> _items;

  /// Direct access for unit test verification.
  List<DeferredSmsInterpretation> get rawItems => _items;

  @override
  Future<bool> enqueueIfAbsent(DeferredSmsInterpretation record) async {
    final bool exists = _items.any(
      (DeferredSmsInterpretation item) =>
          item.id == record.id ||
          item.idempotencyFingerprint == record.idempotencyFingerprint,
    );
    if (exists) {
      return false;
    }
    _items.add(
      record.copyWith(
        bankFormat: DriftDeferredSmsRepository._sanitizeBankFormat(
          record.bankFormat,
        ),
        clearBankFormat:
            DriftDeferredSmsRepository._sanitizeBankFormat(record.bankFormat) ==
            null,
      ),
    );
    return true;
  }

  @override
  Future<DeferredSmsInterpretation?> getById(String id) async {
    for (final DeferredSmsInterpretation item in _items) {
      if (item.id == id) {
        return item;
      }
    }
    return null;
  }

  @override
  Future<DeferredSmsInterpretation?> getByFingerprint(
    String idempotencyFingerprint,
  ) async {
    for (final DeferredSmsInterpretation item in _items) {
      if (item.idempotencyFingerprint == idempotencyFingerprint) {
        return item;
      }
    }
    return null;
  }

  @override
  Future<List<DeferredSmsInterpretation>> getRecords({
    DeferredSmsProcessingStatus? status,
  }) async {
    final List<DeferredSmsInterpretation> filtered =
        _items
            .where(
              (DeferredSmsInterpretation item) =>
                  status == null || item.processingStatus == status,
            )
            .toList(growable: false)
          ..sort(
            (DeferredSmsInterpretation a, DeferredSmsInterpretation b) =>
                b.createdAt.compareTo(a.createdAt),
          );
    return List.unmodifiable(filtered);
  }

  @override
  Future<int> reclaimStaleProcessing({
    required DateTime now,
    Duration staleAfter = const Duration(minutes: 2),
  }) async {
    final DateTime cutoff = now.subtract(staleAfter);
    int reclaimed = 0;
    for (int i = 0; i < _items.length; i++) {
      final DeferredSmsInterpretation item = _items[i];
      if (item.processingStatus == DeferredSmsProcessingStatus.processing &&
          (item.processingStartedAt == null ||
              !item.processingStartedAt!.isAfter(cutoff))) {
        _items[i] = item.copyWith(
          processingStatus: DeferredSmsProcessingStatus.deferred,
          clearProcessingToken: true,
          clearProcessingStartedAt: true,
          nextRetryAt: now,
          updatedAt: now,
          lastError: 'Recovered stale deferred processing lease.',
        );
        reclaimed += 1;
      }
    }
    return reclaimed;
  }

  @override
  Future<List<DeferredSmsInterpretation>> claimEligibleBatch({
    required String processingToken,
    required DateTime now,
    int limit = 20,
    Duration staleAfter = const Duration(minutes: 2),
  }) async {
    final String trimmedToken = processingToken.trim();
    if (trimmedToken.isEmpty) {
      throw ArgumentError.value(
        processingToken,
        'processingToken',
        'processingToken must not be empty.',
      );
    }

    await reclaimStaleProcessing(now: now, staleAfter: staleAfter);
    final int safeLimit = limit.clamp(1, 100);
    final List<int> eligibleIndices = <int>[];
    for (int i = 0; i < _items.length; i++) {
      final DeferredSmsInterpretation item = _items[i];
      final bool retryDue =
          item.nextRetryAt == null || !item.nextRetryAt!.isAfter(now);
      final bool notExpired = item.expiresAt.isAfter(now);
      if (item.processingStatus.isRunnable && retryDue && notExpired) {
        eligibleIndices.add(i);
      }
    }
    eligibleIndices.sort(
      (int a, int b) => _items[a].createdAt.compareTo(_items[b].createdAt),
    );

    final List<DeferredSmsInterpretation> claimed =
        <DeferredSmsInterpretation>[];
    for (final int index in eligibleIndices.take(safeLimit)) {
      final DeferredSmsInterpretation updated = _items[index].copyWith(
        processingStatus: DeferredSmsProcessingStatus.processing,
        processingToken: trimmedToken,
        processingStartedAt: now,
        lastAttemptedAt: now,
        updatedAt: now,
      );
      _items[index] = updated;
      claimed.add(updated);
    }
    return List.unmodifiable(claimed);
  }

  @override
  Future<bool> markDeferredForRetry({
    required String id,
    required String processingToken,
    required DateTime nextRetryAt,
    required DateTime updatedAt,
    String? error,
    String? deferralReason,
  }) async {
    final int index = _findOwnedProcessingIndex(id, processingToken);
    if (index < 0) {
      return false;
    }
    final DeferredSmsInterpretation item = _items[index];
    _items[index] = item.copyWith(
      processingStatus: DeferredSmsProcessingStatus.deferred,
      retryCount: item.retryCount + 1,
      nextRetryAt: nextRetryAt,
      updatedAt: updatedAt,
      clearProcessingToken: true,
      clearProcessingStartedAt: true,
      lastError: error ?? item.lastError,
      deferralReason: deferralReason ?? item.deferralReason,
    );
    return true;
  }

  @override
  Future<bool> markFailed({
    required String id,
    required String processingToken,
    required DateTime updatedAt,
    required String error,
    String? deferralReason,
    bool? scrubContent,
  }) async {
    final int index = _findOwnedProcessingIndex(id, processingToken);
    if (index < 0) {
      return false;
    }
    final DeferredSmsInterpretation item = _items[index];
    final String effectiveReason = deferralReason ?? item.deferralReason;
    final bool isUncertain =
        effectiveReason == DeferredSmsInterpretation.uncertainIdempotencyReason;
    final bool shouldScrub = scrubContent ?? !isUncertain;
    _items[index] = item.copyWith(
      processingStatus: DeferredSmsProcessingStatus.failed,
      retryCount: item.retryCount + 1,
      clearNextRetryAt: true,
      updatedAt: updatedAt,
      resolvedAt: isUncertain ? item.resolvedAt : updatedAt,
      clearProcessingToken: true,
      clearProcessingStartedAt: true,
      lastError: error,
      deferralReason: deferralReason ?? item.deferralReason,
      clearOriginalBody: shouldScrub,
      clearNormalizedBody: shouldScrub,
    );
    return true;
  }

  @override
  Future<bool> markResolved({
    required String id,
    required String processingToken,
    required DateTime resolvedAt,
    bool scrubOriginalBody = true,
  }) async {
    final int index = _findOwnedProcessingIndex(id, processingToken);
    if (index < 0) {
      return false;
    }
    _items[index] = _items[index].copyWith(
      processingStatus: DeferredSmsProcessingStatus.resolved,
      resolvedAt: resolvedAt,
      updatedAt: resolvedAt,
      clearProcessingToken: true,
      clearProcessingStartedAt: true,
      clearNextRetryAt: true,
      clearOriginalBody: scrubOriginalBody,
      clearNormalizedBody: scrubOriginalBody,
    );
    return true;
  }

  @override
  Future<bool> markDiscarded({
    required String id,
    required String processingToken,
    required DateTime resolvedAt,
    String? reason,
    bool scrubOriginalBody = true,
  }) async {
    final int index = _findOwnedProcessingIndex(id, processingToken);
    if (index < 0) {
      return false;
    }
    _items[index] = _items[index].copyWith(
      processingStatus: DeferredSmsProcessingStatus.discarded,
      resolvedAt: resolvedAt,
      updatedAt: resolvedAt,
      clearProcessingToken: true,
      clearProcessingStartedAt: true,
      clearNextRetryAt: true,
      deferralReason: reason ?? _items[index].deferralReason,
      clearOriginalBody: scrubOriginalBody,
      clearNormalizedBody: scrubOriginalBody,
    );
    return true;
  }

  @override
  Future<int> cleanupExpiredAndResolved({
    required DateTime now,
    Duration resolvedRetention = const Duration(days: 7),
    Duration rawSmsRetention = const Duration(days: 30),
    Duration staleLeaseDuration = const Duration(minutes: 2),
  }) async {
    final Duration safeRawRetention = rawSmsRetention.isNegative
        ? Duration.zero
        : rawSmsRetention;
    final Duration safeResolvedRetention = resolvedRetention.isNegative
        ? Duration.zero
        : resolvedRetention;
    final Duration effectiveMetadataRetention =
        safeRawRetention < safeResolvedRetention
        ? safeRawRetention
        : safeResolvedRetention;

    final DateTime staleCutoff = now.subtract(staleLeaseDuration);
    final DateTime rawRetentionCutoff = now.subtract(safeRawRetention);
    final DateTime purgeCutoff = now.subtract(effectiveMetadataRetention);
    int affected = 0;

    for (int i = 0; i < _items.length; i++) {
      final DeferredSmsInterpretation item = _items[i];
      final bool isActiveValidLease =
          item.processingStatus == DeferredSmsProcessingStatus.processing &&
          item.processingStartedAt != null &&
          item.processingStartedAt!.isAfter(staleCutoff);

      // 1. Expire overdue non-leased queued/deferred/stale-processing rows.
      if (!isActiveValidLease &&
          (item.processingStatus == DeferredSmsProcessingStatus.queued ||
              item.processingStatus == DeferredSmsProcessingStatus.deferred ||
              item.processingStatus ==
                  DeferredSmsProcessingStatus.processing)) {
        final bool isOverdue =
            !item.expiresAt.isAfter(now) ||
            (safeRawRetention > Duration.zero &&
                !item.createdAt.isAfter(rawRetentionCutoff));
        if (isOverdue) {
          _items[i] = item.copyWith(
            processingStatus: DeferredSmsProcessingStatus.discarded,
            deferralReason: 'expired',
            resolvedAt: now,
            updatedAt: now,
            clearProcessingToken: true,
            clearProcessingStartedAt: true,
            clearNextRetryAt: true,
            clearOriginalBody: true,
            clearNormalizedBody: true,
          );
          affected += 1;
          continue;
        }
      }

      // 2. Scrub any resolved, discarded, or non-recoverable failed rows with content.
      final bool isNonRecoverableFailed =
          item.processingStatus == DeferredSmsProcessingStatus.failed &&
          !item.isUncertain &&
          (!item.hasVerifiedTrustedSender ||
              DeferredSmsInterpretation.nonRecoverableFailureReasons.contains(
                item.deferralReason,
              ));
      final bool isNonUncertainTerminal =
          item.processingStatus == DeferredSmsProcessingStatus.resolved ||
          item.processingStatus == DeferredSmsProcessingStatus.discarded ||
          isNonRecoverableFailed;
      if (isNonUncertainTerminal && !item.hasScrubbedContent) {
        _items[i] = item.copyWith(
          updatedAt: now,
          clearOriginalBody: true,
          clearNormalizedBody: true,
        );
        affected += 1;
        continue;
      }

      // 3. Scrub uncertain idempotency rows and any recoverable failed rows
      // once raw SMS retention elapses.
      if (item.processingStatus == DeferredSmsProcessingStatus.failed &&
          !item.hasScrubbedContent) {
        final bool retentionElapsed =
            safeRawRetention == Duration.zero ||
            !item.expiresAt.isAfter(now) ||
            !item.createdAt.isAfter(rawRetentionCutoff);
        if (retentionElapsed) {
          _items[i] = item.copyWith(
            resolvedAt: now,
            updatedAt: now,
            clearOriginalBody: true,
            clearNormalizedBody: true,
          );
          affected += 1;
        }
      }
    }

    // 4. Purge scrubbed terminal metadata rows past metadata retention.
    final int beforeLength = _items.length;
    _items.removeWhere((DeferredSmsInterpretation item) {
      final bool isTerminal =
          item.processingStatus == DeferredSmsProcessingStatus.resolved ||
          item.processingStatus == DeferredSmsProcessingStatus.discarded ||
          item.processingStatus == DeferredSmsProcessingStatus.failed;
      if (!isTerminal || !item.hasScrubbedContent) {
        return false;
      }
      final DateTime referenceTime = item.resolvedAt ?? item.updatedAt;
      return !referenceTime.isAfter(purgeCutoff);
    });
    affected += beforeLength - _items.length;
    return affected;
  }

  @override
  Future<bool> requeueForManualRetry({
    required String id,
    required DateTime now,
  }) async {
    final int idx = _items.indexWhere(
      (DeferredSmsInterpretation item) => item.id == id,
    );
    if (idx < 0) {
      return false;
    }
    final DeferredSmsInterpretation current = _items[idx];
    if (!current.isEligibleForManualRetry(now: now)) {
      return false;
    }
    _items[idx] = current.copyWith(
      processingStatus: DeferredSmsProcessingStatus.deferred,
      retryCount: 0,
      nextRetryAt: now,
      updatedAt: now,
      clearResolvedAt: true,
      clearProcessingToken: true,
      clearProcessingStartedAt: true,
      clearLastError: true,
    );
    return true;
  }

  @override
  Future<bool> dismissManually({
    required String id,
    required DateTime resolvedAt,
    String reason = 'dismissed_by_user',
    Duration staleLeaseDuration = const Duration(minutes: 2),
  }) async {
    final int idx = _items.indexWhere(
      (DeferredSmsInterpretation item) => item.id == id,
    );
    if (idx < 0) {
      return false;
    }
    final DeferredSmsInterpretation current = _items[idx];
    if (!current.canDismissManually(
      now: resolvedAt,
      staleLeaseDuration: staleLeaseDuration,
    )) {
      return false;
    }
    _items[idx] = current.copyWith(
      processingStatus: DeferredSmsProcessingStatus.discarded,
      deferralReason: reason,
      resolvedAt: resolvedAt,
      updatedAt: resolvedAt,
      clearProcessingToken: true,
      clearProcessingStartedAt: true,
      clearNextRetryAt: true,
      clearOriginalBody: true,
      clearNormalizedBody: true,
    );
    return true;
  }

  @override
  Future<DeferredSmsScheduleSummary> getRetryScheduleSummary({
    required DateTime now,
    Duration staleAfter = const Duration(minutes: 2),
  }) async {
    return DriftDeferredSmsRepository._summarizeRetrySchedule(
      records: _items,
      now: now,
      staleAfter: staleAfter,
    );
  }

  int _findOwnedProcessingIndex(String id, String processingToken) {
    final String trimmedToken = processingToken.trim();
    return _items.indexWhere(
      (DeferredSmsInterpretation item) =>
          item.id == id &&
          item.processingStatus == DeferredSmsProcessingStatus.processing &&
          item.processingToken == trimmedToken,
    );
  }
}
