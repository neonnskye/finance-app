import 'dart:async';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../../domain/models/analytics_preferences.dart';
import 'web_notification_bridge_stub.dart'
    if (dart.library.js_interop) 'web_notification_bridge_web.dart';

/// Themed FinPulse notification copy and visual metadata for the daily
/// transaction logging reminder.
class DailyLogReminderTemplate {
  /// Creates a [DailyLogReminderTemplate].
  const DailyLogReminderTemplate({
    required this.title,
    required this.subtitle,
    required this.body,
    required this.accentColor,
  });

  /// Default dark-lime FinPulse reminder template.
  static const DailyLogReminderTemplate finPulseDefault =
      DailyLogReminderTemplate(
        title: 'FinPulse · Daily Log Reminder',
        subtitle: 'Daily Check-in',
        body:
            "Have you logged today's transactions? Take a quick moment to add "
            "today's income and expenses so your balances and analytics stay "
            'up to date.',
        accentColor: Color(0xFFA3F01A),
      );

  /// Primary notification title.
  final String title;

  /// Short subtitle / category badge shown alongside the title.
  final String subtitle;

  /// Reminder message body shown in the notification banner and expanded view.
  final String body;

  /// Brand accent color applied on supported platforms (Android notification
  /// icon tint & action label highlight).
  final Color accentColor;
}

/// Outcome returned when scheduling a daily log reminder.
class DailyLogReminderScheduleResult {
  /// Creates a [DailyLogReminderScheduleResult].
  const DailyLogReminderScheduleResult({
    required this.scheduled,
    required this.message,
    this.permissionDenied = false,
  });

  /// Whether the OS notification was scheduled successfully.
  final bool scheduled;

  /// Human-readable status suitable for SnackBars and UI feedback.
  final String message;

  /// `true` when the user declined OS notification permission.
  final bool permissionDenied;
}

/// Platform-agnostic contract for scheduling and cancelling the FinPulse daily
/// transaction log reminder notification.
abstract interface class DailyLogReminderScheduler {
  /// Broadcast stream emitting the notification payload whenever the user taps
  /// a FinPulse reminder notification to open the app.
  Stream<String?> get onNotificationTapped;

  /// Initializes notification tap callbacks on supported platforms so tapping
  /// a notification reliably brings the user into the app.
  Future<void> initializeTapHandling();

  /// Schedules a daily reminder at [hour]:[minute] in the device's local time.
  Future<DailyLogReminderScheduleResult> scheduleDailyReminder({
    required int hour,
    required int minute,
    DailyLogReminderTemplate template =
        DailyLogReminderTemplate.finPulseDefault,
  });

  /// Cancels any active daily transaction log reminder notifications.
  Future<void> cancelDailyReminder();
}

/// Cross-platform implementation of [DailyLogReminderScheduler] powered by
/// `flutter_local_notifications` and `timezone`.
///
/// Supports:
/// - **Android:** Repeating daily notification (`DateTimeComponents.time`) with
///   FinPulse neon-lime accent tint, `BigTextStyleInformation`, tap-to-open
///   `MainActivity`, and reboot rescheduling via
///   `ScheduledNotificationBootReceiver`.
/// - **iOS / macOS:** Repeating daily `UNCalendarNotificationTrigger` banner
///   that opens FinPulse into the foreground when tapped.
/// - **Windows:** Dual delivery — queues native Windows Scheduled Toasts for a
///   rolling 7-day window AND arms a precision in-app timer that delivers a
///   native Windows Toast via `show()` at the exact chosen minute (avoiding the
///   unpackaged Win32 `AddToSchedule` drop quirk on `flutter run -d windows`).
/// - **Web (Chrome/Edge):** Requests browser Notification permission and uses a
///   precision repeating timer to dispatch native browser notifications via
///   `flutter_local_notifications_web`.
class LocalDailyLogReminderService implements DailyLogReminderScheduler {
  /// Creates a [LocalDailyLogReminderService].
  LocalDailyLogReminderService({
    FlutterLocalNotificationsPlugin? plugin,
    this._clock,
  }) : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  /// Base notification ID reserved for FinPulse Daily Log Reminders.
  static const int baseNotificationId = 7001;

  /// Number of rolling days scheduled ahead on Windows.
  static const int windowsRollingDays = 7;

  /// Notification payload emitted when a Daily Log Reminder is tapped.
  static const String reminderPayload = 'daily_log_reminder';

