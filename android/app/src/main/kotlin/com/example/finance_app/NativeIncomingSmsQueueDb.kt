package com.example.finance_app

import android.content.ContentValues
import android.content.Context
import android.database.Cursor
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper
import android.os.Build
import androidx.annotation.VisibleForTesting
import java.security.MessageDigest
import java.util.concurrent.locks.ReentrantLock
import kotlin.concurrent.withLock

/**
 * Outcome of inserting an incoming notification into [NativeIncomingSmsQueueDb].
 */
data class EnqueueIncomingResult(
  val inserted: Boolean,
  val queueId: Long,
  val exactFingerprint: String,
)

/**
 * Snapshot of active persistent engine ownership in `native_sync_lease`.
 */
data class SyncLeaseSnapshot(
  val ownerToken: String?,
  val engineKind: String?,
  val expiresAtMs: Long?,
  val isActive: Boolean,
)

/**
 * Summary counts for native staging queues and failure recovery diagnostics.
 */
data class QueueDiagnosticsSnapshot(
  val queuedIncomingCount: Int,
  val processingIncomingCount: Int,
  val failedIncomingCount: Int,
  val rejectedIncomingCount: Int = 0,
  val queuedActionCount: Int,
  val processingActionCount: Int,
  val failedActionCount: Int,
  val runnableIncomingCount: Int,
  val runnableActionCount: Int,
  val staleReclaimableCount: Int,
  val failedIncomingItems: List<Map<String, Any?>>,
  val rejectedIncomingItems: List<Map<String, Any?>> = emptyList(),
  val failedActionItems: List<Map<String, Any?>>,
  val earliestQueuedRetryAtMs: Long? = null,
  val earliestRetryRequiresConnectivity: Boolean = false,
  val runnableWithoutNetworkCount: Int = runnableIncomingCount + runnableActionCount,
  val runnableNetworkCount: Int = 0,
) {
  val hasRunnableWork: Boolean
    get() = runnableIncomingCount > 0 || runnableActionCount > 0 || staleReclaimableCount > 0

  val hasImmediateOfflineWork: Boolean
    get() = runnableWithoutNetworkCount > 0

  val hasOnlyNetworkGatedRunnableWork: Boolean
    get() = runnableWithoutNetworkCount == 0 && runnableNetworkCount > 0

  val hasAnyUnfinishedWork: Boolean
    get() = queuedIncomingCount > 0 ||
      processingIncomingCount > 0 ||
      queuedActionCount > 0 ||
      processingActionCount > 0

  fun toMap(): Map<String, Any?> = mapOf(
    "queuedIncomingCount" to queuedIncomingCount,
    "processingIncomingCount" to processingIncomingCount,
    "failedIncomingCount" to failedIncomingCount,
    "rejectedIncomingCount" to rejectedIncomingCount,
    "queuedActionCount" to queuedActionCount,
    "processingActionCount" to processingActionCount,
    "failedActionCount" to failedActionCount,
    "failedIncomingItems" to failedIncomingItems,
    "rejectedIncomingItems" to rejectedIncomingItems,
    "failedActionItems" to failedActionItems,
    "earliestRetryRequiresConnectivity" to earliestRetryRequiresConnectivity,
  )
}

/**
 * Persistent SQLite staging database (`native_incoming_sms_queue.db`) owned
 * exclusively by Android native components.
 *
 * Uses WAL + busy timeout and serializes all write mutations through a single
 * non-nested `ReentrantLock` + `beginTransactionNonExclusive()` wrapper so
 * `NotificationListenerService`, `BroadcastReceiver`, `WorkManager`, and
 * `MainActivity` never conflict or overlap with Drift's separate `finance_app`
 * database.
 */
