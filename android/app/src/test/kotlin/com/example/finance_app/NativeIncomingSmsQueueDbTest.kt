package com.example.finance_app

import android.Manifest
import android.app.Application
import android.app.Notification
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.os.Looper
import androidx.test.core.app.ApplicationProvider
import androidx.work.ListenableWorker
import androidx.work.NetworkType
import androidx.work.WorkInfo
import androidx.work.WorkManager
import androidx.work.testing.TestListenableWorkerBuilder
import androidx.work.testing.WorkManagerTestInitHelper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.FlutterException
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMethodCodec
import kotlinx.coroutines.runBlocking
import org.robolectric.Shadows
import java.nio.ByteBuffer
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicInteger
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNotSame
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], manifest = Config.NONE)
class NativeIncomingSmsQueueDbTest {

  private lateinit var context: Context
  private lateinit var db: NativeIncomingSmsQueueDb

  @Before
  fun setUp() {
    context = ApplicationProvider.getApplicationContext()
    SmsSyncBackgroundWorker.engineRunnerOverride = null
    NotificationListenerBridge.forceRunningRetryWorkerForTesting = null
    NotificationListenerBridge.allowSenderDiagnosticsForTesting = null
    NotificationListenerBridge.clearObservedSenderHeadersForTesting()
    NotificationListenerBridge.detach()
    NotificationListenerBridge.awaitDbExecutorForTesting()
    NotificationListenerBridge.lastDbOperationThread = null
    NativeIncomingSmsQueueDb.resetInstanceForTesting()
    context.deleteDatabase(NativeIncomingSmsQueueDb.DATABASE_NAME)
    db = NativeIncomingSmsQueueDb(context, "test_native_sms_queue.db")
    db.writableDatabase.execSQL("DELETE FROM ${NativeIncomingSmsQueueDb.TABLE_INCOMING}")
    db.writableDatabase.execSQL("DELETE FROM ${NativeIncomingSmsQueueDb.TABLE_ACTIONS}")
    db.writableDatabase.execSQL(
      "UPDATE ${NativeIncomingSmsQueueDb.TABLE_LEASE} SET owner_token = NULL, engine_kind = NULL, acquired_at_ms = NULL, expires_at_ms = NULL WHERE id = 1",
    )
  }

  @After
  fun tearDown() {
    try {
      SmsSyncBackgroundWorker.engineRunnerOverride = null
      NotificationListenerBridge.forceRunningRetryWorkerForTesting = null
      NotificationListenerBridge.allowSenderDiagnosticsForTesting = null
      NotificationListenerBridge.clearObservedSenderHeadersForTesting()
      NotificationListenerBridge.detach()
      NotificationListenerBridge.awaitDbExecutorForTesting()
      NotificationListenerBridge.lastDbOperationThread = null
      try {
        WorkManagerTestInitHelper.closeWorkDatabase()
      } catch (_: Exception) {
        // Ignore if WorkManager was not initialized in this test.
      }
      try {
        val setDelegate = androidx.work.impl.WorkManagerImpl::class.java
          .getDeclaredMethod("setDelegate", androidx.work.impl.WorkManagerImpl::class.java)
        setDelegate.isAccessible = true
        setDelegate.invoke(null, null)
      } catch (_: Exception) {
        // Best-effort WorkManager delegate reset so uninitialized tests stay isolated.
      }
    } finally {
      try {
        if (::db.isInitialized) {
          db.close()
        }
      } finally {
        try {
          NativeIncomingSmsQueueDb.resetInstanceForTesting()
        } finally {
          if (::context.isInitialized) {
            try {
              context.deleteDatabase("test_native_sms_queue.db")
            } finally {
              context.deleteDatabase(NativeIncomingSmsQueueDb.DATABASE_NAME)
            }
          }
        }
      }
    }
  }

  @Test
  fun enqueueIncoming_deduplicatesIdenticalFingerprintAndRetainsDistinctMessages() {
    val first = db.enqueueIncomingNotification(
      notificationKey = "0|com.google.android.apps.messaging|1|null|1000",
      packageName = "com.google.android.apps.messaging",
      sender = "BOC",
      body = "Online Transfer Debit Rs 2700.00 From A/C No XXXXXXXXXX906.",
      messageTimestampMs = 1_700_000_000_000L,
      postTimeMs = 1_700_000_000_100L,
      nowMs = 1_700_000_000_200L,
    )
    assertTrue(first.inserted)

    // Same notification key, same messageTimestampMs, same body, different postTimeMs -> deduplicated.
    val reposted = db.enqueueIncomingNotification(
      notificationKey = "0|com.google.android.apps.messaging|1|null|1000",
      packageName = "com.google.android.apps.messaging",
      sender = "BOC",
      body = "Online Transfer Debit Rs 2700.00 From A/C No XXXXXXXXXX906.",
      messageTimestampMs = 1_700_000_000_000L,
      postTimeMs = 1_700_000_005_000L,
      nowMs = 1_700_000_005_100L,
    )
    assertFalse(reposted.inserted)

    // Identical sender + body at a different messageTimestampMs -> kept as distinct transaction.
    val secondLegit = db.enqueueIncomingNotification(
      notificationKey = "0|com.google.android.apps.messaging|1|null|1000#1",
      packageName = "com.google.android.apps.messaging",
      sender = "BOC",
      body = "Online Transfer Debit Rs 2700.00 From A/C No XXXXXXXXXX906.",
      messageTimestampMs = 1_700_000_010_000L,
      postTimeMs = 1_700_000_010_100L,
      nowMs = 1_700_000_010_200L,
    )
    assertTrue(secondLegit.inserted)
    assertEquals(2, db.getQueueDiagnostics(1_700_000_010_200L).queuedIncomingCount)
  }

  @Test
  fun incomingRowsRemainQueuedOrProcessingUntilExplicitAck() {
    val inserted = db.enqueueIncomingNotification(
      notificationKey = "k1",
      packageName = "com.android.mms",
      sender = "BOC",
      body = "Online Transfer Debit Rs 2700.00",
      messageTimestampMs = 1000L,
      postTimeMs = 1000L,
      nowMs = 1000L,
    )
    assertTrue(inserted.inserted)

    assertTrue(
      db.acquireSyncLease(
        engineKind = NativeIncomingSmsQueueDb.ENGINE_MAIN,
        ownerToken = "main_1",
        nowMs = 1500L,
      ),
    )

    val claimed = db.claimNextIncomingBatch(ownerToken = "main_1", limit = 10, nowMs = 2000L)
    assertEquals(1, claimed.size)

    // Wrong worker token cannot ack.
    assertFalse(db.ackIncomingNotification(inserted.queueId, "other_worker"))
    assertEquals(1, db.getQueueDiagnostics(2000L).processingIncomingCount)

    // Matching worker token deletes only upon explicit ack.
    assertTrue(db.ackIncomingNotification(inserted.queueId, "main_1"))
    assertEquals(0, db.getQueueDiagnostics(2000L).processingIncomingCount)
    assertEquals(0, db.getQueueDiagnostics(2000L).queuedIncomingCount)
  }

  @Test
  fun nativeActionsEnforcePrimaryKeyMutualExclusionBetweenAcceptAndDismiss() {
    val acceptWon = db.enqueueNativeAction(
      pendingTxId = "pending_1",
      actionType = NativeIncomingSmsQueueDb.ACTION_ACCEPT,
      notificationId = 42,
      nowMs = 1000L,
    )
    val dismissLost = db.enqueueNativeAction(
      pendingTxId = "pending_1",
      actionType = NativeIncomingSmsQueueDb.ACTION_DISMISS,
      notificationId = 42,
      nowMs = 1001L,
    )
    assertTrue(acceptWon)
    assertFalse(dismissLost)

    assertTrue(
      db.acquireSyncLease(
        engineKind = NativeIncomingSmsQueueDb.ENGINE_HEADLESS,
        ownerToken = "bg_1",
        nowMs = 1500L,
      ),
    )

    val claimed = db.claimNextNativeActions("bg_1", nowMs = 2000L)
    assertEquals(1, claimed.size)
    assertEquals(NativeIncomingSmsQueueDb.ACTION_ACCEPT, claimed[0]["actionType"])

    val ackedNotificationId = db.ackNativeAction("pending_1", "bg_1")
    assertEquals(42, ackedNotificationId)
  }

  @Test
  fun staleProcessingLeasesRecoverAndSurfacePermanentFailuresAfterThreeAttempts() {
    val enqueued = db.enqueueIncomingNotification(
      notificationKey = "k_stale",
      packageName = "com.android.mms",
      sender = "BOC",
      body = "Debit Rs 500.00",
      messageTimestampMs = 1000L,
      postTimeMs = 1000L,
      nowMs = 1000L,
    )

    // Claim #1 -> crash (stale > 120_000 ms).
    assertTrue(
      db.acquireSyncLease(
        engineKind = NativeIncomingSmsQueueDb.ENGINE_HEADLESS,
        ownerToken = "bg_1",
        nowMs = 2000L,
      ),
    )
    assertEquals(1, db.claimNextIncomingBatch("bg_1", nowMs = 2000L).size)
    val reclaimed1 = db.reclaimStaleLeases(nowMs = 2000L + 120_001L)
    assertEquals(1, reclaimed1)
    assertEquals(1, db.getQueueDiagnostics(nowMs = 122_001L).queuedIncomingCount)

    // Claim #2 -> crash -> Claim #3 -> crash -> moves to failed at attempt 3.
    assertTrue(
      db.acquireSyncLease(
        engineKind = NativeIncomingSmsQueueDb.ENGINE_HEADLESS,
        ownerToken = "bg_2",
        nowMs = 122_002L,
      ),
    )
    assertEquals(1, db.claimNextIncomingBatch("bg_2", nowMs = 122_002L).size)
    db.reclaimStaleLeases(nowMs = 242_003L)
    assertTrue(
      db.acquireSyncLease(
        engineKind = NativeIncomingSmsQueueDb.ENGINE_HEADLESS,
        ownerToken = "bg_3",
        nowMs = 242_004L,
      ),
    )
    assertEquals(1, db.claimNextIncomingBatch("bg_3", nowMs = 242_004L).size)
    db.reclaimStaleLeases(nowMs = 362_005L)

    val diagnostics = db.getQueueDiagnostics(nowMs = 362_005L)
    assertEquals(0, diagnostics.queuedIncomingCount)
    assertEquals(1, diagnostics.failedIncomingCount)
    assertEquals(enqueued.queueId, diagnostics.failedIncomingItems[0]["queueId"])

    // Manual retry restores it to queued cleanly.
    assertEquals(1, db.retryFailedQueueItems(nowMs = 362_100L))
    assertEquals(1, db.getQueueDiagnostics(nowMs = 362_100L).queuedIncomingCount)
  }

  @Test
  fun syncLeasePreventsConcurrentHeadlessExecutionWhileMainActive() {
    assertTrue(
      db.acquireSyncLease(
        engineKind = NativeIncomingSmsQueueDb.ENGINE_MAIN,
        ownerToken = "main_engine_1",
        nowMs = 10_000L,
      ),
    )
    assertFalse(
      db.acquireSyncLease(
        engineKind = NativeIncomingSmsQueueDb.ENGINE_HEADLESS,
        ownerToken = "bg_engine_1",
        nowMs = 20_000L,
      ),
    )

    val snapshot = db.getActiveLeaseSnapshot(nowMs = 20_000L)
    assertTrue(snapshot.isActive)
    assertEquals(NativeIncomingSmsQueueDb.ENGINE_MAIN, snapshot.engineKind)

    assertTrue(db.releaseSyncLease("main_engine_1"))
    assertNull(db.getActiveLeaseSnapshot(nowMs = 20_001L).ownerToken)
    assertTrue(
      db.acquireSyncLease(
        engineKind = NativeIncomingSmsQueueDb.ENGINE_HEADLESS,
        ownerToken = "bg_engine_1",
        nowMs = 20_002L,
      ),
    )
  }

  @Test
  fun claimOperationsRequireActiveMatchingSyncLease() {
    val inserted = db.enqueueIncomingNotification(
      notificationKey = "k_lease_req",
      packageName = "com.android.mms",
      sender = "BOC",
      body = "Online Transfer Debit Rs 900.00",
      messageTimestampMs = 1000L,
      postTimeMs = 1000L,
      nowMs = 1000L,
    )
    assertTrue(inserted.inserted)
    assertTrue(
      db.enqueueNativeAction(
        pendingTxId = "pending_lease_req",
        actionType = NativeIncomingSmsQueueDb.ACTION_ACCEPT,
        notificationId = 99,
        nowMs = 1000L,
      ),
    )

    // 1. No active lease -> claiming returns empty and leaves rows queued.
    assertTrue(db.claimNextIncomingBatch("worker_1", nowMs = 2000L).isEmpty())
    assertTrue(db.claimNextNativeActions("worker_1", nowMs = 2000L).isEmpty())
    val diagNoLease = db.getQueueDiagnostics(2000L)
    assertEquals(1, diagNoLease.queuedIncomingCount)
    assertEquals(1, diagNoLease.queuedActionCount)

    // 2. Another owner holds the lease -> non-owner cannot claim.
    assertTrue(
      db.acquireSyncLease(
        engineKind = NativeIncomingSmsQueueDb.ENGINE_MAIN,
        ownerToken = "worker_1",
        nowMs = 2000L,
      ),
    )
    assertTrue(db.claimNextIncomingBatch("worker_2", nowMs = 2500L).isEmpty())
    assertTrue(db.claimNextNativeActions("worker_2", nowMs = 2500L).isEmpty())

    // 3. Released lease -> former owner can no longer claim.
    assertTrue(db.releaseSyncLease("worker_1"))
    assertTrue(db.claimNextIncomingBatch("worker_1", nowMs = 2600L).isEmpty())
    assertTrue(db.claimNextNativeActions("worker_1", nowMs = 2600L).isEmpty())

    // 4. Expired lease -> claiming fails until lease is re-acquired.
    assertTrue(
      db.acquireSyncLease(
        engineKind = NativeIncomingSmsQueueDb.ENGINE_MAIN,
        ownerToken = "worker_1",
        nowMs = 3000L,
      ),
    )
    val expiredAt = 3000L + NativeIncomingSmsQueueDb.LEASE_TTL_MS
    assertTrue(db.claimNextIncomingBatch("worker_1", nowMs = expiredAt).isEmpty())
    assertTrue(db.claimNextNativeActions("worker_1", nowMs = expiredAt).isEmpty())
    assertFalse(db.getActiveLeaseSnapshot(expiredAt).isActive)

    // Re-acquiring restores claim eligibility.
    assertTrue(
      db.acquireSyncLease(
        engineKind = NativeIncomingSmsQueueDb.ENGINE_MAIN,
        ownerToken = "worker_1",
        nowMs = expiredAt,
      ),
    )
    assertEquals(1, db.claimNextIncomingBatch("worker_1", nowMs = expiredAt).size)
    assertEquals(1, db.claimNextNativeActions("worker_1", nowMs = expiredAt).size)
  }

  @Test
  fun notificationActionIntentsAreDistinctPerActionAndTransactionId() {
    val accept1 = NotificationListenerBridge.createAcceptIntent(context, "tx_1", 101)
    val dismiss1 = NotificationListenerBridge.createDismissIntent(context, "tx_1", 101)
    val review1 = NotificationListenerBridge.createDetectedReviewIntent(context, "tx_1", 101, null)
    val view1 = NotificationListenerBridge.createViewDetailsIntent(context, "tx_1", 101)
    val accept2 = NotificationListenerBridge.createAcceptIntent(context, "tx_2", 102)
    val review2 = NotificationListenerBridge.createDetectedReviewIntent(context, "tx_2", 102, null)

    val intents: List<Intent> = listOf(accept1, dismiss1, review1, view1, accept2, review2)
    for (i in intents.indices) {
      assertNotNull(intents[i].data)
      for (j in i + 1 until intents.size) {
        assertFalse(
          "Intents $i and $j must not filterEquals",
          intents[i].filterEquals(intents[j]),
        )
      }
    }
  }

