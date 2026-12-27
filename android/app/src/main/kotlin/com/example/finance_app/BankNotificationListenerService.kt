package com.example.finance_app

import androidx.annotation.VisibleForTesting
import android.annotation.TargetApi
import android.app.Notification
import android.app.Person
import android.os.Build
import android.os.Bundle
import android.provider.Telephony
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification

/**
 * Listens for status bar notifications posted by the device's default SMS app
 * and forwards non-empty message payloads into [NotificationListenerBridge].
 */
class BankNotificationListenerService : NotificationListenerService() {
  override fun onNotificationPosted(sbn: StatusBarNotification?) {
    if (sbn == null) {
      return
    }
    if (sbn.packageName == packageName) {
      return
    }

    val notification = sbn.notification ?: return
    val flags = notification.flags
    if ((flags and Notification.FLAG_ONGOING_EVENT) != 0) {
      return
    }
    if ((flags and Notification.FLAG_GROUP_SUMMARY) != 0) {
      return
    }

    if (!isDefaultSmsApp(sbn.packageName)) {
      return
    }

    val payloads = extractPayloads(sbn, notification)
    for (payload in payloads) {
      NotificationListenerBridge.onIncomingNotificationCaptured(
        applicationContext,
        payload,
      )
    }
  }

  private fun isDefaultSmsApp(senderPackage: String?): Boolean {
    if (senderPackage.isNullOrBlank()) {
      return false
    }
    val defaultSmsPackage = Telephony.Sms.getDefaultSmsPackage(applicationContext)
    return !defaultSmsPackage.isNullOrBlank() && senderPackage == defaultSmsPackage
  }

  @VisibleForTesting
  internal fun extractPayloads(
    sbn: StatusBarNotification,
    notification: Notification,
  ): List<Map<String, Any?>> {
    val extras = notification.extras ?: Bundle.EMPTY
    val fallbackTitle =
      extras.getCharSequence(Notification.EXTRA_TITLE)?.toString()?.trim().orEmpty()
    val notificationChannelId = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
      notification.channelId?.trim()?.takeIf { it.isNotEmpty() }
    } else {
      null
    }
    val notificationCategory = notification.category?.trim()?.takeIf { it.isNotEmpty() }

    val bundledMessages = extractMessagingStylePayloads(
      sbn = sbn,
      extras = extras,
      fallbackTitle = fallbackTitle,
    )
    if (bundledMessages.isNotEmpty()) {
      return bundledMessages.map { payload ->
        payload.toMutableMap().apply {
          put("notificationChannelId", notificationChannelId)
          put("notificationCategory", notificationCategory)
        }
      }
    }

    val bigText =
      extras.getCharSequence(Notification.EXTRA_BIG_TEXT)?.toString()?.trim().orEmpty()
    val standardText =
      extras.getCharSequence(Notification.EXTRA_TEXT)?.toString()?.trim().orEmpty()
    val body = if (bigText.isNotEmpty()) bigText else standardText
    if (body.isEmpty()) {
      return emptyList()
    }

    return listOf(
      mapOf(
        "notificationKey" to sbn.key,
        "packageName" to sbn.packageName,
        "sender" to fallbackTitle,
        "senderSource" to if (bigText.isNotEmpty()) "notification_big_text" else "notification_title",
        "body" to body,
        "messageTimestampMs" to null,
        "postTimeMs" to sbn.postTime,
        "receivedAt" to sbn.postTime,
        "batchIndex" to 1,
        "batchCount" to 1,
        "isDuplicateKey" to false,
        "notificationChannelId" to notificationChannelId,
        "notificationCategory" to notificationCategory,
      ),
    )
  }

  private fun extractMessagingStylePayloads(
    sbn: StatusBarNotification,
    extras: Bundle,
    fallbackTitle: String,
  ): List<Map<String, Any?>> {
    val rawMessages = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
      extras.getParcelableArray(Notification.EXTRA_MESSAGES, Bundle::class.java)
    } else {
      @Suppress("DEPRECATION")
      extras.getParcelableArray(Notification.EXTRA_MESSAGES)
    } ?: return emptyList()

    val drafts = mutableListOf<MutableMap<String, Any?>>()
    // Keep notificationKey independent of array growth when new messages arrive
    // in the same MessagingStyle conversation, disambiguating only identical
    // (timestamp, body) entries within the same notification snapshot.
    val seenByTimestampAndBody = HashMap<Pair<Long, String>, Int>()
    for (item in rawMessages) {
      val bundle = item as? Bundle ?: continue
      val body = bundle.getCharSequence("text")?.toString()?.trim().orEmpty()
      if (body.isEmpty()) {
        continue
      }
      val (sender, senderSource) = extractMessageSenderAndSource(bundle, fallbackTitle)
      val rawMessageTime = bundle.getLong("time", -1L)
      val messageTimestampMs = if (rawMessageTime > 0L) rawMessageTime else null
      val effectiveTimestamp = messageTimestampMs ?: sbn.postTime
      val occurrenceKey = effectiveTimestamp to body
      val seenCount = seenByTimestampAndBody[occurrenceKey] ?: 0
      seenByTimestampAndBody[occurrenceKey] = seenCount + 1
      val isDupKey = seenCount > 0
      val key = if (!isDupKey) sbn.key else "${sbn.key}#dup$seenCount"

      drafts.add(
        mutableMapOf(
          "notificationKey" to key,
          "packageName" to sbn.packageName,
          "sender" to sender,
          "senderSource" to senderSource,
          "body" to body,
          "messageTimestampMs" to messageTimestampMs,
          "postTimeMs" to sbn.postTime,
          "receivedAt" to effectiveTimestamp,
          "isDuplicateKey" to isDupKey,
        ),
      )
    }
    val totalCount = drafts.size
    return drafts.mapIndexed { index, payload ->
      payload["batchIndex"] = index + 1
      payload["batchCount"] = totalCount
      payload.toMap()
    }
  }

  private fun extractMessageSenderAndSource(
    bundle: Bundle,
    fallbackTitle: String,
  ): Pair<String, String> {
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
      val personName = extractPersonName(bundle)
      if (personName.isNotEmpty()) {
        return personName to "messaging_person"
      }
    }

    val legacySender = bundle.getCharSequence("sender")?.toString()?.trim().orEmpty()
    return if (legacySender.isNotEmpty()) {
      legacySender to "messaging_legacy"
    } else {
      fallbackTitle to "messaging_title"
    }
  }

  @TargetApi(Build.VERSION_CODES.P)
  private fun extractPersonName(bundle: Bundle): String {
    val person = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
      bundle.getParcelable("sender_person", Person::class.java)
    } else {
      @Suppress("DEPRECATION")
      bundle.getParcelable("sender_person") as? Person
    }
    return person?.name?.toString()?.trim().orEmpty()
  }
}
