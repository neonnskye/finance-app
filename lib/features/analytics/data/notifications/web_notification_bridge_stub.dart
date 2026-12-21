import 'package:flutter/foundation.dart';

/// Stub Web Notification API bridge for non-web platforms.
Future<bool> requestWebNotificationPermission() async => false;

/// Stub Web Notification display helper for non-web platforms.
bool showWebNotification({
  required String title,
  required String body,
  required String tag,
  required VoidCallback onTap,
}) => false;

/// Stub Web Notification close helper for non-web platforms.
void closeWebNotification() {}
