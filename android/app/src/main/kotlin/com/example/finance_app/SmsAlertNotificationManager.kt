package com.example.finance_app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.graphics.drawable.Icon
import android.net.Uri
import android.os.Build
import org.json.JSONObject

/**
 * Manages Android notification channels, [PendingIntent] construction, and
 * privacy-safe user alert rendering for Dhare's SMS parsing pipeline.
 *
 * Extracted from [NotificationListenerBridge] to separate Android notification
 * presentation from platform-channel lifecycle and background queue
 * orchestration while preserving all existing channel IDs, action intents,
 * request codes, and notification IDs.
 */
internal object SmsAlertNotificationManager {

  private const val LEGACY_CHANNEL_ADDED_ID = "dhare_sms_auto_added"
  private const val POSITIVE_INT_MASK = 0x7fffffff
  private const val FALLBACK_POSITIVE_ID = 1

  private const val ACTION_URI_PREFIX = "dhare://sms/action"
  private const val ACTION_SLUG_REVIEW = "review"
  private const val ACTION_SLUG_ACCEPT = "accept"
  private const val ACTION_SLUG_DISMISS = "dismiss"
  private const val ACTION_SLUG_VIEW = "view"
  private const val ACTION_SLUG_DUPLICATE_REVIEW = "dup_review"
  private const val ACTION_SLUG_UNSUPPORTED_REVIEW = "unsupported_review"

  private const val NOTIFICATION_ID_PREFIX_ADDED = "added:"
  private const val NOTIFICATION_ID_PREFIX_DUPLICATE = "duplicate:"
  private const val NOTIFICATION_ID_PREFIX_UNSUPPORTED = "unsupported:"

  private const val ACTION_LABEL_ACCEPT = "Accept"
  private const val ACTION_LABEL_REVIEW_DETAILS = "Review Details"
  private const val ACTION_LABEL_DISMISS = "Dismiss"
  private const val ACTION_LABEL_VIEW_DETAILS = "View Details"

  private const val DEFAULT_DETECTED_TITLE = "Dhare – Transaction Detected"
  private const val DEFAULT_DETECTED_BODY =
    "Tap Review Details to inspect and confirm."
  private const val DEFAULT_ADDED_TITLE = "Dhare – Transaction Added"
  private const val DEFAULT_ADDED_BODY =
    "Tap View Details to inspect this transaction."
  private const val DEFAULT_DUPLICATE_TITLE =
    "Dhare – Duplicate Transaction Detected"
  private const val DEFAULT_DUPLICATE_BODY =
    "This transaction already exists and was not added again."
  private const val DEFAULT_UNSUPPORTED_TITLE = "New SMS Format Needs Review"
  private const val DEFAULT_UNSUPPORTED_BODY =
    "We received a bank SMS in a format Dhare doesn't recognize yet. " +
      "Please review and confirm the format before proceeding."

  private data class NotificationActionSpec(
    val label: String,
    val pendingIntent: PendingIntent,
  )

  fun notificationIdFor(transactionId: String): Int {
    val positive = transactionId.hashCode() and POSITIVE_INT_MASK
    return if (positive == 0) FALLBACK_POSITIVE_ID else positive
  }

  /**
   * Computes a collision-resistant per-action `requestCode` alongside unique
   * `dhare://sms/action/<slug>/<encodedId>` URI data.
   */
  fun uniqueRequestCode(actionSlug: String, transactionId: String): Int {
    val positive =
      "$actionSlug:${transactionId.trim()}".hashCode() and POSITIVE_INT_MASK
    return if (positive == 0) FALLBACK_POSITIVE_ID else positive
  }

  fun buildActionUri(actionSlug: String, transactionId: String): Uri {
    return Uri.parse(
      "$ACTION_URI_PREFIX/$actionSlug/${Uri.encode(transactionId.trim())}",
    )
  }

