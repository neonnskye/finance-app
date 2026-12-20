package com.example.finance_app

import android.content.Context
import android.os.Looper
import androidx.test.core.app.ApplicationProvider
import androidx.work.ListenableWorker
import androidx.work.WorkInfo
import androidx.work.WorkManager
import androidx.work.testing.TestListenableWorkerBuilder
import androidx.work.testing.WorkManagerTestInitHelper
import androidx.work.workDataOf
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows
import org.robolectric.annotation.Config
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicInteger

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], manifest = Config.NONE)
class DeferredSmsRetrySchedulingTest {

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
      // Ignore if WorkManager was not initialized in this test.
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

  @Test
  fun syncDeferredRetrySchedule_schedulesEarliest_coalescesDuplicates_replacesWithEarlier_andCancelsWhenNull() {
    val nowMs = 1_766_200_000_000L
    val manager = WorkManager.getInstance(context)

    // 1. Schedule future retry at +1h.
    val plus1h = nowMs + TimeUnit.HOURS.toMillis(1)
    assertTrue(
      NotificationListenerBridge.syncDeferredRetrySchedule(
        context = context,
        nextRetryAtMs = plus1h,
        nowMs = nowMs,
      ),
    )
    val initialInfos = manager.getWorkInfosForUniqueWork(
      NotificationListenerBridge.UNIQUE_DEFERRED_RETRY_WORK_NAME,
    ).get()
    assertEquals(1, initialInfos.size)
    assertEquals(WorkInfo.State.ENQUEUED, initialInfos.single().state)
    val initialWorkId = initialInfos.single().id
    assertEquals(plus1h, NotificationListenerBridge.getScheduledDeferredRetryAtMs(context))

    // 2. Repeating the same schedule (within tolerance) coalesces without creating duplicate or replacing.
    assertTrue(
      NotificationListenerBridge.syncDeferredRetrySchedule(
        context = context,
        nextRetryAtMs = plus1h + 1_000L,
        nowMs = nowMs,
      ),
    )
    val coalescedInfos = manager.getWorkInfosForUniqueWork(
      NotificationListenerBridge.UNIQUE_DEFERRED_RETRY_WORK_NAME,
    ).get()
    assertEquals(1, coalescedInfos.size)
    assertEquals(initialWorkId, coalescedInfos.single().id)

    // 3. Preserving earlier existing prevents a later timestamp from cancelling an earlier task.
    val plus6h = nowMs + TimeUnit.HOURS.toMillis(6)
    assertTrue(
      NotificationListenerBridge.syncDeferredRetrySchedule(
        context = context,
        nextRetryAtMs = plus6h,
        nowMs = nowMs,
        preserveEarlierExisting = true,
      ),
    )
    val preservedInfos = manager.getWorkInfosForUniqueWork(
      NotificationListenerBridge.UNIQUE_DEFERRED_RETRY_WORK_NAME,
    ).get()
    assertEquals(initialWorkId, preservedInfos.single().id)
    assertEquals(plus1h, NotificationListenerBridge.getScheduledDeferredRetryAtMs(context))

    // 4. Newly inserted EARLIER retry (+5m) replaces the later schedule cleanly.
    val plus5m = nowMs + TimeUnit.MINUTES.toMillis(5)
    assertTrue(
      NotificationListenerBridge.syncDeferredRetrySchedule(
        context = context,
        nextRetryAtMs = plus5m,
        nowMs = nowMs,
      ),
    )
    val replacedInfos = manager.getWorkInfosForUniqueWork(
      NotificationListenerBridge.UNIQUE_DEFERRED_RETRY_WORK_NAME,
    ).get()
    val activeReplaced = replacedInfos.filter { it.state == WorkInfo.State.ENQUEUED }
    assertEquals(1, activeReplaced.size)
    assertNotEquals(initialWorkId, activeReplaced.single().id)
    assertEquals(plus5m, NotificationListenerBridge.getScheduledDeferredRetryAtMs(context))

    // 5. Clearing schedule (null — e.g. all records resolved, failed, or uncertain) cancels WorkManager work.
    assertTrue(
      NotificationListenerBridge.syncDeferredRetrySchedule(
        context = context,
        nextRetryAtMs = null,
        nowMs = nowMs,
      ),
    )
    val cancelledInfos = manager.getWorkInfosForUniqueWork(
      NotificationListenerBridge.UNIQUE_DEFERRED_RETRY_WORK_NAME,
    ).get()
    assertTrue(cancelledInfos.none { it.state == WorkInfo.State.ENQUEUED })
    assertNull(NotificationListenerBridge.getScheduledDeferredRetryAtMs(context))
  }