  @Test
  fun workManagerScheduling_handlesFailureSafelyAndPreventsStacking() {
    // 1. Safe when WorkManager is uninitialized: returns false without losing DB entries.
    val enqueued = db.enqueueIncomingNotification(
      notificationKey = "wm_fail_safe",
      packageName = "com.android.mms",
      sender = "BOC",
      body = "Debit Rs 100.00",
      messageTimestampMs = 1000L,
      postTimeMs = 1000L,
      nowMs = 1000L,
    )
    assertTrue(enqueued.inserted)
    NotificationListenerBridge.consumeSyncRescheduleFlag()
    assertFalse(NotificationListenerBridge.enqueueBackgroundSyncWork(context))
    assertFalse(NotificationListenerBridge.scheduleRecoveryWatchdog(context))
    assertEquals(1, db.getQueueDiagnostics(1000L).queuedIncomingCount)

    // 2. Flag tracking for mid-run arrivals + single-chain WorkManager coordination.
    NotificationListenerBridge.notifySyncWorkArrived()
    assertTrue(NotificationListenerBridge.consumeSyncRescheduleFlag())
    assertFalse(NotificationListenerBridge.consumeSyncRescheduleFlag())

    WorkManagerTestInitHelper.initializeTestWorkManager(context)
    val workManager = WorkManager.getInstance(context)

    assertTrue(NotificationListenerBridge.scheduleRecoveryWatchdog(context))
    val recoveryInfos = workManager
      .getWorkInfosForUniqueWork(NotificationListenerBridge.UNIQUE_RECOVERY_WORK_NAME)
      .get()
    assertEquals(1, recoveryInfos.size)
    assertEquals(WorkInfo.State.ENQUEUED, recoveryInfos[0].state)

    assertTrue(NotificationListenerBridge.enqueueBackgroundSyncWork(context))
    assertTrue(NotificationListenerBridge.enqueueBackgroundSyncWork(context))

    val recoveryAfterImmediate = workManager
      .getWorkInfosForUniqueWork(NotificationListenerBridge.UNIQUE_RECOVERY_WORK_NAME)
      .get()
    assertTrue(
      recoveryAfterImmediate.isEmpty() ||
        recoveryAfterImmediate.all { it.state == WorkInfo.State.CANCELLED },
    )

    val syncInfos = workManager
      .getWorkInfosForUniqueWork(NotificationListenerBridge.UNIQUE_SYNC_WORK_NAME)
      .get()
    assertEquals(1, syncInfos.size)
  }