class NativeIncomingSmsQueueDb @VisibleForTesting internal constructor(
  context: Context,
  dbName: String = DATABASE_NAME,
) : SQLiteOpenHelper(context.applicationContext, dbName, null, DATABASE_VERSION) {

  companion object {
    const val DATABASE_NAME = "native_incoming_sms_queue.db"
    const val DATABASE_VERSION = 3

    const val TABLE_INCOMING = "incoming_notification_queue"
    const val TABLE_ACTIONS = "pending_native_actions"
    const val TABLE_LEASE = "native_sync_lease"
    const val TABLE_PROCESSED_FINGERPRINTS = "processed_incoming_fingerprints"

    const val STATUS_QUEUED = "queued"
    const val STATUS_PROCESSING = "processing"
    const val STATUS_FAILED = "failed"
    const val STATUS_REJECTED = "rejected"

    const val REJECTION_UNVERIFIED_SENDER = "unverified_sender"
    const val REJECTION_UNKNOWN_SENDER = "unknown_sender"
    const val REJECTION_SENDER_BODY_CONFLICT = "sender_body_conflict"
    const val REJECTION_UNSUPPORTED_FORMAT = "unsupported_bank_format"
    const val REJECTION_MISSING_AMOUNT = "missing_amount"
    const val REJECTION_UNKNOWN_DIRECTION = "unknown_transaction_type"
    const val REJECTION_MISSING_DESCRIPTION = "missing_description"

    const val ACTION_ACCEPT = "accept"
    const val ACTION_DISMISS = "dismiss"

    const val ENGINE_MAIN = "main"
    const val ENGINE_HEADLESS = "headless"

    const val STALE_PROCESSING_TIMEOUT_MS = 120_000L
    const val LEASE_TTL_MS = 120_000L
    const val MAX_ATTEMPTS = 3

    /**
     * Conservative maximum retention TTL (7 days) for terminal `'failed'`
     * staging records so raw SMS payloads are never retained indefinitely after
     * exhausting retries.
     */
    const val FAILED_ITEM_RETENTION_TTL_MS = 7L * 24L * 60L * 60L * 1000L

    private val BACKOFF_DELAYS_MS = longArrayOf(10_000L, 60_000L, 300_000L)

    @Volatile
    private var instance: NativeIncomingSmsQueueDb? = null

    fun getInstance(context: Context): NativeIncomingSmsQueueDb {
      return instance ?: synchronized(this) {
        instance ?: NativeIncomingSmsQueueDb(context.applicationContext).also { created ->
          instance = created
        }
      }
    }

    @VisibleForTesting
    internal fun resetInstanceForTesting() {
      synchronized(this) {
        try {
          instance?.close()
        } finally {
          instance = null
        }
      }
    }

    /**
     * Computes deterministic SHA-256 fingerprint across `(notificationKey,
     * effectiveTimestampMs, trimmedBody)`, preferring per-message timestamp over
     * status bar post time when available.
     */
    fun buildExactFingerprint(
      notificationKey: String,
      messageTimestampMs: Long?,
      postTimeMs: Long,
      body: String,
    ): String {
      val effectiveTs = messageTimestampMs ?: postTimeMs
      val canonical = "${notificationKey.trim()}|$effectiveTs|${body.trim()}"
      val digest = MessageDigest.getInstance("SHA-256")
        .digest(canonical.toByteArray(Charsets.UTF_8))
      return digest.joinToString(separator = "") { byte -> "%02x".format(byte) }
    }

    internal fun backoffDelayForAttempt(attemptCount: Int): Long {
      if (attemptCount <= 0) {
        return BACKOFF_DELAYS_MS.first()
      }
      val idx = (attemptCount - 1).coerceIn(0, BACKOFF_DELAYS_MS.lastIndex)
      return BACKOFF_DELAYS_MS[idx]
    }
  }

  private val writeLock = ReentrantLock()

  override fun onConfigure(db: SQLiteDatabase) {
    super.onConfigure(db)
    db.enableWriteAheadLogging()
    db.rawQuery("PRAGMA busy_timeout = 5000", null).use { cursor ->
      cursor.moveToFirst()
    }
  }

  override fun onCreate(db: SQLiteDatabase) {
    db.execSQL(
      """
      CREATE TABLE $TABLE_INCOMING (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        notification_key TEXT NOT NULL,
        package_name TEXT NOT NULL,
        sender TEXT NOT NULL,
        body TEXT NOT NULL,
        message_timestamp_ms INTEGER,
        post_time_ms INTEGER NOT NULL,
        exact_fingerprint TEXT NOT NULL UNIQUE,
        status TEXT NOT NULL DEFAULT '$STATUS_QUEUED',
        worker_token TEXT,
        processing_started_at_ms INTEGER,
        attempt_count INTEGER NOT NULL DEFAULT 0,
        next_retry_at_ms INTEGER NOT NULL DEFAULT 0,
        requires_connectivity INTEGER NOT NULL DEFAULT 0,
        last_error TEXT,
        rejection_reason TEXT,
        detected_bank_format TEXT,
        rejected_at_ms INTEGER,
        created_at_ms INTEGER NOT NULL
      )
      """.trimIndent(),
    )
    db.execSQL(
      """
      CREATE INDEX idx_incoming_status_retry
      ON $TABLE_INCOMING(status, next_retry_at_ms, created_at_ms)
      """.trimIndent(),
    )

    db.execSQL(
      """
      CREATE TABLE $TABLE_PROCESSED_FINGERPRINTS (
        exact_fingerprint TEXT PRIMARY KEY,
        expires_at_ms INTEGER NOT NULL
      )
      """.trimIndent(),
    )
    db.execSQL(
      """
      CREATE INDEX idx_processed_fp_expires
      ON $TABLE_PROCESSED_FINGERPRINTS(expires_at_ms)
      """.trimIndent(),
    )

    db.execSQL(
      """
      CREATE TABLE $TABLE_ACTIONS (
        pending_tx_id TEXT PRIMARY KEY,
        action_type TEXT NOT NULL,
        notification_id INTEGER NOT NULL,
        status TEXT NOT NULL DEFAULT '$STATUS_QUEUED',
        worker_token TEXT,
        processing_started_at_ms INTEGER,
        attempt_count INTEGER NOT NULL DEFAULT 0,
        next_retry_at_ms INTEGER NOT NULL DEFAULT 0,
        requires_connectivity INTEGER NOT NULL DEFAULT 0,
        last_error TEXT,
        created_at_ms INTEGER NOT NULL
      )
      """.trimIndent(),
    )
    db.execSQL(
      """
      CREATE INDEX idx_actions_status_retry
      ON $TABLE_ACTIONS(status, next_retry_at_ms, created_at_ms)
      """.trimIndent(),
    )

    db.execSQL(
      """
      CREATE TABLE $TABLE_LEASE (
        id INTEGER PRIMARY KEY CHECK (id = 1),
        owner_token TEXT,
        engine_kind TEXT,
        acquired_at_ms INTEGER,
        expires_at_ms INTEGER
      )
      """.trimIndent(),
    )
    db.execSQL(
      "INSERT INTO $TABLE_LEASE (id, owner_token, engine_kind, acquired_at_ms, expires_at_ms) VALUES (1, NULL, NULL, NULL, NULL)",
    )
  }

  override fun onUpgrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) {
    if (oldVersion < 2 && !columnExists(db, TABLE_INCOMING, "requires_connectivity")) {
      db.execSQL(
        "ALTER TABLE $TABLE_INCOMING ADD COLUMN requires_connectivity INTEGER NOT NULL DEFAULT 0",
      )
    }
    if (oldVersion < 3) {
      if (!columnExists(db, TABLE_INCOMING, "rejection_reason")) {
        db.execSQL("ALTER TABLE $TABLE_INCOMING ADD COLUMN rejection_reason TEXT")
      }
      if (!columnExists(db, TABLE_INCOMING, "detected_bank_format")) {
        db.execSQL("ALTER TABLE $TABLE_INCOMING ADD COLUMN detected_bank_format TEXT")
      }
      if (!columnExists(db, TABLE_INCOMING, "rejected_at_ms")) {
        db.execSQL("ALTER TABLE $TABLE_INCOMING ADD COLUMN rejected_at_ms INTEGER")
      }
      db.execSQL(
        """
        CREATE TABLE IF NOT EXISTS $TABLE_PROCESSED_FINGERPRINTS (
          exact_fingerprint TEXT PRIMARY KEY,
          expires_at_ms INTEGER NOT NULL
        )
        """.trimIndent(),
      )
      db.execSQL(
        """
        CREATE INDEX IF NOT EXISTS idx_processed_fp_expires
        ON $TABLE_PROCESSED_FINGERPRINTS(expires_at_ms)
        """.trimIndent(),
      )
    }
  }

  private inline fun <T> inWriteTransaction(crossinline block: (SQLiteDatabase) -> T): T {
    return writeLock.withLock {
      val db = writableDatabase
      check(!db.inTransaction()) { "Nested SQLite write transactions are prohibited." }
      db.beginTransactionNonExclusive()
      try {
        val result = block(db)
        db.setTransactionSuccessful()
        result
      } finally {
        db.endTransaction()
      }
    }
  }

  /**
   * Atomically persists a raw incoming SMS notification envelope unless its
   * deterministic `exact_fingerprint` already exists in the active queue.
   */
  fun enqueueIncomingNotification(
    notificationKey: String,
    packageName: String,
    sender: String,
    body: String,
    messageTimestampMs: Long?,
    postTimeMs: Long,
    nowMs: Long = System.currentTimeMillis(),
  ): EnqueueIncomingResult {
    val fingerprint = buildExactFingerprint(
      notificationKey = notificationKey,
      messageTimestampMs = messageTimestampMs,
      postTimeMs = postTimeMs,
      body = body,
    )
    return inWriteTransaction { db ->
      val alreadyProcessed = db.rawQuery(
        "SELECT 1 FROM $TABLE_PROCESSED_FINGERPRINTS WHERE exact_fingerprint = ? AND expires_at_ms > ? LIMIT 1",
        arrayOf(fingerprint, nowMs.toString()),
      ).use { cursor -> cursor.moveToFirst() }
      if (alreadyProcessed) {
        return@inWriteTransaction EnqueueIncomingResult(
          inserted = false,
          queueId = -1L,
          exactFingerprint = fingerprint,
        )
      }

      val values = ContentValues().apply {
        put("notification_key", notificationKey.trim())
        put("package_name", packageName.trim())
        put("sender", sender.trim())
        put("body", body.trim())
        if (messageTimestampMs != null) {
          put("message_timestamp_ms", messageTimestampMs)
        } else {
          putNull("message_timestamp_ms")
        }
        put("post_time_ms", postTimeMs)
        put("exact_fingerprint", fingerprint)
        put("status", STATUS_QUEUED)
        putNull("worker_token")
        putNull("processing_started_at_ms")
        put("attempt_count", 0)
        put("next_retry_at_ms", 0L)
        putNull("last_error")
        put("created_at_ms", nowMs)
      }
      val rowId = db.insertWithOnConflict(
        TABLE_INCOMING,
        null,
        values,
        SQLiteDatabase.CONFLICT_IGNORE,
      )
      EnqueueIncomingResult(
        inserted = rowId != -1L,
        queueId = rowId,
        exactFingerprint = fingerprint,
      )
    }
  }

  /**
   * Atomically records a notification action (`accept` or `dismiss`) keyed by
   * `pending_tx_id PRIMARY KEY` so conflicting actions cannot both win.
   *
   * Returns `true` if inserted, or `false` if an action for [pendingTxId] was
   * already queued or claimed.
   */
  fun enqueueNativeAction(
    pendingTxId: String,
    actionType: String,
    notificationId: Int,
    nowMs: Long = System.currentTimeMillis(),
  ): Boolean {
    val trimmedId = pendingTxId.trim()
    val normalizedAction = actionType.trim().lowercase()
    require(trimmedId.isNotEmpty()) { "pendingTxId must not be empty" }
    require(normalizedAction == ACTION_ACCEPT || normalizedAction == ACTION_DISMISS) {
      "Unsupported native action: $actionType"
    }

    return inWriteTransaction { db ->
      val values = ContentValues().apply {
        put("pending_tx_id", trimmedId)
        put("action_type", normalizedAction)
        put("notification_id", notificationId)
        put("status", STATUS_QUEUED)
        putNull("worker_token")
        putNull("processing_started_at_ms")
        put("attempt_count", 0)
        put("next_retry_at_ms", 0L)
        putNull("last_error")
        put("created_at_ms", nowMs)
      }
      val rowId = db.insertWithOnConflict(
        TABLE_ACTIONS,
        null,
        values,
        SQLiteDatabase.CONFLICT_IGNORE,
      )
      rowId != -1L
    }
  }

  /**
   * Attempts to acquire the singleton persistent sync lease for [engineKind]
   * (`main` or `headless`) under [ownerToken]. Reclaims expired leases first.
   */
  fun acquireSyncLease(
    engineKind: String,
    ownerToken: String,
    nowMs: Long = System.currentTimeMillis(),
    leaseDurationMs: Long = LEASE_TTL_MS,
  ): Boolean {
    require(engineKind == ENGINE_MAIN || engineKind == ENGINE_HEADLESS) {
      "Invalid engineKind: $engineKind"
    }
    require(ownerToken.isNotBlank()) { "ownerToken must not be blank" }

    return inWriteTransaction { db ->
      reclaimStaleLeasesLocked(db, nowMs)
      val activeLease = readLeaseSnapshotLocked(db, nowMs)
      if (activeLease.isActive && activeLease.ownerToken != ownerToken) {
        return@inWriteTransaction false
      }
      val values = ContentValues().apply {
        put("owner_token", ownerToken)
        put("engine_kind", engineKind)
        put("acquired_at_ms", nowMs)
        put("expires_at_ms", nowMs + leaseDurationMs)
      }
      val updated = db.update(TABLE_LEASE, values, "id = 1", null)
      updated == 1
    }
  }

  /** Renews an active lease held by [ownerToken]. */
  fun renewSyncLease(
    ownerToken: String,
    nowMs: Long = System.currentTimeMillis(),
    leaseDurationMs: Long = LEASE_TTL_MS,
  ): Boolean {
    return inWriteTransaction { db ->
      val values = ContentValues().apply {
        put("expires_at_ms", nowMs + leaseDurationMs)
      }
      val updated = db.update(
        TABLE_LEASE,
        values,
        "id = 1 AND owner_token = ?",
        arrayOf(ownerToken),
      )
      updated == 1
    }
  }

  /** Releases the singleton sync lease if currently held by [ownerToken]. */
  fun releaseSyncLease(ownerToken: String): Boolean {
    return inWriteTransaction { db ->
      val values = ContentValues().apply {
        putNull("owner_token")
        putNull("engine_kind")
        putNull("acquired_at_ms")
        putNull("expires_at_ms")
      }
      val updated = db.update(
        TABLE_LEASE,
        values,
        "id = 1 AND owner_token = ?",
        arrayOf(ownerToken),
      )
      updated == 1
    }
  }

  /** Reads the current singleton lease status without mutating the DB. */
  fun getActiveLeaseSnapshot(nowMs: Long = System.currentTimeMillis()): SyncLeaseSnapshot {
    return readLeaseSnapshotLocked(readableDatabase, nowMs)
  }

  /**
   * Reclaims expired `'processing'` rows and expired `native_sync_lease`
   * entries in a single write transaction.
   */
  fun reclaimStaleLeases(nowMs: Long = System.currentTimeMillis()): Int {
    return inWriteTransaction { db ->
      reclaimStaleLeasesLocked(db, nowMs)
    }
  }

  /**
   * Claims up to [limit] due `'queued'` incoming notification rows only while
   * [ownerToken] holds an active sync lease.
   */
  fun claimNextIncomingBatch(
    ownerToken: String,
    limit: Int = 20,
    nowMs: Long = System.currentTimeMillis(),
  ): List<Map<String, Any?>> {
    require(ownerToken.isNotBlank()) { "ownerToken must not be blank" }
    val safeLimit = limit.coerceIn(1, 100)

    return inWriteTransaction { db ->
      reclaimStaleLeasesLocked(db, nowMs)
      val lease = readLeaseSnapshotLocked(db, nowMs)
      if (!lease.isActive || lease.ownerToken != ownerToken) {
        return@inWriteTransaction emptyList()
      }

      val claimed = mutableListOf<Map<String, Any?>>()
      db.rawQuery(
        """
        SELECT id, notification_key, package_name, sender, body,
               message_timestamp_ms, post_time_ms, exact_fingerprint,
               attempt_count, created_at_ms
        FROM $TABLE_INCOMING
        WHERE status = ? AND next_retry_at_ms <= ?
        ORDER BY created_at_ms ASC, id ASC
        LIMIT ?
        """.trimIndent(),
        arrayOf(STATUS_QUEUED, nowMs.toString(), safeLimit.toString()),
      ).use { cursor ->
        while (cursor.moveToNext()) {
          val id = cursor.getLong(0)
          val messageTimestampMs = if (cursor.isNull(5)) null else cursor.getLong(5)
          val postTimeMs = cursor.getLong(6)
          val effectiveTimestampMs = messageTimestampMs ?: postTimeMs
          claimed.add(
            mapOf(
              "queueId" to id,
              "notificationKey" to cursor.getString(1),
              "packageName" to cursor.getString(2),
              "sender" to cursor.getString(3),
              "body" to cursor.getString(4),
              "messageTimestampMs" to messageTimestampMs,
              "postTimeMs" to postTimeMs,
              "receivedAt" to effectiveTimestampMs,
              "exactFingerprint" to cursor.getString(7),
              "attemptCount" to cursor.getInt(8),
              "createdAtMs" to cursor.getLong(9),
            ),
          )
        }
      }

      for (item in claimed) {
        val queueId = item["queueId"] as Long
        val values = ContentValues().apply {
          put("status", STATUS_PROCESSING)
          put("worker_token", ownerToken)
          put("processing_started_at_ms", nowMs)
        }
        db.update(
          TABLE_INCOMING,
          values,
          "id = ? AND status = ?",
          arrayOf(queueId.toString(), STATUS_QUEUED),
        )
      }

      claimed
    }
  }

  /**
   * Deletes an incoming notification row once Dart confirms Drift commit or
   * intentional non-transaction discard while holding [ownerToken], recording
   * its `exact_fingerprint` in the PII-free [TABLE_PROCESSED_FINGERPRINTS]
   * cache so repeated Android notification callbacks do not re-insert it.
   */
  fun ackIncomingNotification(
    id: Long,
    ownerToken: String,
    nowMs: Long = System.currentTimeMillis(),
  ): Boolean {
    return inWriteTransaction { db ->
      val fingerprint = db.rawQuery(
        "SELECT exact_fingerprint FROM $TABLE_INCOMING WHERE id = ? AND worker_token = ? AND status = ?",
        arrayOf(id.toString(), ownerToken, STATUS_PROCESSING),
      ).use { cursor ->
        if (!cursor.moveToFirst()) return@inWriteTransaction false
        cursor.getString(0)
      }
      val deleted = db.delete(
        TABLE_INCOMING,
        "id = ? AND worker_token = ? AND status = ?",
        arrayOf(id.toString(), ownerToken, STATUS_PROCESSING),
      )
      if (deleted == 1) {
        recordProcessedFingerprintLocked(db, fingerprint, nowMs)
      }
      deleted == 1
    }
  }

  /**
   * Moves a claimed `'processing'` notification owned by [ownerToken] into
   * non-retryable `'rejected'` retention with non-PII diagnostic metadata so it
   * is never silently lost and never enters WorkManager retry loops.
   */
  fun rejectIncomingNotification(
    id: Long,
    ownerToken: String,
    rejectionReason: String,
    detectedBankFormat: String? = null,
    nowMs: Long = System.currentTimeMillis(),
  ): Boolean {
    val safeReason = rejectionReason.trim().ifEmpty { REJECTION_UNSUPPORTED_FORMAT }.take(64)
    val safeBankFormat = detectedBankFormat?.trim()?.takeIf { it.isNotEmpty() }?.take(64)
    return inWriteTransaction { db ->
      val values = ContentValues().apply {
        put("status", STATUS_REJECTED)
        putNull("worker_token")
        putNull("processing_started_at_ms")
        put("next_retry_at_ms", 0L)
        put("requires_connectivity", 0)
        put("rejection_reason", safeReason)
        if (safeBankFormat != null) {
          put("detected_bank_format", safeBankFormat)
        } else {
          putNull("detected_bank_format")
        }
        put("rejected_at_ms", nowMs)
        put("last_error", safeReason)
      }
      db.update(
        TABLE_INCOMING,
        values,
        "id = ? AND worker_token = ? AND status = ?",
        arrayOf(id.toString(), ownerToken, STATUS_PROCESSING),
      ) == 1
    }
  }

  /**
   * Explicitly re-queues `'rejected'` incoming notifications back to `'queued'`
   * upon user action (either all rejected rows or a single [queueId]).
   */
  fun retryRejectedQueueItems(
    queueId: Long? = null,
    nowMs: Long = System.currentTimeMillis(),
  ): Int {
    return inWriteTransaction { db ->
      val values = ContentValues().apply {
        put("status", STATUS_QUEUED)
        put("attempt_count", 0)
        put("next_retry_at_ms", nowMs)
        putNull("worker_token")
        putNull("processing_started_at_ms")
        put("requires_connectivity", 0)
        putNull("last_error")
        putNull("rejection_reason")
        putNull("detected_bank_format")
        putNull("rejected_at_ms")
      }
      if (queueId != null) {
        db.update(
          TABLE_INCOMING,
          values,
          "id = ? AND status = ?",
          arrayOf(queueId.toString(), STATUS_REJECTED),
        )
      } else {
        db.update(
          TABLE_INCOMING,
          values,
          "status = ?",
          arrayOf(STATUS_REJECTED),
        )
      }
    }
  }

  /**
   * Explicitly dismisses a `'rejected'` incoming notification row and caches
   * its `exact_fingerprint` so repeated Android notification callbacks do not
   * re-capture it.
   */
  fun dismissRejectedQueueItem(
    queueId: Long,
    nowMs: Long = System.currentTimeMillis(),
  ): Boolean {
    return inWriteTransaction { db ->
      val fingerprint = db.rawQuery(
        "SELECT exact_fingerprint FROM $TABLE_INCOMING WHERE id = ? AND status = ?",
        arrayOf(queueId.toString(), STATUS_REJECTED),
      ).use { cursor ->
        if (!cursor.moveToFirst()) return@inWriteTransaction false
        cursor.getString(0)
      }
      val deleted = db.delete(
        TABLE_INCOMING,
        "id = ? AND status = ?",
        arrayOf(queueId.toString(), STATUS_REJECTED),
      )
      if (deleted == 1) {
        recordProcessedFingerprintLocked(db, fingerprint, nowMs)
      }
      deleted == 1
    }
  }

  private fun recordProcessedFingerprintLocked(
    db: SQLiteDatabase,
    fingerprint: String,
    nowMs: Long,
  ) {
    val values = ContentValues().apply {
      put("exact_fingerprint", fingerprint)
      put("expires_at_ms", nowMs + FAILED_ITEM_RETENTION_TTL_MS)
    }
    db.insertWithOnConflict(
      TABLE_PROCESSED_FINGERPRINTS,
      null,
      values,
      SQLiteDatabase.CONFLICT_REPLACE,
    )
  }

  /**
   * Records a transient failure on an incoming notification owned by
   * [ownerToken], scheduling exponential backoff or transitioning to
   * `'failed'` after [MAX_ATTEMPTS].
   */
  fun failIncomingNotification(
    id: Long,
    ownerToken: String,
    error: String,
    nowMs: Long = System.currentTimeMillis(),
    requiresConnectivity: Boolean = false,
  ): Boolean {
    val safeError = error.trim().take(500)
    return inWriteTransaction { db ->
      val attempts = db.rawQuery(
        "SELECT attempt_count FROM $TABLE_INCOMING WHERE id = ? AND worker_token = ? AND status = ?",
        arrayOf(id.toString(), ownerToken, STATUS_PROCESSING),
      ).use { cursor ->
        if (!cursor.moveToFirst()) return@inWriteTransaction false
        cursor.getInt(0)
      }

      val nextAttempts = attempts + 1
      val values = ContentValues().apply {
        put("attempt_count", nextAttempts)
        putNull("worker_token")
        putNull("processing_started_at_ms")
        put("last_error", safeError)
        if (nextAttempts >= MAX_ATTEMPTS) {
          put("status", STATUS_FAILED)
          put("next_retry_at_ms", 0L)
          put("requires_connectivity", 0)
        } else {
          put("status", STATUS_QUEUED)
          put("next_retry_at_ms", nowMs + backoffDelayForAttempt(nextAttempts))
          put("requires_connectivity", if (requiresConnectivity) 1 else 0)
        }
      }
      db.update(
        TABLE_INCOMING,
        values,
        "id = ? AND worker_token = ?",
        arrayOf(id.toString(), ownerToken),
      ) == 1
    }
  }

  /**
   * Claims up to [limit] due `'queued'` native notification actions only while
   * [ownerToken] holds an active sync lease.
   */
  fun claimNextNativeActions(
    ownerToken: String,
    limit: Int = 20,
    nowMs: Long = System.currentTimeMillis(),
  ): List<Map<String, Any?>> {
    require(ownerToken.isNotBlank()) { "ownerToken must not be blank" }
    val safeLimit = limit.coerceIn(1, 100)

    return inWriteTransaction { db ->
      reclaimStaleLeasesLocked(db, nowMs)
      val lease = readLeaseSnapshotLocked(db, nowMs)
      if (!lease.isActive || lease.ownerToken != ownerToken) {
        return@inWriteTransaction emptyList()
      }

      val claimed = mutableListOf<Map<String, Any?>>()
      db.rawQuery(
        """
        SELECT pending_tx_id, action_type, notification_id, attempt_count, created_at_ms
        FROM $TABLE_ACTIONS
        WHERE status = ? AND next_retry_at_ms <= ?
        ORDER BY created_at_ms ASC
        LIMIT ?
        """.trimIndent(),
        arrayOf(STATUS_QUEUED, nowMs.toString(), safeLimit.toString()),
      ).use { cursor ->
        while (cursor.moveToNext()) {
          claimed.add(
            mapOf(
              "pendingTxId" to cursor.getString(0),
              "actionType" to cursor.getString(1),
              "notificationId" to cursor.getInt(2),
              "attemptCount" to cursor.getInt(3),
              "createdAtMs" to cursor.getLong(4),
            ),
          )
        }
      }

      for (item in claimed) {
        val pendingTxId = item["pendingTxId"] as String
        val values = ContentValues().apply {
          put("status", STATUS_PROCESSING)
          put("worker_token", ownerToken)
          put("processing_started_at_ms", nowMs)
        }
        db.update(
          TABLE_ACTIONS,
          values,
          "pending_tx_id = ? AND status = ?",
          arrayOf(pendingTxId, STATUS_QUEUED),
        )
      }

      claimed
    }
  }

  /**
   * Deletes a claimed native action owned by [ownerToken] once Dart confirms
   * Drift state resolution, returning the associated `notification_id` or `null`
   * if missing/not owned.
   */
  fun ackNativeAction(pendingTxId: String, ownerToken: String): Int? {
    return inWriteTransaction { db ->
      val notificationId = db.rawQuery(
        "SELECT notification_id FROM $TABLE_ACTIONS WHERE pending_tx_id = ? AND worker_token = ? AND status = ?",
        arrayOf(pendingTxId, ownerToken, STATUS_PROCESSING),
      ).use { cursor ->
        if (!cursor.moveToFirst()) return@inWriteTransaction null
        cursor.getInt(0)
      }
      val deleted = db.delete(
        TABLE_ACTIONS,
        "pending_tx_id = ? AND worker_token = ? AND status = ?",
        arrayOf(pendingTxId, ownerToken, STATUS_PROCESSING),
      )
      if (deleted == 1) notificationId else null
    }
  }

  /**
   * Records a failure on a claimed native action owned by [ownerToken],
   * applying backoff or moving to `'failed'` after [MAX_ATTEMPTS].
   */
  fun failNativeAction(
    pendingTxId: String,
    ownerToken: String,
    error: String,
    nowMs: Long = System.currentTimeMillis(),
  ): Boolean {
    val safeError = error.trim().take(500)
    return inWriteTransaction { db ->
      val attempts = db.rawQuery(
        "SELECT attempt_count FROM $TABLE_ACTIONS WHERE pending_tx_id = ? AND worker_token = ? AND status = ?",
        arrayOf(pendingTxId, ownerToken, STATUS_PROCESSING),
      ).use { cursor ->
        if (!cursor.moveToFirst()) return@inWriteTransaction false
        cursor.getInt(0)
      }

      val nextAttempts = attempts + 1
      val values = ContentValues().apply {
        put("attempt_count", nextAttempts)
        putNull("worker_token")
        putNull("processing_started_at_ms")
        put("last_error", safeError)
        if (nextAttempts >= MAX_ATTEMPTS) {
          put("status", STATUS_FAILED)
          put("next_retry_at_ms", 0L)
        } else {
          put("status", STATUS_QUEUED)
          put("next_retry_at_ms", nowMs + backoffDelayForAttempt(nextAttempts))
        }
      }
      db.update(
        TABLE_ACTIONS,
        values,
        "pending_tx_id = ? AND worker_token = ?",
        arrayOf(pendingTxId, ownerToken),
      ) == 1
    }
  }

  /** Resets all `'failed'` incoming and action records back to `'queued'`. */
  fun retryFailedQueueItems(nowMs: Long = System.currentTimeMillis()): Int {
    return inWriteTransaction { db ->
      val baseResetValues = ContentValues().apply {
        put("status", STATUS_QUEUED)
        put("attempt_count", 0)
        put("next_retry_at_ms", nowMs)
        putNull("worker_token")
        putNull("processing_started_at_ms")
        putNull("last_error")
      }
      val incomingResetValues = ContentValues(baseResetValues).apply {
        put("requires_connectivity", 0)
      }
      val incomingCount = db.update(
        TABLE_INCOMING,
        incomingResetValues,
        "status = ?",
        arrayOf(STATUS_FAILED),
      )
      val actionCount = db.update(
        TABLE_ACTIONS,
        baseResetValues,
        "status = ?",
        arrayOf(STATUS_FAILED),
      )
      incomingCount + actionCount
    }
  }

  /**
   * Deletes terminal `'failed'` and `'rejected'` incoming SMS rows and
   * terminal `'failed'` native action staging rows older than [failedTtlMs] so
   * raw SMS payloads cannot persist indefinitely, and prunes expired entries
   * from [TABLE_PROCESSED_FINGERPRINTS].
   *
   * Preserves:
   * - All retryable `'queued'` records.
   * - All actively leased `'processing'` records (and any row with a non-null
   *   `worker_token`).
   * - Terminal `'failed'` and `'rejected'` rows still within the retention window.
   */
  fun cleanupExpiredFailedItems(
    nowMs: Long = System.currentTimeMillis(),
    failedTtlMs: Long = FAILED_ITEM_RETENTION_TTL_MS,
  ): Int {
    val safeTtlMs = failedTtlMs.coerceAtLeast(0L)
    val cutoffMs = nowMs - safeTtlMs
    return inWriteTransaction { db ->
      val incomingDeleted = db.delete(
        TABLE_INCOMING,
        "status IN (?, ?) AND worker_token IS NULL AND created_at_ms <= ?",
        arrayOf(STATUS_FAILED, STATUS_REJECTED, cutoffMs.toString()),
      )
      val actionsDeleted = db.delete(
        TABLE_ACTIONS,
        "status = ? AND worker_token IS NULL AND created_at_ms <= ?",
        arrayOf(STATUS_FAILED, cutoffMs.toString()),
      )
      db.delete(
        TABLE_PROCESSED_FINGERPRINTS,
        "expires_at_ms <= ?",
        arrayOf(nowMs.toString()),
      )
      incomingDeleted + actionsDeleted
    }
  }

  /** Returns live counts and redacted failure metadata for diagnostics & retry. */
  fun getQueueDiagnostics(nowMs: Long = System.currentTimeMillis()): QueueDiagnosticsSnapshot {
    return writeLock.withLock {
      val db = writableDatabase
      check(!db.inTransaction()) { "Nested SQLite transactions are prohibited." }
      if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.VANILLA_ICE_CREAM) {
        db.beginTransactionReadOnly()
      } else {
        db.beginTransactionNonExclusive()
      }
      try {
        val snapshot = readQueueDiagnosticsLocked(db, nowMs)
        db.setTransactionSuccessful()
        snapshot
      } finally {
        db.endTransaction()
      }
    }
  }

  private fun readQueueDiagnosticsLocked(
    db: SQLiteDatabase,
    nowMs: Long,
  ): QueueDiagnosticsSnapshot {
    val incomingQueued = countRows(db, TABLE_INCOMING, "status = ?", arrayOf(STATUS_QUEUED))
    val incomingProcessing = countRows(db, TABLE_INCOMING, "status = ?", arrayOf(STATUS_PROCESSING))
    val incomingFailed = countRows(db, TABLE_INCOMING, "status = ?", arrayOf(STATUS_FAILED))
    val incomingRejected = countRows(db, TABLE_INCOMING, "status = ?", arrayOf(STATUS_REJECTED))
    val actionQueued = countRows(db, TABLE_ACTIONS, "status = ?", arrayOf(STATUS_QUEUED))
    val actionProcessing = countRows(db, TABLE_ACTIONS, "status = ?", arrayOf(STATUS_PROCESSING))
    val actionFailed = countRows(db, TABLE_ACTIONS, "status = ?", arrayOf(STATUS_FAILED))

    val runnableIncomingWithoutNetwork = countRows(
      db,
      TABLE_INCOMING,
      "status = ? AND next_retry_at_ms <= ? AND requires_connectivity = 0",
      arrayOf(STATUS_QUEUED, nowMs.toString()),
    )
    val runnableNetwork = countRows(
      db,
      TABLE_INCOMING,
      "status = ? AND next_retry_at_ms <= ? AND requires_connectivity = 1",
      arrayOf(STATUS_QUEUED, nowMs.toString()),
    )
    val runnableIncoming = runnableIncomingWithoutNetwork + runnableNetwork
    val runnableActions = countRows(
      db,
      TABLE_ACTIONS,
      "status = ? AND next_retry_at_ms <= ?",
      arrayOf(STATUS_QUEUED, nowMs.toString()),
    )
    val runnableWithoutNetwork = runnableIncomingWithoutNetwork + runnableActions

    val staleCutoff = nowMs - STALE_PROCESSING_TIMEOUT_MS
    val staleIncoming = countRows(
      db,
      TABLE_INCOMING,
      "status = ? AND processing_started_at_ms IS NOT NULL AND processing_started_at_ms < ?",
      arrayOf(STATUS_PROCESSING, staleCutoff.toString()),
    )
    val staleActions = countRows(
      db,
      TABLE_ACTIONS,
      "status = ? AND processing_started_at_ms IS NOT NULL AND processing_started_at_ms < ?",
      arrayOf(STATUS_PROCESSING, staleCutoff.toString()),
    )
    val earliestLocalIncomingRetryAtMs = minLongOrNull(
      db,
      "SELECT MIN(next_retry_at_ms) FROM $TABLE_INCOMING WHERE status = ? AND requires_connectivity = 0",
      arrayOf(STATUS_QUEUED),
    )
    val earliestNetworkIncomingRetryAtMs = minLongOrNull(
      db,
      "SELECT MIN(next_retry_at_ms) FROM $TABLE_INCOMING WHERE status = ? AND requires_connectivity = 1",
      arrayOf(STATUS_QUEUED),
    )
    val earliestActionRetryAtMs = minLongOrNull(
      db,
      "SELECT MIN(next_retry_at_ms) FROM $TABLE_ACTIONS WHERE status = ?",
      arrayOf(STATUS_QUEUED),
    )
    val earliestLocalRetryAtMs = listOfNotNull(
      earliestLocalIncomingRetryAtMs,
      earliestActionRetryAtMs,
    ).minOrNull()
    val (earliestQueuedRetryAtMs, earliestRetryRequiresConnectivity) =
      if (earliestLocalRetryAtMs != null) {
        earliestLocalRetryAtMs to false
      } else {
        earliestNetworkIncomingRetryAtMs to (earliestNetworkIncomingRetryAtMs != null)
      }

    val failedIncomingItems = mutableListOf<Map<String, Any?>>()
    db.rawQuery(
      """
      SELECT id, sender, attempt_count, last_error, created_at_ms
      FROM $TABLE_INCOMING
      WHERE status = ?
      ORDER BY created_at_ms DESC
      LIMIT 25
      """.trimIndent(),
      arrayOf(STATUS_FAILED),
    ).use { cursor ->
      while (cursor.moveToNext()) {
        val (safeSender, _) = NotificationListenerBridge.sanitizeSenderForDiagnostics(
          cursor.getString(1),
        )
        failedIncomingItems.add(
          mapOf(
            "queueId" to cursor.getLong(0),
            "sender" to safeSender,
            "attemptCount" to cursor.getInt(2),
            "lastError" to cursor.getStringOrNull(3),
            "createdAtMs" to cursor.getLong(4),
          ),
        )
      }
    }

    val rejectedIncomingItems = mutableListOf<Map<String, Any?>>()
    db.rawQuery(
      """
      SELECT id, sender, rejection_reason, detected_bank_format, created_at_ms, rejected_at_ms, body
      FROM $TABLE_INCOMING
      WHERE status = ?
      ORDER BY COALESCE(rejected_at_ms, created_at_ms) DESC, id DESC
      LIMIT 25
      """.trimIndent(),
      arrayOf(STATUS_REJECTED),
    ).use { cursor ->
      while (cursor.moveToNext()) {
        val (safeSender, _) = NotificationListenerBridge.sanitizeSenderForDiagnostics(
          cursor.getString(1),
        )
        val rejectionReason = cursor.getStringOrNull(2) ?: REJECTION_UNSUPPORTED_FORMAT
        val rawBody = if (rejectionReason == REJECTION_UNSUPPORTED_FORMAT) {
          cursor.getStringOrNull(6)
        } else {
          null
        }
        rejectedIncomingItems.add(
          mapOf(
            "queueId" to cursor.getLong(0),
            "sender" to safeSender,
            "rejectionReason" to rejectionReason,
            "detectedBankFormat" to cursor.getStringOrNull(3),
            "rawBody" to rawBody,
            "createdAtMs" to cursor.getLong(4),
            "rejectedAtMs" to if (cursor.isNull(5)) null else cursor.getLong(5),
          ),
        )
      }
    }

    val failedActionItems = mutableListOf<Map<String, Any?>>()
    db.rawQuery(
      """
      SELECT pending_tx_id, action_type, attempt_count, last_error, created_at_ms
      FROM $TABLE_ACTIONS
      WHERE status = ?
      ORDER BY created_at_ms DESC
      LIMIT 25
      """.trimIndent(),
      arrayOf(STATUS_FAILED),
    ).use { cursor ->
      while (cursor.moveToNext()) {
        failedActionItems.add(
          mapOf(
            "pendingTxId" to cursor.getString(0),
            "actionType" to cursor.getString(1),
            "attemptCount" to cursor.getInt(2),
            "lastError" to cursor.getStringOrNull(3),
            "createdAtMs" to cursor.getLong(4),
          ),
        )
      }
    }

    return QueueDiagnosticsSnapshot(
      queuedIncomingCount = incomingQueued,
      processingIncomingCount = incomingProcessing,
      failedIncomingCount = incomingFailed,
      rejectedIncomingCount = incomingRejected,
      queuedActionCount = actionQueued,
      processingActionCount = actionProcessing,
      failedActionCount = actionFailed,
      runnableIncomingCount = runnableIncoming,
      runnableActionCount = runnableActions,
      staleReclaimableCount = staleIncoming + staleActions,
      failedIncomingItems = failedIncomingItems,
      rejectedIncomingItems = rejectedIncomingItems,
      failedActionItems = failedActionItems,
      earliestQueuedRetryAtMs = earliestQueuedRetryAtMs,
      earliestRetryRequiresConnectivity = earliestRetryRequiresConnectivity,
      runnableWithoutNetworkCount = runnableWithoutNetwork,
      runnableNetworkCount = runnableNetwork,
    )
  }

  /**
   * Immediately releases any `'processing'` rows still claimed by a terminated
   * or timed-out [ownerToken], incrementing `attempt_count` so retry workers do
   * not skip interrupted rows during the 120-second stale lease window.
   */
  fun abandonProcessingRowsForWorker(
    ownerToken: String,
    error: String = "Headless worker interrupted before acknowledging queued items.",
    nowMs: Long = System.currentTimeMillis(),
  ): Int {
    val trimmedOwner = ownerToken.trim()
    if (trimmedOwner.isEmpty()) {
      return 0
    }
    val safeError = error.trim().take(500)
    return inWriteTransaction { db ->
      var abandoned = 0

      val incomingRows = mutableListOf<Pair<Long, Int>>()
      db.rawQuery(
        "SELECT id, attempt_count FROM $TABLE_INCOMING WHERE status = ? AND worker_token = ?",
        arrayOf(STATUS_PROCESSING, trimmedOwner),
      ).use { cursor ->
        while (cursor.moveToNext()) {
          incomingRows.add(cursor.getLong(0) to cursor.getInt(1))
        }
      }
      for ((id, attempts) in incomingRows) {
        val nextAttempts = attempts + 1
        val values = ContentValues().apply {
          put("attempt_count", nextAttempts)
          putNull("worker_token")
          putNull("processing_started_at_ms")
          put("last_error", safeError)
          if (nextAttempts >= MAX_ATTEMPTS) {
            put("status", STATUS_FAILED)
            put("next_retry_at_ms", 0L)
          } else {
            put("status", STATUS_QUEUED)
            put("next_retry_at_ms", nowMs)
          }
        }
        abandoned += db.update(
          TABLE_INCOMING,
          values,
          "id = ? AND status = ? AND worker_token = ?",
          arrayOf(id.toString(), STATUS_PROCESSING, trimmedOwner),
        )
      }

      val actionRows = mutableListOf<Pair<String, Int>>()
      db.rawQuery(
        "SELECT pending_tx_id, attempt_count FROM $TABLE_ACTIONS WHERE status = ? AND worker_token = ?",
        arrayOf(STATUS_PROCESSING, trimmedOwner),
      ).use { cursor ->
        while (cursor.moveToNext()) {
          actionRows.add(cursor.getString(0) to cursor.getInt(1))
        }
      }
      for ((pendingTxId, attempts) in actionRows) {
        val nextAttempts = attempts + 1
        val values = ContentValues().apply {
          put("attempt_count", nextAttempts)
          putNull("worker_token")
          putNull("processing_started_at_ms")
          put("last_error", safeError)
          if (nextAttempts >= MAX_ATTEMPTS) {
            put("status", STATUS_FAILED)
            put("next_retry_at_ms", 0L)
          } else {
            put("status", STATUS_QUEUED)
            put("next_retry_at_ms", nowMs)
          }
        }
        abandoned += db.update(
          TABLE_ACTIONS,
          values,
          "pending_tx_id = ? AND status = ? AND worker_token = ?",
          arrayOf(pendingTxId, STATUS_PROCESSING, trimmedOwner),
        )
      }

      abandoned
    }
  }

  private fun reclaimStaleLeasesLocked(db: SQLiteDatabase, nowMs: Long): Int {
    var totalReclaimed = 0

    // Clear expired global engine lease.
    val expiredLeaseValues = ContentValues().apply {
      putNull("owner_token")
      putNull("engine_kind")
      putNull("acquired_at_ms")
      putNull("expires_at_ms")
    }
    db.update(
      TABLE_LEASE,
      expiredLeaseValues,
      "id = 1 AND expires_at_ms IS NOT NULL AND expires_at_ms <= ?",
      arrayOf(nowMs.toString()),
    )

    val staleCutoff = nowMs - STALE_PROCESSING_TIMEOUT_MS

    // Recover stale incoming rows.
    val staleIncoming = mutableListOf<Pair<Long, Int>>()
    db.rawQuery(
      """
      SELECT id, attempt_count
      FROM $TABLE_INCOMING
      WHERE status = ? AND processing_started_at_ms IS NOT NULL AND processing_started_at_ms < ?
      """.trimIndent(),
      arrayOf(STATUS_PROCESSING, staleCutoff.toString()),
    ).use { cursor ->
      while (cursor.moveToNext()) {
        staleIncoming.add(cursor.getLong(0) to cursor.getInt(1))
      }
    }
    for ((id, attempts) in staleIncoming) {
      val nextAttempts = attempts + 1
      val values = ContentValues().apply {
        put("attempt_count", nextAttempts)
        putNull("worker_token")
        putNull("processing_started_at_ms")
        put("last_error", "Recovered stale processing lease after interruption.")
        if (nextAttempts >= MAX_ATTEMPTS) {
          put("status", STATUS_FAILED)
          put("next_retry_at_ms", 0L)
        } else {
          put("status", STATUS_QUEUED)
          put("next_retry_at_ms", nowMs)
        }
      }
      totalReclaimed += db.update(
        TABLE_INCOMING,
        values,
        "id = ? AND status = ?",
        arrayOf(id.toString(), STATUS_PROCESSING),
      )
    }

    // Recover stale native action rows.
    val staleActions = mutableListOf<Pair<String, Int>>()
    db.rawQuery(
      """
      SELECT pending_tx_id, attempt_count
      FROM $TABLE_ACTIONS
      WHERE status = ? AND processing_started_at_ms IS NOT NULL AND processing_started_at_ms < ?
      """.trimIndent(),
      arrayOf(STATUS_PROCESSING, staleCutoff.toString()),
    ).use { cursor ->
      while (cursor.moveToNext()) {
        staleActions.add(cursor.getString(0) to cursor.getInt(1))
      }
    }
    for ((pendingTxId, attempts) in staleActions) {
      val nextAttempts = attempts + 1
      val values = ContentValues().apply {
        put("attempt_count", nextAttempts)
        putNull("worker_token")
        putNull("processing_started_at_ms")
        put("last_error", "Recovered stale action lease after interruption.")
        if (nextAttempts >= MAX_ATTEMPTS) {
          put("status", STATUS_FAILED)
          put("next_retry_at_ms", 0L)
        } else {
          put("status", STATUS_QUEUED)
          put("next_retry_at_ms", nowMs)
        }
      }
      totalReclaimed += db.update(
        TABLE_ACTIONS,
        values,
        "pending_tx_id = ? AND status = ?",
        arrayOf(pendingTxId, STATUS_PROCESSING),
      )
    }

    return totalReclaimed
  }

  private fun readLeaseSnapshotLocked(db: SQLiteDatabase, nowMs: Long): SyncLeaseSnapshot {
    db.rawQuery(
      "SELECT owner_token, engine_kind, expires_at_ms FROM $TABLE_LEASE WHERE id = 1",
      null,
    ).use { cursor ->
      if (!cursor.moveToFirst()) {
        return SyncLeaseSnapshot(null, null, null, isActive = false)
      }
      val ownerToken = cursor.getStringOrNull(0)
      val engineKind = cursor.getStringOrNull(1)
      val expiresAtMs = if (cursor.isNull(2)) null else cursor.getLong(2)
      val active = ownerToken != null && expiresAtMs != null && expiresAtMs > nowMs
      return SyncLeaseSnapshot(
        ownerToken = if (active) ownerToken else null,
        engineKind = if (active) engineKind else null,
        expiresAtMs = if (active) expiresAtMs else null,
        isActive = active,
      )
    }
  }

  private fun countRows(
    db: SQLiteDatabase,
    table: String,
    whereClause: String,
    args: Array<String>,
  ): Int {
    db.rawQuery("SELECT COUNT(*) FROM $table WHERE $whereClause", args).use { cursor ->
      return if (cursor.moveToFirst()) cursor.getInt(0) else 0
    }
  }

  private fun minLongOrNull(
    db: SQLiteDatabase,
    sql: String,
    args: Array<String>,
  ): Long? {
    db.rawQuery(sql, args).use { cursor ->
      return if (cursor.moveToFirst() && !cursor.isNull(0)) cursor.getLong(0) else null
    }
  }

  private fun columnExists(
    db: SQLiteDatabase,
    table: String,
    columnName: String,
  ): Boolean {
    db.rawQuery("PRAGMA table_info($table)", null).use { cursor ->
      val nameIndex = cursor.getColumnIndex("name")
      while (cursor.moveToNext()) {
        if (nameIndex >= 0 && cursor.getString(nameIndex) == columnName) {
          return true
        }
      }
    }
    return false
  }

  private fun Cursor.getStringOrNull(index: Int): String? {
    return if (isNull(index)) null else getString(index)
  }
}