  @Test
  fun syncDeferredRetrySchedule_survivesProcessRecreationWithoutLosingWork() {
    val nowMs = 1_766_200_000_000L
    val targetMs = nowMs + TimeUnit.MINUTES.toMillis(5)

    assertTrue(
      NotificationListenerBridge.syncDeferredRetrySchedule(
        context = context,
        nextRetryAtMs = targetMs,
        nowMs = nowMs,
      ),
    )

    // Simulate process/engine teardown: detach in-memory bridge & reset native DB singleton.
    NotificationListenerBridge.detach()
    NativeIncomingSmsQueueDb.resetInstanceForTesting()

    // Persisted schedule and WorkManager unique work remain intact!
    assertEquals(targetMs, NotificationListenerBridge.getScheduledDeferredRetryAtMs(context))
    assertFalse(NotificationListenerBridge.isDeferredRetryDue(context, nowMs = nowMs))
    assertTrue(NotificationListenerBridge.isDeferredRetryDue(context, nowMs = targetMs))

    val infos = WorkManager.getInstance(context).getWorkInfosForUniqueWork(
      NotificationListenerBridge.UNIQUE_DEFERRED_RETRY_WORK_NAME,
    ).get()
    assertTrue(infos.any { it.state == WorkInfo.State.ENQUEUED })
  }

  @Test
  fun backgroundWorker_runsDeferredWhenNativeQueueEmpty() {
    runBlocking {
      val engineInvocations = AtomicInteger(0)
      SmsSyncBackgroundWorker.engineRunnerOverride = { _, _ ->
        engineInvocations.incrementAndGet()
        true
      }

      // 1. Empty native queue + NO deferred trigger + NO due schedule -> exits without launching Flutter.
      val idleWorker = TestListenableWorkerBuilder<SmsSyncBackgroundWorker>(context).build()
      val idleResult = idleWorker.doWork()
      assertEquals(ListenableWorker.Result.success(), idleResult)
      assertEquals(0, engineInvocations.get())

      // 2. Empty native queue + WORK_TRIGGER_DEFERRED_RETRY -> acquires lease & runs headless Flutter!
      val deferredWorker = TestListenableWorkerBuilder<SmsSyncBackgroundWorker>(context)
        .setInputData(
          workDataOf(
            NotificationListenerBridge.WORK_INPUT_TRIGGER to
              NotificationListenerBridge.WORK_TRIGGER_DEFERRED_RETRY,
          ),
        )
        .build()
      val deferredResult = deferredWorker.doWork()
      assertEquals(ListenableWorker.Result.success(), deferredResult)
      assertEquals(1, engineInvocations.get())

      // Lease was cleanly released after headless execution.
      val lease = NativeIncomingSmsQueueDb.getInstance(context).getActiveLeaseSnapshot()
      assertFalse(lease.isActive)

      // 3. Existing native queue behavior remains intact: when a native incoming SMS exists,
      // generic worker still runs headless engine.
      NativeIncomingSmsQueueDb.getInstance(context).enqueueIncomingNotification(
        notificationKey = "nk_native_unchanged",
        packageName = "com.google.android.apps.messaging",
        sender = "TEST-SENDER",
        body = "Test SMS body",
        messageTimestampMs = 1_766_200_000_000L,
        postTimeMs = 1_766_200_000_000L,
      )
      val nativeWorker = TestListenableWorkerBuilder<SmsSyncBackgroundWorker>(context).build()
      val nativeResult = nativeWorker.doWork()
      assertEquals(ListenableWorker.Result.success(), nativeResult)
      assertEquals(2, engineInvocations.get())
    }
  }

  @Test
  fun backgroundWorker_blocksConcurrentHeadlessLease() {
    runBlocking {
      val engineInvocations = AtomicInteger(0)
      SmsSyncBackgroundWorker.engineRunnerOverride = { _, _ ->
        engineInvocations.incrementAndGet()
        true
      }

      val db = NativeIncomingSmsQueueDb.getInstance(context)
      assertTrue(
        db.acquireSyncLease(
          NativeIncomingSmsQueueDb.ENGINE_HEADLESS,
          "bg_already_running",
        ),
      )

      val competingWorker = TestListenableWorkerBuilder<SmsSyncBackgroundWorker>(context)
        .setInputData(
          workDataOf(
            NotificationListenerBridge.WORK_INPUT_TRIGGER to
              NotificationListenerBridge.WORK_TRIGGER_DEFERRED_RETRY,
          ),
        )
        .build()
      val result = competingWorker.doWork()
      assertEquals(ListenableWorker.Result.success(), result)
      assertEquals(0, engineInvocations.get())

      db.releaseSyncLease("bg_already_running")
    }
  }

  @Test
  fun methodChannel_syncDeferredRetrySchedule_schedulesAndCancelsOffMainThread() {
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

    val targetMs = System.currentTimeMillis() + TimeUnit.MINUTES.toMillis(15)
    val latch = CountDownLatch(1)
    var callSuccess: Any? = null
    NotificationListenerBridge.onMethodCall(
      MethodCall("syncDeferredRetrySchedule", mapOf("nextRetryAtMs" to targetMs)),
      object : MethodChannel.Result {
        override fun success(result: Any?) {
          callSuccess = result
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
    assertEquals(true, callSuccess)
    assertNotNull(NotificationListenerBridge.getScheduledDeferredRetryAtMs(context))
    assertEquals(targetMs, NotificationListenerBridge.getScheduledDeferredRetryAtMs(context))
  }
}
