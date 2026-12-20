package com.example.finance_app

import android.content.Context
import android.os.Looper
import androidx.test.core.app.ApplicationProvider
import androidx.work.ListenableWorker
import androidx.work.testing.TestListenableWorkerBuilder
import androidx.work.testing.WorkManagerTestInitHelper
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows
import org.robolectric.annotation.Config
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], manifest = Config.NONE)
class NativeQueueRetentionTest {

  private lateinit var context: Context

  @Before
  fun setUp() {
    context = ApplicationProvider.getApplicationContext()
    SmsSyncBackgroundWorker.engineRunnerOverride = null
    NotificationListenerBridge.detach()
    NotificationListenerBridge.awaitDbExecutorForTesting()
    NativeIncomingSmsQueueDb.resetInstanceForTesting()
    context.deleteDatabase(NativeIncomingSmsQueueDb.DATABASE_NAME)
    context.getDatabasePath(NativeIncomingSmsQueueDb.DATABASE_NAME).parentFile?.mkdirs()
    WorkManagerTestInitHelper.initializeTestWorkManager(context)
    NotificationListenerBridge.clearDeferredRetryScheduleForTesting(context)
  }

  @After
  fun tearDown() {
    SmsSyncBackgroundWorker.engineRunnerOverride = null
    NotificationListenerBridge.clearDeferredRetryScheduleForTesting(context)
    NotificationListenerBridge.detach()
    NotificationListenerBridge.awaitDbExecutorForTesting()
    try {
      WorkManagerTestInitHelper.closeWorkDatabase()
    } catch (_: Exception) {
      // Ignore if WorkManager was not initialized.
    }
    try {
      val setDelegate = androidx.work.impl.WorkManagerImpl::class.java
        .getDeclaredMethod("setDelegate", androidx.work.impl.WorkManagerImpl::class.java)
      setDelegate.isAccessible = true
      setDelegate.invoke(null, null)
    } catch (_: Exception) {
      // Best-effort WorkManager singleton reset for sibling test classes.
    }
    NativeIncomingSmsQueueDb.resetInstanceForTesting()
    context.deleteDatabase(NativeIncomingSmsQueueDb.DATABASE_NAME)
  }

  private fun exhaustIncomingToFailed(
    db: NativeIncomingSmsQueueDb,
    notificationKey: String,
    body: String,
    createdAtMs: Long,
  ): Long {
    val enqueued = db.enqueueIncomingNotification(
      notificationKey = notificationKey,
      packageName = "com.google.android.apps.messaging",
      sender = "TEST-BOC-SENDER",
      body = body,
      messageTimestampMs = createdAtMs,
      postTimeMs = createdAtMs,
      nowMs = createdAtMs,
    )
    assertTrue(enqueued.inserted)
    var t = createdAtMs
    for (attempt in 1..NativeIncomingSmsQueueDb.MAX_ATTEMPTS) {
      assertTrue(db.acquireSyncLease(NativeIncomingSmsQueueDb.ENGINE_MAIN, "tok_$attempt", nowMs = t))
      val batch = db.claimNextIncomingBatch("tok_$attempt", limit = 10, nowMs = t)
      assertTrue(batch.any { (it["queueId"] as Long) == enqueued.queueId })
      assertTrue(db.failIncomingNotification(enqueued.queueId, "tok_$attempt", "err_$attempt", nowMs = t))
      db.releaseSyncLease("tok_$attempt")
      t += TimeUnit.MINUTES.toMillis(10)
    }
    return enqueued.queueId
  }

  private fun exhaustActionToFailed(
    db: NativeIncomingSmsQueueDb,
    pendingTxId: String,
    createdAtMs: Long,
  ) {
    assertTrue(
      db.enqueueNativeAction(
        pendingTxId = pendingTxId,
        actionType = NativeIncomingSmsQueueDb.ACTION_ACCEPT,
        notificationId = 42,
        nowMs = createdAtMs,
      ),
    )
    var t = createdAtMs
    for (attempt in 1..NativeIncomingSmsQueueDb.MAX_ATTEMPTS) {
      assertTrue(db.acquireSyncLease(NativeIncomingSmsQueueDb.ENGINE_MAIN, "act_$attempt", nowMs = t))
      val batch = db.claimNextNativeActions("act_$attempt", limit = 10, nowMs = t)
      assertTrue(batch.any { it["pendingTxId"] == pendingTxId })
      assertTrue(db.failNativeAction(pendingTxId, "act_$attempt", "err_$attempt", nowMs = t))
      db.releaseSyncLease("act_$attempt")
      t += TimeUnit.MINUTES.toMillis(10)
    }
  }

