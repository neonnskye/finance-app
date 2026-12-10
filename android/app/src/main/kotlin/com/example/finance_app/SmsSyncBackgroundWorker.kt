package com.example.finance_app

import android.content.Context
import androidx.work.CoroutineWorker
import androidx.work.WorkerParameters
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugins.GeneratedPluginRegistrant
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import java.util.UUID

/**
 * WorkManager background worker that drains unacknowledged notifications and
 * notification actions via a transient headless [FlutterEngine] when the main
 * UI engine is unavailable or failed to acknowledge work within its recovery
 * window.
 */
class SmsSyncBackgroundWorker(
  appContext: Context,
  params: WorkerParameters,
) : CoroutineWorker(appContext, params) {

  companion object {
    const val ENTRYPOINT_LIBRARY_URI =
      "package:finance_app/sms_parser/domain/services/sms_background_entrypoint.dart"
    const val ENTRYPOINT_FUNCTION = "smsSyncBackgroundMain"
    const val ENGINE_EXECUTION_TIMEOUT_MS = 25_000L
  }

  private data class BackgroundOutcome(
    val success: Boolean,
    val processedCount: Int,
    val error: String?,
  )

  override suspend fun doWork(): Result {
    val workerToken = "bg_${UUID.randomUUID()}"
    val db = NativeIncomingSmsQueueDb.getInstance(applicationContext)
    db.reclaimStaleLeases()

    val diagnostics = db.getQueueDiagnostics()
    if (!diagnostics.hasRunnableWork) {
      NotificationListenerBridge.consumeSyncRescheduleFlag()
      return Result.success()
    }

    // Never spawn a competing headless engine while the main engine holds an
    // active lease or is actively in the foreground. When main is backgrounded
    // (onStop) and holds no lease, proceed with headless processing so Review
    // First / Auto-Sync notifications are delivered promptly.
    val activeLease = db.getActiveLeaseSnapshot()
    val mainForegroundActive = NotificationListenerBridge.isMainEngineInForeground() &&
      (!activeLease.isActive || activeLease.engineKind == NativeIncomingSmsQueueDb.ENGINE_MAIN)
    val mainLeaseHeld =
      activeLease.isActive && activeLease.engineKind == NativeIncomingSmsQueueDb.ENGINE_MAIN
    if (mainForegroundActive || mainLeaseHeld) {
      NotificationListenerBridge.nudgeMainEngineDrain()
      return Result.retry()
    }

    // If another headless worker already holds the lease, signal it for
    // follow-up instead of spawning a competing retry chain.
    if (activeLease.isActive &&
      activeLease.engineKind == NativeIncomingSmsQueueDb.ENGINE_HEADLESS
    ) {
      NotificationListenerBridge.notifySyncWorkArrived()
      return Result.success()
    }

    if (!db.acquireSyncLease(NativeIncomingSmsQueueDb.ENGINE_HEADLESS, workerToken)) {
      val refreshedLease = db.getActiveLeaseSnapshot()
      return if (refreshedLease.isActive &&
        refreshedLease.engineKind == NativeIncomingSmsQueueDb.ENGINE_HEADLESS
      ) {
        NotificationListenerBridge.notifySyncWorkArrived()
        Result.success()
      } else {
        Result.retry()
      }
    }

    NotificationListenerBridge.consumeSyncRescheduleFlag()

    var headlessEngine: FlutterEngine? = null
    val completion = CompletableDeferred<BackgroundOutcome>()
    var succeeded = false

    return try {
      withContext(Dispatchers.Main) {
        val loader = FlutterInjector.instance().flutterLoader()
        loader.ensureInitializationComplete(applicationContext, null)

        val engine = FlutterEngine(applicationContext)
        headlessEngine = engine
        GeneratedPluginRegistrant.registerWith(engine)

        NotificationListenerBridge.attachHeadless(
          context = applicationContext,
          messenger = engine.dartExecutor.binaryMessenger,
          workerToken = workerToken,
        ) { success, processedCount, error ->
          if (!completion.isCompleted) {
            completion.complete(
              BackgroundOutcome(
                success = success,
                processedCount = processedCount,
                error = error,
              ),
            )
          }
        }

        val entrypoint = DartExecutor.DartEntrypoint(
          loader.findAppBundlePath(),
          ENTRYPOINT_LIBRARY_URI,
          ENTRYPOINT_FUNCTION,
        )
        engine.dartExecutor.executeDartEntrypoint(entrypoint)
      }

      val outcome = withTimeoutOrNull(ENGINE_EXECUTION_TIMEOUT_MS) {
        completion.await()
      }
      if (outcome == null || !outcome.success) {
        Result.retry()
      } else {
        succeeded = true
        Result.success()
      }
    } catch (e: CancellationException) {
      throw e
    } catch (_: Exception) {
      Result.retry()
    } finally {
      try {
        withContext(NonCancellable + Dispatchers.Main) {
          try {
            NotificationListenerBridge.detachHeadless(workerToken)
          } finally {
            headlessEngine?.destroy()
          }
        }
      } finally {
        db.releaseSyncLease(workerToken)
        if (succeeded && NotificationListenerBridge.consumeSyncRescheduleFlag()) {
          NotificationListenerBridge.enqueueFollowUpSyncWork(applicationContext)
        }
      }
    }
  }
}