  fun createDetectedReviewIntent(
    context: Context,
    transactionId: String,
    notificationId: Int,
    transactionJson: String?,
  ): Intent {
    return Intent(context, MainActivity::class.java).apply {
      action = NotificationListenerBridge.ACTION_REVIEW_TRANSACTION
      data = buildActionUri(ACTION_SLUG_REVIEW, transactionId)
      addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
      putExtra(NotificationListenerBridge.EXTRA_TRANSACTION_ID, transactionId)
      putExtra(NotificationListenerBridge.EXTRA_NOTIFICATION_ID, notificationId)
      if (transactionJson != null) {
        putExtra(NotificationListenerBridge.EXTRA_TRANSACTION_JSON, transactionJson)
      }
    }
  }

  fun createAcceptIntent(
    context: Context,
    transactionId: String,
    notificationId: Int,
  ): Intent {
    return Intent(context, TransactionNotificationActionReceiver::class.java).apply {
      action = NotificationListenerBridge.ACTION_ACCEPT_TRANSACTION
      data = buildActionUri(ACTION_SLUG_ACCEPT, transactionId)
      putExtra(NotificationListenerBridge.EXTRA_TRANSACTION_ID, transactionId)
      putExtra(NotificationListenerBridge.EXTRA_NOTIFICATION_ID, notificationId)
    }
  }

  fun createDismissIntent(
    context: Context,
    transactionId: String,
    notificationId: Int,
  ): Intent {
    return Intent(context, TransactionNotificationActionReceiver::class.java).apply {
      action = NotificationListenerBridge.ACTION_DISMISS_TRANSACTION
      data = buildActionUri(ACTION_SLUG_DISMISS, transactionId)
      putExtra(NotificationListenerBridge.EXTRA_TRANSACTION_ID, transactionId)
      putExtra(NotificationListenerBridge.EXTRA_NOTIFICATION_ID, notificationId)
    }
  }

  fun createViewDetailsIntent(
    context: Context,
    confirmedTxId: String,
    notificationId: Int,
  ): Intent {
    return Intent(context, MainActivity::class.java).apply {
      action = NotificationListenerBridge.ACTION_VIEW_TRANSACTION_DETAILS
      data = buildActionUri(ACTION_SLUG_VIEW, confirmedTxId)
      addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
      putExtra(NotificationListenerBridge.EXTRA_TRANSACTION_ID, confirmedTxId)
      putExtra(NotificationListenerBridge.EXTRA_NOTIFICATION_ID, notificationId)
    }
  }

  fun showDetectedNotification(
    context: Context,
    args: Map<String, Any?>,
    notificationsEnabled: Boolean,
  ): Boolean {
    if (!notificationsEnabled) {
      return false
    }
    val transactionId = args["id"]?.toString()?.trim().orEmpty()
    if (transactionId.isEmpty()) {
      return false
    }

    val canAccept = (args["canAccept"] as? Boolean) ?: false
    val title = extractOrDefault(args, "notificationTitle", DEFAULT_DETECTED_TITLE)
    val body = extractOrDefault(args, "notificationBody", DEFAULT_DETECTED_BODY)
    val transactionJson = serializeTransactionJson(args)

    val notificationId = notificationIdFor(transactionId)
    val flags = pendingIntentFlags()
    val reviewPendingIntent = PendingIntent.getActivity(
      context,
      uniqueRequestCode(ACTION_SLUG_REVIEW, transactionId),
      createDetectedReviewIntent(context, transactionId, notificationId, transactionJson),
      flags,
    )
    val dismissPendingIntent = PendingIntent.getBroadcast(
      context,
      uniqueRequestCode(ACTION_SLUG_DISMISS, transactionId),
      createDismissIntent(context, transactionId, notificationId),
      flags,
    )
    val actions = buildList {
      if (canAccept) {
        val acceptPendingIntent = PendingIntent.getBroadcast(
          context,
          uniqueRequestCode(ACTION_SLUG_ACCEPT, transactionId),
          createAcceptIntent(context, transactionId, notificationId),
          flags,
        )
        add(NotificationActionSpec(ACTION_LABEL_ACCEPT, acceptPendingIntent))
      }
      add(NotificationActionSpec(ACTION_LABEL_REVIEW_DETAILS, reviewPendingIntent))
      add(NotificationActionSpec(ACTION_LABEL_DISMISS, dismissPendingIntent))
    }

    return buildAndPostNotification(
      context = context,
      channelId = NotificationListenerBridge.CHANNEL_DETECTED_ID,
      ensureChannel = ::ensureDetectedChannel,
      notificationId = notificationId,
      title = title,
      body = body,
      contentIntent = reviewPendingIntent,
      autoCancel = false,
      legacyPriority = @Suppress("DEPRECATION") Notification.PRIORITY_HIGH,
      actions = actions,
    )
  }