  @Test
  fun failedItems_retainedBeforeTtlExpiry() {
    val db = NativeIncomingSmsQueueDb.getInstance(context)
    val t0 = 1_766_200_000_000L
    exhaustIncomingToFailed(db, "nk_fresh_fail", "Sensitive SMS LKR 1,250.00", t0)
    exhaustActionToFailed(db, "ptx_fresh_fail", t0)

    val beforeExpiry = t0 + NativeIncomingSmsQueueDb.FAILED_ITEM_RETENTION_TTL_MS - 1_000L
    val deleted = db.cleanupExpiredFailedItems(nowMs = beforeExpiry)
    assertEquals(0, deleted)

    val diagnostics = db.getQueueDiagnostics(nowMs = beforeExpiry)
    assertEquals(1, diagnostics.failedIncomingCount)
    assertEquals(1, diagnostics.failedActionCount)
  }

  @Test
  fun failedItems_deletedAfterTtlExpiry() {
    val db = NativeIncomingSmsQueueDb.getInstance(context)
    val t0 = 1_766_200_000_000L
    exhaustIncomingToFailed(db, "nk_old_fail", "Sensitive Raw Body A/C 9988", t0)
    exhaustActionToFailed(db, "ptx_old_fail", t0)

    val atExpiry = t0 + NativeIncomingSmsQueueDb.FAILED_ITEM_RETENTION_TTL_MS
    val deleted = db.cleanupExpiredFailedItems(nowMs = atExpiry)
    assertEquals(2, deleted)

    val diagnostics = db.getQueueDiagnostics(nowMs = atExpiry)
    assertEquals(0, diagnostics.failedIncomingCount)
    assertEquals(0, diagnostics.failedActionCount)

    // Verify raw SMS body no longer exists anywhere in incoming_notification_queue.
    db.readableDatabase.rawQuery(
      "SELECT COUNT(*) FROM ${NativeIncomingSmsQueueDb.TABLE_INCOMING}",
      null,
    ).use { cursor ->
      assertTrue(cursor.moveToFirst())
      assertEquals(0, cursor.getInt(0))
    }
  }

  @Test
  fun queuedRetryableItems_notRemovedByCleanup() {
    val db = NativeIncomingSmsQueueDb.getInstance(context)
    val t0 = 1_766_200_000_000L

    // Enqueue retryable incoming + action rows that are older than 7 days.
    val queuedIncoming = db.enqueueIncomingNotification(
      notificationKey = "nk_retryable",
      packageName = "com.google.android.apps.messaging",
      sender = "TEST-BOC-SENDER",
      body = "Retryable SMS LKR 500.00",
      messageTimestampMs = t0,
      postTimeMs = t0,
      nowMs = t0,
    )
    assertTrue(queuedIncoming.inserted)
    assertTrue(
      db.enqueueNativeAction(
        pendingTxId = "ptx_retryable",
        actionType = NativeIncomingSmsQueueDb.ACTION_DISMISS,
        notificationId = 7,
        nowMs = t0,
      ),
    )

    val muchLater = t0 + TimeUnit.DAYS.toMillis(30)
    val deleted = db.cleanupExpiredFailedItems(nowMs = muchLater)
    assertEquals(0, deleted)

    val diagnostics = db.getQueueDiagnostics(nowMs = muchLater)
    assertEquals(1, diagnostics.queuedIncomingCount)
    assertEquals(1, diagnostics.queuedActionCount)
  }

  @Test
  fun activeProcessingLeases_protectedFromCleanup() {
    val db = NativeIncomingSmsQueueDb.getInstance(context)
    val t0 = 1_766_200_000_000L

    val incoming = db.enqueueIncomingNotification(
      notificationKey = "nk_active_lease",
      packageName = "com.google.android.apps.messaging",
      sender = "TEST-BOC-SENDER",
      body = "Active Lease SMS LKR 900.00",
      messageTimestampMs = t0,
      postTimeMs = t0,
      nowMs = t0,
    )
    assertTrue(incoming.inserted)
    assertTrue(
      db.enqueueNativeAction(
        pendingTxId = "ptx_active_lease",
        actionType = NativeIncomingSmsQueueDb.ACTION_ACCEPT,
        notificationId = 9,
        nowMs = t0,
      ),
    )

    val leaseTime = t0 + TimeUnit.DAYS.toMillis(14)
    assertTrue(
      db.acquireSyncLease(
        NativeIncomingSmsQueueDb.ENGINE_HEADLESS,
        "bg_active",
        nowMs = leaseTime,
      ),
    )
    assertEquals(1, db.claimNextIncomingBatch("bg_active", limit = 10, nowMs = leaseTime).size)
    assertEquals(1, db.claimNextNativeActions("bg_active", limit = 10, nowMs = leaseTime).size)

    // Even with zero TTL, actively leased STATUS_PROCESSING rows are NEVER removed.
    val deleted = db.cleanupExpiredFailedItems(nowMs = leaseTime, failedTtlMs = 0L)
    assertEquals(0, deleted)

    val diagnostics = db.getQueueDiagnostics(nowMs = leaseTime)
    assertEquals(1, diagnostics.processingIncomingCount)
    assertEquals(1, diagnostics.processingActionCount)

    // Worker can still cleanly acknowledge both rows.
    assertTrue(db.ackIncomingNotification(incoming.queueId, "bg_active"))
    assertEquals(9, db.ackNativeAction("ptx_active_lease", "bg_active"))
    db.releaseSyncLease("bg_active")
  }

