package com.example.finance_app

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * Reconciles persisted native SMS queues, interrupted processing leases, and
 * native retry WorkManager schedules after device reboot or app upgrade.
 */
class BootRecoveryReceiver : BroadcastReceiver() {
  override fun onReceive(context: Context, intent: Intent?) {
    val action = intent?.action ?: return
    if (action != Intent.ACTION_BOOT_COMPLETED &&
      action != Intent.ACTION_MY_PACKAGE_REPLACED
    ) {
      return
    }
    NotificationListenerBridge.reconcileRecoveryOnAppWake(context.applicationContext)
  }
}
