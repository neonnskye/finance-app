package com.example.finance_app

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

  private fun extractPayloads(
    sbn: StatusBarNotification,
    notification: Notification,
  ): List<Map<String, Any?>> {
    val extras = notification.extras ?: Bundle.EMPTY
    val fallbackTitle =
      extras.getCharSequence(Notification.EXTRA_TITLE)?.toString()?.trim().orEmpty()

    val bundledMessages = extractMessagingStylePayloads(
      sbn = sbn,
      extras = extras,
      fallbackTitle = fallbackTitle,
    )
    if (bundledMessages.isNotEmpty()) {
      return bundledMessages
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
        "body" to body,
        "messageTimestampMs" to null,
        "postTimeMs" to sbn.postTime,
        "receivedAt" to sbn.postTime,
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

    val results = mutableListOf<Map<String, Any?>>()
    rawMessages.forEachIndexed { index, item ->
      val bundle = item as? Bundle ?: return@forEachIndexed
      val body = bundle.getCharSequence("text")?.toString()?.trim().orEmpty()
      if (body.isEmpty()) {
        return@forEachIndexed
      }
      val sender = extractMessageSender(bundle, fallbackTitle)
      val rawMessageTime = bundle.getLong("time", -1L)
      val messageTimestampMs = if (rawMessageTime > 0L) rawMessageTime else null
      val effectiveTimestamp = messageTimestampMs ?: sbn.postTime
      val key = if (rawMessages.size == 1) sbn.key else "${sbn.key}#$index"

      results.add(
        mapOf(
          "notificationKey" to key,
          "packageName" to sbn.packageName,
          "sender" to sender,
          "body" to body,
          "messageTimestampMs" to messageTimestampMs,
          "postTimeMs" to sbn.postTime,
          "receivedAt" to effectiveTimestamp,
        ),
      )
    }
    return results
  }

  private fun extractMessageSender(bundle: Bundle, fallbackTitle: String): String {
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
      val personName = extractPersonName(bundle)
      if (personName.isNotEmpty()) {
        return personName
      }
    }

    val legacySender = bundle.getCharSequence("sender")?.toString()?.trim().orEmpty()
    return if (legacySender.isNotEmpty()) legacySender else fallbackTitle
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