  fun showAddedNotification(
    context: Context,
    args: Map<String, Any?>,
    notificationsEnabled: Boolean,
  ): Boolean {
    if (!notificationsEnabled) {
      return false
    }
    val confirmedTxId = args["id"]?.toString()?.trim().orEmpty()
    if (confirmedTxId.isEmpty()) {
      return false
    }

    val title = extractOrDefault(args, "notificationTitle", DEFAULT_ADDED_TITLE)
    val body = extractOrDefault(args, "notificationBody", DEFAULT_ADDED_BODY)
    val notificationId = notificationIdFor("$NOTIFICATION_ID_PREFIX_ADDED$confirmedTxId")
    val viewDetailsPendingIntent = PendingIntent.getActivity(
      context,
      uniqueRequestCode(ACTION_SLUG_VIEW, confirmedTxId),
      createViewDetailsIntent(context, confirmedTxId, notificationId),
      pendingIntentFlags(),
    )

    return buildAndPostNotification(
      context = context,
      channelId = NotificationListenerBridge.CHANNEL_ADDED_ID,
      ensureChannel = ::ensureAddedChannel,
      notificationId = notificationId,
      title = title,
      body = body,
      contentIntent = viewDetailsPendingIntent,
      autoCancel = false,
      legacyPriority = @Suppress("DEPRECATION") Notification.PRIORITY_HIGH,
      actions = listOf(
        NotificationActionSpec(ACTION_LABEL_VIEW_DETAILS, viewDetailsPendingIntent),
      ),
    )
  }

  fun showDuplicateNotification(
    context: Context,
    args: Map<String, Any?>,
    notificationsEnabled: Boolean,
  ): Boolean {
    if (!notificationsEnabled) {
      return false
    }
    val pendingTxId = args["id"]?.toString()?.trim().orEmpty()
    if (pendingTxId.isEmpty()) {
      return false
    }

    val title = extractOrDefault(args, "notificationTitle", DEFAULT_DUPLICATE_TITLE)
    val body = extractOrDefault(args, "notificationBody", DEFAULT_DUPLICATE_BODY)
    val notificationId =
      notificationIdFor("$NOTIFICATION_ID_PREFIX_DUPLICATE$pendingTxId")
    val reviewPendingIntent = PendingIntent.getActivity(
      context,
      uniqueRequestCode(ACTION_SLUG_DUPLICATE_REVIEW, pendingTxId),
      createDetectedReviewIntent(context, pendingTxId, notificationId, null),
      pendingIntentFlags(),
    )

    return buildAndPostNotification(
      context = context,
      channelId = NotificationListenerBridge.CHANNEL_DETECTED_ID,
      ensureChannel = ::ensureDetectedChannel,
      notificationId = notificationId,
      title = title,
      body = body,
      contentIntent = reviewPendingIntent,
      autoCancel = true,
      legacyPriority = @Suppress("DEPRECATION") Notification.PRIORITY_DEFAULT,
      actions = listOf(
        NotificationActionSpec(ACTION_LABEL_REVIEW_DETAILS, reviewPendingIntent),
      ),
    )
  }

