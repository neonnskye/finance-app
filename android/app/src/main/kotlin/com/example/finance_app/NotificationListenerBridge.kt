package com.example.finance_app

import android.Manifest
import android.app.Activity
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.graphics.drawable.Icon
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.util.Log
import androidx.annotation.VisibleForTesting
import androidx.work.Constraints
import androidx.work.ExistingWorkPolicy
import androidx.work.NetworkType
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.WorkInfo
import androidx.work.WorkManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import java.lang.ref.WeakReference
import java.util.concurrent.CountDownLatch
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import java.util.concurrent.RejectedExecutionException
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Coordinates Android NotificationListener / BroadcastReceiver events,
 * [NativeIncomingSmsQueueDb], [WorkManager] background sync scheduling, dual
 * notification channels, and Flutter platform channels for both the main UI
 * engine and headless background worker engine.
 */
object NotificationListenerBridge : MethodChannel.MethodCallHandler {

  const val METHOD_CHANNEL_NAME =
    "com.example.finance_app/sms_notifications_methods"
  const val EVENT_CHANNEL_NAME =
    "com.example.finance_app/sms_notifications_events"
  const val ACTION_EVENT_CHANNEL_NAME =
    "com.example.finance_app/sms_notifications_actions"
  const val BACKGROUND_CONTROL_CHANNEL_NAME =
    "com.example.finance_app/sms_background_control"

  const val ACTION_ACCEPT_TRANSACTION =
    "com.example.finance_app.ACTION_ACCEPT_TRANSACTION"
  const val ACTION_REVIEW_TRANSACTION =
    "com.example.finance_app.ACTION_REVIEW_TRANSACTION"
  const val ACTION_DISMISS_TRANSACTION =
    "com.example.finance_app.ACTION_DISMISS_TRANSACTION"
  const val ACTION_VIEW_TRANSACTION_DETAILS =
    "com.example.finance_app.ACTION_VIEW_TRANSACTION_DETAILS"

  const val EXTRA_TRANSACTION_ID = "transactionId"
  const val EXTRA_NOTIFICATION_ID = "notificationId"
  const val EXTRA_TRANSACTION_JSON = "transactionJson"

  const val CHANNEL_DETECTED_ID = "dhare_sms_transactions"
  const val CHANNEL_DETECTED_NAME = "Transaction Detected"
  const val CHANNEL_DETECTED_DESCRIPTION =
    "Alerts requiring review or confirmation for detected SMS transactions."

  private const val LEGACY_CHANNEL_ADDED_ID = "dhare_sms_auto_added"
  const val CHANNEL_ADDED_ID = "dhare_sms_auto_added_v2"
  const val CHANNEL_ADDED_NAME = "Transaction Added"
  const val CHANNEL_ADDED_DESCRIPTION =
    "User-visible confirmations when Auto-Sync records a transaction."

  const val UNIQUE_SYNC_WORK_NAME = "dhare_sms_sync_work"
  const val UNIQUE_RECOVERY_WORK_NAME = "dhare_sms_sync_recovery"
  const val UNIQUE_NATIVE_RETRY_WORK_NAME = "dhare_sms_native_retry_work"
  const val RECOVERY_DELAY_SECONDS = 20L
  const val MIN_NATIVE_RETRY_DELAY_MS = 1_000L

  const val REQUEST_POST_NOTIFICATIONS = 9031

  private const val METHOD_IS_ACCESS_ENABLED = "isNotificationAccessEnabled"
  private const val METHOD_OPEN_SETTINGS = "openNotificationAccessSettings"
  const val METHOD_ARE_APP_NOTIFICATIONS_ENABLED = "areAppNotificationsEnabled"
  private const val METHOD_REQUEST_APP_NOTIFICATIONS_PERMISSION =
    "requestAppNotificationsPermission"
  private const val METHOD_SHOW_CONFIRMATION_NOTIFICATION =
    "showTransactionConfirmationNotification"
  private const val METHOD_SHOW_ADDED_NOTIFICATION =
    "showTransactionAddedNotification"
  private const val METHOD_SHOW_DUPLICATE_NOTIFICATION =
    "showDuplicateTransactionNotification"
  private const val METHOD_SHOW_UNSUPPORTED_FORMAT_NOTIFICATION =
    "showUnsupportedFormatNotification"
  private const val METHOD_DISMISS_CONFIRMATION_NOTIFICATION =
    "dismissTransactionConfirmationNotification"

  private const val METHOD_ACQUIRE_SYNC_LEASE = "acquireSyncLease"
  private const val METHOD_RENEW_SYNC_LEASE = "renewSyncLease"
  private const val METHOD_RELEASE_SYNC_LEASE = "releaseSyncLease"
  private const val METHOD_RECLAIM_STALE_LEASES = "reclaimStaleLeases"
  private const val METHOD_CLAIM_NEXT_INCOMING_BATCH = "claimNextIncomingBatch"
  private const val METHOD_ACK_INCOMING_NOTIFICATION = "ackIncomingNotification"
  private const val METHOD_REJECT_INCOMING_NOTIFICATION = "rejectIncomingNotification"
  private const val METHOD_FAIL_INCOMING_NOTIFICATION = "failIncomingNotification"
  private const val METHOD_CLAIM_NEXT_NATIVE_ACTIONS = "claimNextNativeActions"
  private const val METHOD_ACK_NATIVE_ACTION = "ackNativeAction"
  private const val METHOD_FAIL_NATIVE_ACTION = "failNativeAction"
  private const val METHOD_GET_QUEUE_DIAGNOSTICS = "getQueueDiagnostics"
  private const val METHOD_RETRY_FAILED_QUEUE_ITEMS = "retryFailedQueueItems"
  private const val METHOD_RETRY_REJECTED_QUEUE_ITEMS = "retryRejectedQueueItems"
  private const val METHOD_DISMISS_REJECTED_QUEUE_ITEM = "dismissRejectedQueueItem"
  private const val METHOD_CLEANUP_EXPIRED_FAILED_QUEUE_ITEMS =
    "cleanupExpiredFailedQueueItems"
  private const val METHOD_CONSUME_PENDING_NAVIGATION_INTENT =
    "consumePendingNavigationIntent"
  private const val METHOD_GET_OBSERVED_SENDER_HEADERS =
    "getObservedSenderHeaders"

  private const val SENDER_DIAG_TAG = "DhareSmsSender"

  private const val METHOD_GET_WORKER_CONTEXT = "getWorkerContext"
  private const val METHOD_REPORT_BACKGROUND_COMPLETE = "reportBackgroundSyncComplete"
  private const val METHOD_REPORT_BACKGROUND_FAILURE = "reportBackgroundSyncFailure"

  private const val MAX_MEMORY_QUEUE_SIZE = 50

  private val lock = Any()
  private val mainHandler = Handler(Looper.getMainLooper())
  private val pendingQueue = ArrayDeque<Map<String, Any?>>()
  private val pendingActionQueue = ArrayDeque<Map<String, Any?>>()
  private val observedSenderHeaders = ArrayDeque<Map<String, Any?>>()
  private val observedSenderEvidenceCounts = HashMap<String, Int>()
  private var pendingNavigationIntent: Map<String, Any?>? = null
  private var pendingSyncReschedule = false
  private var pendingNativeRetryAtMs: Long? = null
  private var pendingNativeRetryCommit = false
  private var pendingNativeRetryRequiresConnectivity = false

  private var appContext: Context? = null
  private var activityRef: WeakReference<Activity>? = null
  private var pendingPermissionResult: MethodChannel.Result? = null

  private var mainEngineAttached = false
  private var mainEngineForeground = false
  private var mainEngineGeneration = 0L
  private var mainMethodChannel: MethodChannel? = null
  private var eventChannel: EventChannel? = null
  private var actionEventChannel: EventChannel? = null
  private var eventSink: EventChannel.EventSink? = null
  private var actionEventSink: EventChannel.EventSink? = null
  private var actionStreamGeneration = 0L
  private var navigationIntentGeneration = 0L

  private var headlessMethodChannel: MethodChannel? = null
  private var headlessControlChannel: MethodChannel? = null
  private var headlessEngineGeneration = 0L
  private var activeHeadlessWorkerToken: String? = null
  private var headlessCompletionCallback: ((Boolean, Int, String?) -> Unit)? = null

  private var dbExecutor: ExecutorService? = null

  @VisibleForTesting
  @Volatile
  internal var lastDbOperationThread: Thread? = null

  @VisibleForTesting
  @Volatile
  internal var forceRunningRetryWorkerForTesting: Boolean? = null

  @VisibleForTesting
  @Volatile
  internal var allowSenderDiagnosticsForTesting: Boolean? = null

  @VisibleForTesting
  internal fun clearObservedSenderHeadersForTesting() {
    synchronized(lock) {
      observedSenderHeaders.clear()
      observedSenderEvidenceCounts.clear()
    }
  }

  private fun isSenderDiagnosticsEnabled(context: Context): Boolean {
    return allowSenderDiagnosticsForTesting
      ?: ((context.applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE) != 0)
  }