  @Test
  fun cleanup_preservesDedupeAndAcknowledgement() {
    val db = NativeIncomingSmsQueueDb.getInstance(context)
    val t0 = 1_766_200_000_000L

    exhaustIncomingToFailed(db, "nk_expired_fail", "Old failed SMS", t0)

    val tNow = t0 + TimeUnit.DAYS.toMillis(10)
    val active = db.enqueueIncomingNotification(
      notificationKey = "nk_live_dedupe",
      packageName = "com.google.android.apps.messaging",
      sender = "TEST-BOC-SENDER",
      body = "Live SMS LKR 2,500.00",
      messageTimestampMs = tNow,
      postTimeMs = tNow,
      nowMs = tNow,
    )
    assertTrue(active.inserted)

    // Run cleanup: deletes only the expired failed row.
    assertEquals(1, db.cleanupExpiredFailedItems(nowMs = tNow))

    // Exact fingerprint deduplication still blocks duplicate re-insertion of active row.
    val duplicate = db.enqueueIncomingNotification(
      notificationKey = "nk_live_dedupe",
      packageName = "com.google.android.apps.messaging",
      sender = "TEST-BOC-SENDER",
      body = "Live SMS LKR 2,500.00",
      messageTimestampMs = tNow,
      postTimeMs = tNow,
      nowMs = tNow,
    )
    assertFalse(duplicate.inserted)

    // Claiming and acknowledging the active row still works cleanly.
    assertTrue(db.acquireSyncLease(NativeIncomingSmsQueueDb.ENGINE_MAIN, "main_ack", nowMs = tNow))
    val claimed = db.claimNextIncomingBatch("main_ack", limit = 10, nowMs = tNow)
    assertEquals(1, claimed.size)
    assertEquals(active.queueId, claimed.single()["queueId"])
    assertTrue(db.ackIncomingNotification(active.queueId, "main_ack"))
    db.releaseSyncLease("main_ack")

    val diagnostics = db.getQueueDiagnostics(nowMs = tNow)
    assertEquals(0, diagnostics.queuedIncomingCount)
    assertEquals(0, diagnostics.processingIncomingCount)
    assertEquals(0, diagnostics.failedIncomingCount)
  }

  @Test
  fun workerAndBridge_cleanupEnforcesBoundedTtlOffMainThread() {
    runBlocking {
      val db = NativeIncomingSmsQueueDb.getInstance(context)
      val oldTime = System.currentTimeMillis() - TimeUnit.DAYS.toMillis(10)
      exhaustIncomingToFailed(db, "nk_worker_old", "Expired worker raw SMS", oldTime)

      // SmsSyncBackgroundWorker cleans up expired failed rows even when no runnable work remains.
      val worker = TestListenableWorkerBuilder<SmsSyncBackgroundWorker>(context).build()
      assertEquals(ListenableWorker.Result.success(), worker.doWork())
      assertEquals(0, db.getQueueDiagnostics().failedIncomingCount)

      // Seed another 10-day-old failed row and call bridge MethodChannel with an oversized 90-day TTL:
      // bridge must clamp TTL to 7-day ceiling and still delete the 10-day-old row off the main thread.
      exhaustIncomingToFailed(db, "nk_bridge_old", "Expired bridge raw SMS", oldTime)

      val messenger = object : io.flutter.plugin.common.BinaryMessenger {
        override fun send(channel: String, message: java.nio.ByteBuffer?) = Unit
        override fun send(
          channel: String,
          message: java.nio.ByteBuffer?,
          callback: io.flutter.plugin.common.BinaryMessenger.BinaryReply?,
        ) = Unit
        override fun setMessageHandler(
          channel: String,
          handler: io.flutter.plugin.common.BinaryMessenger.BinaryMessageHandler?,
        ) = Unit
      }
      NotificationListenerBridge.attach(context, messenger)

      val latch = CountDownLatch(1)
      var deletedResult: Any? = null
      NotificationListenerBridge.onMethodCall(
        MethodCall(
          "cleanupExpiredFailedQueueItems",
          mapOf("failedTtlMs" to TimeUnit.DAYS.toMillis(90)),
        ),
        object : MethodChannel.Result {
          override fun success(result: Any?) {
            deletedResult = result
            latch.countDown()
          }

          override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) {
            latch.countDown()
          }

          override fun notImplemented() {
            latch.countDown()
          }
        },
      )
      NotificationListenerBridge.awaitDbExecutorForTesting()
      Shadows.shadowOf(Looper.getMainLooper()).idle()

      assertTrue(latch.await(5, TimeUnit.SECONDS))
      assertEquals(1, deletedResult)
      assertNotNull(NotificationListenerBridge.lastDbOperationThread)
      assertNotEquals(Looper.getMainLooper().thread, NotificationListenerBridge.lastDbOperationThread)
      assertEquals(0, db.getQueueDiagnostics().failedIncomingCount)
    }
  }
}