  /// Android notification channel identifier.
  static const String androidChannelId = 'finpulse_daily_log_reminder';

  /// Android notification channel display name.
  static const String androidChannelName = 'Daily Log Reminder';

  /// Android notification channel description.
  static const String androidChannelDescription =
      'Daily FinPulse reminder to record your income and expenses.';

  /// Windows AppUserModelID registered for FinPulse Toast notifications.
  static const String windowsAppUserModelId = 'FinPulse.FinanceApp.Desktop';

  /// Stable Windows notification GUID for FinPulse.
  static const String windowsAppGuid = 'a4c9f8b2-6d31-4e7a-9b42-81f0e3a5c219';

  final FlutterLocalNotificationsPlugin _plugin;
  final DateTime Function()? _clock;
  final StreamController<String?> _tapController =
      StreamController<String?>.broadcast();

  Timer? _inAppDailyTimer;
  bool _initialized = false;
  bool _timezonesInitialized = false;

  @override
  Stream<String?> get onNotificationTapped => _tapController.stream;

  DateTime _nowLocal() => _clock?.call() ?? DateTime.now();

  bool get _isSupportedPlatform {
    if (kIsWeb) {
      return true;
    }
    return defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.macOS ||
        defaultTargetPlatform == TargetPlatform.linux;
  }

  /// Computes the next local [tz.TZDateTime] matching [hour]:[minute] strictly
  /// after [nowLocal].
  @visibleForTesting
  static tz.TZDateTime computeNextLocalTrigger({
    required DateTime nowLocal,
    required tz.Location location,
    required int hour,
    required int minute,
    int dayOffset = 0,
  }) {
    final int safeHour = hour.clamp(0, 23);
    final int safeMinute = minute.clamp(0, 59);
    DateTime candidate = DateTime(
      nowLocal.year,
      nowLocal.month,
      nowLocal.day,
      safeHour,
      safeMinute,
    );
    if (!candidate.isAfter(nowLocal)) {
      candidate = candidate.add(const Duration(days: 1));
    }
    if (dayOffset > 0) {
      candidate = candidate.add(Duration(days: dayOffset));
    }
    return tz.TZDateTime(
      location,
      candidate.year,
      candidate.month,
      candidate.day,
      candidate.hour,
      candidate.minute,
    );
  }

  /// Computes the next local wall-clock [DateTime] for [hour]:[minute]
  /// strictly after [nowLocal].
  @visibleForTesting
  static DateTime computeNextLocalDateTime({
    required DateTime nowLocal,
    required int hour,
    required int minute,
  }) {
    final int safeHour = hour.clamp(0, 23);
    final int safeMinute = minute.clamp(0, 59);
    DateTime candidate = DateTime(
      nowLocal.year,
      nowLocal.month,
      nowLocal.day,
      safeHour,
      safeMinute,
    );
    if (!candidate.isAfter(nowLocal)) {
      candidate = candidate.add(const Duration(days: 1));
    }
    return candidate;
  }

  tz.Location _resolveLocalTimezoneLocation(DateTime nowLocal) {
    if (!_timezonesInitialized) {
      tz_data.initializeTimeZones();
      _timezonesInitialized = true;
    }

    final Duration targetOffset = nowLocal.timeZoneOffset;
    // Prefer Asia/Colombo for UTC+05:30 (Sri Lanka Standard Time).
    if (targetOffset == const Duration(hours: 5, minutes: 30)) {
      final tz.Location? colombo =
          tz.timeZoneDatabase.locations['Asia/Colombo'];
      if (colombo != null) {
        tz.setLocalLocation(colombo);
        return colombo;
      }
    }

    final int nowUtcMs = nowLocal.toUtc().millisecondsSinceEpoch;
    for (final tz.Location candidate in tz.timeZoneDatabase.locations.values) {
      if (candidate.timeZone(nowUtcMs).offset == targetOffset) {
        tz.setLocalLocation(candidate);
        return candidate;
      }
    }

    tz.setLocalLocation(tz.UTC);
    return tz.UTC;
  }

  void _handleNotificationResponse(NotificationResponse response) {
    if (!_tapController.isClosed) {
      _tapController.add(response.payload ?? reminderPayload);
    }
  }