  private fun recordObservedSenderHeaderIfDebug(
    context: Context,
    packageName: String,
    rawSender: String,
    senderSource: String,
    capturedAtMs: Long,
    batchIndex: Int = 1,
    batchCount: Int = 1,
    isDuplicateKey: Boolean = false,
    notificationChannelId: String? = null,
    notificationCategory: String? = null,
  ) {
    if (!isSenderDiagnosticsEnabled(context)) {
      return
    }
    val trimmedPackage = packageName.trim()
    val (safeRaw, safeNormalized) = sanitizeSenderForDiagnostics(rawSender)
    val safeSource = senderSource.trim().ifEmpty { "unknown" }
    val safeBatchCount = batchCount.coerceAtLeast(1)
    val safeBatchIndex = batchIndex.coerceIn(1, safeBatchCount)
    val safeChannelId = notificationChannelId?.trim()?.takeIf { it.isNotEmpty() }?.take(64)
    val safeCategory = notificationCategory?.trim()?.takeIf { it.isNotEmpty() }?.take(64)
    val manufacturer = Build.MANUFACTURER?.trim().orEmpty()
    val model = Build.MODEL?.trim().orEmpty()
    val deviceModel = when {
      model.isEmpty() && manufacturer.isEmpty() -> null
      model.isEmpty() -> manufacturer.take(64)
      manufacturer.isEmpty() -> model.take(64)
      model.startsWith(manufacturer, ignoreCase = true) -> model.take(64)
      else -> "$manufacturer $model".take(64)
    }
    val androidVersion = Build.VERSION.RELEASE?.trim()?.takeIf { it.isNotEmpty() }?.take(32)
    val androidSdkInt = Build.VERSION.SDK_INT
    val evidenceKey = "$trimmedPackage|$safeSource|$safeNormalized|${safeChannelId.orEmpty()}"
    val observationCount = synchronized(lock) {
      val nextCount = (observedSenderEvidenceCounts[evidenceKey] ?: 0) + 1
      observedSenderEvidenceCounts[evidenceKey] = nextCount
      val entry = mutableMapOf<String, Any?>(
        "rawSender" to safeRaw,
        "normalizedSender" to safeNormalized,
        "packageName" to trimmedPackage,
        "senderSource" to safeSource,
        "capturedAtMs" to capturedAtMs,
        "batchIndex" to safeBatchIndex,
        "batchCount" to safeBatchCount,
        "isDuplicateKey" to isDuplicateKey,
        "androidSdkInt" to androidSdkInt,
        "observationCount" to nextCount,
      ).apply {
        if (safeChannelId != null) {
          put("notificationChannelId", safeChannelId)
        }
        if (safeCategory != null) {
          put("notificationCategory", safeCategory)
        }
        if (deviceModel != null) {
          put("deviceModel", deviceModel)
        }
        if (androidVersion != null) {
          put("androidVersion", androidVersion)
        }
      }
      observedSenderHeaders.addLast(entry)
      while (observedSenderHeaders.size > MAX_MEMORY_QUEUE_SIZE) {
        observedSenderHeaders.removeFirst()
      }
      nextCount
    }
    try {
      Log.i(
        SENDER_DIAG_TAG,
        "pkg=$trimmedPackage source=$safeSource raw=$safeRaw normalized=$safeNormalized channel=${safeChannelId ?: "none"} category=${safeCategory ?: "none"} sdk=$androidSdkInt count=$observationCount batch=$safeBatchIndex/$safeBatchCount dupKey=$isDuplicateKey",
      )
    } catch (_: Exception) {
      // Non-fatal in JVM/unit test environments without Android Log stub.
    }
  }

  internal fun sanitizeSenderForDiagnostics(rawSender: String): Pair<String, String> {
    val trimmed = rawSender.trim()
    if (trimmed.isEmpty()) {
      return "" to ""
    }
    val phoneCandidate = trimmed.matches(Regex("^[+()0-9\\s.-]+$"))
    val digitsOnly = trimmed.filter { it.isDigit() }
    if (phoneCandidate && digitsOnly.length >= 7) {
      val masked = "<PHONE:****${digitsOnly.takeLast(4)}>"
      return masked to masked
    }
    val normalized = trimmed
      .replace(Regex("[\\u200B-\\u200F\\uFEFF\\s\\-_]+"), "")
      .uppercase()
    return trimmed.take(64) to normalized.take(64)
  }

  private enum class EngineScope {
    MAIN,
    HEADLESS,
    ANY_ATTACHED,
  }

  private data class EngineCallToken(
    val scope: EngineScope,
    val mainGeneration: Long,
    val headlessGeneration: Long,
    val hadMain: Boolean,
    val hadHeadless: Boolean,
  )

  private class OnceMethodResult(
    private val delegate: MethodChannel.Result,
  ) : MethodChannel.Result {
    private val completed = AtomicBoolean(false)

    override fun success(result: Any?) {
      if (completed.compareAndSet(false, true)) {
        delegate.success(result)
      }
    }

    override fun error(
      errorCode: String,
      errorMessage: String?,
      errorDetails: Any?,
    ) {
      if (completed.compareAndSet(false, true)) {
        delegate.error(errorCode, errorMessage, errorDetails)
      }
    }

    override fun notImplemented() {
      if (completed.compareAndSet(false, true)) {
        delegate.notImplemented()
      }
    }
  }

  private val incomingStreamHandler = object : EventChannel.StreamHandler {
    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
      if (events == null) {
        return
      }
      val queuedItems: List<Map<String, Any?>>
      synchronized(lock) {
        eventSink = events
        queuedItems = pendingQueue.toList()
        pendingQueue.clear()
      }
      mainHandler.post {
        for (item in queuedItems) {
          val activeSink = synchronized(lock) { eventSink } ?: break
          activeSink.success(item)
        }
      }
    }

