package com.example.finance_app

import android.content.Context
import androidx.annotation.VisibleForTesting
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
    const val MAX_ENGINE_INIT_RUN_ATTEMPTS = 5

    @VisibleForTesting
    @Volatile
    internal var engineRunnerOverride: (suspend (Context, String) -> Boolean)? = null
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
    db.cleanupExpiredFailedItems()

    val diagnostics = db.getQueueDiagnostics()
    if (!diagnostics.hasRunnableWork) {
      NotificationListenerBridge.consumeSyncRescheduleFlag()
      if (diagnostics.earliestQueuedRetryAtMs != null) {
        NotificationListenerBridge.scheduleNativeQueueRetryWork(
          context = applicationContext,
          earliestRetryAtMs = diagnostics.earliestQueuedRetryAtMs,
          requiresConnectivity = diagnostics.earliestRetryRequiresConnectivity,
        )
      }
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
      val overrideRunner = engineRunnerOverride
      if (overrideRunner != null) {
        val overrideSuccess = withTimeoutOrNull(ENGINE_EXECUTION_TIMEOUT_MS) {
          overrideRunner(applicationContext, workerToken)
        } ?: false
        if (!overrideSuccess) {
          retryOrFailOnLimit()
        } else {
          succeeded = true
          Result.success()
        }
      } else {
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
          retryOrFailOnLimit()
        } else {
          succeeded = true
          Result.success()
        }
      }
    } catch (e: CancellationException) {
      throw e
    } catch (_: Exception) {
      retryOrFailOnLimit()
    } finally {
      try {
        val engineToDestroy = headlessEngine
        if (engineToDestroy != null) {
          withContext(NonCancellable + Dispatchers.Main) {
            try {
              NotificationListenerBridge.detachHeadless(workerToken)
            } finally {
              engineToDestroy.destroy()
            }
          }
        }
      } finally {
        if (!succeeded) {
          db.abandonProcessingRowsForWorker(workerToken)
        }
        db.releaseSyncLease(workerToken)
        if (succeeded) {
          if (NotificationListenerBridge.consumeSyncRescheduleFlag()) {
            NotificationListenerBridge.enqueueFollowUpSyncWork(applicationContext)
          }
          NotificationListenerBridge.commitPendingNativeRetryScheduleAfterRun(
            applicationContext,
          )
        }
      }
    }
  }

  private fun retryOrFailOnLimit(): Result {
    return if (runAttemptCount >= MAX_ENGINE_INIT_RUN_ATTEMPTS) {
      Result.failure()
    } else {
      Result.retry()
    }
  }
}