  Future<bool> _ensureInitialized() async {
    if (_initialized) {
      return true;
    }
    if (!_isSupportedPlatform) {
      return false;
    }
    if (kIsWeb) {
      // Web uses the direct W3C Notification API bridge (no custom Service
      // Worker required, so debug `flutter run -d chrome` works reliably).
      _initialized = true;
      return true;
    }

    const AndroidInitializationSettings androidSettings =
        AndroidInitializationSettings('@mipmap/ic_launcher');
    const DarwinInitializationSettings darwinSettings =
        DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        );
    const LinuxInitializationSettings linuxSettings =
        LinuxInitializationSettings(defaultActionName: 'Open FinPulse');
    const WindowsInitializationSettings windowsSettings =
        WindowsInitializationSettings(
          appName: 'FinPulse',
          appUserModelId: windowsAppUserModelId,
          guid: windowsAppGuid,
        );

    const InitializationSettings initSettings = InitializationSettings(
      android: androidSettings,
      iOS: darwinSettings,
      macOS: darwinSettings,
      linux: linuxSettings,
      windows: windowsSettings,
    );

    final bool? ok = await _plugin.initialize(
      settings: initSettings,
      onDidReceiveNotificationResponse: _handleNotificationResponse,
    );
    _initialized = ok ?? true;
    return _initialized;
  }

  @override
  Future<void> initializeTapHandling() async {
    if (!_isSupportedPlatform || kIsWeb) {
      return;
    }
    try {
      final bool ready = await _ensureInitialized();
      if (!ready) {
        return;
      }
      final NotificationAppLaunchDetails? launchDetails = await _plugin
          .getNotificationAppLaunchDetails();
      if (launchDetails?.didNotificationLaunchApp == true &&
          !_tapController.isClosed) {
        _tapController.add(
          launchDetails?.notificationResponse?.payload ?? reminderPayload,
        );
      }
    } catch (_) {
      // Gracefully ignore when platform channels are unavailable (e.g. tests).
    }
  }

  Future<bool> _requestPermissionsIfNeeded() async {
    if (kIsWeb) {
      return requestWebNotificationPermission();
    }
    if (defaultTargetPlatform == TargetPlatform.android) {
      final AndroidFlutterLocalNotificationsPlugin? androidImpl = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      final bool? granted = await androidImpl?.requestNotificationsPermission();
      return granted ?? true;
    }
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      final IOSFlutterLocalNotificationsPlugin? iosImpl = _plugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >();
      final bool? granted = await iosImpl?.requestPermissions(
        alert: true,
        badge: true,
        sound: true,
      );
      return granted ?? false;
    }
    if (defaultTargetPlatform == TargetPlatform.macOS) {
      final MacOSFlutterLocalNotificationsPlugin? macImpl = _plugin
          .resolvePlatformSpecificImplementation<
            MacOSFlutterLocalNotificationsPlugin
          >();
      final bool? granted = await macImpl?.requestPermissions(
        alert: true,
        badge: true,
        sound: true,
      );
      return granted ?? false;
    }
    // Windows & Linux desktop notifications do not require a runtime modal.
    return true;
  }

  NotificationDetails _buildNotificationDetails(
    DailyLogReminderTemplate template,
  ) {
    final AndroidNotificationDetails androidDetails =
        AndroidNotificationDetails(
          androidChannelId,
          androidChannelName,
          channelDescription: androidChannelDescription,
          importance: Importance.high,
          priority: Priority.high,
          autoCancel: true,
          color: template.accentColor,
          subText: template.subtitle,
          ticker: template.title,
          styleInformation: BigTextStyleInformation(
            template.body,
            contentTitle: template.title,
            summaryText: 'FinPulse · ${template.subtitle}',
          ),
          actions: <AndroidNotificationAction>[
            AndroidNotificationAction(
              'open_finpulse',
              'Log Transactions',
              titleColor: template.accentColor,
              showsUserInterface: true,
              cancelNotification: true,
            ),
          ],
        );

    final DarwinNotificationDetails darwinDetails = DarwinNotificationDetails(
      subtitle: template.subtitle,
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
      presentBanner: true,
      presentList: true,
      interruptionLevel: InterruptionLevel.active,
    );

    // Keep Windows Toast XML clean and unpackaged-Win32 friendly so both
    // `flutter run -d windows` and packaged builds display banners reliably.
    final WindowsNotificationDetails windowsDetails =
        WindowsNotificationDetails(
          subtitle: 'FinPulse · ${template.subtitle}',
          duration: WindowsNotificationDuration.long,
          actions: const <WindowsAction>[
            WindowsAction(
              content: 'Open FinPulse',
              arguments: reminderPayload,
              activationType: WindowsActivationType.foreground,
            ),
          ],
        );

    const WebNotificationDetails webDetails = WebNotificationDetails(
      requireInteraction: true,
      renotify: true,
    );

    const LinuxNotificationDetails linuxDetails = LinuxNotificationDetails(
      urgency: LinuxNotificationUrgency.normal,
    );

    return NotificationDetails(
      android: androidDetails,
      iOS: darwinDetails,
      macOS: darwinDetails,
      windows: windowsDetails,
      web: webDetails,
      linux: linuxDetails,
    );
  }

  void _armInAppDailyTimer({
    required int hour,
    required int minute,
    required DailyLogReminderTemplate template,
    required NotificationDetails details,
  }) {
    _inAppDailyTimer?.cancel();
    final DateTime nowLocal = _nowLocal();
    final DateTime nextTrigger = computeNextLocalDateTime(
      nowLocal: nowLocal,
      hour: hour,
      minute: minute,
    );
    final Duration delay = nextTrigger.difference(nowLocal);
    _inAppDailyTimer = Timer(delay, () {
      unawaited(
        _dispatchInAppTimerNotification(
          hour: hour,
          minute: minute,
          template: template,
          details: details,
        ),
      );
    });
  }

  Future<void> _dispatchInAppTimerNotification({
    required int hour,
    required int minute,
    required DailyLogReminderTemplate template,
    required NotificationDetails details,
  }) async {
    try {
      if (kIsWeb) {
        showWebNotification(
          title: template.title,
          body: template.body,
          tag: reminderPayload,
          onTap: () {
            if (!_tapController.isClosed) {
              _tapController.add(reminderPayload);
            }
          },
        );
        return;
      }
      final bool ready = await _ensureInitialized();
      if (!ready) {
        return;
      }
      if (defaultTargetPlatform == TargetPlatform.windows) {
        // Cancel today's scheduled slot first so Windows never double-fires if
        // `AddToSchedule` also succeeded on packaged builds.
        await _plugin.cancel(id: baseNotificationId);
      }
      await _plugin.show(
        id: baseNotificationId,
        title: template.title,
        body: template.body,
        notificationDetails: details,
        payload: reminderPayload,
      );
    } catch (_) {
      // Never crash the app if the OS suppresses a toast while firing.
    } finally {
      // Automatically schedule tomorrow's occurrence while the app stays open.
      _armInAppDailyTimer(
        hour: hour,
        minute: minute,
        template: template,
        details: details,
      );
    }
  }

  @override
  Future<DailyLogReminderScheduleResult> scheduleDailyReminder({
    required int hour,
    required int minute,
    DailyLogReminderTemplate template =
        DailyLogReminderTemplate.finPulseDefault,
  }) async {
    final int safeHour = hour.clamp(0, 23);
    final int safeMinute = minute.clamp(0, 59);

    if (!_isSupportedPlatform) {
      return const DailyLogReminderScheduleResult(
        scheduled: false,
        message: 'Reminder time saved.',
      );
    }

    try {
      final bool ready = await _ensureInitialized();
      if (!ready) {
        return const DailyLogReminderScheduleResult(
          scheduled: false,
          message:
              'Reminder time saved, but notifications could not initialize.',
        );
      }

      final bool permitted = await _requestPermissionsIfNeeded();
      if (!permitted) {
        return const DailyLogReminderScheduleResult(
          scheduled: false,
          permissionDenied: true,
          message:
              'Notification permission is disabled. Enable notifications in '
              'device or browser settings to receive daily reminders.',
        );
      }

      await cancelDailyReminder();

      final DateTime nowLocal = _nowLocal();
      final DateTime nextLocal = computeNextLocalDateTime(
        nowLocal: nowLocal,
        hour: safeHour,
        minute: safeMinute,
      );
      final bool isToday =
          nextLocal.year == nowLocal.year &&
          nextLocal.month == nowLocal.month &&
          nextLocal.day == nowLocal.day;
      final String formattedTime = AnalyticsPreferences.formatReminderTime(
        safeHour,
        safeMinute,
      );
      final String scheduleSummary =
          'Daily reminder set for $formattedTime '
          '(next alert ${isToday ? 'today' : 'tomorrow'} at $formattedTime)';

      final NotificationDetails details = _buildNotificationDetails(template);

      if (kIsWeb) {
        // Web uses the direct W3C Notification API + precision repeating timer.
        _armInAppDailyTimer(
          hour: safeHour,
          minute: safeMinute,
          template: template,
          details: details,
        );
        return DailyLogReminderScheduleResult(
          scheduled: true,
          message: scheduleSummary,
        );
      }

      final tz.Location location = _resolveLocalTimezoneLocation(nowLocal);

      if (defaultTargetPlatform == TargetPlatform.windows) {
        // Arm a precision in-app timer so unpackaged `flutter run -d windows`
        // builds ALWAYS show a real Windows Toast at the exact minute, and also
        // queue a 7-day rolling OS schedule for packaged/background delivery.
        _armInAppDailyTimer(
          hour: safeHour,
          minute: safeMinute,
          template: template,
          details: details,
        );
        try {
          for (int dayOffset = 0; dayOffset < windowsRollingDays; dayOffset++) {
            final tz.TZDateTime trigger = computeNextLocalTrigger(
              nowLocal: nowLocal,
              location: location,
              hour: safeHour,
              minute: safeMinute,
              dayOffset: dayOffset,
            );
            await _plugin.zonedSchedule(
              id: baseNotificationId + dayOffset,
              title: template.title,
              body: template.body,
              scheduledDate: trigger,
              notificationDetails: details,
              androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
              payload: reminderPayload,
            );
          }
        } catch (_) {
          // Keep the in-app precision timer active even if WinRT AddToSchedule
          // rejects unpackaged Win32 or near-term triggers.
        }
      } else {
        final tz.TZDateTime trigger = computeNextLocalTrigger(
          nowLocal: nowLocal,
          location: location,
          hour: safeHour,
          minute: safeMinute,
        );
        await _plugin.zonedSchedule(
          id: baseNotificationId,
          title: template.title,
          body: template.body,
          scheduledDate: trigger,
          notificationDetails: details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          matchDateTimeComponents: DateTimeComponents.time,
          payload: reminderPayload,
        );
      }

      return DailyLogReminderScheduleResult(
        scheduled: true,
        message: scheduleSummary,
      );
    } catch (error) {
      return DailyLogReminderScheduleResult(
        scheduled: false,
        message: 'Reminder time saved (scheduling unavailable: $error)',
      );
    }
  }

  @override
  Future<void> cancelDailyReminder() async {
    _inAppDailyTimer?.cancel();
    _inAppDailyTimer = null;

    if (!_isSupportedPlatform) {
      return;
    }
    try {
      final bool ready = await _ensureInitialized();
      if (!ready) {
        return;
      }
      if (kIsWeb) {
        closeWebNotification();
        return;
      }
      for (int offset = 0; offset < windowsRollingDays; offset++) {
        await _plugin.cancel(id: baseNotificationId + offset);
      }
    } catch (_) {
      // Ignore platform cancellation errors so UI toggles never crash.
    }
  }
}