  fun showUnsupportedFormatNotification(
    context: Context,
    args: Map<String, Any?>,
    notificationsEnabled: Boolean,
  ): Boolean {
    if (!notificationsEnabled) {
      return false
    }
    val itemId = args["id"]?.toString()?.trim().orEmpty()
    if (itemId.isEmpty()) {
      return false
    }

    val title = extractOrDefault(args, "notificationTitle", DEFAULT_UNSUPPORTED_TITLE)
    val body = extractOrDefault(args, "notificationBody", DEFAULT_UNSUPPORTED_BODY)
    val notificationId =
      notificationIdFor("$NOTIFICATION_ID_PREFIX_UNSUPPORTED$itemId")
    val reviewPendingIntent = PendingIntent.getActivity(
      context,
      uniqueRequestCode(ACTION_SLUG_UNSUPPORTED_REVIEW, itemId),
      createDetectedReviewIntent(context, itemId, notificationId, null),
      pendingIntentFlags(),
    )

    return buildAndPostNotification(
      context = context,
      channelId = NotificationListenerBridge.CHANNEL_DETECTED_ID,
      ensureChannel = ::ensureDetectedChannel,
      notificationId = notificationId,
      title = title,
      body = body,
      contentIntent = reviewPendingIntent,
      autoCancel = true,
      legacyPriority = @Suppress("DEPRECATION") Notification.PRIORITY_HIGH,
      actions = listOf(
        NotificationActionSpec(ACTION_LABEL_REVIEW_DETAILS, reviewPendingIntent),
      ),
    )
  }

  fun ensureNotificationChannels(context: Context) {
    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
      return
    }
    val manager =
      context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
        ?: return
    ensureDetectedChannel(manager)
    ensureAddedChannel(manager)
  }

  fun parseTransactionJson(rawJson: String?): Map<String, Any?>? {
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

  private fun buildAndPostNotification(
    context: Context,
    channelId: String,
    ensureChannel: (NotificationManager) -> Unit,
    notificationId: Int,
    title: String,
    body: String,
    contentIntent: PendingIntent,
    autoCancel: Boolean,
    legacyPriority: Int,
    actions: List<NotificationActionSpec>,
  ): Boolean {
    val manager =
      context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
        ?: return false
    ensureChannel(manager)

    val smallIcon = context.applicationInfo.icon.takeIf { it != 0 }
      ?: android.R.drawable.ic_dialog_info

    val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
      Notification.Builder(context, channelId)
    } else {
      @Suppress("DEPRECATION")
      Notification.Builder(context)
    }

    builder
      .setSmallIcon(smallIcon)
      .setContentTitle(title)
      .setContentText(body)
      .setStyle(Notification.BigTextStyle().bigText(body))
      .setAutoCancel(autoCancel)
      .setContentIntent(contentIntent)

    for (action in actions) {
      addActionCompat(builder, action.label, action.pendingIntent)
    }

    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
      @Suppress("DEPRECATION")
      builder.setPriority(legacyPriority)
    }

    return try {
      manager.notify(notificationId, builder.build())
      true
    } catch (_: SecurityException) {
      false
    }
  }

  private fun addActionCompat(
    builder: Notification.Builder,
    label: String,
    pendingIntent: PendingIntent,
  ) {
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
      builder.addAction(
        Notification.Action.Builder(
          null as Icon?,
          label,
          pendingIntent,
        ).build(),
      )
    } else {
      @Suppress("DEPRECATION")
      builder.addAction(0, label, pendingIntent)
    }
  }

  private fun extractOrDefault(
    args: Map<String, Any?>,
    key: String,
    fallback: String,
  ): String {
    return args[key]?.toString()?.trim().orEmpty().ifEmpty { fallback }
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
    if (manager.getNotificationChannel(NotificationListenerBridge.CHANNEL_DETECTED_ID) != null) {
      return
    }
    val channel = NotificationChannel(
      NotificationListenerBridge.CHANNEL_DETECTED_ID,
      NotificationListenerBridge.CHANNEL_DETECTED_NAME,
      NotificationManager.IMPORTANCE_HIGH,
    ).apply {
      description = NotificationListenerBridge.CHANNEL_DETECTED_DESCRIPTION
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
    if (manager.getNotificationChannel(NotificationListenerBridge.CHANNEL_ADDED_ID) != null) {
      return
    }
    val channel = NotificationChannel(
      NotificationListenerBridge.CHANNEL_ADDED_ID,
      NotificationListenerBridge.CHANNEL_ADDED_NAME,
      NotificationManager.IMPORTANCE_HIGH,
    ).apply {
      description = NotificationListenerBridge.CHANNEL_ADDED_DESCRIPTION
    }
    manager.createNotificationChannel(channel)
  }
}
