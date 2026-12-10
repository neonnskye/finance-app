package com.example.finance_app

import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
  override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
    super.configureFlutterEngine(flutterEngine)
    NotificationListenerBridge.attach(
      applicationContext,
      flutterEngine.dartExecutor.binaryMessenger,
      this,
    )
    NotificationListenerBridge.handleNotificationIntent(applicationContext, intent)
  }

  override fun onStart() {
    super.onStart()
    NotificationListenerBridge.setMainEngineForeground(true)
  }

  override fun onStop() {
    NotificationListenerBridge.setMainEngineForeground(false)
    super.onStop()
  }

  override fun onNewIntent(intent: Intent) {
    super.onNewIntent(intent)
    setIntent(intent)
    NotificationListenerBridge.handleNotificationIntent(applicationContext, intent)
  }

  override fun onRequestPermissionsResult(
    requestCode: Int,
    permissions: Array<out String>,
    grantResults: IntArray,
  ) {
    if (NotificationListenerBridge.onRequestPermissionsResult(requestCode, grantResults)) {
      return
    }
    super.onRequestPermissionsResult(requestCode, permissions, grantResults)
  }

  override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
    NotificationListenerBridge.detach()
    super.cleanUpFlutterEngine(flutterEngine)
  }
}