/// No-op [DailyLogReminderScheduler] for deterministic tests.
class NoopDailyLogReminderScheduler implements DailyLogReminderScheduler {
  /// Creates a [NoopDailyLogReminderScheduler].
  const NoopDailyLogReminderScheduler();

  @override
  Stream<String?> get onNotificationTapped => const Stream<String?>.empty();

  @override
  Future<void> initializeTapHandling() async {}

  @override
  Future<DailyLogReminderScheduleResult> scheduleDailyReminder({
    required int hour,
    required int minute,
    DailyLogReminderTemplate template =
        DailyLogReminderTemplate.finPulseDefault,
  }) async {
    return const DailyLogReminderScheduleResult(
      scheduled: true,
      message: 'Daily log reminder scheduled',
    );
  }

  @override
  Future<void> cancelDailyReminder() async {}
}

/// Shared service locator for [DailyLogReminderScheduler], allowing tests to
/// inject deterministic fakes without invoking native notification channels.
abstract final class DailyLogReminderServiceProvider {
  static DailyLogReminderScheduler _instance = LocalDailyLogReminderService();

  /// Active scheduler instance.
  static DailyLogReminderScheduler get instance => _instance;

  /// Overrides the active scheduler (used in unit/widget tests).
  static void override(DailyLogReminderScheduler scheduler) {
    _instance = scheduler;
  }

  /// Restores the default [LocalDailyLogReminderService].
  static void reset() {
    _instance = LocalDailyLogReminderService();
  }
}