  @Test
  fun dismissNotificationWithoutExplicitIdCancelsBothDetectedAndAddedAlerts() {
    val messenger = object : BinaryMessenger {
      override fun send(channel: String, message: ByteBuffer?) {}
      override fun send(channel: String, message: ByteBuffer?, callback: BinaryMessenger.BinaryReply?) {}
      override fun setMessageHandler(channel: String, handler: BinaryMessenger.BinaryMessageHandler?) {}
    }
    NotificationListenerBridge.attach(context, messenger, null)
    try {
      val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
      val detectedId = NotificationListenerBridge.notificationIdFor("tx_dual_cancel")
      val addedId = NotificationListenerBridge.notificationIdFor("added:tx_dual_cancel")
      assertTrue(detectedId != addedId)

      manager.notify(detectedId, Notification.Builder(context, NotificationListenerBridge.CHANNEL_DETECTED_ID).build())
      manager.notify(addedId, Notification.Builder(context, NotificationListenerBridge.CHANNEL_ADDED_ID).build())
      val shadowManager = Shadows.shadowOf(manager)
      assertEquals(2, shadowManager.allNotifications.size)

      var replied = false
      NotificationListenerBridge.onMethodCall(
        MethodCall(
          "dismissTransactionConfirmationNotification",
          mapOf("transactionId" to "tx_dual_cancel"),
        ),
        object : MethodChannel.Result {
          override fun success(result: Any?) {
            replied = true
          }
          override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) {}
          override fun notImplemented() {}
        },
      )

      assertTrue(replied)
      assertEquals(0, shadowManager.allNotifications.size)
    } finally {
      NotificationListenerBridge.detach()
    }
  }

  @Test
  fun coldAndWarmStartNavigationIntentsNeverDeliverDuplicates() {
    val handlers = mutableMapOf<String, BinaryMessenger.BinaryMessageHandler?>()
    val emittedActions = mutableListOf<Map<*, *>>()
    val messenger = object : BinaryMessenger {
      override fun send(channel: String, message: ByteBuffer?) {
        if (channel == NotificationListenerBridge.ACTION_EVENT_CHANNEL_NAME && message != null) {
          message.rewind()
          val decoded = StandardMethodCodec.INSTANCE.decodeEnvelope(message) as? Map<*, *>
          if (decoded != null) {
            emittedActions.add(decoded)
          }
        }
      }

      override fun send(
        channel: String,
        message: ByteBuffer?,
        callback: BinaryMessenger.BinaryReply?,
      ) {}

      override fun setMessageHandler(
        channel: String,
        handler: BinaryMessenger.BinaryMessageHandler?,
      ) {
        if (handler == null) {
          handlers.remove(channel)
        } else {
          handlers[channel] = handler
        }
      }
    }

    fun consumePendingNav(): Map<*, *>? {
      var consumed: Any? = null
      NotificationListenerBridge.onMethodCall(
        MethodCall("consumePendingNavigationIntent", null),
        object : MethodChannel.Result {
          override fun success(result: Any?) {
            consumed = result
          }
          override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) {}
          override fun notImplemented() {}
        },
      )
      return consumed as? Map<*, *>
    }

    fun attachActionStream() {
      val handler = handlers[NotificationListenerBridge.ACTION_EVENT_CHANNEL_NAME]
      assertNotNull(handler)
      val listenCall = StandardMethodCodec.INSTANCE.encodeMethodCall(MethodCall("listen", null))
      listenCall.rewind()
      handler!!.onMessage(listenCall) { }
      Shadows.shadowOf(Looper.getMainLooper()).idle()
    }

    fun cancelActionStream() {
      val handler = handlers[NotificationListenerBridge.ACTION_EVENT_CHANNEL_NAME] ?: return
      val cancelCall = StandardMethodCodec.INSTANCE.encodeMethodCall(MethodCall("cancel", null))
      cancelCall.rewind()
      handler.onMessage(cancelCall) { }
    }

    NotificationListenerBridge.attach(context, messenger, null)
    try {
      // 1. Cold start: consumePendingNavigationIntent() first -> EventChannel listen does not replay.
      val coldIntent1 = NotificationListenerBridge.createDetectedReviewIntent(
        context,
        "tx_cold_1",
        NotificationListenerBridge.notificationIdFor("tx_cold_1"),
        null,
      )
      NotificationListenerBridge.handleNotificationIntent(context, coldIntent1)

      val consumed1 = consumePendingNav()
      assertNotNull(consumed1)
      assertEquals("tx_cold_1", consumed1!!["transactionId"])
      assertNull(consumePendingNav())

      attachActionStream()
      assertTrue(emittedActions.isEmpty())

      // 2. Warm start while action stream is attached -> EventChannel receives once, pending nav stays null.
      val warmIntent = NotificationListenerBridge.createViewDetailsIntent(
        context,
        "tx_warm_1",
        NotificationListenerBridge.notificationIdFor("tx_warm_1"),
      )
      NotificationListenerBridge.handleNotificationIntent(context, warmIntent)
      Shadows.shadowOf(Looper.getMainLooper()).idle()
      assertEquals(1, emittedActions.size)
      assertEquals("tx_warm_1", emittedActions[0]["transactionId"])
      assertNull(consumePendingNav())

      // 3. Cold start: EventChannel attaches first -> delivers once and clears pendingNavigationIntent.
      emittedActions.clear()
      cancelActionStream()
      val coldIntent2 = NotificationListenerBridge.createDetectedReviewIntent(
        context,
        "tx_cold_2",
        NotificationListenerBridge.notificationIdFor("tx_cold_2"),
        null,
      )
      NotificationListenerBridge.handleNotificationIntent(context, coldIntent2)
      attachActionStream()
      assertEquals(1, emittedActions.size)
      assertEquals("tx_cold_2", emittedActions[0]["transactionId"])
      assertNull(consumePendingNav())
    } finally {
      consumePendingNav()
      NotificationListenerBridge.detach()
    }
  }

  @Test
  fun multipleColdStartNavigationIntentsDiscardSupersededAndPreserveDistinctActions() {
    val handlers = mutableMapOf<String, BinaryMessenger.BinaryMessageHandler?>()
    val emittedActions = mutableListOf<Map<*, *>>()
    val messenger = object : BinaryMessenger {
      override fun send(channel: String, message: ByteBuffer?) {
        if (channel == NotificationListenerBridge.ACTION_EVENT_CHANNEL_NAME && message != null) {
          message.rewind()
          val decoded = StandardMethodCodec.INSTANCE.decodeEnvelope(message) as? Map<*, *>
          if (decoded != null) {
            emittedActions.add(decoded)
          }
        }
      }

      override fun send(
        channel: String,
        message: ByteBuffer?,
        callback: BinaryMessenger.BinaryReply?,
      ) {}

      override fun setMessageHandler(
        channel: String,
        handler: BinaryMessenger.BinaryMessageHandler?,
      ) {
        if (handler == null) {
          handlers.remove(channel)
        } else {
          handlers[channel] = handler
        }
      }
    }

    fun consumePendingNav(): Map<*, *>? {
      var consumed: Any? = null
      NotificationListenerBridge.onMethodCall(
        MethodCall("consumePendingNavigationIntent", null),
        object : MethodChannel.Result {
          override fun success(result: Any?) {
            consumed = result
          }
          override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) {}
          override fun notImplemented() {}
        },
      )
      return consumed as? Map<*, *>
    }

    fun attachActionStream() {
      val handler = handlers[NotificationListenerBridge.ACTION_EVENT_CHANNEL_NAME]
      assertNotNull(handler)
      val listenCall = StandardMethodCodec.INSTANCE.encodeMethodCall(MethodCall("listen", null))
      listenCall.rewind()
      handler!!.onMessage(listenCall) { }
      Shadows.shadowOf(Looper.getMainLooper()).idle()
    }

    fun cancelActionStream() {
      val handler = handlers[NotificationListenerBridge.ACTION_EVENT_CHANNEL_NAME] ?: return
      val cancelCall = StandardMethodCodec.INSTANCE.encodeMethodCall(MethodCall("cancel", null))
      cancelCall.rewind()
      handler.onMessage(cancelCall) { }
    }

    NotificationListenerBridge.attach(context, messenger, null)
    try {
      // 1. Distinct non-navigation action ('dismiss') + two rapid cold-start navigation taps
      //    before Flutter attaches, then consumePendingNavigationIntent() runs first.
      NotificationListenerBridge.onNotificationActionReceived(
        context = context,
        transactionId = "tx_dismiss_0",
        actionType = NativeIncomingSmsQueueDb.ACTION_DISMISS,
        notificationId = NotificationListenerBridge.notificationIdFor("tx_dismiss_0"),
      )

      val firstNav = NotificationListenerBridge.createDetectedReviewIntent(
        context,
        "tx_cold_superseded",
        NotificationListenerBridge.notificationIdFor("tx_cold_superseded"),
        null,
      )
      val secondNav = NotificationListenerBridge.createViewDetailsIntent(
        context,
        "tx_cold_latest",
        NotificationListenerBridge.notificationIdFor("tx_cold_latest"),
      )
      NotificationListenerBridge.handleNotificationIntent(context, firstNav)
      NotificationListenerBridge.handleNotificationIntent(context, secondNav)

      val consumed = consumePendingNav()
      assertNotNull(consumed)
      assertEquals("viewDetails", consumed!!["action"])
      assertEquals("tx_cold_latest", consumed["transactionId"])
      assertNull(consumePendingNav())

      // Attaching the action stream must deliver ONLY the preserved dismiss action,
      // never the superseded 'tx_cold_superseded' or already-consumed 'tx_cold_latest'.
      attachActionStream()
      assertEquals(1, emittedActions.size)
      assertEquals(NativeIncomingSmsQueueDb.ACTION_DISMISS, emittedActions[0]["action"])
      assertEquals("tx_dismiss_0", emittedActions[0]["transactionId"])

      // 2. Two rapid cold-start navigation taps when EventChannel attaches first:
      //    only the latest intent is delivered, and pendingNavigationIntent is cleared.
      emittedActions.clear()
      cancelActionStream()
      val olderNav = NotificationListenerBridge.createDetectedReviewIntent(
        context,
        "tx_cold_older",
        NotificationListenerBridge.notificationIdFor("tx_cold_older"),
        null,
      )
      val newerNav = NotificationListenerBridge.createDetectedReviewIntent(
        context,
        "tx_cold_newer",
        NotificationListenerBridge.notificationIdFor("tx_cold_newer"),
        null,
      )
      NotificationListenerBridge.handleNotificationIntent(context, olderNav)
      NotificationListenerBridge.handleNotificationIntent(context, newerNav)

      attachActionStream()
      assertEquals(1, emittedActions.size)
      assertEquals("review", emittedActions[0]["action"])
      assertEquals("tx_cold_newer", emittedActions[0]["transactionId"])
      assertNull(consumePendingNav())
    } finally {
      consumePendingNav()
      cancelActionStream()
      NotificationListenerBridge.detach()
    }
  }

  @Test
  fun actionStreamCancellationAndDetachBeforeDrainPreserveQueuedActions() {
    val handlers = mutableMapOf<String, BinaryMessenger.BinaryMessageHandler?>()
    val emittedActions = mutableListOf<Map<*, *>>()
    val messenger = object : BinaryMessenger {
      override fun send(channel: String, message: ByteBuffer?) {
        if (channel == NotificationListenerBridge.ACTION_EVENT_CHANNEL_NAME && message != null) {
          message.rewind()
          val decoded = StandardMethodCodec.INSTANCE.decodeEnvelope(message) as? Map<*, *>
          if (decoded != null) {
            emittedActions.add(decoded)
          }
        }
      }

      override fun send(
        channel: String,
        message: ByteBuffer?,
        callback: BinaryMessenger.BinaryReply?,
      ) {}

      override fun setMessageHandler(
        channel: String,
        handler: BinaryMessenger.BinaryMessageHandler?,
      ) {
        if (handler == null) {
          handlers.remove(channel)
        } else {
          handlers[channel] = handler
        }
      }
    }

    fun consumePendingNav(): Map<*, *>? {
      var consumed: Any? = null
      NotificationListenerBridge.onMethodCall(
        MethodCall("consumePendingNavigationIntent", null),
        object : MethodChannel.Result {
          override fun success(result: Any?) {
            consumed = result
          }
          override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) {}
          override fun notImplemented() {}
        },
      )
      return consumed as? Map<*, *>
    }

    fun postListenWithoutIdling() {
      val handler = handlers[NotificationListenerBridge.ACTION_EVENT_CHANNEL_NAME]
      assertNotNull(handler)
      val listenCall = StandardMethodCodec.INSTANCE.encodeMethodCall(MethodCall("listen", null))
      listenCall.rewind()
      handler!!.onMessage(listenCall) { }
    }

    fun cancelActionStream() {
      val handler = handlers[NotificationListenerBridge.ACTION_EVENT_CHANNEL_NAME] ?: return
      val cancelCall = StandardMethodCodec.INSTANCE.encodeMethodCall(MethodCall("cancel", null))
      cancelCall.rewind()
      handler.onMessage(cancelCall) { }
    }

    NotificationListenerBridge.attach(context, messenger, null)
    try {
      // 1. onListen() followed immediately by onCancel() before mainHandler runs:
      //    nothing is emitted to the cancelled stream, and both dismiss + nav survive.
      NotificationListenerBridge.onNotificationActionReceived(
        context = context,
        transactionId = "tx_cancel_accept",
        actionType = NativeIncomingSmsQueueDb.ACTION_ACCEPT,
        notificationId = NotificationListenerBridge.notificationIdFor("tx_cancel_accept"),
      )
      val cancelNavIntent = NotificationListenerBridge.createDetectedReviewIntent(
        context,
        "tx_cancel_nav",
        NotificationListenerBridge.notificationIdFor("tx_cancel_nav"),
        null,
      )
      NotificationListenerBridge.handleNotificationIntent(context, cancelNavIntent)

      postListenWithoutIdling()
      cancelActionStream()
      Shadows.shadowOf(Looper.getMainLooper()).idle()
      assertTrue(emittedActions.isEmpty())

      // Re-attaching must deliver both preserved actions once and clear pendingNavigationIntent.
      postListenWithoutIdling()
      Shadows.shadowOf(Looper.getMainLooper()).idle()
      assertEquals(2, emittedActions.size)
      assertEquals(NativeIncomingSmsQueueDb.ACTION_ACCEPT, emittedActions[0]["action"])
      assertEquals("tx_cancel_accept", emittedActions[0]["transactionId"])
      assertEquals("review", emittedActions[1]["action"])
      assertEquals("tx_cancel_nav", emittedActions[1]["transactionId"])
      assertNull(consumePendingNav())

      // 2. onListen() followed immediately by detach() before mainHandler runs:
      //    re-attaching preserves both pendingNavigationIntent and distinct dismiss action.
      emittedActions.clear()
      cancelActionStream()
      NotificationListenerBridge.onNotificationActionReceived(
        context = context,
        transactionId = "tx_detach_dismiss",
        actionType = NativeIncomingSmsQueueDb.ACTION_DISMISS,
        notificationId = NotificationListenerBridge.notificationIdFor("tx_detach_dismiss"),
      )
      val detachNavIntent = NotificationListenerBridge.createViewDetailsIntent(
        context,
        "tx_detach_nav",
        NotificationListenerBridge.notificationIdFor("tx_detach_nav"),
      )
      NotificationListenerBridge.handleNotificationIntent(context, detachNavIntent)

      postListenWithoutIdling()
      NotificationListenerBridge.detach()
      Shadows.shadowOf(Looper.getMainLooper()).idle()
      assertTrue(emittedActions.isEmpty())

      NotificationListenerBridge.attach(context, messenger, null)
      val consumedAfterDetach = consumePendingNav()
      assertNotNull(consumedAfterDetach)
      assertEquals("viewDetails", consumedAfterDetach!!["action"])
      assertEquals("tx_detach_nav", consumedAfterDetach["transactionId"])
      assertNull(consumePendingNav())

      postListenWithoutIdling()
      Shadows.shadowOf(Looper.getMainLooper()).idle()
      assertEquals(1, emittedActions.size)
      assertEquals(NativeIncomingSmsQueueDb.ACTION_DISMISS, emittedActions[0]["action"])
      assertEquals("tx_detach_dismiss", emittedActions[0]["transactionId"])
    } finally {
      consumePendingNav()
      cancelActionStream()
      NotificationListenerBridge.detach()
    }
  }

  @Test
  fun dequeueDeliveryBoundaryPreservesUndeliveredAndNeverReplaysDeliveredActions() {
    val handlers = mutableMapOf<String, BinaryMessenger.BinaryMessageHandler?>()
    val emittedActions = mutableListOf<Map<*, *>>()
    var throwOnNextSend = false
    var cancelAfterFirstSend = false

    fun cancelActionStream() {
      val handler = handlers[NotificationListenerBridge.ACTION_EVENT_CHANNEL_NAME] ?: return
      val cancelCall = StandardMethodCodec.INSTANCE.encodeMethodCall(MethodCall("cancel", null))
      cancelCall.rewind()
      handler.onMessage(cancelCall) { }
    }

    val messenger = object : BinaryMessenger {
      override fun send(channel: String, message: ByteBuffer?) {
        if (channel == NotificationListenerBridge.ACTION_EVENT_CHANNEL_NAME && message != null) {
          if (throwOnNextSend) {
            throwOnNextSend = false
            throw IllegalStateException("Simulated EventSink handoff failure")
          }
          message.rewind()
          val decoded = StandardMethodCodec.INSTANCE.decodeEnvelope(message) as? Map<*, *>
          if (decoded != null) {
            emittedActions.add(decoded)
          }
          if (cancelAfterFirstSend) {
            cancelAfterFirstSend = false
            cancelActionStream()
          }
        }
      }

      override fun send(
        channel: String,
        message: ByteBuffer?,
        callback: BinaryMessenger.BinaryReply?,
      ) {}

      override fun setMessageHandler(
        channel: String,
        handler: BinaryMessenger.BinaryMessageHandler?,
      ) {
        if (handler == null) {
          handlers.remove(channel)
        } else {
          handlers[channel] = handler
        }
      }
    }

    fun consumePendingNav(): Map<*, *>? {
      var consumed: Any? = null
      NotificationListenerBridge.onMethodCall(
        MethodCall("consumePendingNavigationIntent", null),
        object : MethodChannel.Result {
          override fun success(result: Any?) {
            consumed = result
          }
          override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) {}
          override fun notImplemented() {}
        },
      )
      return consumed as? Map<*, *>
    }

    fun attachActionStream() {
      val handler = handlers[NotificationListenerBridge.ACTION_EVENT_CHANNEL_NAME]
      assertNotNull(handler)
      val listenCall = StandardMethodCodec.INSTANCE.encodeMethodCall(MethodCall("listen", null))
      listenCall.rewind()
      handler!!.onMessage(listenCall) { }
      Shadows.shadowOf(Looper.getMainLooper()).idle()
    }

    NotificationListenerBridge.attach(context, messenger, null)
    try {
      NotificationListenerBridge.onNotificationActionReceived(
        context = context,
        transactionId = "tx_boundary_1",
        actionType = NativeIncomingSmsQueueDb.ACTION_ACCEPT,
        notificationId = NotificationListenerBridge.notificationIdFor("tx_boundary_1"),
      )
      val navIntent = NotificationListenerBridge.createDetectedReviewIntent(
        context,
        "tx_boundary_nav",
        NotificationListenerBridge.notificationIdFor("tx_boundary_nav"),
        null,
      )
      NotificationListenerBridge.handleNotificationIntent(context, navIntent)

      // 1. Simulated sink failure on first item: nothing removed, next listener gets both.
      throwOnNextSend = true
      attachActionStream()
      assertTrue(emittedActions.isEmpty())

      // 2. Re-attach and cancel re-entrantly immediately after item 1 is handed off:
      //    item 1 is removed (never replayed) while item 2 remains queued for next listener.
      cancelActionStream()
      cancelAfterFirstSend = true
      attachActionStream()
      assertEquals(1, emittedActions.size)
      assertEquals("tx_boundary_1", emittedActions[0]["transactionId"])

      // Next listener receives only the undelivered navigation intent, and item 1 is not replayed.
      emittedActions.clear()
      attachActionStream()
      assertEquals(1, emittedActions.size)
      assertEquals("review", emittedActions[0]["action"])
      assertEquals("tx_boundary_nav", emittedActions[0]["transactionId"])
      assertNull(consumePendingNav())
    } finally {
      consumePendingNav()
      cancelActionStream()
      NotificationListenerBridge.detach()
    }
  }

  @Test
  fun warmStartSupersedesOlderScheduledNavigationIntentAndPreservesDistinctActions() {
    val handlers = mutableMapOf<String, BinaryMessenger.BinaryMessageHandler?>()
    val emittedActions = mutableListOf<Map<*, *>>()
    val messenger = object : BinaryMessenger {
      override fun send(channel: String, message: ByteBuffer?) {
        if (channel == NotificationListenerBridge.ACTION_EVENT_CHANNEL_NAME && message != null) {
          message.rewind()
          val decoded = StandardMethodCodec.INSTANCE.decodeEnvelope(message) as? Map<*, *>
          if (decoded != null) {
            emittedActions.add(decoded)
          }
        }
      }

      override fun send(
        channel: String,
        message: ByteBuffer?,
        callback: BinaryMessenger.BinaryReply?,
      ) {}

      override fun setMessageHandler(
        channel: String,
        handler: BinaryMessenger.BinaryMessageHandler?,
      ) {
        if (handler == null) {
          handlers.remove(channel)
        } else {
          handlers[channel] = handler
        }
      }
    }

    fun consumePendingNav(): Map<*, *>? {
      var consumed: Any? = null
      NotificationListenerBridge.onMethodCall(
        MethodCall("consumePendingNavigationIntent", null),
        object : MethodChannel.Result {
          override fun success(result: Any?) {
            consumed = result
          }
          override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) {}
          override fun notImplemented() {}
        },
      )
      return consumed as? Map<*, *>
    }

    fun attachActionStream() {
      val handler = handlers[NotificationListenerBridge.ACTION_EVENT_CHANNEL_NAME]
      assertNotNull(handler)
      val listenCall = StandardMethodCodec.INSTANCE.encodeMethodCall(MethodCall("listen", null))
      listenCall.rewind()
      handler!!.onMessage(listenCall) { }
      Shadows.shadowOf(Looper.getMainLooper()).idle()
    }

    fun cancelActionStream() {
      val handler = handlers[NotificationListenerBridge.ACTION_EVENT_CHANNEL_NAME] ?: return
      val cancelCall = StandardMethodCodec.INSTANCE.encodeMethodCall(MethodCall("cancel", null))
      cancelCall.rewind()
      handler.onMessage(cancelCall) { }
    }

    NotificationListenerBridge.attach(context, messenger, null)
    try {
      attachActionStream()
      assertTrue(emittedActions.isEmpty())

      // 1. Schedule navigation A, distinct accept, newer navigation B, and distinct dismiss
      //    all before mainHandler drains.
      val intentA = NotificationListenerBridge.createDetectedReviewIntent(
        context,
        "tx_warm_superseded_a",
        NotificationListenerBridge.notificationIdFor("tx_warm_superseded_a"),
        null,
      )
      val intentB = NotificationListenerBridge.createViewDetailsIntent(
        context,
        "tx_warm_latest_b",
        NotificationListenerBridge.notificationIdFor("tx_warm_latest_b"),
      )
      NotificationListenerBridge.handleNotificationIntent(context, intentA)
      NotificationListenerBridge.onNotificationActionReceived(
        context = context,
        transactionId = "tx_warm_accept_preserved",
        actionType = NativeIncomingSmsQueueDb.ACTION_ACCEPT,
        notificationId = NotificationListenerBridge.notificationIdFor("tx_warm_accept_preserved"),
      )
      NotificationListenerBridge.handleNotificationIntent(context, intentB)
      NotificationListenerBridge.onNotificationActionReceived(
        context = context,
        transactionId = "tx_warm_dismiss_preserved",
        actionType = NativeIncomingSmsQueueDb.ACTION_DISMISS,
        notificationId = NotificationListenerBridge.notificationIdFor("tx_warm_dismiss_preserved"),
      )

      Shadows.shadowOf(Looper.getMainLooper()).idle()

      assertEquals(3, emittedActions.size)
      assertTrue(emittedActions.none { it["transactionId"] == "tx_warm_superseded_a" })
      assertEquals(NativeIncomingSmsQueueDb.ACTION_ACCEPT, emittedActions[0]["action"])
      assertEquals("tx_warm_accept_preserved", emittedActions[0]["transactionId"])
      assertEquals("viewDetails", emittedActions[1]["action"])
      assertEquals("tx_warm_latest_b", emittedActions[1]["transactionId"])
      assertEquals(NativeIncomingSmsQueueDb.ACTION_DISMISS, emittedActions[2]["action"])
      assertEquals("tx_warm_dismiss_preserved", emittedActions[2]["transactionId"])
      assertNull(consumePendingNav())

      // 2. Superseded scheduled navigation followed by stream cancellation before drain:
      //    only the latest navigation intent recovers for the next listener.
      emittedActions.clear()
      val intentC = NotificationListenerBridge.createDetectedReviewIntent(
        context,
        "tx_warm_superseded_c",
        NotificationListenerBridge.notificationIdFor("tx_warm_superseded_c"),
        null,
      )
      val intentD = NotificationListenerBridge.createDetectedReviewIntent(
        context,
        "tx_warm_latest_d",
        NotificationListenerBridge.notificationIdFor("tx_warm_latest_d"),
        null,
      )
      NotificationListenerBridge.handleNotificationIntent(context, intentC)
      NotificationListenerBridge.handleNotificationIntent(context, intentD)
      cancelActionStream()
      Shadows.shadowOf(Looper.getMainLooper()).idle()
      assertTrue(emittedActions.isEmpty())

      attachActionStream()
      assertEquals(1, emittedActions.size)
      assertEquals("review", emittedActions[0]["action"])
      assertEquals("tx_warm_latest_d", emittedActions[0]["transactionId"])
      assertNull(consumePendingNav())
    } finally {
      consumePendingNav()
      cancelActionStream()
      NotificationListenerBridge.detach()
    }
  }

  @Test
  fun methodChannelDbOperationsExecuteOffMainThreadAndPreserveResultsAndErrors() {
    val messenger = object : BinaryMessenger {
      override fun send(channel: String, message: ByteBuffer?) {}
      override fun send(channel: String, message: ByteBuffer?, callback: BinaryMessenger.BinaryReply?) {}
      override fun setMessageHandler(channel: String, handler: BinaryMessenger.BinaryMessageHandler?) {}
    }

    class RecordingResult : MethodChannel.Result {
      val callbackCount = AtomicInteger(0)
      var hasSuccess = false
      var successValue: Any? = null
      var errorCode: String? = null
      var errorMessage: String? = null
      var notImplementedCalled = false

      override fun success(result: Any?) {
        callbackCount.incrementAndGet()
        hasSuccess = true
        successValue = result
      }

      override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) {
        callbackCount.incrementAndGet()
        this.errorCode = errorCode
        this.errorMessage = errorMessage
      }

      override fun notImplemented() {
        callbackCount.incrementAndGet()
        notImplementedCalled = true
      }
    }

    // Detached call must still fail synchronously with UNAVAILABLE.
    val detachedResult = RecordingResult()
    NotificationListenerBridge.onMethodCall(
      MethodCall("getQueueDiagnostics", null),
      detachedResult,
    )
    assertEquals(1, detachedResult.callbackCount.get())
    assertEquals("UNAVAILABLE", detachedResult.errorCode)

    NotificationListenerBridge.attach(context, messenger, null)
    try {
      // Main-thread operations remain synchronous and never use dbExecutor.
      val syncCheckResult = RecordingResult()
      NotificationListenerBridge.onMethodCall(
        MethodCall("areAppNotificationsEnabled", null),
        syncCheckResult,
      )
      assertEquals(1, syncCheckResult.callbackCount.get())
      assertTrue(syncCheckResult.hasSuccess)
      assertNull(NotificationListenerBridge.lastDbOperationThread)

      val unknownResult = RecordingResult()
      NotificationListenerBridge.onMethodCall(
        MethodCall("unknownMethodName", null),
        unknownResult,
      )
      assertEquals(1, unknownResult.callbackCount.get())
      assertTrue(unknownResult.notImplementedCalled)
      assertNull(NotificationListenerBridge.lastDbOperationThread)

      // Seed singleton DB with one incoming message, one action, and a live notification.
      val singletonDb = NativeIncomingSmsQueueDb.getInstance(context)
      val enqueued = singletonDb.enqueueIncomingNotification(
        notificationKey = "k_mc_async",
        packageName = "com.android.mms",
        sender = "BOC",
        body = "Online Transfer Debit Rs 1500.00",
        messageTimestampMs = 1000L,
        postTimeMs = 1000L,
        nowMs = 1000L,
      )
      assertTrue(enqueued.inserted)
      val txId = "tx_mc_action"
      val notifId = NotificationListenerBridge.notificationIdFor(txId)
      assertTrue(
        singletonDb.enqueueNativeAction(
          pendingTxId = txId,
          actionType = NativeIncomingSmsQueueDb.ACTION_ACCEPT,
          notificationId = notifId,
          nowMs = 1000L,
        ),
      )
      val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
      manager.notify(
        notifId,
        Notification.Builder(context, NotificationListenerBridge.CHANNEL_DETECTED_ID).build(),
      )

      // Block executor so we can verify non-blocking return and queued multi-request ordering.
      val gate = CountDownLatch(1)
      val blockerStarted = NotificationListenerBridge.enqueueDbBlockerForTesting(gate)
      assertTrue(blockerStarted.await(5, TimeUnit.SECONDS))

      val acquireResult = RecordingResult()
      val claimIncomingResult = RecordingResult()
      val diagnosticsResult = RecordingResult()
      val invalidEngineResult = RecordingResult()
      val emptyOwnerResult = RecordingResult()

      NotificationListenerBridge.onMethodCall(
        MethodCall(
          "acquireSyncLease",
          mapOf("engineKind" to NativeIncomingSmsQueueDb.ENGINE_MAIN, "ownerToken" to "mc_main_1"),
        ),
        acquireResult,
      )
      NotificationListenerBridge.onMethodCall(
        MethodCall("claimNextIncomingBatch", mapOf("ownerToken" to "mc_main_1", "limit" to 10)),
        claimIncomingResult,
      )
      NotificationListenerBridge.onMethodCall(
        MethodCall("getQueueDiagnostics", null),
        diagnosticsResult,
      )
      NotificationListenerBridge.onMethodCall(
        MethodCall(
          "acquireSyncLease",
          mapOf("engineKind" to "invalid_engine", "ownerToken" to "mc_main_2"),
        ),
        invalidEngineResult,
      )
      NotificationListenerBridge.onMethodCall(
        MethodCall("claimNextIncomingBatch", mapOf("ownerToken" to "")),
        emptyOwnerResult,
      )

      // Arg validation errors complete synchronously once; queued DB operations do not block main.
      assertEquals(1, emptyOwnerResult.callbackCount.get())
      assertEquals("INVALID_ARGS", emptyOwnerResult.errorCode)
      assertEquals(0, acquireResult.callbackCount.get())
      assertEquals(0, claimIncomingResult.callbackCount.get())
      assertEquals(0, diagnosticsResult.callbackCount.get())
      assertEquals(0, invalidEngineResult.callbackCount.get())

      gate.countDown()
      NotificationListenerBridge.awaitDbExecutorForTesting()
      Shadows.shadowOf(Looper.getMainLooper()).idle()

      assertEquals(1, acquireResult.callbackCount.get())
      assertEquals(true, acquireResult.successValue)

      assertEquals(1, claimIncomingResult.callbackCount.get())
      @Suppress("UNCHECKED_CAST")
      val claimedIncoming = claimIncomingResult.successValue as List<Map<String, Any?>>
      assertEquals(1, claimedIncoming.size)
      assertEquals(enqueued.queueId, claimedIncoming[0]["queueId"])

      assertEquals(1, diagnosticsResult.callbackCount.get())
      @Suppress("UNCHECKED_CAST")
      val diagMap = diagnosticsResult.successValue as Map<String, Any?>
      assertEquals(1, diagMap["processingIncomingCount"])

      // DB-thrown IllegalArgumentException propagates as INVALID_ARGS once.
      assertEquals(1, invalidEngineResult.callbackCount.get())
      assertEquals("INVALID_ARGS", invalidEngineResult.errorCode)
      assertNotNull(invalidEngineResult.errorMessage)

      // Verify ack + notification cancellation + release execute off main thread too.
      val ackIncomingResult = RecordingResult()
      val claimActionsResult = RecordingResult()
      val ackActionResult = RecordingResult()
      val releaseResult = RecordingResult()

      NotificationListenerBridge.onMethodCall(
        MethodCall(
          "ackIncomingNotification",
          mapOf("queueId" to enqueued.queueId, "ownerToken" to "mc_main_1"),
        ),
        ackIncomingResult,
      )
      NotificationListenerBridge.onMethodCall(
        MethodCall("claimNextNativeActions", mapOf("ownerToken" to "mc_main_1", "limit" to 10)),
        claimActionsResult,
      )
      NotificationListenerBridge.onMethodCall(
        MethodCall(
          "ackNativeAction",
          mapOf("pendingTxId" to txId, "ownerToken" to "mc_main_1", "cancelNotification" to true),
        ),
        ackActionResult,
      )
      NotificationListenerBridge.onMethodCall(
        MethodCall("releaseSyncLease", mapOf("ownerToken" to "mc_main_1")),
        releaseResult,
      )

      NotificationListenerBridge.awaitDbExecutorForTesting()
      val dbThread = NotificationListenerBridge.lastDbOperationThread
      assertNotNull(dbThread)
      assertNotSame(Looper.getMainLooper().thread, dbThread)
      assertEquals("dhare-sms-queue-db", dbThread!!.name)

      Shadows.shadowOf(Looper.getMainLooper()).idle()

      assertEquals(1, ackIncomingResult.callbackCount.get())
      assertEquals(true, ackIncomingResult.successValue)
      assertEquals(1, claimActionsResult.callbackCount.get())
      @Suppress("UNCHECKED_CAST")
      val claimedActions = claimActionsResult.successValue as List<Map<String, Any?>>
      assertEquals(1, claimedActions.size)
      assertEquals(1, ackActionResult.callbackCount.get())
      assertEquals(true, ackActionResult.successValue)
      assertEquals(0, Shadows.shadowOf(manager).allNotifications.size)
      assertEquals(1, releaseResult.callbackCount.get())
      assertEquals(true, releaseResult.successValue)
    } finally {
      NotificationListenerBridge.detach()
    }
  }

  @Test
  fun methodChannelDbOperationsDetachSafelyWithoutCallbacksOnInvalidEngine() {
    val messenger = object : BinaryMessenger {
      override fun send(channel: String, message: ByteBuffer?) {}
      override fun send(channel: String, message: ByteBuffer?, callback: BinaryMessenger.BinaryReply?) {}
      override fun setMessageHandler(channel: String, handler: BinaryMessenger.BinaryMessageHandler?) {}
    }

    val detachedResultCallbacks = AtomicInteger(0)
    val inFlightResult = object : MethodChannel.Result {
      override fun success(result: Any?) {
        detachedResultCallbacks.incrementAndGet()
      }
      override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) {
        detachedResultCallbacks.incrementAndGet()
      }
      override fun notImplemented() {
        detachedResultCallbacks.incrementAndGet()
      }
    }

    NotificationListenerBridge.attach(context, messenger, null)
    val gate = CountDownLatch(1)
    try {
      val started = NotificationListenerBridge.enqueueDbBlockerForTesting(gate)
      assertTrue(started.await(5, TimeUnit.SECONDS))

      NotificationListenerBridge.onMethodCall(
        MethodCall("getQueueDiagnostics", null),
        inFlightResult,
      )
      NotificationListenerBridge.detach()
    } finally {
      gate.countDown()
    }

    NotificationListenerBridge.awaitDbExecutorForTesting()
    Shadows.shadowOf(Looper.getMainLooper()).idle()
    assertEquals(0, detachedResultCallbacks.get())

    // Re-attaching allocates a fresh executor and completes subsequent DB calls cleanly.
    val reattachedCount = AtomicInteger(0)
    var reattachedDiag: Any? = null
    NotificationListenerBridge.attach(context, messenger, null)
    try {
      NotificationListenerBridge.onMethodCall(
        MethodCall("getQueueDiagnostics", null),
        object : MethodChannel.Result {
          override fun success(result: Any?) {
            reattachedCount.incrementAndGet()
            reattachedDiag = result
          }
          override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) {
            reattachedCount.incrementAndGet()
          }
          override fun notImplemented() {
            reattachedCount.incrementAndGet()
          }
        },
      )
      NotificationListenerBridge.awaitDbExecutorForTesting()
      Shadows.shadowOf(Looper.getMainLooper()).idle()
      assertEquals(1, reattachedCount.get())
      assertTrue(reattachedDiag is Map<*, *>)
    } finally {
      NotificationListenerBridge.detach()
    }
  }

  @Test
  fun attachHeadlessReplacesAndInvalidatesPriorHeadlessEngineSafely() {
    class TestMessenger : BinaryMessenger {
      val handlers = mutableMapOf<String, BinaryMessenger.BinaryMessageHandler?>()
      val clearedChannels = mutableListOf<String>()

      override fun send(channel: String, message: ByteBuffer?) {}
      override fun send(channel: String, message: ByteBuffer?, callback: BinaryMessenger.BinaryReply?) {}

      override fun setMessageHandler(
        channel: String,
        handler: BinaryMessenger.BinaryMessageHandler?,
      ) {
        if (handler == null) {
          handlers.remove(channel)
          clearedChannels.add(channel)
        } else {
          handlers[channel] = handler
        }
      }
    }

    data class BinaryOutcome(
      val callbackCount: AtomicInteger = AtomicInteger(0),
      var successValue: Any? = null,
      var errorCode: String? = null,
    )

    fun invokeHandler(
      handler: BinaryMessenger.BinaryMessageHandler,
      method: String,
      args: Any?,
    ): BinaryOutcome {
      val outcome = BinaryOutcome()
      val callBytes = StandardMethodCodec.INSTANCE.encodeMethodCall(MethodCall(method, args))
      callBytes.rewind()
      handler.onMessage(callBytes) { replyBytes ->
        outcome.callbackCount.incrementAndGet()
        if (replyBytes != null) {
          replyBytes.rewind()
          try {
            outcome.successValue = StandardMethodCodec.INSTANCE.decodeEnvelope(replyBytes)
          } catch (e: FlutterException) {
            outcome.errorCode = e.code
          }
        }
      }
      return outcome
    }

    val messengerA = TestMessenger()
    val messengerB = TestMessenger()
    val messengerMain = TestMessenger()
    val completedA = AtomicInteger(0)
    var completedBArgs: Triple<Boolean, Int, String?>? = null

    NotificationListenerBridge.attachHeadless(
      context = context,
      messenger = messengerA,
      workerToken = "worker_A",
    ) { _, _, _ -> completedA.incrementAndGet() }

    val savedMethodHandlerA = messengerA.handlers[NotificationListenerBridge.METHOD_CHANNEL_NAME]
    val savedControlHandlerA =
      messengerA.handlers[NotificationListenerBridge.BACKGROUND_CONTROL_CHANNEL_NAME]
    assertNotNull(savedMethodHandlerA)
    assertNotNull(savedControlHandlerA)

    // Hold DB executor so engine A has an in-flight DB request when engine B replaces it.
    val gate = CountDownLatch(1)
    val inFlightAOutcome: BinaryOutcome
    try {
      val blockerStarted = NotificationListenerBridge.enqueueDbBlockerForTesting(gate)
      assertTrue(blockerStarted.await(5, TimeUnit.SECONDS))

      inFlightAOutcome = invokeHandler(
        savedMethodHandlerA!!,
        "acquireSyncLease",
        mapOf("engineKind" to NativeIncomingSmsQueueDb.ENGINE_HEADLESS, "ownerToken" to "worker_A"),
      )

      // Attach headless engine B directly without detaching A first.
      NotificationListenerBridge.attachHeadless(
        context = context,
        messenger = messengerB,
        workerToken = "worker_B",
      ) { success, processedCount, error ->
        completedBArgs = Triple(success, processedCount, error)
      }
    } finally {
      gate.countDown()
    }

    // 1. A's channels on messengerA were unregistered.
    assertNull(messengerA.handlers[NotificationListenerBridge.METHOD_CHANNEL_NAME])
    assertNull(messengerA.handlers[NotificationListenerBridge.BACKGROUND_CONTROL_CHANNEL_NAME])
    assertTrue(messengerA.clearedChannels.contains(NotificationListenerBridge.METHOD_CHANNEL_NAME))
    assertTrue(
      messengerA.clearedChannels.contains(NotificationListenerBridge.BACKGROUND_CONTROL_CHANNEL_NAME),
    )

    // 2. Old worker token cannot detach B.
    NotificationListenerBridge.detachHeadless("worker_A")
    assertNotNull(messengerB.handlers[NotificationListenerBridge.METHOD_CHANNEL_NAME])
    assertNotNull(messengerB.handlers[NotificationListenerBridge.BACKGROUND_CONTROL_CHANNEL_NAME])

    // Drain A's in-flight task -> must not deliver stale reply after replacement.
    NotificationListenerBridge.awaitDbExecutorForTesting()
    Shadows.shadowOf(Looper.getMainLooper()).idle()
    assertEquals(0, inFlightAOutcome.callbackCount.get())

    // 3. Direct calls on A's saved method/control handlers must be rejected as UNAVAILABLE.
    val staleMethodCallOnA = invokeHandler(savedMethodHandlerA, "getQueueDiagnostics", null)
    assertEquals(1, staleMethodCallOnA.callbackCount.get())
    assertEquals("UNAVAILABLE", staleMethodCallOnA.errorCode)

    val staleGetContextOnA = invokeHandler(savedControlHandlerA!!, "getWorkerContext", null)
    assertEquals(1, staleGetContextOnA.callbackCount.get())
    assertEquals("UNAVAILABLE", staleGetContextOnA.errorCode)

    val staleCompleteOnA = invokeHandler(
      savedControlHandlerA,
      "reportBackgroundSyncComplete",
      mapOf("workerToken" to "worker_B", "processedCount" to 9, "success" to true),
    )
    assertEquals(1, staleCompleteOnA.callbackCount.get())
    assertEquals("UNAVAILABLE", staleCompleteOnA.errorCode)
    assertEquals(0, completedA.get())
    assertNull(completedBArgs)

    // Release worker_A's in-flight lease cleanly so we can also assert B acquires & releases its own lease.
    val singletonDb = NativeIncomingSmsQueueDb.getInstance(context)
    assertTrue(singletonDb.releaseSyncLease("worker_A"))

    try {
      // 4. B can execute DB and control requests, even across main engine attach/detach.
      val methodHandlerB = messengerB.handlers[NotificationListenerBridge.METHOD_CHANNEL_NAME]!!
      val controlHandlerB =
        messengerB.handlers[NotificationListenerBridge.BACKGROUND_CONTROL_CHANNEL_NAME]!!

      NotificationListenerBridge.attach(context, messengerMain, null)
      assertTrue(NotificationListenerBridge.isMainEngineAttached())
      NotificationListenerBridge.detach()
      assertFalse(NotificationListenerBridge.isMainEngineAttached())

      // Verify B survived main detach cleanly and executes DB + control channel operations.
      val acquireB = invokeHandler(
        methodHandlerB,
        "acquireSyncLease",
        mapOf("engineKind" to NativeIncomingSmsQueueDb.ENGINE_HEADLESS, "ownerToken" to "worker_B"),
      )
      val diagB = invokeHandler(methodHandlerB, "getQueueDiagnostics", null)
      val releaseB = invokeHandler(
        methodHandlerB,
        "releaseSyncLease",
        mapOf("ownerToken" to "worker_B"),
      )
      NotificationListenerBridge.awaitDbExecutorForTesting()
      Shadows.shadowOf(Looper.getMainLooper()).idle()

      assertEquals(1, acquireB.callbackCount.get())
      assertEquals(true, acquireB.successValue)
      assertEquals(1, diagB.callbackCount.get())
      assertTrue(diagB.successValue is Map<*, *>)
      assertEquals(1, releaseB.callbackCount.get())
      assertEquals(true, releaseB.successValue)

      val contextB = invokeHandler(controlHandlerB, "getWorkerContext", null)
      assertEquals(1, contextB.callbackCount.get())
      @Suppress("UNCHECKED_CAST")
      val contextMapB = contextB.successValue as Map<*, *>
      assertEquals("worker_B", contextMapB["workerToken"])

      val completeB = invokeHandler(
        controlHandlerB,
        "reportBackgroundSyncComplete",
        mapOf("workerToken" to "worker_B", "processedCount" to 2, "success" to true),
      )
      assertEquals(1, completeB.callbackCount.get())
      assertEquals(true, completeB.successValue)
      assertEquals(Triple(true, 2, null), completedBArgs)
    } finally {
      NotificationListenerBridge.detachHeadless("worker_B")
      NotificationListenerBridge.detach()
    }
    assertNull(messengerB.handlers[NotificationListenerBridge.METHOD_CHANNEL_NAME])
  }

  @Test
  fun rapidDetachAndReattachPreservesDbOperationOrdering() {
    val messenger = object : BinaryMessenger {
      override fun send(channel: String, message: ByteBuffer?) {}
      override fun send(channel: String, message: ByteBuffer?, callback: BinaryMessenger.BinaryReply?) {}
      override fun setMessageHandler(channel: String, handler: BinaryMessenger.BinaryMessageHandler?) {}
    }

    val singletonDb = NativeIncomingSmsQueueDb.getInstance(context)
    assertTrue(
      singletonDb.acquireSyncLease(
        engineKind = NativeIncomingSmsQueueDb.ENGINE_MAIN,
        ownerToken = "main_1",
      ),
    )

    val release1Callbacks = AtomicInteger(0)
    val acquire2Callbacks = AtomicInteger(0)
    var acquire2Success: Any? = null

    NotificationListenerBridge.attach(context, messenger, null)
    val gate = CountDownLatch(1)
    try {
      val started = NotificationListenerBridge.enqueueDbBlockerForTesting(gate)
      assertTrue(started.await(5, TimeUnit.SECONDS))

      // Engine 1 queues releaseSyncLease, then detaches before DB thread runs it.
      NotificationListenerBridge.onMethodCall(
        MethodCall("releaseSyncLease", mapOf("ownerToken" to "main_1")),
        object : MethodChannel.Result {
          override fun success(result: Any?) { release1Callbacks.incrementAndGet() }
          override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) {
            release1Callbacks.incrementAndGet()
          }
          override fun notImplemented() { release1Callbacks.incrementAndGet() }
        },
      )
      NotificationListenerBridge.detach()

      // Engine 2 immediately attaches and requests acquireSyncLease before gate opens.
      NotificationListenerBridge.attach(context, messenger, null)
      NotificationListenerBridge.onMethodCall(
        MethodCall(
          "acquireSyncLease",
          mapOf("engineKind" to NativeIncomingSmsQueueDb.ENGINE_MAIN, "ownerToken" to "main_2"),
        ),
        object : MethodChannel.Result {
          override fun success(result: Any?) {
            acquire2Callbacks.incrementAndGet()
            acquire2Success = result
          }
          override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) {
            acquire2Callbacks.incrementAndGet()
          }
          override fun notImplemented() { acquire2Callbacks.incrementAndGet() }
        },
      )
    } finally {
      gate.countDown()
    }

    NotificationListenerBridge.awaitDbExecutorForTesting()
    Shadows.shadowOf(Looper.getMainLooper()).idle()

    // Engine 1's stale callback is suppressed, yet FIFO ordering ensured release ran before acquire2.
    assertEquals(0, release1Callbacks.get())
    assertEquals(1, acquire2Callbacks.get())
    assertEquals(true, acquire2Success)
    NotificationListenerBridge.detach()
  }

  private class RecordingBinaryMessenger : BinaryMessenger {
    val handlers = mutableMapOf<String, BinaryMessenger.BinaryMessageHandler?>()
    val clearedChannels = mutableListOf<String>()

    override fun send(channel: String, message: ByteBuffer?) {}
    override fun send(channel: String, message: ByteBuffer?, callback: BinaryMessenger.BinaryReply?) {}

    override fun setMessageHandler(
      channel: String,
      handler: BinaryMessenger.BinaryMessageHandler?,
    ) {
      if (handler == null) {
        handlers.remove(channel)
        clearedChannels.add(channel)
      } else {
        handlers[channel] = handler
      }
    }
  }

  private data class EncodedCallOutcome(
    val callbackCount: AtomicInteger = AtomicInteger(0),
    var successValue: Any? = null,
    var errorCode: String? = null,
    var errorMessage: String? = null,
  )

  private fun invokeEncodedHandler(
    handler: BinaryMessenger.BinaryMessageHandler,
    method: String,
    args: Any?,
  ): EncodedCallOutcome {
    val outcome = EncodedCallOutcome()
    val callBytes = StandardMethodCodec.INSTANCE.encodeMethodCall(MethodCall(method, args))
    callBytes.rewind()
    handler.onMessage(callBytes) { replyBytes ->
      outcome.callbackCount.incrementAndGet()
      if (replyBytes != null) {
        replyBytes.rewind()
        try {
          outcome.successValue = StandardMethodCodec.INSTANCE.decodeEnvelope(replyBytes)
        } catch (e: FlutterException) {
          outcome.errorCode = e.code
          outcome.errorMessage = e.message
        }
      }
    }
    return outcome
  }

  @Test
  fun staleMainEngineMethodHandlerIsRejectedAfterDetachAndReattach() {
    val messengerA = RecordingBinaryMessenger()
    val messengerB = RecordingBinaryMessenger()

    NotificationListenerBridge.attach(context, messengerA, null)
    val savedHandlerA = messengerA.handlers[NotificationListenerBridge.METHOD_CHANNEL_NAME]!!
    NotificationListenerBridge.detach()
    assertTrue(messengerA.clearedChannels.contains(NotificationListenerBridge.METHOD_CHANNEL_NAME))

    NotificationListenerBridge.attach(context, messengerB, null)
    try {
      val staleResultA = invokeEncodedHandler(savedHandlerA, "getQueueDiagnostics", null)
      assertEquals(1, staleResultA.callbackCount.get())
      assertEquals("UNAVAILABLE", staleResultA.errorCode)

      val handlerB = messengerB.handlers[NotificationListenerBridge.METHOD_CHANNEL_NAME]!!
      val resultB = invokeEncodedHandler(handlerB, "getQueueDiagnostics", null)
      NotificationListenerBridge.awaitDbExecutorForTesting()
      Shadows.shadowOf(Looper.getMainLooper()).idle()
      assertEquals(1, resultB.callbackCount.get())
      assertTrue(resultB.successValue is Map<*, *>)
    } finally {
      NotificationListenerBridge.detach()
    }
  }

  @Test
  fun simultaneousMainAndHeadlessEnginesIsolateSelectiveDetach() {
    val messengerMain = RecordingBinaryMessenger()
    val messengerHeadless = RecordingBinaryMessenger()

    // 1. Both attached -> detach only main -> main callback suppressed, headless succeeds.
    NotificationListenerBridge.attach(context, messengerMain, null)
    NotificationListenerBridge.attachHeadless(
      context = context,
      messenger = messengerHeadless,
      workerToken = "worker_dual_1",
    ) { _, _, _ -> }

    try {
      val mainHandler = messengerMain.handlers[NotificationListenerBridge.METHOD_CHANNEL_NAME]!!
      val headlessHandler =
        messengerHeadless.handlers[NotificationListenerBridge.METHOD_CHANNEL_NAME]!!

      val gate1 = CountDownLatch(1)
      val mainOutcome1: EncodedCallOutcome
      val headlessOutcome1: EncodedCallOutcome
      try {
        assertTrue(NotificationListenerBridge.enqueueDbBlockerForTesting(gate1).await(5, TimeUnit.SECONDS))
        mainOutcome1 = invokeEncodedHandler(mainHandler, "getQueueDiagnostics", null)
        headlessOutcome1 = invokeEncodedHandler(headlessHandler, "getQueueDiagnostics", null)
        NotificationListenerBridge.detach()
      } finally {
        gate1.countDown()
      }

      NotificationListenerBridge.awaitDbExecutorForTesting()
      Shadows.shadowOf(Looper.getMainLooper()).idle()
      assertEquals(0, mainOutcome1.callbackCount.get())
      assertEquals(1, headlessOutcome1.callbackCount.get())
      assertTrue(headlessOutcome1.successValue is Map<*, *>)

      // 2. Re-attach main -> detach only headless -> headless suppressed, main succeeds.
      val messengerMain2 = RecordingBinaryMessenger()
      NotificationListenerBridge.attach(context, messengerMain2, null)
      val mainHandler2 = messengerMain2.handlers[NotificationListenerBridge.METHOD_CHANNEL_NAME]!!

      val gate2 = CountDownLatch(1)
      val mainOutcome2: EncodedCallOutcome
      val headlessOutcome2: EncodedCallOutcome
      try {
        assertTrue(NotificationListenerBridge.enqueueDbBlockerForTesting(gate2).await(5, TimeUnit.SECONDS))
        mainOutcome2 = invokeEncodedHandler(mainHandler2, "getQueueDiagnostics", null)
        headlessOutcome2 = invokeEncodedHandler(headlessHandler, "getQueueDiagnostics", null)
        NotificationListenerBridge.detachHeadless("worker_dual_1")
      } finally {
        gate2.countDown()
      }

      NotificationListenerBridge.awaitDbExecutorForTesting()
      Shadows.shadowOf(Looper.getMainLooper()).idle()
      assertEquals(0, headlessOutcome2.callbackCount.get())
      assertEquals(1, mainOutcome2.callbackCount.get())
      assertTrue(mainOutcome2.successValue is Map<*, *>)
    } finally {
      NotificationListenerBridge.detachHeadless("worker_dual_1")
      NotificationListenerBridge.detach()
    }
  }

  @Test
  fun remainingMethodChannelDbBranchesAndGenericDbErrorWorkOffMainThread() {
    val messenger = RecordingBinaryMessenger()
    NotificationListenerBridge.attach(context, messenger, null)
    try {
      val handler = messenger.handlers[NotificationListenerBridge.METHOD_CHANNEL_NAME]!!
      val singletonDb = NativeIncomingSmsQueueDb.getInstance(context)
      val enqueued = singletonDb.enqueueIncomingNotification(
        notificationKey = "k_branches",
        packageName = "com.android.mms",
        sender = "BOC",
        body = "Online Transfer Debit Rs 800.00",
        messageTimestampMs = 1000L,
        postTimeMs = 1000L,
        nowMs = 1000L,
      )
      assertTrue(enqueued.inserted)
      assertTrue(
        singletonDb.enqueueNativeAction(
          pendingTxId = "tx_branches_fail",
          actionType = NativeIncomingSmsQueueDb.ACTION_ACCEPT,
          notificationId = 55,
          nowMs = 1000L,
        ),
      )

      val acquireOutcome = invokeEncodedHandler(
        handler,
        "acquireSyncLease",
        mapOf("engineKind" to NativeIncomingSmsQueueDb.ENGINE_MAIN, "ownerToken" to "main_br"),
      )
      val renewValidOutcome = invokeEncodedHandler(
        handler,
        "renewSyncLease",
        mapOf("ownerToken" to "main_br"),
      )
      val renewBlankOutcome = invokeEncodedHandler(
        handler,
        "renewSyncLease",
        mapOf("ownerToken" to "   "),
      )
      val claimIncomingOutcome = invokeEncodedHandler(
        handler,
        "claimNextIncomingBatch",
        mapOf("ownerToken" to "main_br", "limit" to 10),
      )
      val claimActionsOutcome = invokeEncodedHandler(
        handler,
        "claimNextNativeActions",
        mapOf("ownerToken" to "main_br", "limit" to 10),
      )
      NotificationListenerBridge.awaitDbExecutorForTesting()
      Shadows.shadowOf(Looper.getMainLooper()).idle()

      assertEquals(true, acquireOutcome.successValue)
      assertEquals(true, renewValidOutcome.successValue)
      assertEquals(false, renewBlankOutcome.successValue)
      assertEquals(1, (claimIncomingOutcome.successValue as List<*>).size)
      assertEquals(1, (claimActionsOutcome.successValue as List<*>).size)

      val failIncomingOutcome = invokeEncodedHandler(
        handler,
        "failIncomingNotification",
        mapOf(
          "queueId" to enqueued.queueId,
          "ownerToken" to "main_br",
          "error" to "Simulated incoming failure",
        ),
      )
      val failActionOutcome = invokeEncodedHandler(
        handler,
        "failNativeAction",
        mapOf(
          "pendingTxId" to "tx_branches_fail",
          "ownerToken" to "main_br",
          "error" to "Simulated action failure",
        ),
      )
      NotificationListenerBridge.awaitDbExecutorForTesting()
      Shadows.shadowOf(Looper.getMainLooper()).idle()

      assertEquals(true, failIncomingOutcome.successValue)
      assertEquals(true, failActionOutcome.successValue)

      // Make one processing incoming row stale and one action row permanently failed for MethodChannel recovery.
      singletonDb.writableDatabase.execSQL(
        "UPDATE ${NativeIncomingSmsQueueDb.TABLE_INCOMING} SET status = ?, processing_started_at_ms = 0, worker_token = ? WHERE id = ?",
        arrayOf<Any>(NativeIncomingSmsQueueDb.STATUS_PROCESSING, "stale_worker", enqueued.queueId),
      )
      singletonDb.writableDatabase.execSQL(
        "UPDATE ${NativeIncomingSmsQueueDb.TABLE_ACTIONS} SET status = ? WHERE pending_tx_id = ?",
        arrayOf(NativeIncomingSmsQueueDb.STATUS_FAILED, "tx_branches_fail"),
      )

      val reclaimOutcome = invokeEncodedHandler(handler, "reclaimStaleLeases", null)
      val retryFailedOutcome = invokeEncodedHandler(handler, "retryFailedQueueItems", null)
      NotificationListenerBridge.awaitDbExecutorForTesting()
      Shadows.shadowOf(Looper.getMainLooper()).idle()

      assertEquals(1, reclaimOutcome.callbackCount.get())
      assertEquals(1, reclaimOutcome.successValue)
      assertEquals(1, retryFailedOutcome.callbackCount.get())
      assertEquals(1, retryFailedOutcome.successValue)

      // Trigger an unexpected SQLiteException to verify generic DB_ERROR propagation.
      singletonDb.writableDatabase.execSQL(
        "DROP TABLE ${NativeIncomingSmsQueueDb.TABLE_INCOMING}",
      )
      val dbErrorOutcome = invokeEncodedHandler(handler, "getQueueDiagnostics", null)
      NotificationListenerBridge.awaitDbExecutorForTesting()
      Shadows.shadowOf(Looper.getMainLooper()).idle()

      assertEquals(1, dbErrorOutcome.callbackCount.get())
      assertEquals("DB_ERROR", dbErrorOutcome.errorCode)
      assertNotNull(dbErrorOutcome.errorMessage)
    } finally {
      NotificationListenerBridge.detach()
    }
  }

  @Test
  fun headlessControlHandlerValidatesFailureMismatchedTokenAndDetach() {
    val messenger = RecordingBinaryMessenger()
    val recordedCompletions = mutableListOf<Triple<Boolean, Int, String?>>()

    NotificationListenerBridge.attachHeadless(
      context = context,
      messenger = messenger,
      workerToken = "worker_ctrl",
    ) { success, processedCount, error ->
      recordedCompletions.add(Triple(success, processedCount, error))
    }

    try {
      val controlHandler =
        messenger.handlers[NotificationListenerBridge.BACKGROUND_CONTROL_CHANNEL_NAME]!!

      // Mismatched worker tokens return false without firing completion callback.
      val mismatchComplete = invokeEncodedHandler(
        controlHandler,
        "reportBackgroundSyncComplete",
        mapOf("workerToken" to "wrong_token", "processedCount" to 3, "success" to true),
      )
      val mismatchFailure = invokeEncodedHandler(
        controlHandler,
        "reportBackgroundSyncFailure",
        mapOf("workerToken" to "wrong_token", "error" to "Should be ignored"),
      )
      assertEquals(false, mismatchComplete.successValue)
      assertEquals(false, mismatchFailure.successValue)
      assertTrue(recordedCompletions.isEmpty())

      // Matching token failure call delivers exact failure details.
      val validFailure = invokeEncodedHandler(
        controlHandler,
        "reportBackgroundSyncFailure",
        mapOf("workerToken" to "worker_ctrl", "error" to "Worker timeout"),
      )
      assertEquals(true, validFailure.successValue)
      assertEquals(listOf(Triple(false, 0, "Worker timeout")), recordedCompletions)

      // Detaching invalidates saved control handler atomically with UNAVAILABLE.
      NotificationListenerBridge.detachHeadless("worker_ctrl")
      val detachedComplete = invokeEncodedHandler(
        controlHandler,
        "reportBackgroundSyncComplete",
        mapOf("workerToken" to "worker_ctrl", "processedCount" to 1, "success" to true),
      )
      assertEquals(1, detachedComplete.callbackCount.get())
      assertEquals("UNAVAILABLE", detachedComplete.errorCode)
    } finally {
      NotificationListenerBridge.detachHeadless("worker_ctrl")
    }
  }

  @Test
  fun anyAttachedScopeRemainsValidWhileAtLeastOneOriginatingEngineStaysAttached() {
    val messengerMain = RecordingBinaryMessenger()
    val messengerHeadless = RecordingBinaryMessenger()

    NotificationListenerBridge.attach(context, messengerMain, null)
    NotificationListenerBridge.attachHeadless(
      context = context,
      messenger = messengerHeadless,
      workerToken = "worker_any_scope",
    ) { _, _, _ -> }

    try {
      val stillAttachedOutcomes = AtomicInteger(0)
      val gate1 = CountDownLatch(1)
      try {
        assertTrue(NotificationListenerBridge.enqueueDbBlockerForTesting(gate1).await(5, TimeUnit.SECONDS))
        NotificationListenerBridge.onMethodCall(
          MethodCall("getQueueDiagnostics", null),
          object : MethodChannel.Result {
            override fun success(result: Any?) { stillAttachedOutcomes.incrementAndGet() }
            override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) {}
            override fun notImplemented() {}
          },
        )
        // Detaching only main while headless remains attached keeps direct ANY_ATTACHED call eligible.
        NotificationListenerBridge.detach()
      } finally {
        gate1.countDown()
      }
      NotificationListenerBridge.awaitDbExecutorForTesting()
      Shadows.shadowOf(Looper.getMainLooper()).idle()
      assertEquals(1, stillAttachedOutcomes.get())

      // Detaching the remaining headless engine suppresses direct ANY_ATTACHED callback.
      val allDetachedOutcomes = AtomicInteger(0)
      val gate2 = CountDownLatch(1)
      try {
        assertTrue(NotificationListenerBridge.enqueueDbBlockerForTesting(gate2).await(5, TimeUnit.SECONDS))
        NotificationListenerBridge.onMethodCall(
          MethodCall("getQueueDiagnostics", null),
          object : MethodChannel.Result {
            override fun success(result: Any?) { allDetachedOutcomes.incrementAndGet() }
            override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) {
              allDetachedOutcomes.incrementAndGet()
            }
            override fun notImplemented() { allDetachedOutcomes.incrementAndGet() }
          },
        )
        NotificationListenerBridge.detachHeadless("worker_any_scope")
      } finally {
        gate2.countDown()
      }
      NotificationListenerBridge.awaitDbExecutorForTesting()
      Shadows.shadowOf(Looper.getMainLooper()).idle()
      assertEquals(0, allDetachedOutcomes.get())
    } finally {
      NotificationListenerBridge.detachHeadless("worker_any_scope")
      NotificationListenerBridge.detach()
    }
  }

  @Test
  fun showDetectedAndAddedNotificationsRespectPermissionsAndChannelsWithoutDuplicates() {
    val messenger = RecordingBinaryMessenger()
    val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
    val shadowManager = Shadows.shadowOf(manager)
    val shadowApp = Shadows.shadowOf(context as Application)

    NotificationListenerBridge.attach(context, messenger, null)
    try {
      // 1. When POST_NOTIFICATIONS is denied (Android 13+) or manager notifications are disabled,
      //    confirmation notification returns false and posts nothing.
      shadowApp.denyPermissions(Manifest.permission.POST_NOTIFICATIONS)
      shadowManager.setNotificationsEnabled(false)
      val blockedOutcome = invokeEncodedHandler(
        messenger.handlers[NotificationListenerBridge.METHOD_CHANNEL_NAME]!!,
        "showTransactionConfirmationNotification",
        mapOf(
          "id" to "psms_blocked_1",
          "transactionType" to "debit",
          "amount" to 2700.0,
          "currency" to "LKR",
          "bankName" to "Bank of Ceylon (BOC)",
          "description" to "Online Transfer",
          "rawSms" to "Online Transfer Debit Rs 2700.00",
          "confidence" to 0.95,
          "canAccept" to true,
          "notificationTitle" to "Dhare – Transaction Detected",
          "notificationBody" to "LKR 2,700.00 debit detected from Bank of Ceylon.",
        ),
      )
      assertEquals(false, blockedOutcome.successValue)
      assertEquals(0, shadowManager.allNotifications.size)

      // 2. When enabled & permitted, Review First notification posts on CHANNEL_DETECTED_ID with expected actions.
      shadowApp.grantPermissions(Manifest.permission.POST_NOTIFICATIONS)
      shadowManager.setNotificationsEnabled(true)
      val handler = messenger.handlers[NotificationListenerBridge.METHOD_CHANNEL_NAME]!!
      val firstOutcome = invokeEncodedHandler(
        handler,
        "showTransactionConfirmationNotification",
        mapOf(
          "id" to "psms_review_1",
          "transactionType" to "debit",
          "amount" to 2700.0,
          "currency" to "LKR",
          "bankName" to "Bank of Ceylon (BOC)",
          "description" to "Online Transfer",
          "rawSms" to "Online Transfer Debit Rs 2700.00",
          "confidence" to 0.95,
          "canAccept" to true,
          "notificationTitle" to "Dhare – Transaction Detected",
          "notificationBody" to "LKR 2,700.00 debit detected from Bank of Ceylon.",
        ),
      )
      assertEquals(true, firstOutcome.successValue)
      assertEquals(1, shadowManager.allNotifications.size)
      val detectedChannel = manager.getNotificationChannel(NotificationListenerBridge.CHANNEL_DETECTED_ID)
      assertNotNull(detectedChannel)
      assertEquals(NotificationManager.IMPORTANCE_HIGH, detectedChannel.importance)

      val firstNotif = shadowManager.getNotification(NotificationListenerBridge.notificationIdFor("psms_review_1"))
      assertNotNull(firstNotif)
      assertEquals(3, firstNotif!!.actions.size)
      assertEquals("Accept", firstNotif.actions[0].title.toString())
      assertEquals("Review Details", firstNotif.actions[1].title.toString())
      assertEquals("Dismiss", firstNotif.actions[2].title.toString())

      // Re-posting same transaction ID updates in place without creating a duplicate notification.
      val dupOutcome = invokeEncodedHandler(
        handler,
        "showTransactionConfirmationNotification",
        mapOf(
          "id" to "psms_review_1",
          "transactionType" to "debit",
          "amount" to 2700.0,
          "currency" to "LKR",
          "bankName" to "Bank of Ceylon (BOC)",
          "description" to "Online Transfer",
          "rawSms" to "Online Transfer Debit Rs 2700.00",
          "confidence" to 0.95,
          "canAccept" to true,
          "notificationTitle" to "Dhare – Transaction Detected",
          "notificationBody" to "LKR 2,700.00 debit detected from Bank of Ceylon.",
        ),
      )
      assertEquals(true, dupOutcome.successValue)
      assertEquals(1, shadowManager.allNotifications.size)

      // 3. Second distinct transaction without quick-accept omits Accept while keeping Review Details & Dismiss.
      val secondOutcome = invokeEncodedHandler(
        handler,
        "showTransactionConfirmationNotification",
        mapOf(
          "id" to "psms_review_2",
          "transactionType" to "credit",
          "amount" to 1000.0,
          "currency" to "LKR",
          "bankName" to "People's Bank (PB)",
          "description" to "CDM Credit",
          "rawSms" to "Credited by Rs. 1000.00",
          "confidence" to 0.90,
          "canAccept" to false,
          "notificationTitle" to "Dhare – Transaction Detected",
          "notificationBody" to "LKR 1,000.00 credit detected from People's Bank (PB).",
        ),
      )
      assertEquals(true, secondOutcome.successValue)
      assertEquals(2, shadowManager.allNotifications.size)
      val secondNotif = shadowManager.getNotification(NotificationListenerBridge.notificationIdFor("psms_review_2"))
      assertNotNull(secondNotif)
      assertEquals(2, secondNotif!!.actions.size)
      assertEquals("Review Details", secondNotif.actions[0].title.toString())
      assertEquals("Dismiss", secondNotif.actions[1].title.toString())

      // 4. Transaction Added alert posts independently on CHANNEL_ADDED_ID with View Details.
      val addedOutcome = invokeEncodedHandler(
        handler,
        "showTransactionAddedNotification",
        mapOf(
          "id" to "txn_added_1",
          "notificationTitle" to "Dhare – Transaction Added",
          "notificationBody" to "-LKR 2,700.00 recorded to Bank of Ceylon.",
        ),
      )
      assertEquals(true, addedOutcome.successValue)
      assertEquals(3, shadowManager.allNotifications.size)
      val addedNotif = shadowManager.getNotification(NotificationListenerBridge.notificationIdFor("added:txn_added_1"))
      assertNotNull(addedNotif)
      assertEquals(1, addedNotif!!.actions.size)
      assertEquals("View Details", addedNotif.actions[0].title.toString())
    } finally {
      NotificationListenerBridge.detach()
    }
  }

  @Test
  fun backgroundedMainActivityEnqueuesImmediateBackgroundSyncWork() {
    WorkManagerTestInitHelper.initializeTestWorkManager(context)
    val workManager = WorkManager.getInstance(context)
    val messenger = RecordingBinaryMessenger()

    NotificationListenerBridge.attach(context, messenger, null)
    try {
      assertTrue(NotificationListenerBridge.isMainEngineAttached())
      assertTrue(NotificationListenerBridge.isMainEngineInForeground())

      // Foreground SMS schedules delayed recovery watchdog, not immediate sync work.
      NotificationListenerBridge.onIncomingNotificationCaptured(
        context,
        mapOf(
          "notificationKey" to "k_fg_1",
          "packageName" to "com.google.android.apps.messaging",
          "sender" to "BOC",
          "body" to "Online Transfer Debit Rs 100.00 From A/C No XXXXXXXXXX906.",
          "postTimeMs" to 1000L,
        ),
      )
      assertTrue(
        workManager.getWorkInfosForUniqueWork(NotificationListenerBridge.UNIQUE_SYNC_WORK_NAME).get().isEmpty(),
      )
      assertEquals(
        1,
        workManager.getWorkInfosForUniqueWork(NotificationListenerBridge.UNIQUE_RECOVERY_WORK_NAME).get().size,
      )

      // Backgrounded MainActivity (onStop) still keeps main attached, yet enqueues immediate background sync.
      NotificationListenerBridge.setMainEngineForeground(false)
      assertTrue(NotificationListenerBridge.isMainEngineAttached())
      assertFalse(NotificationListenerBridge.isMainEngineInForeground())

      NotificationListenerBridge.onIncomingNotificationCaptured(
        context,
        mapOf(
          "notificationKey" to "k_bg_1",
          "packageName" to "com.google.android.apps.messaging",
          "sender" to "BOC",
          "body" to "Online Transfer Debit Rs 200.00 From A/C No XXXXXXXXXX906.",
          "postTimeMs" to 2000L,
        ),
      )
      val bgInfos = workManager
        .getWorkInfosForUniqueWork(NotificationListenerBridge.UNIQUE_SYNC_WORK_NAME)
        .get()
      assertEquals(1, bgInfos.size)
      assertTrue(
        bgInfos[0].state == WorkInfo.State.ENQUEUED ||
          bgInfos[0].state == WorkInfo.State.RUNNING,
      )
    } finally {
      workManager.cancelAllWork()
      Shadows.shadowOf(Looper.getMainLooper()).idle()
      NotificationListenerBridge.detach()
    }
  }

  @Test
  fun failIncomingAndActionScheduleNativeRetryWorkAndClearWhenIdleOrExhausted() {
    WorkManagerTestInitHelper.initializeTestWorkManager(context)
    val workManager = WorkManager.getInstance(context)
    val messenger = RecordingBinaryMessenger()

    NotificationListenerBridge.attach(context, messenger, null)
    try {
      val handler = messenger.handlers[NotificationListenerBridge.METHOD_CHANNEL_NAME]!!
      val dbInstance = NativeIncomingSmsQueueDb.getInstance(context)
      val enqueued = dbInstance.enqueueIncomingNotification(
        notificationKey = "k_fail_sched",
        packageName = "com.google.android.apps.messaging",
        sender = "BOC",
        body = "Online Transfer Debit Rs 1500.00",
        messageTimestampMs = 1000L,
        postTimeMs = 1000L,
        nowMs = 1000L,
      )
      assertTrue(enqueued.inserted)

      invokeEncodedHandler(
        handler,
        "acquireSyncLease",
        mapOf("engineKind" to NativeIncomingSmsQueueDb.ENGINE_HEADLESS, "ownerToken" to "bg_fail_sched"),
      )
      invokeEncodedHandler(
        handler,
        "claimNextIncomingBatch",
        mapOf("ownerToken" to "bg_fail_sched", "limit" to 10),
      )
      val fail1 = invokeEncodedHandler(
        handler,
        "failIncomingNotification",
        mapOf(
          "queueId" to enqueued.queueId,
          "ownerToken" to "bg_fail_sched",
          "error" to "Transient SQLite failure 1",
        ),
      )
      NotificationListenerBridge.awaitDbExecutorForTesting()
      Shadows.shadowOf(Looper.getMainLooper()).idle()
      assertEquals(true, fail1.successValue)

      val scheduledAfterFail1 = workManager
        .getWorkInfosForUniqueWork(NotificationListenerBridge.UNIQUE_NATIVE_RETRY_WORK_NAME)
        .get()
      assertEquals(1, scheduledAfterFail1.size)
      assertEquals(WorkInfo.State.ENQUEUED, scheduledAfterFail1.single().state)

      // Make row immediately due and succeed via ack -> retry work cancels cleanly.
      dbInstance.writableDatabase.execSQL(
        "UPDATE ${NativeIncomingSmsQueueDb.TABLE_INCOMING} SET next_retry_at_ms = 0 WHERE id = ?",
        arrayOf(enqueued.queueId),
      )
      invokeEncodedHandler(
        handler,
        "claimNextIncomingBatch",
        mapOf("ownerToken" to "bg_fail_sched", "limit" to 10),
      )
      val ackOutcome = invokeEncodedHandler(
        handler,
        "ackIncomingNotification",
        mapOf("queueId" to enqueued.queueId, "ownerToken" to "bg_fail_sched"),
      )
      NotificationListenerBridge.awaitDbExecutorForTesting()
      Shadows.shadowOf(Looper.getMainLooper()).idle()
      assertEquals(true, ackOutcome.successValue)

      val afterAck = workManager
        .getWorkInfosForUniqueWork(NotificationListenerBridge.UNIQUE_NATIVE_RETRY_WORK_NAME)
        .get()
      assertTrue(afterAck.none { it.state == WorkInfo.State.ENQUEUED })

      // Exhausting MAX_ATTEMPTS cancels retry work so terminal failed items do not loop.
      val second = dbInstance.enqueueIncomingNotification(
        notificationKey = "k_fail_exhaust",
        packageName = "com.google.android.apps.messaging",
        sender = "BOC",
        body = "Online Transfer Debit Rs 1900.00",
        messageTimestampMs = 2000L,
        postTimeMs = 2000L,
        nowMs = 2000L,
      )
      assertTrue(second.inserted)
      repeat(NativeIncomingSmsQueueDb.MAX_ATTEMPTS) { attemptIdx ->
        dbInstance.writableDatabase.execSQL(
          "UPDATE ${NativeIncomingSmsQueueDb.TABLE_INCOMING} SET next_retry_at_ms = 0 WHERE id = ?",
          arrayOf(second.queueId),
        )
        invokeEncodedHandler(
          handler,
          "claimNextIncomingBatch",
          mapOf("ownerToken" to "bg_fail_sched", "limit" to 10),
        )
        invokeEncodedHandler(
          handler,
          "failIncomingNotification",
          mapOf(
            "queueId" to second.queueId,
            "ownerToken" to "bg_fail_sched",
            "error" to "Attempt ${attemptIdx + 1}",
          ),
        )
        NotificationListenerBridge.awaitDbExecutorForTesting()
        Shadows.shadowOf(Looper.getMainLooper()).idle()
      }
      val afterExhaust = workManager
        .getWorkInfosForUniqueWork(NotificationListenerBridge.UNIQUE_NATIVE_RETRY_WORK_NAME)
        .get()
      assertTrue(afterExhaust.none { it.state == WorkInfo.State.ENQUEUED })
      assertEquals(1, dbInstance.getQueueDiagnostics().failedIncomingCount)
    } finally {
      workManager.cancelAllWork()
      Shadows.shadowOf(Looper.getMainLooper()).idle()
      NotificationListenerBridge.detach()
    }
  }

  @Test
  fun bootRecoveryReceiver_reconcilesRunnableAndRetryableNativeWorkOnBootAndUpgrade() {
    WorkManagerTestInitHelper.initializeTestWorkManager(context)
    val workManager = WorkManager.getInstance(context)
    val receiver = BootRecoveryReceiver()
    val dbInstance = NativeIncomingSmsQueueDb.getInstance(context)

    try {
      // 1. Runnable incoming notification -> ACTION_BOOT_COMPLETED enqueues immediate sync work.
      val enqueued = dbInstance.enqueueIncomingNotification(
        notificationKey = "k_boot_runnable",
        packageName = "com.google.android.apps.messaging",
        sender = "BOC",
        body = "Online Transfer Debit Rs 2100.00",
        messageTimestampMs = 1000L,
        postTimeMs = 1000L,
        nowMs = 1000L,
      )
      assertTrue(enqueued.inserted)

      val diagBeforeBoot = dbInstance.getQueueDiagnostics()
      workManager.cancelAllWork().result.get()
      Shadows.shadowOf(Looper.getMainLooper()).idle()

      receiver.onReceive(context, android.content.Intent(android.content.Intent.ACTION_BOOT_COMPLETED))
      NotificationListenerBridge.awaitDbExecutorForTesting()
      Shadows.shadowOf(Looper.getMainLooper()).idle()

      val syncAfterBoot = workManager
        .getWorkInfosForUniqueWork(NotificationListenerBridge.UNIQUE_SYNC_WORK_NAME)
        .get()
      assertTrue(
        "Expected ENQUEUED/RUNNING sync work after boot; " +
          "diagBeforeBoot=$diagBeforeBoot, " +
          "isFg=${NotificationListenerBridge.isMainEngineInForeground()}, " +
          "states=${syncAfterBoot.map { it.state }}, " +
          "diagAfterBoot=${dbInstance.getQueueDiagnostics()}",
        syncAfterBoot.any { it.state == WorkInfo.State.ENQUEUED || it.state == WorkInfo.State.RUNNING },
      )

      // 2. Non-due failed retry item -> ACTION_MY_PACKAGE_REPLACED schedules delayed native retry work.
      assertTrue(dbInstance.acquireSyncLease(NativeIncomingSmsQueueDb.ENGINE_HEADLESS, "bg_boot_test"))
      assertEquals(1, dbInstance.claimNextIncomingBatch("bg_boot_test", 10).size)
      assertTrue(dbInstance.failIncomingNotification(enqueued.queueId, "bg_boot_test", "Transient error"))
      assertTrue(dbInstance.releaseSyncLease("bg_boot_test"))

      val diagBeforeUpgrade = dbInstance.getQueueDiagnostics()
      workManager.cancelAllWork().result.get()
      Shadows.shadowOf(Looper.getMainLooper()).idle()

      receiver.onReceive(context, android.content.Intent(android.content.Intent.ACTION_MY_PACKAGE_REPLACED))

      val retryAfterUpgrade = workManager
        .getWorkInfosForUniqueWork(NotificationListenerBridge.UNIQUE_NATIVE_RETRY_WORK_NAME)
        .get()
      assertTrue(
        "Expected ENQUEUED native retry work; diagBeforeUpgrade=$diagBeforeUpgrade, states=${retryAfterUpgrade.map { it.state }}",
        retryAfterUpgrade.any { it.state == WorkInfo.State.ENQUEUED },
      )
    } finally {
      workManager.cancelAllWork()
      Shadows.shadowOf(Looper.getMainLooper()).idle()
      NotificationListenerBridge.detach()
    }
  }

  @Test
  fun abandonProcessingRowsForWorker_reclaimsActiveRowsImmediatelyAndTransitionsAtMaxAttempts() {
    val baseNow = 100_000L
    val first = db.enqueueIncomingNotification(
      notificationKey = "k_abandon_1",
      packageName = "com.google.android.apps.messaging",
      sender = "BOC",
      body = "Online Transfer Debit Rs 1200.00",
      messageTimestampMs = baseNow,
      postTimeMs = baseNow,
      nowMs = baseNow,
    )
    val second = db.enqueueIncomingNotification(
      notificationKey = "k_abandon_2",
      packageName = "com.google.android.apps.messaging",
      sender = "BOC",
      body = "Online Transfer Debit Rs 2400.00",
      messageTimestampMs = baseNow + 1,
      postTimeMs = baseNow + 1,
      nowMs = baseNow + 1,
    )
    assertTrue(first.inserted)
    assertTrue(second.inserted)
    assertTrue(
      db.enqueueNativeAction(
        pendingTxId = "tx_abandon_1",
        actionType = NativeIncomingSmsQueueDb.ACTION_ACCEPT,
        notificationId = 101,
        nowMs = baseNow,
      ),
    )

    assertTrue(db.acquireSyncLease(NativeIncomingSmsQueueDb.ENGINE_HEADLESS, "bg_abandon", nowMs = baseNow))
    val claimedIncoming = db.claimNextIncomingBatch("bg_abandon", limit = 10, nowMs = baseNow)
    val claimedActions = db.claimNextNativeActions("bg_abandon", limit = 10, nowMs = baseNow)
    assertEquals(2, claimedIncoming.size)
    assertEquals(1, claimedActions.size)
    assertEquals(2, db.getQueueDiagnostics(baseNow).processingIncomingCount)
    assertEquals(1, db.getQueueDiagnostics(baseNow).processingActionCount)

    // Without waiting 120s stale lease timeout, abandon returns rows to queued immediately.
    val abandoned = db.abandonProcessingRowsForWorker(
      ownerToken = "bg_abandon",
      error = "Worker interrupted",
      nowMs = baseNow + 500L,
    )
    assertEquals(3, abandoned)

    val afterAbandon = db.getQueueDiagnostics(baseNow + 500L)
    assertEquals(0, afterAbandon.processingIncomingCount)
    assertEquals(0, afterAbandon.processingActionCount)
    assertEquals(2, afterAbandon.runnableIncomingCount)
    assertEquals(1, afterAbandon.runnableActionCount)

    // Repeating abandon across MAX_ATTEMPTS moves exhausted rows to 'failed'.
    repeat(NativeIncomingSmsQueueDb.MAX_ATTEMPTS - 1) { step ->
      val t = baseNow + 1_000L * (step + 1)
      db.claimNextIncomingBatch("bg_abandon", limit = 10, nowMs = t)
      db.claimNextNativeActions("bg_abandon", limit = 10, nowMs = t)
      db.abandonProcessingRowsForWorker("bg_abandon", nowMs = t + 100L)
    }

    val exhausted = db.getQueueDiagnostics(baseNow + 10_000L)
    assertEquals(0, exhausted.queuedIncomingCount)
    assertEquals(0, exhausted.queuedActionCount)
    assertEquals(2, exhausted.failedIncomingCount)
    assertEquals(1, exhausted.failedActionCount)
  }

  @Test
  fun smsSyncBackgroundWorker_abandonsProcessingRowsAndEnforcesMaxEngineInitRunAttempts() {
    WorkManagerTestInitHelper.initializeTestWorkManager(context)
    val dbInstance = NativeIncomingSmsQueueDb.getInstance(context)

    val enqueued = dbInstance.enqueueIncomingNotification(
      notificationKey = "k_worker_attempts",
      packageName = "com.google.android.apps.messaging",
      sender = "BOC",
      body = "Online Transfer Debit Rs 1800.00",
      messageTimestampMs = 1_000L,
      postTimeMs = 1_000L,
      nowMs = 1_000L,
    )
    assertTrue(enqueued.inserted)

    try {
      SmsSyncBackgroundWorker.engineRunnerOverride = { _, workerToken ->
        dbInstance.claimNextIncomingBatch(workerToken, limit = 10)
        false
      }

      val retryWorker = TestListenableWorkerBuilder<SmsSyncBackgroundWorker>(context)
        .setRunAttemptCount(SmsSyncBackgroundWorker.MAX_ENGINE_INIT_RUN_ATTEMPTS - 1)
        .build()
      val retryResult = runBlocking { retryWorker.doWork() }
      assertEquals(ListenableWorker.Result.retry(), retryResult)

      val afterRetry = dbInstance.getQueueDiagnostics()
      assertEquals(0, afterRetry.processingIncomingCount)
      assertEquals(1, afterRetry.queuedIncomingCount)
      assertFalse(dbInstance.getActiveLeaseSnapshot().isActive)

      // Next failed attempt hits MAX_ENGINE_INIT_RUN_ATTEMPTS -> Result.failure().
      val failureWorker = TestListenableWorkerBuilder<SmsSyncBackgroundWorker>(context)
        .setRunAttemptCount(SmsSyncBackgroundWorker.MAX_ENGINE_INIT_RUN_ATTEMPTS)
        .build()
      val failureResult = runBlocking { failureWorker.doWork() }
      assertEquals(ListenableWorker.Result.failure(), failureResult)
      assertEquals(0, dbInstance.getQueueDiagnostics().processingIncomingCount)
      assertFalse(dbInstance.getActiveLeaseSnapshot().isActive)
    } finally {
      SmsSyncBackgroundWorker.engineRunnerOverride = null
      NotificationListenerBridge.detach()
    }
  }

  @Test
  fun nativeQueueDb_v1ToV2UpgradePreservesRows() {
    val upgradeDbName = "v1_v2_up.db"
    context.deleteDatabase(upgradeDbName)
    try {
      val v1Helper = object : android.database.sqlite.SQLiteOpenHelper(context, upgradeDbName, null, 1) {
        override fun onCreate(sqLiteDatabase: android.database.sqlite.SQLiteDatabase) {
          sqLiteDatabase.execSQL(
            """
            CREATE TABLE ${NativeIncomingSmsQueueDb.TABLE_INCOMING} (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              notification_key TEXT NOT NULL,
              package_name TEXT NOT NULL,
              sender TEXT NOT NULL,
              body TEXT NOT NULL,
              message_timestamp_ms INTEGER,
              post_time_ms INTEGER NOT NULL,
              exact_fingerprint TEXT NOT NULL UNIQUE,
              status TEXT NOT NULL DEFAULT 'queued',
              worker_token TEXT,
              processing_started_at_ms INTEGER,
              attempt_count INTEGER NOT NULL DEFAULT 0,
              next_retry_at_ms INTEGER NOT NULL DEFAULT 0,
              last_error TEXT,
              created_at_ms INTEGER NOT NULL
            )
            """.trimIndent(),
          )
          sqLiteDatabase.execSQL(
            """
            CREATE TABLE ${NativeIncomingSmsQueueDb.TABLE_ACTIONS} (
              pending_tx_id TEXT PRIMARY KEY,
              action_type TEXT NOT NULL,
              notification_id INTEGER NOT NULL,
              status TEXT NOT NULL DEFAULT 'queued',
              worker_token TEXT,
              processing_started_at_ms INTEGER,
              attempt_count INTEGER NOT NULL DEFAULT 0,
              next_retry_at_ms INTEGER NOT NULL DEFAULT 0,
              last_error TEXT,
              created_at_ms INTEGER NOT NULL
            )
            """.trimIndent(),
          )
          sqLiteDatabase.execSQL(
            """
            CREATE TABLE ${NativeIncomingSmsQueueDb.TABLE_LEASE} (
              id INTEGER PRIMARY KEY CHECK (id = 1),
              owner_token TEXT,
              engine_kind TEXT,
              acquired_at_ms INTEGER,
              expires_at_ms INTEGER
            )
            """.trimIndent(),
          )
          sqLiteDatabase.execSQL(
            "INSERT INTO ${NativeIncomingSmsQueueDb.TABLE_LEASE} (id, owner_token, engine_kind, acquired_at_ms, expires_at_ms) VALUES (1, NULL, NULL, NULL, NULL)",
          )
          sqLiteDatabase.execSQL(
            """
            INSERT INTO ${NativeIncomingSmsQueueDb.TABLE_INCOMING} (
              notification_key, package_name, sender, body, message_timestamp_ms,
              post_time_ms, exact_fingerprint, status, created_at_ms
            ) VALUES (
              'k_v1_row', 'com.google.android.apps.messaging', 'BOC',
              'Online Transfer Debit Rs 950.00', 1000, 1000, 'fp_v1_preserved', 'queued', 1000
            )
            """.trimIndent(),
          )
        }

        override fun onUpgrade(
          sqLiteDatabase: android.database.sqlite.SQLiteDatabase,
          oldVersion: Int,
          newVersion: Int,
        ) = Unit
      }
      v1Helper.use { helper ->
        helper.writableDatabase
      }

      val upgraded = NativeIncomingSmsQueueDb(context, upgradeDbName)
      try {
        val diag = upgraded.getQueueDiagnostics(nowMs = 2_000L)
        assertEquals(1, diag.queuedIncomingCount)
        assertEquals(1, diag.runnableIncomingCount)
        assertTrue(diag.hasImmediateOfflineWork)
        assertFalse(diag.hasOnlyNetworkGatedRunnableWork)

        val columnNames = mutableSetOf<String>()
        upgraded.readableDatabase.rawQuery(
          "PRAGMA table_info(${NativeIncomingSmsQueueDb.TABLE_INCOMING})",
          null,
        ).use { cursor ->
          val nameIdx = cursor.getColumnIndex("name")
          while (cursor.moveToNext()) {
            columnNames.add(cursor.getString(nameIdx))
          }
        }
        assertTrue(columnNames.contains("requires_connectivity"))
      } finally {
        upgraded.close()
      }
    } finally {
      context.deleteDatabase(upgradeDbName)
    }
  }

  @Test
  fun networkRetryWork_setsConnectedConstraintAndBootRecovery() {
    WorkManagerTestInitHelper.initializeTestWorkManager(context)
    val workManager = WorkManager.getInstance(context)
    val messenger = RecordingBinaryMessenger()
    val receiver = BootRecoveryReceiver()

    NotificationListenerBridge.attach(context, messenger, null)
    try {
      val handler = messenger.handlers[NotificationListenerBridge.METHOD_CHANNEL_NAME]!!
      val dbInstance = NativeIncomingSmsQueueDb.getInstance(context)
      val enqueued = dbInstance.enqueueIncomingNotification(
        notificationKey = "k_net_retry",
        packageName = "com.google.android.apps.messaging",
        sender = "BOC",
        body = "BOC priority notice: LKR 3,100.00 debited.",
        messageTimestampMs = 1_000L,
        postTimeMs = 1_000L,
        nowMs = 1_000L,
      )
      assertTrue(enqueued.inserted)

      invokeEncodedHandler(
        handler,
        "acquireSyncLease",
        mapOf("engineKind" to NativeIncomingSmsQueueDb.ENGINE_HEADLESS, "ownerToken" to "bg_net_1"),
      )
      invokeEncodedHandler(
        handler,
        "claimNextIncomingBatch",
        mapOf("ownerToken" to "bg_net_1", "limit" to 10),
      )
      val failOutcome = invokeEncodedHandler(
        handler,
        "failIncomingNotification",
        mapOf(
          "queueId" to enqueued.queueId,
          "ownerToken" to "bg_net_1",
          "error" to "Cloud AI offline",
          "requiresConnectivity" to true,
        ),
      )
      NotificationListenerBridge.awaitDbExecutorForTesting()
      Shadows.shadowOf(Looper.getMainLooper()).idle()
      assertEquals(true, failOutcome.successValue)
      assertTrue(dbInstance.getQueueDiagnostics(nowMs = 1_000L).earliestRetryRequiresConnectivity)

      val scheduledRetry = workManager
        .getWorkInfosForUniqueWork(NotificationListenerBridge.UNIQUE_NATIVE_RETRY_WORK_NAME)
        .get()
      assertEquals(1, scheduledRetry.size)
      assertEquals(WorkInfo.State.ENQUEUED, scheduledRetry.single().state)
      assertEquals(NetworkType.CONNECTED, scheduledRetry.single().constraints.requiredNetworkType)

      // 2. Simulate offline reboot AFTER next_retry_at_ms already passed -> BootRecoveryReceiver
      // still schedules connectivity-constrained retry instead of waking unconstrained offline.
      NotificationListenerBridge.detach()
      dbInstance.releaseSyncLease("bg_net_1")
      dbInstance.writableDatabase.execSQL(
        "UPDATE ${NativeIncomingSmsQueueDb.TABLE_INCOMING} SET next_retry_at_ms = 500 WHERE id = ?",
        arrayOf(enqueued.queueId),
      )
      workManager.cancelAllWork().result.get()
      Shadows.shadowOf(Looper.getMainLooper()).idle()

      receiver.onReceive(context, Intent(Intent.ACTION_BOOT_COMPLETED))
      Shadows.shadowOf(Looper.getMainLooper()).idle()

      val syncAfterOfflineBoot = workManager
        .getWorkInfosForUniqueWork(NotificationListenerBridge.UNIQUE_SYNC_WORK_NAME)
        .get()
      assertTrue(syncAfterOfflineBoot.none { it.state == WorkInfo.State.ENQUEUED })

      val retryAfterOfflineBoot = workManager
        .getWorkInfosForUniqueWork(NotificationListenerBridge.UNIQUE_NATIVE_RETRY_WORK_NAME)
        .get()
      assertEquals(1, retryAfterOfflineBoot.size)
      assertEquals(WorkInfo.State.ENQUEUED, retryAfterOfflineBoot.single().state)
      assertEquals(NetworkType.CONNECTED, retryAfterOfflineBoot.single().constraints.requiredNetworkType)

      // 3. When UNIQUE_NATIVE_RETRY_WORK_NAME is RUNNING, scheduling defers and commit preserves CONNECTED.
      val futureTargetMs = System.currentTimeMillis() + 30_000L
      NotificationListenerBridge.forceRunningRetryWorkerForTesting = true
      try {
        assertTrue(
          NotificationListenerBridge.scheduleNativeQueueRetryWork(
            context = context,
            earliestRetryAtMs = futureTargetMs,
            requiresConnectivity = true,
          ),
        )
      } finally {
        NotificationListenerBridge.forceRunningRetryWorkerForTesting = null
      }
      assertTrue(NotificationListenerBridge.commitPendingNativeRetryScheduleAfterRun(context))
      val committedInfos = workManager
        .getWorkInfosForUniqueWork(NotificationListenerBridge.UNIQUE_NATIVE_RETRY_WORK_NAME)
        .get()
      assertTrue(
        committedInfos.any {
          it.state == WorkInfo.State.ENQUEUED &&
            it.constraints.requiredNetworkType == NetworkType.CONNECTED
        },
      )

      // 4. Adding a local (requiresConnectivity = false) queued retry clears the global network
      // gate so offline local retries are never starved waiting for network.
      val localRow = dbInstance.enqueueIncomingNotification(
        notificationKey = "k_local_retry",
        packageName = "com.google.android.apps.messaging",
        sender = "BOC",
        body = "Online Transfer Debit Rs 400.00",
        messageTimestampMs = 2_000L,
        postTimeMs = 2_000L,
        nowMs = 2_000L,
      )
      assertTrue(localRow.inserted)
      assertTrue(dbInstance.acquireSyncLease(NativeIncomingSmsQueueDb.ENGINE_HEADLESS, "bg_local_mix"))
      val mixedClaimed = dbInstance.claimNextIncomingBatch("bg_local_mix", limit = 10, nowMs = 999_999L)
      val claimedLocal = mixedClaimed.first { (it["queueId"] as Long) == localRow.queueId }
      assertEquals(localRow.queueId, claimedLocal["queueId"])
      assertTrue(
        dbInstance.failIncomingNotification(
          id = localRow.queueId,
          ownerToken = "bg_local_mix",
          error = "Local DB contention",
          nowMs = 1_000_000L,
          requiresConnectivity = false,
        ),
      )
      val mixedDiag = dbInstance.getQueueDiagnostics(nowMs = 1_000_000L)
      assertFalse(mixedDiag.earliestRetryRequiresConnectivity)
    } finally {
      workManager.cancelAllWork()
      Shadows.shadowOf(Looper.getMainLooper()).idle()
      NotificationListenerBridge.detach()
    }
  }

  @Test
  fun messagingStyleBundle_dedupsPriorSms() {
    WorkManagerTestInitHelper.initializeTestWorkManager(context)
    val dbInstance = NativeIncomingSmsQueueDb.getInstance(context)
    val service = org.robolectric.Robolectric.buildService(BankNotificationListenerService::class.java).get()

    fun makeMessagingSbn(postTime: Long, messages: List<Pair<Long, String>>): android.service.notification.StatusBarNotification {
      val bundles = messages.map { (ts, body) ->
        android.os.Bundle().apply {
          putCharSequence("sender", "BOC")
          putCharSequence("text", body)
          putLong("time", ts)
        }
      }.toTypedArray()
      val extras = android.os.Bundle().apply {
        putCharSequence(Notification.EXTRA_TITLE, "BOC")
        putParcelableArray(Notification.EXTRA_MESSAGES, bundles)
      }
      val notification = Notification().apply {
        this.extras = extras
      }
      return android.service.notification.StatusBarNotification(
        "com.google.android.apps.messaging",
        "com.google.android.apps.messaging",
        77,
        null,
        1000,
        0,
        0,
        notification,
        android.os.Process.myUserHandle(),
        postTime,
      )
    }

    try {
      // Snapshot 1: single message arrives in thread.
      val sbn1 = makeMessagingSbn(
        postTime = 10_000L,
        messages = listOf(10_000L to "Online Transfer Debit Rs 1500.00 From A/C No XXXXXXXXXX906."),
      )
      for (payload in service.extractPayloads(sbn1, sbn1.notification)) {
        NotificationListenerBridge.onIncomingNotificationCaptured(context, payload)
      }
      assertEquals(1, dbInstance.getQueueDiagnostics().queuedIncomingCount)

      // Snapshot 2: second message arrives; MessagingStyle re-delivers msg1 alongside msg2.
      val sbn2 = makeMessagingSbn(
        postTime = 20_000L,
        messages = listOf(
          10_000L to "Online Transfer Debit Rs 1500.00 From A/C No XXXXXXXXXX906.",
          20_000L to "Online Transfer Credit Rs 2500.00 To A/C No XXXXXXXXXX906.",
        ),
      )
      for (payload in service.extractPayloads(sbn2, sbn2.notification)) {
        NotificationListenerBridge.onIncomingNotificationCaptured(context, payload)
      }
      // msg1 must stay deduplicated rather than mutating key to #0!
      assertEquals(2, dbInstance.getQueueDiagnostics().queuedIncomingCount)

      // Snapshot 3: two identical charges in the same millisecond/bundle remain preserved via #dup1.
      val sbnDup = makeMessagingSbn(
        postTime = 30_000L,
        messages = listOf(
          30_000L to "Online Transfer Debit Rs 100.00 From A/C No XXXXXXXXXX906.",
          30_000L to "Online Transfer Debit Rs 100.00 From A/C No XXXXXXXXXX906.",
        ),
      )
      for (payload in service.extractPayloads(sbnDup, sbnDup.notification)) {
        NotificationListenerBridge.onIncomingNotificationCaptured(context, payload)
      }
      assertEquals(4, dbInstance.getQueueDiagnostics().queuedIncomingCount)
    } finally {
      WorkManager.getInstance(context).cancelAllWork()
      Shadows.shadowOf(Looper.getMainLooper()).idle()
      NotificationListenerBridge.detach()
    }
  }

  @Test
  fun senderHeaders_debugOnlyAndRedactsPhones() {
    WorkManagerTestInitHelper.initializeTestWorkManager(context)
    val messenger = RecordingBinaryMessenger()
    val service = org.robolectric.Robolectric.buildService(BankNotificationListenerService::class.java).get()

    NotificationListenerBridge.attach(context, messenger, null)
    try {
      val handler = messenger.handlers[NotificationListenerBridge.METHOD_CHANNEL_NAME]!!

      // 1. Release mode (false) captures nothing and fails closed on RPC.
      NotificationListenerBridge.allowSenderDiagnosticsForTesting = false
      NotificationListenerBridge.onIncomingNotificationCaptured(
        context,
        mapOf(
          "notificationKey" to "nk_rel_sender",
          "packageName" to "com.google.android.apps.messaging",
          "sender" to "TEST-BANK",
          "senderSource" to "notification_title",
          "body" to "Online Transfer Debit Rs 1000.00 From A/C No XXXXXXXXXX906.",
          "postTimeMs" to 1000L,
        ),
      )
      val releaseResp = invokeEncodedHandler(handler, "getObservedSenderHeaders", null)
      assertEquals(emptyList<Any>(), releaseResp.successValue)

      // 2. Debug mode captures sender header + senderSource + channel/category/OS
      //    metadata without SMS body and redacts phones.
      NotificationListenerBridge.allowSenderDiagnosticsForTesting = true
      val extras = android.os.Bundle().apply {
        putCharSequence(Notification.EXTRA_TITLE, "TEST-HNB")
        putCharSequence(Notification.EXTRA_TEXT, "SECRET BODY TEXT MUST NEVER APPEAR")
      }
      val notif = Notification.Builder(context, "sms_incoming_channel")
        .setCategory(Notification.CATEGORY_MESSAGE)
        .setExtras(extras)
        .build()
      val sbn = android.service.notification.StatusBarNotification(
        "com.samsung.android.messaging",
        "com.samsung.android.messaging",
        88,
        null,
        1000,
        0,
        0,
        notif,
        android.os.Process.myUserHandle(),
        2000L,
      )
      for (payload in service.extractPayloads(sbn, notif)) {
        NotificationListenerBridge.onIncomingNotificationCaptured(context, payload)
      }
      // Distinct timestamp observation for the same sender/channel increments observationCount.
      val sbnSecond = android.service.notification.StatusBarNotification(
        "com.samsung.android.messaging",
        "com.samsung.android.messaging",
        88,
        null,
        1000,
        0,
        0,
        notif,
        android.os.Process.myUserHandle(),
        2500L,
      )
      for (payload in service.extractPayloads(sbnSecond, notif)) {
        NotificationListenerBridge.onIncomingNotificationCaptured(context, payload)
      }
      NotificationListenerBridge.onIncomingNotificationCaptured(
        context,
        mapOf(
          "notificationKey" to "nk_dbg_phone",
          "packageName" to "com.google.android.apps.messaging",
          "sender" to "+94771234567",
          "senderSource" to "messaging_person",
          "body" to "Private personal chat message",
          "postTimeMs" to 3000L,
        ),
      )

      val debugResp = invokeEncodedHandler(handler, "getObservedSenderHeaders", null)
      @Suppress("UNCHECKED_CAST")
      val headers = debugResp.successValue as List<Map<String, Any?>>
      assertEquals(3, headers.size)

      assertEquals("TEST-HNB", headers[0]["rawSender"])
      assertEquals("TESTHNB", headers[0]["normalizedSender"])
      assertEquals("com.samsung.android.messaging", headers[0]["packageName"])
      assertEquals("notification_title", headers[0]["senderSource"])
      assertEquals("sms_incoming_channel", headers[0]["notificationChannelId"])
      assertEquals(Notification.CATEGORY_MESSAGE, headers[0]["notificationCategory"])
      assertEquals(34, headers[0]["androidSdkInt"])
      assertEquals(1, headers[0]["observationCount"])
      assertEquals(1, headers[0]["batchIndex"])
      assertEquals(1, headers[0]["batchCount"])
      assertEquals(false, headers[0]["isDuplicateKey"])
      assertFalse(headers[0].containsKey("body"))

      assertEquals("TEST-HNB", headers[1]["rawSender"])
      assertEquals(2, headers[1]["observationCount"])
      assertFalse(headers[1].values.joinToString("|").contains("SECRET BODY"))

      assertEquals("<PHONE:****4567>", headers[2]["rawSender"])
      assertEquals("<PHONE:****4567>", headers[2]["normalizedSender"])
      assertEquals("messaging_person", headers[2]["senderSource"])
      assertEquals(1, headers[2]["observationCount"])
      assertEquals(1, headers[2]["batchIndex"])
      assertEquals(1, headers[2]["batchCount"])
      for (entry in headers) {
        val serializedValues = entry.values.joinToString("|")
        assertFalse(serializedValues.contains("SECRET BODY"))
        assertFalse(serializedValues.contains("Private personal"))
        assertFalse(serializedValues.contains("+94771234567"))
      }
    } finally {
      WorkManager.getInstance(context).cancelAllWork()
      Shadows.shadowOf(Looper.getMainLooper()).idle()
      NotificationListenerBridge.detach()
    }
  }

  @Test
  fun upgradeV2ToV3_preservesPopulatedRowsActionsAndLeaseWhileEnablingRejectionAndDedupe() {
    val migrationDbName = "test_migration_v2_to_v3.db"
    context.deleteDatabase(migrationDbName)
    val dbFile = context.getDatabasePath(migrationDbName)
    dbFile.parentFile?.mkdirs()

    val now = 1_766_300_000_000L
    val rawV2 = android.database.sqlite.SQLiteDatabase.openOrCreateDatabase(dbFile, null)
    try {
      rawV2.execSQL(
        """
        CREATE TABLE ${NativeIncomingSmsQueueDb.TABLE_INCOMING} (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          notification_key TEXT NOT NULL,
          package_name TEXT NOT NULL,
          sender TEXT NOT NULL,
          body TEXT NOT NULL,
          message_timestamp_ms INTEGER,
          post_time_ms INTEGER NOT NULL,
          exact_fingerprint TEXT NOT NULL UNIQUE,
          status TEXT NOT NULL DEFAULT 'queued',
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
      rawV2.execSQL(
        """
        CREATE TABLE ${NativeIncomingSmsQueueDb.TABLE_ACTIONS} (
          pending_tx_id TEXT PRIMARY KEY,
          action_type TEXT NOT NULL,
          notification_id INTEGER NOT NULL,
          status TEXT NOT NULL DEFAULT 'queued',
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
      rawV2.execSQL(
        """
        CREATE TABLE ${NativeIncomingSmsQueueDb.TABLE_LEASE} (
          id INTEGER PRIMARY KEY CHECK (id = 1),
          owner_token TEXT,
          engine_kind TEXT,
          acquired_at_ms INTEGER,
          expires_at_ms INTEGER
        )
        """.trimIndent(),
      )
      rawV2.execSQL(
        """
        INSERT INTO ${NativeIncomingSmsQueueDb.TABLE_INCOMING}
        (notification_key, package_name, sender, body, message_timestamp_ms, post_time_ms, exact_fingerprint, status, worker_token, processing_started_at_ms, attempt_count, next_retry_at_ms, requires_connectivity, last_error, created_at_ms)
        VALUES
        ('nk_q', 'com.google.android.apps.messaging', 'BOC', 'Queued body', ?, ?, 'fp_v2_q', 'queued', NULL, NULL, 0, 0, 0, NULL, ?),
        ('nk_p', 'com.google.android.apps.messaging', 'BOC', 'Processing body', ?, ?, 'fp_v2_p', 'processing', 'v2_main', ?, 1, 0, 0, NULL, ?),
        ('nk_f', 'com.google.android.apps.messaging', '+94771234567', 'Failed body', ?, ?, 'fp_v2_f', 'failed', NULL, NULL, 3, 0, 0, 'SQLite lock', ?)
        """.trimIndent(),
        arrayOf(now, now, now, now + 1, now + 1, now + 1, now + 1, now + 2, now + 2, now + 2),
      )
      rawV2.execSQL(
        """
        INSERT INTO ${NativeIncomingSmsQueueDb.TABLE_ACTIONS}
        (pending_tx_id, action_type, notification_id, status, created_at_ms)
        VALUES ('psms_v2_1', 'accept', 707, 'queued', ?)
        """.trimIndent(),
        arrayOf(now),
      )
      rawV2.execSQL(
        "INSERT INTO ${NativeIncomingSmsQueueDb.TABLE_LEASE} (id, owner_token, engine_kind, acquired_at_ms, expires_at_ms) VALUES (1, 'v2_main', 'main', ?, ?)",
        arrayOf(now, now + 60_000L),
      )
      rawV2.version = 2
    } finally {
      rawV2.close()
    }

    val upgraded = NativeIncomingSmsQueueDb(context, migrationDbName)
    try {
      val lease = upgraded.getActiveLeaseSnapshot(nowMs = now + 10_000L)
      assertTrue(lease.isActive)
      assertEquals("v2_main", lease.ownerToken)
      assertEquals(NativeIncomingSmsQueueDb.ENGINE_MAIN, lease.engineKind)

      val diag = upgraded.getQueueDiagnostics(nowMs = now + 10_000L)
      assertEquals(1, diag.queuedIncomingCount)
      assertEquals(1, diag.processingIncomingCount)
      assertEquals(1, diag.failedIncomingCount)
      assertEquals(0, diag.rejectedIncomingCount)
      assertEquals(1, diag.queuedActionCount)
      // Phone sender in failed diagnostics is masked cleanly.
      assertEquals("<PHONE:****4567>", diag.failedIncomingItems.single()["sender"])

      // Processing row from v2 can now transition to rejected under v3.
      val processingRowId = upgraded.readableDatabase.rawQuery(
        "SELECT id FROM ${NativeIncomingSmsQueueDb.TABLE_INCOMING} WHERE exact_fingerprint = 'fp_v2_p'",
        null,
      ).use { cursor ->
        assertTrue(cursor.moveToFirst())
        cursor.getLong(0)
      }
      assertTrue(
        upgraded.rejectIncomingNotification(
          id = processingRowId,
          ownerToken = "v2_main",
          rejectionReason = NativeIncomingSmsQueueDb.REJECTION_UNVERIFIED_SENDER,
          detectedBankFormat = "bankOfCeylon",
          nowMs = now + 11_000L,
        ),
      )

      val postRejectDiag = upgraded.getQueueDiagnostics(nowMs = now + 11_000L)
      assertEquals(1, postRejectDiag.rejectedIncomingCount)
      assertEquals(0, postRejectDiag.processingIncomingCount)
      assertEquals(1, postRejectDiag.queuedIncomingCount)
      assertEquals(
        NativeIncomingSmsQueueDb.REJECTION_UNVERIFIED_SENDER,
        postRejectDiag.rejectedIncomingItems.single()["rejectionReason"],
      )
      assertEquals(
        "bankOfCeylon",
        postRejectDiag.rejectedIncomingItems.single()["detectedBankFormat"],
      )
    } finally {
      upgraded.close()
      context.deleteDatabase(migrationDbName)
    }
  }
}
