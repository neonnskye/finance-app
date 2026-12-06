package com.example.finance_app

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * Handles background notification action broadcasts (`Accept` and `Dismiss`)
 * for Dhare transaction alerts without launching the UI and without prematurely
 * cancelling the Android notification prior to persistence acknowledgement.
 */
class TransactionNotificationActionReceiver : BroadcastReceiver() {
  override fun onReceive(context: Context, intent: Intent?) {
    val actionType = when (intent?.action) {
      NotificationListenerBridge.ACTION_ACCEPT_TRANSACTION ->
        NativeIncomingSmsQueueDb.ACTION_ACCEPT
      NotificationListenerBridge.ACTION_DISMISS_TRANSACTION ->
        NativeIncomingSmsQueueDb.ACTION_DISMISS
      else -> return
    }

    val transactionId =
      intent.getStringExtra(NotificationListenerBridge.EXTRA_TRANSACTION_ID)
        ?.trim()
        .orEmpty()
    if (transactionId.isEmpty()) {
      return
    }

    val notificationId = intent.getIntExtra(
      NotificationListenerBridge.EXTRA_NOTIFICATION_ID,
      NotificationListenerBridge.notificationIdFor(transactionId),
    )

    NotificationListenerBridge.onNotificationActionReceived(
      context = context,
      transactionId = transactionId,
      actionType = actionType,
      notificationId = notificationId,
    )
  }
}
