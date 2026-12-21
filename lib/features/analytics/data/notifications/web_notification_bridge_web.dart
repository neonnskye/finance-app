import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter/foundation.dart';
import 'package:web/web.dart' as web;

web.Notification? _activeNotification;

bool _isNotificationApiAvailable() {
  try {
    return web.window.hasProperty('Notification'.toJS).toDart;
  } catch (_) {
    return false;
  }
}

/// Requests native browser Notification permission without requiring a custom
/// Service Worker (so it works reliably in `flutter run -d chrome` / Edge as
/// well as production web builds).
Future<bool> requestWebNotificationPermission() async {
  if (!_isNotificationApiAvailable()) {
    return false;
  }
  final String current = web.Notification.permission;
  if (current == 'granted') {
    return true;
  }
  if (current == 'denied') {
    return false;
  }
  try {
    final JSString result = await web.Notification.requestPermission().toDart;
    return result.toDart == 'granted';
  } catch (_) {
    return false;
  }
}

/// Displays a native browser notification via `window.Notification` and wires
/// click-to-focus so clicking the notification brings FinPulse to the front.
bool showWebNotification({
  required String title,
  required String body,
  required String tag,
  required VoidCallback onTap,
}) {
  if (!_isNotificationApiAvailable()) {
    return false;
  }
  if (web.Notification.permission != 'granted') {
    return false;
  }
  try {
    _activeNotification?.close();
    final web.Notification notification = web.Notification(
      title,
      web.NotificationOptions(
        body: body,
        tag: tag,
        icon: 'icons/Icon-192.png',
        requireInteraction: true,
      ),
    );
    notification.onclick = ((web.Event _) {
      web.window.focus();
      notification.close();
      onTap();
    }).toJS;
    _activeNotification = notification;
    return true;
  } catch (_) {
    return false;
  }
}

/// Closes any currently displayed FinPulse web notification.
void closeWebNotification() {
  try {
    _activeNotification?.close();
  } catch (_) {
    // Ignore browser close errors.
  } finally {
    _activeNotification = null;
  }
}
