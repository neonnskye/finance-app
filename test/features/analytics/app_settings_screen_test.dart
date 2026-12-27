import 'package:drift/native.dart';
import 'package:finance_app/data/database/app_database.dart';
import 'package:finance_app/features/analytics/data/notifications/daily_log_reminder_service.dart';
import 'package:finance_app/features/analytics/data/preferences/analytics_preferences_repository.dart';
import 'package:finance_app/features/analytics/domain/models/analytics_preferences.dart';
import 'package:finance_app/features/analytics/ui/providers/analytics_preferences_controller.dart';
import 'package:finance_app/features/analytics/ui/views/app_settings_screen.dart';
import 'package:finance_app/features/analytics/ui/views/dashboard_layout_screen.dart';
import 'package:finance_app/features/analytics/ui/views/theme/analytics_theme.dart';
import 'package:finance_app/ui/core/theme/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

class _FakeDailyLogReminderScheduler implements DailyLogReminderScheduler {
  final List<({int hour, int minute, DailyLogReminderTemplate template})>
  scheduledCalls =
      <({int hour, int minute, DailyLogReminderTemplate template})>[];
  int cancelCount = 0;
  bool denyPermission = false;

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
    if (denyPermission) {
      return const DailyLogReminderScheduleResult(
        scheduled: false,
        permissionDenied: true,
        message: 'Notification permission denied',
      );
    }
    scheduledCalls.add((hour: hour, minute: minute, template: template));
    return const DailyLogReminderScheduleResult(
      scheduled: true,
      message: 'Daily log reminder scheduled',
    );
  }

  @override
  Future<void> cancelDailyReminder() async {
    cancelCount += 1;
  }
}