    override fun onCancel(arguments: Any?) {
      synchronized(lock) {
        eventSink = null
      }
    }
  }

  private val actionStreamHandler = object : EventChannel.StreamHandler {
    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
      if (events == null) {
        return
      }
      val listenGeneration = synchronized(lock) {
        actionEventSink = events
        actionStreamGeneration += 1
        actionStreamGeneration
      }
      mainHandler.post {
        while (true) {
          synchronized(lock) {
            if (actionEventSink !== events || actionStreamGeneration != listenGeneration) {
              return@post
            }
            val nextItem = pendingActionQueue.firstOrNull() ?: return@post
            try {
              events.success(nextItem)
            } catch (_: Exception) {
              return@post
            }
            if (pendingActionQueue.firstOrNull() === nextItem) {
              pendingActionQueue.removeFirst()
            } else {
              pendingActionQueue.remove(nextItem)
            }
            val currentNavigation = pendingNavigationIntent
            if (currentNavigation != null &&
              isSameNavigationAction(nextItem, currentNavigation)
            ) {
              pendingNavigationIntent = null
            }
          }
        }
      }
    }

    override fun onCancel(arguments: Any?) {
      synchronized(lock) {
        actionEventSink = null
        actionStreamGeneration += 1
      }
    }
  }

  private fun isHeadlessHandlerActiveLocked(
    expectedGeneration: Long,
    expectedWorkerToken: String,
  ): Boolean {
    return headlessEngineGeneration == expectedGeneration &&
      activeHeadlessWorkerToken == expectedWorkerToken &&
      headlessMethodChannel != null
  }

  private fun createHeadlessControlHandler(
    expectedGeneration: Long,
    expectedWorkerToken: String,
  ): MethodChannel.MethodCallHandler {
    return MethodChannel.MethodCallHandler { call, rawResult ->
      val result = OnceMethodResult(rawResult)
      val activeToken = synchronized(lock) {
        if (isHeadlessHandlerActiveLocked(expectedGeneration, expectedWorkerToken)) {
          activeHeadlessWorkerToken
        } else {
          null
        }
      }
      if (activeToken == null) {
        result.error("UNAVAILABLE", "Headless worker is not attached.", null)
        return@MethodCallHandler
      }
      when (call.method) {
        METHOD_GET_WORKER_CONTEXT -> {
          result.success(mapOf("workerToken" to activeToken))
        }
        METHOD_REPORT_BACKGROUND_COMPLETE -> {
          handleHeadlessCompletionReport(
            token = call.argument<String>("workerToken")?.trim().orEmpty(),
            success = call.argument<Boolean>("success") ?: true,
            processedCount = call.argument<Int>("processedCount") ?: 0,
            error = call.argument<String>("error"),
            expectedGeneration = expectedGeneration,
            expectedWorkerToken = expectedWorkerToken,
            result = result,
          )
        }
        METHOD_REPORT_BACKGROUND_FAILURE -> {
          handleHeadlessCompletionReport(
            token = call.argument<String>("workerToken")?.trim().orEmpty(),
            success = false,
            processedCount = 0,
            error = call.argument<String>("error") ?: "Background worker error",
            expectedGeneration = expectedGeneration,
            expectedWorkerToken = expectedWorkerToken,
            result = result,
          )
        }
        else -> result.notImplemented()
      }
    }
  }

  /** Whether a main UI FlutterEngine is currently attached. */
  fun isMainEngineAttached(): Boolean = synchronized(lock) { mainEngineAttached }

  /**
   * Updates whether the main [MainActivity] UI is currently in the foreground
   * (`onStart`..`onStop`).
   */
  fun setMainEngineForeground(isForeground: Boolean) {
    synchronized(lock) {
      mainEngineForeground = isForeground && mainEngineAttached
    }
  }

  /**
   * Whether a main UI FlutterEngine is attached AND its Activity is currently
   * in the foreground (`onStart`..`onStop`).
   */
  fun isMainEngineInForeground(): Boolean =
    synchronized(lock) { mainEngineAttached && mainEngineForeground }

  /**
   * Attaches the main UI [FlutterEngine] and [activity]. Preserves separate
   * headless state if present, though WorkManager yields while main is active
   * in the foreground.
   */
  fun attach(
    context: Context,
    messenger: BinaryMessenger,
    activity: Activity? = null,
  ) {
    detach()
    val appCtx = context.applicationContext
    synchronized(lock) {
      appContext = appCtx
      activityRef = activity?.let { WeakReference(it) }
      mainEngineAttached = true
      mainEngineForeground = true
      mainEngineGeneration += 1
      val boundMainGeneration = mainEngineGeneration
      mainMethodChannel = MethodChannel(messenger, METHOD_CHANNEL_NAME).apply {
        setMethodCallHandler { call, result ->
          handleMethodCall(
            call = call,
            rawResult = result,
            scope = EngineScope.MAIN,
            expectedMainGeneration = boundMainGeneration,
          )
        }
      }
      eventChannel = EventChannel(messenger, EVENT_CHANNEL_NAME).apply {
        setStreamHandler(incomingStreamHandler)
      }
      actionEventChannel = EventChannel(messenger, ACTION_EVENT_CHANNEL_NAME).apply {
        setStreamHandler(actionStreamHandler)
      }
    }
    ensureNotificationChannels(appCtx)
  }

  /** Detaches the main UI [FlutterEngine] without clearing persistent DB rows. */
  fun detach() {
    synchronized(lock) {
      mainEngineAttached = false
      mainEngineForeground = false
      mainEngineGeneration += 1
      mainMethodChannel?.setMethodCallHandler(null)
      eventChannel?.setStreamHandler(null)
      actionEventChannel?.setStreamHandler(null)
      mainMethodChannel = null
      eventChannel = null
      actionEventChannel = null
      eventSink = null
      actionEventSink = null
      actionStreamGeneration += 1
      pendingPermissionResult = null
      activityRef = null
      if (headlessMethodChannel == null) {
        appContext = null
      }
    }
  }

  private fun cleanupHeadlessChannelsLocked() {
    headlessMethodChannel?.setMethodCallHandler(null)
    headlessControlChannel?.setMethodCallHandler(null)
    headlessMethodChannel = null
    headlessControlChannel = null
    headlessEngineGeneration += 1
    activeHeadlessWorkerToken = null
    headlessCompletionCallback = null
  }

  /**
   * Attaches a transient headless worker [FlutterEngine] without touching
   * [activityRef], main event sinks, or [mainEngineAttached]. Safely
   * invalidates and unregisters any previously attached headless engine first.
   */
  fun attachHeadless(
    context: Context,
    messenger: BinaryMessenger,
    workerToken: String,
    onCompleted: (success: Boolean, processedCount: Int, error: String?) -> Unit,
  ) {
    synchronized(lock) {
      cleanupHeadlessChannelsLocked()
      appContext = context.applicationContext
      activeHeadlessWorkerToken = workerToken
      headlessCompletionCallback = onCompleted
      headlessEngineGeneration += 1
      val boundHeadlessGeneration = headlessEngineGeneration
      headlessMethodChannel = MethodChannel(messenger, METHOD_CHANNEL_NAME).apply {
        setMethodCallHandler { call, result ->
          handleMethodCall(
            call = call,
            rawResult = result,
            scope = EngineScope.HEADLESS,
            expectedHeadlessGeneration = boundHeadlessGeneration,
          )
        }
      }
      headlessControlChannel = MethodChannel(
        messenger,
        BACKGROUND_CONTROL_CHANNEL_NAME,
      ).apply {
        setMethodCallHandler(
          createHeadlessControlHandler(boundHeadlessGeneration, workerToken),
        )
      }
    }
  }

  /** Detaches the headless worker channels cleanly in worker teardown. */
  fun detachHeadless(workerToken: String) {
    synchronized(lock) {
      if (activeHeadlessWorkerToken != workerToken) {
        return
      }
      cleanupHeadlessChannelsLocked()
      if (!mainEngineAttached) {
        appContext = null
      }
    }
  }

  private fun handleHeadlessCompletionReport(
    token: String,
    success: Boolean,
    processedCount: Int,
    error: String?,
    expectedGeneration: Long,
    expectedWorkerToken: String,
    result: OnceMethodResult,
  ) {
    var attached = false
    var tokenMatched = false
    var callback: ((Boolean, Int, String?) -> Unit)? = null
    synchronized(lock) {
      if (isHeadlessHandlerActiveLocked(expectedGeneration, expectedWorkerToken)) {
        attached = true
        if (token == activeHeadlessWorkerToken) {
          tokenMatched = true
          callback = headlessCompletionCallback
        }
      }
    }
    if (!attached) {
      result.error("UNAVAILABLE", "Headless worker is not attached.", null)
      return
    }
    if (tokenMatched) {
      callback?.invoke(success, processedCount, error)
    }
    result.success(tokenMatched)
  }

  /**
   * Persists an incoming notification into [NativeIncomingSmsQueueDb] and
   * either nudges the attached main engine (with a delayed recovery watchdog)
   * or enqueues immediate WorkManager background execution.
   *
   * Never discards or deletes queue rows when WorkManager is scheduled.
   */
  fun onIncomingNotificationCaptured(
    context: Context,
    payload: Map<String, Any?>,
  ) {
    val appCtx = context.applicationContext
    val notificationKey = payload["notificationKey"]?.toString()?.trim().orEmpty()
    val packageName = payload["packageName"]?.toString()?.trim().orEmpty()
    val sender = payload["sender"]?.toString()?.trim().orEmpty()
    val body = payload["body"]?.toString()?.trim().orEmpty()
    if (notificationKey.isEmpty() || packageName.isEmpty() || body.isEmpty()) {
      return
    }

    val messageTimestampMs = (payload["messageTimestampMs"] as? Number)?.toLong()
    val postTimeMs = (payload["postTimeMs"] as? Number)?.toLong()
      ?: (payload["receivedAt"] as? Number)?.toLong()
      ?: System.currentTimeMillis()

    val db = NativeIncomingSmsQueueDb.getInstance(appCtx)
    val result = db.enqueueIncomingNotification(
      notificationKey = notificationKey,
      packageName = packageName,
      sender = sender,
      body = body,
      messageTimestampMs = messageTimestampMs,
      postTimeMs = postTimeMs,
    )
    if (!result.inserted) {
      return
    }

    val senderSource = payload["senderSource"]?.toString()?.trim().orEmpty()
    val batchIndex = (payload["batchIndex"] as? Number)?.toInt() ?: 1
    val batchCount = (payload["batchCount"] as? Number)?.toInt() ?: 1
    val isDuplicateKey = (payload["isDuplicateKey"] as? Boolean) ?: false
    val notificationChannelId = payload["notificationChannelId"]?.toString()
    val notificationCategory = payload["notificationCategory"]?.toString()
    recordObservedSenderHeaderIfDebug(
      context = appCtx,
      packageName = packageName,
      rawSender = sender,
      senderSource = senderSource,
      capturedAtMs = messageTimestampMs ?: postTimeMs,
      batchIndex = batchIndex,
      batchCount = batchCount,
      isDuplicateKey = isDuplicateKey,
      notificationChannelId = notificationChannelId,
      notificationCategory = notificationCategory,
    )

    val enrichedPayload = payload.toMutableMap().apply {
      put("queueId", result.queueId)
      put("exactFingerprint", result.exactFingerprint)
      put("messageTimestampMs", messageTimestampMs)
      put("postTimeMs", postTimeMs)
    }

    if (isMainEngineInForeground()) {
      dispatchIncomingToMainSink(enrichedPayload)
      scheduleRecoveryWatchdog(appCtx)
    } else {
      if (isMainEngineAttached()) {
        dispatchIncomingToMainSink(enrichedPayload)
      }
      enqueueBackgroundSyncWork(appCtx)
    }
  }

  /**
   * Backward-compatible alias that also ensures WorkManager persistence when
   * called without an explicit Context by using attached [appContext] if any.
   */
  fun enqueueNotification(payload: Map<String, Any>) {
    val context = synchronized(lock) { appContext }
    if (context != null) {
      onIncomingNotificationCaptured(context, payload)
      return
    }
    dispatchIncomingToMainSink(payload)
  }

  /**
   * Atomically claims an `Accept` or `Dismiss` notification action in
   * `pending_native_actions` (`pending_tx_id PRIMARY KEY`) without cancelling
   * the notification prematurely.
   */
  fun onNotificationActionReceived(
    context: Context,
    transactionId: String,
    actionType: String,
    notificationId: Int,
  ) {
    val trimmed = transactionId.trim()
    if (trimmed.isEmpty()) {
      return
    }
    val appCtx = context.applicationContext
    val db = NativeIncomingSmsQueueDb.getInstance(appCtx)
    val claimed = db.enqueueNativeAction(
      pendingTxId = trimmed,
      actionType = actionType,
      notificationId = notificationId,
    )
    if (!claimed) {
      // Another action (e.g., Accept vs Dismiss) already won pending_tx_id.
      return
    }

    if (isMainEngineInForeground()) {
      enqueueAction(
        mapOf(
          "action" to actionType,
          "transactionId" to trimmed,
          "notificationId" to notificationId,
        ),
      )
      scheduleRecoveryWatchdog(appCtx)
    } else {
      if (isMainEngineAttached()) {
        enqueueAction(
          mapOf(
            "action" to actionType,
            "transactionId" to trimmed,
            "notificationId" to notificationId,
          ),
        )
      }
      enqueueBackgroundSyncWork(appCtx)
    }
  }

  /**
   * Forwards `Review Details` or `View Details` notification taps into Flutter
   * without cancelling the notification before Dart renders the target screen.
   */
  fun handleNotificationIntent(context: Context, intent: Intent?) {
    val action = intent?.action ?: return
    val normalizedAction = when (action) {
      ACTION_REVIEW_TRANSACTION -> "review"
      ACTION_VIEW_TRANSACTION_DETAILS -> "viewDetails"
      else -> return
    }

    val transactionId =
      intent.getStringExtra(EXTRA_TRANSACTION_ID)?.trim().orEmpty()
    if (transactionId.isEmpty()) {
      return
    }

    val notificationId = intent.getIntExtra(
      EXTRA_NOTIFICATION_ID,
      notificationIdFor(transactionId),
    )
    val transactionJson = intent.getStringExtra(EXTRA_TRANSACTION_JSON)

    // Clear intent extras/action so configuration changes do not replay the tap.
    intent.action = null
    intent.data = null
    intent.removeExtra(EXTRA_TRANSACTION_ID)
    intent.removeExtra(EXTRA_NOTIFICATION_ID)
    intent.removeExtra(EXTRA_TRANSACTION_JSON)

    val transactionMap = parseTransactionJson(transactionJson)
    val payload = mapOf(
      "action" to normalizedAction,
      "transactionId" to transactionId,
      "notificationId" to notificationId,
      "transaction" to transactionMap,
    )
    var hasActiveActionSink = false
    var navGeneration = 0L
    synchronized(lock) {
      navigationIntentGeneration += 1
      navGeneration = navigationIntentGeneration
      removeNavigationActionsLocked()
      if (actionEventSink != null) {
        pendingNavigationIntent = null
        hasActiveActionSink = true
      } else {
        pendingNavigationIntent = payload
        pendingActionQueue.addLast(payload)
        while (pendingActionQueue.size > MAX_MEMORY_QUEUE_SIZE) {
          pendingActionQueue.removeFirst()
        }
      }
    }
    if (hasActiveActionSink) {
      postActionDelivery(payload, navigationGeneration = navGeneration)
    }
  }

  /**
   * Records that new background-eligible work arrived while a headless worker
   * may already be executing, without queueing stacked WorkManager chains.
   */
  internal fun notifySyncWorkArrived() {
    synchronized(lock) {
      pendingSyncReschedule = true
    }
  }

  /** Consumes and clears the follow-up background sync flag atomically. */
  internal fun consumeSyncRescheduleFlag(): Boolean {
    return synchronized(lock) {
      val current = pendingSyncReschedule
      pendingSyncReschedule = false
      current
    }
  }

  /**
   * Sends a best-effort main-looper `requestQueueDrain` signal to the
   * attached main UI engine so dropped/unacknowledged events recover promptly
   * without spawning a competing headless engine.
   */
  fun nudgeMainEngineDrain() {
    mainHandler.post {
      val channel = synchronized(lock) {
        if (mainEngineAttached) mainMethodChannel else null
      } ?: return@post
      try {
        channel.invokeMethod("requestQueueDrain", null)
      } catch (_: Exception) {
        // Best-effort nudge; WorkManager recovery handles detached/failed states.
      }
    }
  }

  /**
   * Schedules immediate WorkManager sync execution when UI engine is away.
   * Cancels any redundant delayed recovery watchdog and uses
   * `ExistingWorkPolicy.KEEP` so rapid captures never stack parallel/chained
   * workers; new arrivals mid-run set [pendingSyncReschedule] for at most one
   * follow-up pass.
   */
  fun enqueueBackgroundSyncWork(context: Context): Boolean {
    notifySyncWorkArrived()
    return try {
      val manager = WorkManager.getInstance(context.applicationContext)
      manager.cancelUniqueWork(UNIQUE_RECOVERY_WORK_NAME)
      val request = OneTimeWorkRequestBuilder<SmsSyncBackgroundWorker>().build()
      manager.enqueueUniqueWork(
        UNIQUE_SYNC_WORK_NAME,
        ExistingWorkPolicy.KEEP,
        request,
      )
      true
    } catch (_: Exception) {
      // Queue entries remain persisted in NativeIncomingSmsQueueDb for startup
      // reconciliation even if WorkManager cannot be scheduled.
      false
    }
  }

  /**
   * Schedules a single follow-up worker execution after a running worker exits
   * when new entries arrived mid-execution.
   */
  internal fun enqueueFollowUpSyncWork(context: Context): Boolean {
    return try {
      val request = OneTimeWorkRequestBuilder<SmsSyncBackgroundWorker>().build()
      WorkManager.getInstance(context.applicationContext).enqueueUniqueWork(
        UNIQUE_SYNC_WORK_NAME,
        ExistingWorkPolicy.APPEND_OR_REPLACE,
        request,
      )
      true
    } catch (_: Exception) {
      false
    }
  }

  /**
   * Schedules a delayed 20-second safety-net WorkManager check so
   * unacknowledged rows are recovered automatically if an attached main engine
   * drops an event or dies.
   */
  fun scheduleRecoveryWatchdog(context: Context): Boolean {
    return try {
      val request = OneTimeWorkRequestBuilder<SmsSyncBackgroundWorker>()
        .setInitialDelay(RECOVERY_DELAY_SECONDS, TimeUnit.SECONDS)
        .build()
      WorkManager.getInstance(context.applicationContext).enqueueUniqueWork(
        UNIQUE_RECOVERY_WORK_NAME,
        ExistingWorkPolicy.KEEP,
        request,
      )
      true
    } catch (_: Exception) {
      false
    }
  }

  private fun cancelRecoveryWatchdogIfIdle(context: Context) {
    try {
      val diagnostics = NativeIncomingSmsQueueDb.getInstance(context).getQueueDiagnostics()
      if (!diagnostics.hasAnyUnfinishedWork) {
        val manager = WorkManager.getInstance(context.applicationContext)
        manager.cancelUniqueWork(UNIQUE_RECOVERY_WORK_NAME)
        scheduleNativeQueueRetryWork(context, null)
      }
    } catch (_: Exception) {
      // Non-fatal: worker re-checks diagnostics and exits immediately if idle.
    }
  }

  /**
   * Schedules or cancels [UNIQUE_NATIVE_RETRY_WORK_NAME] for transient
   * backoff retries (`10s`, `60s`, `300s`) recorded via
   * `failIncomingNotification` or `failNativeAction`.
   *
   * Never replaces an actively `RUNNING` retry worker mid-flight; instead
   * defers follow-up scheduling until worker teardown via
   * [commitPendingNativeRetryScheduleAfterRun].
   */
  fun scheduleNativeQueueRetryWork(
    context: Context,
    earliestRetryAtMs: Long?,
    nowMs: Long = System.currentTimeMillis(),
    requiresConnectivity: Boolean = false,
  ): Boolean {
    val appCtx = context.applicationContext
    return try {
      val manager = WorkManager.getInstance(appCtx)
      val existingInfos = try {
        manager.getWorkInfosForUniqueWork(UNIQUE_NATIVE_RETRY_WORK_NAME).get()
      } catch (_: Exception) {
        emptyList()
      }
      val hasRunningRetryWorker = forceRunningRetryWorkerForTesting
        ?: existingInfos.any { it.state == WorkInfo.State.RUNNING }

      if (earliestRetryAtMs == null) {
        synchronized(lock) {
          pendingNativeRetryAtMs = null
          pendingNativeRetryCommit = false
          pendingNativeRetryRequiresConnectivity = false
        }
        if (!hasRunningRetryWorker) {
          manager.cancelUniqueWork(UNIQUE_NATIVE_RETRY_WORK_NAME)
        }
        return true
      }

      if (hasRunningRetryWorker) {
        synchronized(lock) {
          pendingNativeRetryAtMs = earliestRetryAtMs
          pendingNativeRetryCommit = true
          pendingNativeRetryRequiresConnectivity = requiresConnectivity
        }
        return true
      }

      synchronized(lock) {
        pendingNativeRetryAtMs = null
        pendingNativeRetryCommit = false
        pendingNativeRetryRequiresConnectivity = false
      }
      val delayMs = (earliestRetryAtMs - nowMs).coerceAtLeast(MIN_NATIVE_RETRY_DELAY_MS)
      val requestBuilder = OneTimeWorkRequestBuilder<SmsSyncBackgroundWorker>()
        .setInitialDelay(delayMs, TimeUnit.MILLISECONDS)
      if (requiresConnectivity) {
        requestBuilder.setConstraints(
          Constraints.Builder()
            .setRequiredNetworkType(NetworkType.CONNECTED)
            .build(),
        )
      }
      manager.enqueueUniqueWork(
        UNIQUE_NATIVE_RETRY_WORK_NAME,
        ExistingWorkPolicy.REPLACE,
        requestBuilder.build(),
      )
      true
    } catch (_: Exception) {
      false
    }
  }

  internal fun commitPendingNativeRetryScheduleAfterRun(
    context: Context,
    nowMs: Long = System.currentTimeMillis(),
  ): Boolean {
    val (targetRetryAtMs, requiresConnectivity) = synchronized(lock) {
      val shouldCommit = pendingNativeRetryCommit
      val target = pendingNativeRetryAtMs
      val connectivity = pendingNativeRetryRequiresConnectivity
      pendingNativeRetryCommit = false
      pendingNativeRetryAtMs = null
      pendingNativeRetryRequiresConnectivity = false
      if (shouldCommit) (target to connectivity) else (null to false)
    }
    if (targetRetryAtMs == null) {
      return false
    }

    val delayMs = (targetRetryAtMs - nowMs).coerceAtLeast(MIN_NATIVE_RETRY_DELAY_MS)
    return try {
      val requestBuilder = OneTimeWorkRequestBuilder<SmsSyncBackgroundWorker>()
        .setInitialDelay(delayMs, TimeUnit.MILLISECONDS)
      if (requiresConnectivity) {
        requestBuilder.setConstraints(
          Constraints.Builder()
            .setRequiredNetworkType(NetworkType.CONNECTED)
            .build(),
        )
      }
      WorkManager.getInstance(context.applicationContext).enqueueUniqueWork(
        UNIQUE_NATIVE_RETRY_WORK_NAME,
        ExistingWorkPolicy.APPEND_OR_REPLACE,
        requestBuilder.build(),
      )
      true
    } catch (_: Exception) {
      false
    }
  }

  /**
   * Reconciles native queues, interrupted leases, and scheduled native retries
   * after device reboot (`BOOT_COMPLETED`) or app upgrade (`MY_PACKAGE_REPLACED`).
   */
  fun reconcileRecoveryOnAppWake(
    context: Context,
    nowMs: Long = System.currentTimeMillis(),
  ): Boolean {
    val appCtx = context.applicationContext
    return try {
      val db = NativeIncomingSmsQueueDb.getInstance(appCtx)
      db.reclaimStaleLeases(nowMs)
      val diagnostics = db.getQueueDiagnostics(nowMs)
      if (diagnostics.hasImmediateOfflineWork) {
        if (isMainEngineInForeground()) {
          nudgeMainEngineDrain()
          scheduleRecoveryWatchdog(appCtx)
        } else {
          enqueueBackgroundSyncWork(appCtx)
        }
      } else if (diagnostics.hasOnlyNetworkGatedRunnableWork) {
        if (isMainEngineInForeground()) {
          nudgeMainEngineDrain()
          scheduleRecoveryWatchdog(appCtx)
        } else {
          scheduleNativeQueueRetryWork(
            context = appCtx,
            earliestRetryAtMs = nowMs + MIN_NATIVE_RETRY_DELAY_MS,
            nowMs = nowMs,
            requiresConnectivity = true,
          )
        }
      } else if (diagnostics.earliestQueuedRetryAtMs != null) {
        scheduleNativeQueueRetryWork(
          context = appCtx,
          earliestRetryAtMs = diagnostics.earliestQueuedRetryAtMs,
          nowMs = nowMs,
          requiresConnectivity = diagnostics.earliestRetryRequiresConnectivity,
        )
      }
      true
    } catch (_: Exception) {
      false
    }
  }

  /** Resolves pending `POST_NOTIFICATIONS` permission requests from [MainActivity]. */
  fun onRequestPermissionsResult(
    requestCode: Int,
    grantResults: IntArray,
  ): Boolean {
    if (requestCode != REQUEST_POST_NOTIFICATIONS) {
      return false
    }
    val result: MethodChannel.Result?
    val context: Context?
    synchronized(lock) {
      result = pendingPermissionResult
      pendingPermissionResult = null
      context = appContext
    }
    if (result == null) {
      return true
    }
    val granted = grantResults.isNotEmpty() &&
      grantResults[0] == PackageManager.PERMISSION_GRANTED
    val enabled = granted && (context?.let {
      ensureNotificationChannels(it)
      areAppNotificationsEnabled(it)
    } ?: true)
    result.success(enabled)
    return true
  }

  fun notificationIdFor(transactionId: String): Int {
    val positive = transactionId.hashCode() and 0x7fffffff
    return if (positive == 0) 1 else positive
  }

  /**
   * Computes a collision-resistant per-action `requestCode` alongside unique
   * `dhare://sms/action/<slug>/<encodedId>` URI data.
   */
  @VisibleForTesting
  internal fun uniqueRequestCode(actionSlug: String, transactionId: String): Int {
    val positive = "$actionSlug:${transactionId.trim()}".hashCode() and 0x7fffffff
    return if (positive == 0) 1 else positive
  }

  @VisibleForTesting
  internal fun buildActionUri(actionSlug: String, transactionId: String): Uri {
    return Uri.parse("dhare://sms/action/$actionSlug/${Uri.encode(transactionId.trim())}")
  }

  @VisibleForTesting
  internal fun createDetectedReviewIntent(
    context: Context,
    transactionId: String,
    notificationId: Int,
    transactionJson: String?,
  ): Intent {
    return Intent(context, MainActivity::class.java).apply {
      action = ACTION_REVIEW_TRANSACTION
      data = buildActionUri("review", transactionId)
      addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
      putExtra(EXTRA_TRANSACTION_ID, transactionId)
      putExtra(EXTRA_NOTIFICATION_ID, notificationId)
      if (transactionJson != null) {
        putExtra(EXTRA_TRANSACTION_JSON, transactionJson)
      }
    }
  }

  @VisibleForTesting
  internal fun createAcceptIntent(
    context: Context,
    transactionId: String,
    notificationId: Int,
  ): Intent {
    return Intent(context, TransactionNotificationActionReceiver::class.java).apply {
      action = ACTION_ACCEPT_TRANSACTION
      data = buildActionUri("accept", transactionId)
      putExtra(EXTRA_TRANSACTION_ID, transactionId)
      putExtra(EXTRA_NOTIFICATION_ID, notificationId)
    }
  }

  @VisibleForTesting
  internal fun createDismissIntent(
    context: Context,
    transactionId: String,
    notificationId: Int,
  ): Intent {
    return Intent(context, TransactionNotificationActionReceiver::class.java).apply {
      action = ACTION_DISMISS_TRANSACTION
      data = buildActionUri("dismiss", transactionId)
      putExtra(EXTRA_TRANSACTION_ID, transactionId)
      putExtra(EXTRA_NOTIFICATION_ID, notificationId)
    }
  }

  @VisibleForTesting
  internal fun createViewDetailsIntent(
    context: Context,
    confirmedTxId: String,
    notificationId: Int,
  ): Intent {
    return Intent(context, MainActivity::class.java).apply {
      action = ACTION_VIEW_TRANSACTION_DETAILS
      data = buildActionUri("view", confirmedTxId)
      addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
      putExtra(EXTRA_TRANSACTION_ID, confirmedTxId)
      putExtra(EXTRA_NOTIFICATION_ID, notificationId)
    }
  }

  override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
    handleMethodCall(call, result, EngineScope.ANY_ATTACHED)
  }

  private fun handleMethodCall(
    call: MethodCall,
    rawResult: MethodChannel.Result,
    scope: EngineScope,
    expectedMainGeneration: Long? = null,
    expectedHeadlessGeneration: Long? = null,
  ) {
    val result = OnceMethodResult(rawResult)
    val captured = synchronized(lock) {
      val ctx = appContext ?: return@synchronized null
      val scopeAttached = when (scope) {
        EngineScope.MAIN ->
          mainEngineAttached &&
            (expectedMainGeneration == null || mainEngineGeneration == expectedMainGeneration)
        EngineScope.HEADLESS ->
          headlessMethodChannel != null &&
            (expectedHeadlessGeneration == null || headlessEngineGeneration == expectedHeadlessGeneration)
        EngineScope.ANY_ATTACHED -> mainEngineAttached || headlessMethodChannel != null
      }
      if (!scopeAttached) {
        return@synchronized null
      }
      ctx to EngineCallToken(
        scope = scope,
        mainGeneration = mainEngineGeneration,
        headlessGeneration = headlessEngineGeneration,
        hadMain = mainEngineAttached,
        hadHeadless = headlessMethodChannel != null,
      )
    }
    if (captured == null) {
      result.error("UNAVAILABLE", "Android context is not attached.", null)
      return
    }
    val (context, token) = captured

    when (call.method) {
      METHOD_IS_ACCESS_ENABLED -> {
        result.success(isNotificationAccessEnabled(context))
      }
      METHOD_OPEN_SETTINGS -> {
        result.success(openNotificationAccessSettings(context))
      }
      METHOD_ARE_APP_NOTIFICATIONS_ENABLED -> {
        result.success(areAppNotificationsEnabled(context))
      }
      METHOD_REQUEST_APP_NOTIFICATIONS_PERMISSION -> {
        requestAppNotificationsPermission(context, result)
      }
      METHOD_SHOW_CONFIRMATION_NOTIFICATION -> {
        @Suppress("UNCHECKED_CAST")
        val args = call.arguments as? Map<String, Any?>
        if (args == null) {
          result.error("INVALID_ARGS", "Transaction payload map is required.", null)
          return
        }
        result.success(showDetectedNotification(context, args))
      }
      METHOD_SHOW_ADDED_NOTIFICATION -> {
        @Suppress("UNCHECKED_CAST")
        val args = call.arguments as? Map<String, Any?>
        if (args == null) {
          result.error("INVALID_ARGS", "Transaction payload map is required.", null)
          return
        }
        result.success(showAddedNotification(context, args))
      }
      METHOD_SHOW_DUPLICATE_NOTIFICATION -> {
        @Suppress("UNCHECKED_CAST")
        val args = call.arguments as? Map<String, Any?>
        if (args == null) {
          result.error("INVALID_ARGS", "Transaction payload map is required.", null)
          return
        }
        result.success(showDuplicateNotification(context, args))
      }
      METHOD_SHOW_UNSUPPORTED_FORMAT_NOTIFICATION -> {
        @Suppress("UNCHECKED_CAST")
        val args = call.arguments as? Map<String, Any?>
        if (args == null) {
          result.error("INVALID_ARGS", "Notification payload map is required.", null)
          return
        }
        result.success(showUnsupportedFormatNotification(context, args))
      }
      METHOD_DISMISS_CONFIRMATION_NOTIFICATION -> {
        val transactionId = call.argument<String>("transactionId")?.trim().orEmpty()
        val explicitNotificationId = call.argument<Int>("notificationId")
        val manager =
          context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
        if (explicitNotificationId != null) {
          manager?.cancel(explicitNotificationId)
        } else if (transactionId.isNotEmpty()) {
          manager?.cancel(notificationIdFor(transactionId))
          manager?.cancel(notificationIdFor("added:$transactionId"))
          manager?.cancel(notificationIdFor("duplicate:$transactionId"))
          manager?.cancel(notificationIdFor("unsupported:$transactionId"))
        }
        result.success(null)
      }
      METHOD_ACQUIRE_SYNC_LEASE -> {
        val engineKind = call.argument<String>("engineKind")
          ?: NativeIncomingSmsQueueDb.ENGINE_MAIN
        val ownerToken = call.argument<String>("ownerToken")?.trim().orEmpty()
        if (ownerToken.isEmpty()) {
          result.error("INVALID_ARGS", "ownerToken is required.", null)
          return
        }
        runDbMethodAsync(context, token, result) { db ->
          db.acquireSyncLease(engineKind, ownerToken)
        }
      }
      METHOD_RENEW_SYNC_LEASE -> {
        val ownerToken = call.argument<String>("ownerToken")?.trim().orEmpty()
        if (ownerToken.isEmpty()) {
          result.success(false)
          return
        }
        runDbMethodAsync(context, token, result) { db ->
          db.renewSyncLease(ownerToken)
        }
      }
      METHOD_RELEASE_SYNC_LEASE -> {
        val ownerToken = call.argument<String>("ownerToken")?.trim().orEmpty()
        if (ownerToken.isEmpty()) {
          result.success(false)
          return
        }
        runDbMethodAsync(context, token, result) { db ->
          db.releaseSyncLease(ownerToken)
        }
      }
      METHOD_RECLAIM_STALE_LEASES -> {
        runDbMethodAsync(context, token, result) { db ->
          db.reclaimStaleLeases()
        }
      }
      METHOD_CLAIM_NEXT_INCOMING_BATCH -> {
        val ownerToken = call.argument<String>("ownerToken")?.trim().orEmpty()
        val limit = call.argument<Int>("limit") ?: 20
        if (ownerToken.isEmpty()) {
          result.error("INVALID_ARGS", "ownerToken is required.", null)
          return
        }
        runDbMethodAsync(context, token, result) { db ->
          db.claimNextIncomingBatch(ownerToken, limit)
        }
      }
      METHOD_ACK_INCOMING_NOTIFICATION -> {
        val queueId = (call.argument<Number>("queueId"))?.toLong()
        val ownerToken = call.argument<String>("ownerToken")?.trim().orEmpty()
        if (queueId == null || ownerToken.isEmpty()) {
          result.error("INVALID_ARGS", "queueId and ownerToken are required.", null)
          return
        }
        runDbMethodAsync(context, token, result) { db ->
          val acked = db.ackIncomingNotification(queueId, ownerToken)
          cancelRecoveryWatchdogIfIdle(context)
          acked
        }
      }
      METHOD_REJECT_INCOMING_NOTIFICATION -> {
        val queueId = (call.argument<Number>("queueId"))?.toLong()
        val ownerToken = call.argument<String>("ownerToken")?.trim().orEmpty()
        val rejectionReason = call.argument<String>("rejectionReason")?.trim().orEmpty()
        val detectedBankFormat = call.argument<String>("detectedBankFormat")?.trim()
        if (queueId == null || ownerToken.isEmpty() || rejectionReason.isEmpty()) {
          result.error(
            "INVALID_ARGS",
            "queueId, ownerToken, and rejectionReason are required.",
            null,
          )
          return
        }
        runDbMethodAsync(context, token, result) { db ->
          val rejected = db.rejectIncomingNotification(
            id = queueId,
            ownerToken = ownerToken,
            rejectionReason = rejectionReason,
            detectedBankFormat = detectedBankFormat,
          )
          cancelRecoveryWatchdogIfIdle(context)
          rejected
        }
      }
      METHOD_FAIL_INCOMING_NOTIFICATION -> {
        val queueId = (call.argument<Number>("queueId"))?.toLong()
        val ownerToken = call.argument<String>("ownerToken")?.trim().orEmpty()
        val error = call.argument<String>("error") ?: "Processing failed"
        val requiresConnectivity = call.argument<Boolean>("requiresConnectivity") ?: false
        if (queueId == null || ownerToken.isEmpty()) {
          result.error("INVALID_ARGS", "queueId and ownerToken are required.", null)
          return
        }
        runDbMethodAsync(context, token, result) { db ->
          val recorded = db.failIncomingNotification(
            id = queueId,
            ownerToken = ownerToken,
            error = error,
            requiresConnectivity = requiresConnectivity,
          )
          if (recorded) {
            val diag = db.getQueueDiagnostics()
            scheduleNativeQueueRetryWork(
              context = context,
              earliestRetryAtMs = diag.earliestQueuedRetryAtMs,
              requiresConnectivity = diag.earliestRetryRequiresConnectivity,
            )
          }
          recorded
        }
      }
      METHOD_CLAIM_NEXT_NATIVE_ACTIONS -> {
        val ownerToken = call.argument<String>("ownerToken")?.trim().orEmpty()
        val limit = call.argument<Int>("limit") ?: 20
        if (ownerToken.isEmpty()) {
          result.error("INVALID_ARGS", "ownerToken is required.", null)
          return
        }
        runDbMethodAsync(context, token, result) { db ->
          db.claimNextNativeActions(ownerToken, limit)
        }
      }
      METHOD_ACK_NATIVE_ACTION -> {
        val pendingTxId = call.argument<String>("pendingTxId")?.trim().orEmpty()
        val ownerToken = call.argument<String>("ownerToken")?.trim().orEmpty()
        val cancelNotification = call.argument<Boolean>("cancelNotification") ?: true
        if (pendingTxId.isEmpty() || ownerToken.isEmpty()) {
          result.error(
            "INVALID_ARGS",
            "pendingTxId and ownerToken are required.",
            null,
          )
          return
        }
        runDbMethodAsync(
          context = context,
          token = token,
          result = result,
          onMainBeforeReply = { notificationId ->
            if (notificationId != null && cancelNotification) {
              try {
                val manager =
                  context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
                manager?.cancel(notificationId)
              } catch (_: Exception) {
                // Non-fatal if OS/notification shadow is shutting down.
              }
            }
          },
          mapResult = { notificationId -> notificationId != null },
        ) { db ->
          val notificationId = db.ackNativeAction(pendingTxId, ownerToken)
          cancelRecoveryWatchdogIfIdle(context)
          notificationId
        }
      }
      METHOD_FAIL_NATIVE_ACTION -> {
        val pendingTxId = call.argument<String>("pendingTxId")?.trim().orEmpty()
        val ownerToken = call.argument<String>("ownerToken")?.trim().orEmpty()
        val error = call.argument<String>("error") ?: "Action failed"
        if (pendingTxId.isEmpty() || ownerToken.isEmpty()) {
          result.error(
            "INVALID_ARGS",
            "pendingTxId and ownerToken are required.",
            null,
          )
          return
        }
        runDbMethodAsync(context, token, result) { db ->
          val recorded = db.failNativeAction(pendingTxId, ownerToken, error)
          if (recorded) {
            val diag = db.getQueueDiagnostics()
            scheduleNativeQueueRetryWork(
              context = context,
              earliestRetryAtMs = diag.earliestQueuedRetryAtMs,
              requiresConnectivity = diag.earliestRetryRequiresConnectivity,
            )
          }
          recorded
        }
      }
      METHOD_GET_QUEUE_DIAGNOSTICS -> {
        runDbMethodAsync(context, token, result) { db ->
          db.getQueueDiagnostics().toMap()
        }
      }
      METHOD_RETRY_FAILED_QUEUE_ITEMS -> {
        runDbMethodAsync(context, token, result) { db ->
          val resetCount = db.retryFailedQueueItems()
          if (resetCount > 0) {
            if (isMainEngineAttached()) {
              scheduleRecoveryWatchdog(context)
            } else {
              enqueueBackgroundSyncWork(context)
            }
          }
          resetCount
        }
      }
      METHOD_RETRY_REJECTED_QUEUE_ITEMS -> {
        val queueId = (call.argument<Number>("queueId"))?.toLong()
        runDbMethodAsync(context, token, result) { db ->
          val resetCount = db.retryRejectedQueueItems(queueId = queueId)
          if (resetCount > 0) {
            if (isMainEngineAttached()) {
              scheduleRecoveryWatchdog(context)
            } else {
              enqueueBackgroundSyncWork(context)
            }
          }
          resetCount
        }
      }
      METHOD_DISMISS_REJECTED_QUEUE_ITEM -> {
        val queueId = (call.argument<Number>("queueId"))?.toLong()
        if (queueId == null) {
          result.error("INVALID_ARGS", "queueId is required.", null)
          return
        }
        runDbMethodAsync(context, token, result) { db ->
          db.dismissRejectedQueueItem(queueId)
        }
      }
      METHOD_CLEANUP_EXPIRED_FAILED_QUEUE_ITEMS -> {
        val requestedTtlMs = call.argument<Number>("failedTtlMs")?.toLong()
        val effectiveTtlMs = requestedTtlMs
          ?.coerceIn(0L, NativeIncomingSmsQueueDb.FAILED_ITEM_RETENTION_TTL_MS)
          ?: NativeIncomingSmsQueueDb.FAILED_ITEM_RETENTION_TTL_MS
        runDbMethodAsync(context, token, result) { db ->
          db.cleanupExpiredFailedItems(failedTtlMs = effectiveTtlMs)
        }
      }
      METHOD_CONSUME_PENDING_NAVIGATION_INTENT -> {
        val nextIntent = synchronized(lock) {
          val value = pendingNavigationIntent
          pendingNavigationIntent = null
          if (value != null) {
            navigationIntentGeneration += 1
            removeNavigationActionsLocked()
          }
          value
        }
        result.success(nextIntent)
      }
      METHOD_GET_OBSERVED_SENDER_HEADERS -> {
        if (!isSenderDiagnosticsEnabled(context)) {
          result.success(emptyList<Map<String, Any?>>())
        } else {
          val snapshot = synchronized(lock) {
            observedSenderHeaders.toList()
          }
          result.success(snapshot)
        }
      }
      else -> result.notImplemented()
    }
  }

  private fun isEngineTokenValidLocked(token: EngineCallToken): Boolean {
    if (appContext == null) {
      return false
    }
    return when (token.scope) {
      EngineScope.MAIN ->
        mainEngineAttached && mainEngineGeneration == token.mainGeneration
      EngineScope.HEADLESS ->
        headlessMethodChannel != null && headlessEngineGeneration == token.headlessGeneration
      EngineScope.ANY_ATTACHED ->
        (token.hadMain && mainEngineAttached && mainEngineGeneration == token.mainGeneration) ||
          (token.hadHeadless && headlessMethodChannel != null && headlessEngineGeneration == token.headlessGeneration)
    }
  }

  private fun getOrCreateDbExecutorLocked(): ExecutorService {
    val existing = dbExecutor
    if (existing != null && !existing.isShutdown && !existing.isTerminated) {
      return existing
    }
    return Executors.newSingleThreadExecutor { runnable ->
      Thread(runnable, "dhare-sms-queue-db").apply {
        isDaemon = true
      }
    }.also { created ->
      dbExecutor = created
    }
  }

  private fun <T> runDbMethodAsync(
    context: Context,
    token: EngineCallToken,
    result: OnceMethodResult,
    onMainBeforeReply: ((T) -> Unit)? = null,
    mapResult: (T) -> Any? = { it },
    work: (NativeIncomingSmsQueueDb) -> T,
  ) {
    val runnable = Runnable {
      lastDbOperationThread = Thread.currentThread()
      try {
        val db = NativeIncomingSmsQueueDb.getInstance(context)
        val value = work(db)
        mainHandler.post {
          onMainBeforeReply?.invoke(value)
          val canReply = synchronized(lock) { isEngineTokenValidLocked(token) }
          if (canReply) {
            result.success(mapResult(value))
          }
        }
      } catch (e: Exception) {
        mainHandler.post {
          val canReply = synchronized(lock) { isEngineTokenValidLocked(token) }
          if (canReply) {
            val errorCode = if (e is IllegalArgumentException) {
              "INVALID_ARGS"
            } else {
              "DB_ERROR"
            }
            result.error(
              errorCode,
              e.message ?: "Native SMS queue database operation failed.",
              null,
            )
          }
        }
      }
    }

    val submitted = synchronized(lock) {
      if (!isEngineTokenValidLocked(token)) {
        false
      } else {
        try {
          getOrCreateDbExecutorLocked().execute(runnable)
          true
        } catch (_: RejectedExecutionException) {
          false
        }
      }
    }
    if (!submitted) {
      result.error("UNAVAILABLE", "Android context is not attached.", null)
    }
  }

  @VisibleForTesting
  internal fun enqueueDbBlockerForTesting(gate: CountDownLatch): CountDownLatch {
    val started = CountDownLatch(1)
    synchronized(lock) {
      getOrCreateDbExecutorLocked().execute {
        started.countDown()
        gate.await(10, TimeUnit.SECONDS)
      }
    }
    return started
  }

  @VisibleForTesting
  internal fun awaitDbExecutorForTesting(timeoutMs: Long = 5_000L) {
    val activeExecutor = synchronized(lock) { dbExecutor } ?: return
    if (activeExecutor.isShutdown) {
      return
    }
    val barrier = CountDownLatch(1)
    try {
      activeExecutor.execute { barrier.countDown() }
      barrier.await(timeoutMs, TimeUnit.MILLISECONDS)
    } catch (_: RejectedExecutionException) {
      // Executor unavailable.
    }
  }

  private fun dispatchIncomingToMainSink(payload: Map<String, Any?>) {
    synchronized(lock) {
      if (eventSink == null) {
        pendingQueue.addLast(payload)
        while (pendingQueue.size > MAX_MEMORY_QUEUE_SIZE) {
          pendingQueue.removeFirst()
        }
        return
      }
    }

    mainHandler.post {
      val sink: EventChannel.EventSink?
      synchronized(lock) {
        sink = eventSink
        if (sink == null) {
          pendingQueue.addLast(payload)
          while (pendingQueue.size > MAX_MEMORY_QUEUE_SIZE) {
            pendingQueue.removeFirst()
          }
        }
      }
      sink?.success(payload)
    }
  }

  private fun enqueueAction(actionPayload: Map<String, Any?>) {
    synchronized(lock) {
      if (actionEventSink == null) {
        pendingActionQueue.addLast(actionPayload)
        while (pendingActionQueue.size > MAX_MEMORY_QUEUE_SIZE) {
          pendingActionQueue.removeFirst()
        }
        return
      }
    }

    postActionDelivery(actionPayload, navigationGeneration = null)
  }

  private fun postActionDelivery(
    actionPayload: Map<String, Any?>,
    navigationGeneration: Long?,
  ) {
    mainHandler.post {
      synchronized(lock) {
        if (navigationGeneration != null &&
          navigationGeneration != navigationIntentGeneration
        ) {
          return@post
        }
        val sink = actionEventSink
        if (sink != null) {
          try {
            sink.success(actionPayload)
            return@post
          } catch (_: Exception) {
            // Fall back to buffering undelivered action below.
          }
        }
        if (navigationGeneration != null) {
          if (navigationGeneration != navigationIntentGeneration) {
            return@post
          }
          removeNavigationActionsLocked()
          pendingNavigationIntent = actionPayload
        }
        pendingActionQueue.addLast(actionPayload)
        while (pendingActionQueue.size > MAX_MEMORY_QUEUE_SIZE) {
          pendingActionQueue.removeFirst()
        }
      }
    }
  }

  private fun isNavigationAction(payload: Map<String, Any?>): Boolean {
    val action = payload["action"]
    return action == "review" || action == "viewDetails"
  }

  private fun isSameNavigationAction(
    first: Map<String, Any?>,
    second: Map<String, Any?>,
  ): Boolean {
    return first["action"] == second["action"] &&
      first["transactionId"] == second["transactionId"] &&
      first["notificationId"] == second["notificationId"]
  }

  private fun removeNavigationActionsLocked() {
    val iterator = pendingActionQueue.iterator()
    while (iterator.hasNext()) {
      if (isNavigationAction(iterator.next())) {
        iterator.remove()
      }
    }
  }

  private fun isNotificationAccessEnabled(context: Context): Boolean {
    val enabledListeners = Settings.Secure.getString(
      context.contentResolver,
      "enabled_notification_listeners",
    ) ?: return false

    val targetComponent = ComponentName(
      context,
      BankNotificationListenerService::class.java,
    )
    return enabledListeners
      .split(':')
      .mapNotNull { entry -> ComponentName.unflattenFromString(entry) }
      .any { component -> component == targetComponent }
  }

  private fun openNotificationAccessSettings(context: Context): Boolean {
    return try {
      val intent = Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS).apply {
        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
      }
      context.startActivity(intent)
      true
    } catch (_: Exception) {
      false
    }
  }

  private fun areAppNotificationsEnabled(context: Context): Boolean {
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
      val granted = context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
        PackageManager.PERMISSION_GRANTED
      if (!granted) {
        return false
      }
    }
    val manager =
      context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
        ?: return false
    return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
      manager.areNotificationsEnabled()
    } else {
      true
    }
  }

  private fun requestAppNotificationsPermission(
    context: Context,
    result: MethodChannel.Result,
  ) {
    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
      ensureNotificationChannels(context)
      result.success(areAppNotificationsEnabled(context))
      return
    }
    if (context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
      PackageManager.PERMISSION_GRANTED
    ) {
      ensureNotificationChannels(context)
      result.success(areAppNotificationsEnabled(context))
      return
    }

    val activity = synchronized(lock) { activityRef?.get() }
    if (activity == null) {
      result.success(false)
      return
    }

    synchronized(lock) {
      if (pendingPermissionResult != null) {
        result.success(false)
        return
      }
      pendingPermissionResult = result
    }

    activity.requestPermissions(
      arrayOf(Manifest.permission.POST_NOTIFICATIONS),
      REQUEST_POST_NOTIFICATIONS,
    )
  }

  private fun showDetectedNotification(
    context: Context,
    args: Map<String, Any?>,
  ): Boolean {
    if (!areAppNotificationsEnabled(context)) {
      return false
    }

    val transactionId = args["id"]?.toString()?.trim().orEmpty()
    if (transactionId.isEmpty()) {
      return false
    }

    val canAccept = (args["canAccept"] as? Boolean) ?: false
    val title = args["notificationTitle"]?.toString()?.trim().orEmpty()
      .ifEmpty { "Dhare – Transaction Detected" }
    val body = args["notificationBody"]?.toString()?.trim().orEmpty()
      .ifEmpty { "Tap Review Details to inspect and confirm." }
    val transactionJson = serializeTransactionJson(args)

    val manager =
      context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
        ?: return false
    ensureDetectedChannel(manager)

    val notificationId = notificationIdFor(transactionId)
    val pendingFlags = pendingIntentFlags()
    val smallIcon = context.applicationInfo.icon.takeIf { it != 0 }
      ?: android.R.drawable.ic_dialog_info

    val reviewPendingIntent = PendingIntent.getActivity(
      context,
      uniqueRequestCode("review", transactionId),
      createDetectedReviewIntent(context, transactionId, notificationId, transactionJson),
      pendingFlags,
    )
    val dismissPendingIntent = PendingIntent.getBroadcast(
      context,
      uniqueRequestCode("dismiss", transactionId),
      createDismissIntent(context, transactionId, notificationId),
      pendingFlags,
    )
    val acceptPendingIntent = if (canAccept) {
      PendingIntent.getBroadcast(
        context,
        uniqueRequestCode("accept", transactionId),
        createAcceptIntent(context, transactionId, notificationId),
        pendingFlags,
      )
    } else {
      null
    }

    val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
      Notification.Builder(context, CHANNEL_DETECTED_ID)
    } else {
      @Suppress("DEPRECATION")
      Notification.Builder(context)
    }

    builder
      .setSmallIcon(smallIcon)
      .setContentTitle(title)
      .setContentText(body)
      .setStyle(Notification.BigTextStyle().bigText(body))
      .setAutoCancel(false)
      .setContentIntent(reviewPendingIntent)

    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
      if (acceptPendingIntent != null) {
        builder.addAction(
          Notification.Action.Builder(
            null as Icon?,
            "Accept",
            acceptPendingIntent,
          ).build(),
        )
      }
      builder.addAction(
        Notification.Action.Builder(
          null as Icon?,
          "Review Details",
          reviewPendingIntent,
        ).build(),
      )
      builder.addAction(
        Notification.Action.Builder(
          null as Icon?,
          "Dismiss",
          dismissPendingIntent,
        ).build(),
      )
    } else {
      if (acceptPendingIntent != null) {
        @Suppress("DEPRECATION")
        builder.addAction(0, "Accept", acceptPendingIntent)
      }
      @Suppress("DEPRECATION")
      builder.addAction(0, "Review Details", reviewPendingIntent)
      @Suppress("DEPRECATION")
      builder.addAction(0, "Dismiss", dismissPendingIntent)
    }

    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
      @Suppress("DEPRECATION")
      builder.setPriority(Notification.PRIORITY_HIGH)
    }

    return try {
      manager.notify(notificationId, builder.build())
      true
    } catch (_: SecurityException) {
      false
    }
  }

  private fun showAddedNotification(
    context: Context,
    args: Map<String, Any?>,
  ): Boolean {
    if (!areAppNotificationsEnabled(context)) {
      return false
    }

    val confirmedTxId = args["id"]?.toString()?.trim().orEmpty()
    if (confirmedTxId.isEmpty()) {
      return false
    }

    val title = args["notificationTitle"]?.toString()?.trim().orEmpty()
      .ifEmpty { "Dhare – Transaction Added" }
    val body = args["notificationBody"]?.toString()?.trim().orEmpty()
      .ifEmpty { "Tap View Details to inspect this transaction." }

    val manager =
      context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
        ?: return false
    ensureAddedChannel(manager)

    val notificationId = notificationIdFor("added:$confirmedTxId")
    val smallIcon = context.applicationInfo.icon.takeIf { it != 0 }
      ?: android.R.drawable.ic_dialog_info
    val viewDetailsPendingIntent = PendingIntent.getActivity(
      context,
      uniqueRequestCode("view", confirmedTxId),
      createViewDetailsIntent(context, confirmedTxId, notificationId),
      pendingIntentFlags(),
    )

    val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
      Notification.Builder(context, CHANNEL_ADDED_ID)
    } else {
      @Suppress("DEPRECATION")
      Notification.Builder(context)
    }

    builder
      .setSmallIcon(smallIcon)
      .setContentTitle(title)
      .setContentText(body)
      .setStyle(Notification.BigTextStyle().bigText(body))
      .setAutoCancel(false)
      .setContentIntent(viewDetailsPendingIntent)

    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
      builder.addAction(
        Notification.Action.Builder(
          null as Icon?,
          "View Details",
          viewDetailsPendingIntent,
        ).build(),
      )
    } else {
      @Suppress("DEPRECATION")
      builder.addAction(0, "View Details", viewDetailsPendingIntent)
    }

    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
      @Suppress("DEPRECATION")
      builder.setPriority(Notification.PRIORITY_HIGH)
    }

    return try {
      manager.notify(notificationId, builder.build())
      true
    } catch (_: SecurityException) {
      false
    }
  }

  private fun showDuplicateNotification(
    context: Context,
    args: Map<String, Any?>,
  ): Boolean {
    if (!areAppNotificationsEnabled(context)) {
      return false
    }

    val pendingTxId = args["id"]?.toString()?.trim().orEmpty()
    if (pendingTxId.isEmpty()) {
      return false
    }

    val title = args["notificationTitle"]?.toString()?.trim().orEmpty()
      .ifEmpty { "Dhare – Duplicate Transaction Detected" }
    val body = args["notificationBody"]?.toString()?.trim().orEmpty()
      .ifEmpty { "This transaction already exists and was not added again." }

    val manager =
      context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
        ?: return false
    ensureDetectedChannel(manager)

    val notificationId = notificationIdFor("duplicate:$pendingTxId")
    val smallIcon = context.applicationInfo.icon.takeIf { it != 0 }
      ?: android.R.drawable.ic_dialog_info
    val reviewPendingIntent = PendingIntent.getActivity(
      context,
      uniqueRequestCode("dup_review", pendingTxId),
      createDetectedReviewIntent(context, pendingTxId, notificationId, null),
      pendingIntentFlags(),
    )

    val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
      Notification.Builder(context, CHANNEL_DETECTED_ID)
    } else {
      @Suppress("DEPRECATION")
      Notification.Builder(context)
    }

    builder
      .setSmallIcon(smallIcon)
      .setContentTitle(title)
      .setContentText(body)
      .setStyle(Notification.BigTextStyle().bigText(body))
      .setAutoCancel(true)
      .setContentIntent(reviewPendingIntent)

    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
      builder.addAction(
        Notification.Action.Builder(
          null as Icon?,
          "Review Details",
          reviewPendingIntent,
        ).build(),
      )
    } else {
      @Suppress("DEPRECATION")
      builder.addAction(0, "Review Details", reviewPendingIntent)
    }

    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
      @Suppress("DEPRECATION")
      builder.setPriority(Notification.PRIORITY_DEFAULT)
    }

    return try {
      manager.notify(notificationId, builder.build())
      true
    } catch (_: SecurityException) {
      false
    }
  }

  private fun showUnsupportedFormatNotification(
    context: Context,
    args: Map<String, Any?>,
  ): Boolean {
    if (!areAppNotificationsEnabled(context)) {
      return false
    }

    val itemId = args["id"]?.toString()?.trim().orEmpty()
    if (itemId.isEmpty()) {
      return false
    }

    val title = args["notificationTitle"]?.toString()?.trim().orEmpty()
      .ifEmpty { "New SMS Format Needs Review" }
    val body = args["notificationBody"]?.toString()?.trim().orEmpty()
      .ifEmpty {
        "We received a bank SMS in a format Dhare doesn't recognize yet. " +
          "Please review and confirm the format before proceeding."
      }

    val manager =
      context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
        ?: return false
    ensureDetectedChannel(manager)

    val notificationId = notificationIdFor("unsupported:$itemId")
    val smallIcon = context.applicationInfo.icon.takeIf { it != 0 }
      ?: android.R.drawable.ic_dialog_info
    val reviewPendingIntent = PendingIntent.getActivity(
      context,
      uniqueRequestCode("unsupported_review", itemId),
      createDetectedReviewIntent(context, itemId, notificationId, null),
      pendingIntentFlags(),
    )

    val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
      Notification.Builder(context, CHANNEL_DETECTED_ID)
    } else {
      @Suppress("DEPRECATION")
      Notification.Builder(context)
    }

    builder
      .setSmallIcon(smallIcon)
      .setContentTitle(title)
      .setContentText(body)
      .setStyle(Notification.BigTextStyle().bigText(body))
      .setAutoCancel(true)
      .setContentIntent(reviewPendingIntent)

    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
      builder.addAction(
        Notification.Action.Builder(
          null as Icon?,
          "Review Details",
          reviewPendingIntent,
        ).build(),
      )
    } else {
      @Suppress("DEPRECATION")
      builder.addAction(0, "Review Details", reviewPendingIntent)
    }

    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
      @Suppress("DEPRECATION")
      builder.setPriority(Notification.PRIORITY_HIGH)
    }

    return try {
      manager.notify(notificationId, builder.build())
      true
    } catch (_: SecurityException) {
      false
    }
  }

  private fun ensureNotificationChannels(context: Context) {
    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
      return
    }
    val manager =
      context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
        ?: return
    ensureDetectedChannel(manager)
    ensureAddedChannel(manager)
  }

  private fun serializeTransactionJson(args: Map<String, Any?>): String? {
    return try {
      JSONObject(args).toString()
    } catch (_: Exception) {
      null
    }
  }

  private fun pendingIntentFlags(): Int {
    return PendingIntent.FLAG_UPDATE_CURRENT or
      if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
        PendingIntent.FLAG_IMMUTABLE
      } else {
        0
      }
  }

  private fun ensureDetectedChannel(manager: NotificationManager) {
    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
      return
    }
    if (manager.getNotificationChannel(CHANNEL_DETECTED_ID) != null) {
      return
    }
    val channel = NotificationChannel(
      CHANNEL_DETECTED_ID,
      CHANNEL_DETECTED_NAME,
      NotificationManager.IMPORTANCE_HIGH,
    ).apply {
      description = CHANNEL_DETECTED_DESCRIPTION
    }
    manager.createNotificationChannel(channel)
  }

  private fun ensureAddedChannel(manager: NotificationManager) {
    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
      return
    }
    if (manager.getNotificationChannel(LEGACY_CHANNEL_ADDED_ID) != null) {
      manager.deleteNotificationChannel(LEGACY_CHANNEL_ADDED_ID)
    }
    if (manager.getNotificationChannel(CHANNEL_ADDED_ID) != null) {
      return
    }
    val channel = NotificationChannel(
      CHANNEL_ADDED_ID,
      CHANNEL_ADDED_NAME,
      NotificationManager.IMPORTANCE_HIGH,
    ).apply {
      description = CHANNEL_ADDED_DESCRIPTION
    }
    manager.createNotificationChannel(channel)
  }

  private fun parseTransactionJson(rawJson: String?): Map<String, Any?>? {
    if (rawJson.isNullOrBlank()) {
      return null
    }
    return try {
      val json = JSONObject(rawJson)
      val map = mutableMapOf<String, Any?>()
      val keys = json.keys()
      while (keys.hasNext()) {
        val key = keys.next()
        val value = json.opt(key)
        map[key] = if (value == JSONObject.NULL) null else value
      }
      map
    } catch (_: Exception) {
      null
    }
  }
}