void main() {
  group('Daily Log Reminder persistence in central AppDatabase', () {
    test(
      'persists, reloads, and resets daily reminder columns on schema v6',
      () async {
        final AppDatabase db = AppDatabase(NativeDatabase.memory(), false);
        addTearDown(db.close);

        expect(db.schemaVersion, 6);

        final DriftAnalyticsPreferencesRepository repo =
            DriftAnalyticsPreferencesRepository(database: db);

        final AnalyticsPreferences initial = await repo.loadPreferences();
        expect(initial.dailyReminderEnabled, isFalse);
        expect(initial.dailyReminderHour, 20);
        expect(initial.dailyReminderMinute, 0);
        expect(initial.formattedDailyReminderTime, '8:00 PM');

        await repo.savePreferences(
          initial.copyWith(
            dailyReminderEnabled: true,
            dailyReminderHour: 21,
            dailyReminderMinute: 45,
          ),
        );

        final AnalyticsPreferences reloaded = await repo.loadPreferences();
        expect(reloaded.dailyReminderEnabled, isTrue);
        expect(reloaded.dailyReminderHour, 21);
        expect(reloaded.dailyReminderMinute, 45);
        expect(reloaded.formattedDailyReminderTime, '9:45 PM');

        final AnalyticsPreferences reset = await repo.resetPreferences();
        expect(reset.dailyReminderEnabled, isFalse);
        expect(reset.dailyReminderHour, 20);
        expect(reset.dailyReminderMinute, 0);
      },
    );
  });

  group('LocalDailyLogReminderService trigger scheduling math', () {
    setUpAll(() {
      tz_data.initializeTimeZones();
    });

    test(
      'schedules today when target time is still ahead, tomorrow otherwise',
      () {
        final tz.Location colombo = tz.getLocation('Asia/Colombo');

        final tz.TZDateTime sameDay =
            LocalDailyLogReminderService.computeNextLocalTrigger(
              nowLocal: DateTime(2026, 12, 21, 18, 30),
              location: colombo,
              hour: 20,
              minute: 15,
            );
        expect(sameDay.year, 2026);
        expect(sameDay.month, 12);
        expect(sameDay.day, 21);
        expect(sameDay.hour, 20);
        expect(sameDay.minute, 15);

        final tz.TZDateTime nextDay =
            LocalDailyLogReminderService.computeNextLocalTrigger(
              nowLocal: DateTime(2026, 12, 21, 21, 10),
              location: colombo,
              hour: 20,
              minute: 0,
            );
        expect(nextDay.day, 22);
        expect(nextDay.hour, 20);
        expect(nextDay.minute, 0);

        final tz.TZDateTime windowsOffset =
            LocalDailyLogReminderService.computeNextLocalTrigger(
              nowLocal: DateTime(2026, 12, 21, 21, 10),
              location: colombo,
              hour: 20,
              minute: 0,
              dayOffset: 3,
            );
        expect(windowsOffset.day, 25);
        expect(windowsOffset.hour, 20);

        final DateTime nextLocalSameDay =
            LocalDailyLogReminderService.computeNextLocalDateTime(
              nowLocal: DateTime(2026, 12, 21, 21, 33, 20),
              hour: 21,
              minute: 34,
            );
        expect(nextLocalSameDay, DateTime(2026, 12, 21, 21, 34));

        final DateTime nextLocalTomorrow =
            LocalDailyLogReminderService.computeNextLocalDateTime(
              nowLocal: DateTime(2026, 12, 21, 21, 34, 0),
              hour: 21,
              minute: 34,
            );
        expect(nextLocalTomorrow, DateTime(2026, 12, 22, 21, 34));
      },
    );
  });

  group('AppSettingsScreen widget tests', () {
    late InMemoryAnalyticsPreferencesRepository repo;
    late AnalyticsPreferencesController controller;
    late _FakeDailyLogReminderScheduler fakeScheduler;

    setUp(() {
      repo = InMemoryAnalyticsPreferencesRepository();
      fakeScheduler = _FakeDailyLogReminderScheduler();
      controller = AnalyticsPreferencesController(
        repository: repo,
        reminderScheduler: fakeScheduler,
      );
      DailyLogReminderServiceProvider.override(fakeScheduler);
    });

    tearDown(() {
      controller.dispose();
      DailyLogReminderServiceProvider.reset();
    });

    Widget buildApp() {
      return MaterialApp(
        theme: ThemeData.dark(useMaterial3: true),
        home: AppSettingsScreen(preferencesController: controller),
      );
    }

    testWidgets(
      'keeps Notifications & Alerts independent of Daily Log Reminder and schedules/cancels reminder',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(buildApp());
        await tester.pumpAndSettle();

        expect(find.text('App Settings'), findsOneWidget);
        expect(find.text('THEME & APPEARANCE'), findsOneWidget);
        expect(find.text('NOTIFICATIONS & REMINDERS'), findsOneWidget);
        expect(find.text('Daily Log Reminder Time'), findsOneWidget);
        expect(find.text('8:00 PM'), findsOneWidget);
        // Test notification preview button was intentionally removed.
        expect(find.text('Test'), findsNothing);

        // Toggling Notifications & Alerts (UI-only) does NOT schedule or cancel
        // the Daily Log Reminder.
        await tester.ensureVisible(
          find.byKey(const Key('notifications_alerts_toggle')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('notifications_alerts_toggle')));
        await tester.pumpAndSettle();
        expect(fakeScheduler.scheduledCalls, isEmpty);
        expect(fakeScheduler.cancelCount, 0);

        // Even with Notifications & Alerts toggled OFF, Daily Log Reminder
        // works independently via its time picker.
        await tester.ensureVisible(
          find.byKey(const Key('daily_reminder_time_pill')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('daily_reminder_time_pill')));
        await tester.pumpAndSettle();

        expect(find.text('SELECT DAILY LOG REMINDER TIME'), findsOneWidget);
        await tester.tap(find.widgetWithText(TextButton, 'Set Reminder'));
        await tester.pumpAndSettle();

        expect(fakeScheduler.scheduledCalls.length, 1);
        expect(fakeScheduler.scheduledCalls.first.hour, 20);
        expect(fakeScheduler.scheduledCalls.first.minute, 0);
        expect(controller.preferences.dailyReminderEnabled, isTrue);
        expect(
          find.byKey(const Key('daily_reminder_turn_off')),
          findsOneWidget,
        );

        // Turn off Daily Log Reminder directly from its row.
        await tester.tap(find.byKey(const Key('daily_reminder_turn_off')));
        await tester.pumpAndSettle();

        expect(fakeScheduler.cancelCount, 1);
        expect(controller.preferences.dailyReminderEnabled, isFalse);

        // Scroll to verify remaining UI-only sections render without overflow.
        await tester.scrollUntilVisible(
          find.text('APP INFORMATION'),
          240,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('DATA SYNC & STORAGE'), findsOneWidget);
        expect(find.text('SECURITY & PRIVACY'), findsOneWidget);
        expect(find.text('APP INFORMATION'), findsOneWidget);
      },
    );

    testWidgets(
      'opens themed Primary Accent Color picker sheet and saves Set Layout directly',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(buildApp());
        await tester.pumpAndSettle();

        await tester.tap(find.text('Primary Accent Color'));
        await tester.pumpAndSettle();

        expect(find.text('Preview FinPulse accent palette'), findsOneWidget);
        await tester.tap(find.text('Electric Sky Blue'));
        await tester.pumpAndSettle();
        expect(find.text('Electric Sky Blue'), findsOneWidget);

        // Navigate to Set Layout directly from App Settings and persist layout.
        await tester.tap(find.text('Set Layout'));
        await tester.pumpAndSettle();
        expect(find.byType(DashboardLayoutScreen), findsOneWidget);

        await tester.tap(find.text('+ Add').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Apply Layout'));
        await tester.pumpAndSettle();

        expect(find.byType(AppSettingsScreen), findsOneWidget);
        expect(controller.preferences.visibleWidgets, const [
          DashboardWidgetId.cashflowTrend,
          DashboardWidgetId.incomeGraph,
        ]);
      },
    );

    testWidgets(
      'toggles Dark Mode Theme switch to activate Light Mode across app_theme and AnalyticsTheme',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          appThemeController.setDarkMode(true);
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        expect(appThemeController.isDarkMode, isTrue);
        expect(AnalyticsTheme.canvas, AppColors.darkBackground);

        await tester.pumpWidget(buildApp());
        await tester.pumpAndSettle();

        final Finder darkModeSwitch = find.byType(Switch).first;
        await tester.tap(darkModeSwitch);
        await tester.pumpAndSettle();

        expect(appThemeController.isDarkMode, isFalse);
        expect(appThemeController.themeMode, ThemeMode.light);
        expect(AnalyticsTheme.canvas, AppColors.lightBackground);
        expect(AnalyticsTheme.primaryLime, AppColors.lightPrimary);

        final ColorScheme lightScheme = fallbackColorScheme(
          brightness: Brightness.light,
        );
        expect(lightScheme.surface, AppColors.lightBackground);
        expect(lightScheme.surfaceContainerHigh, AppColors.lightCardSurface);
        expect(lightScheme.primary, AppColors.lightPrimary);
      },
    );
  });
}
