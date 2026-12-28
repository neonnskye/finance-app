import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../ui/core/theme/app_theme.dart';
import '../../../../ui/core/widgets/app_bottom_nav_bar.dart';
import '../../domain/models/analytics_preferences.dart';
import '../providers/analytics_preferences_controller.dart';
import 'analytics_customization_screen.dart';
import 'dashboard_layout_screen.dart';
import 'theme/analytics_theme.dart';
import 'widgets/analytics_grouped_list_card.dart';
import 'widgets/analytics_screen_header.dart';

/// FinPulse App Settings screen styled in the dark-mode neon-lime theme.
///
/// Functional scope:
/// - **Daily Log Reminder Time** (independent setting with themed time picker,
///   persistent SQLite storage, cross-platform Android/iOS/Windows scheduled
///   daily notifications that open FinPulse when tapped, and turn-off control).
/// - Quick navigation to Analytics Customization and Dashboard Layout.
/// - All other settings rows (including Notifications & Alerts) render as
///   UI-only controls matching the FinPulse design specification.
class AppSettingsScreen extends StatefulWidget {
  /// Creates an [AppSettingsScreen].
  const AppSettingsScreen({
    super.key,
    this.preferencesController,
    this.onBackPressed,
    this.onNavTabSelected,
  });

  /// Optional controller override (defaults to
  /// [analyticsPreferencesController]).
  final AnalyticsPreferencesController? preferencesController;

  /// Optional back press handler.
  final VoidCallback? onBackPressed;

  /// Optional bottom navigation bar handler.
  final ValueChanged<AppNavTab>? onNavTabSelected;

  @override
  State<AppSettingsScreen> createState() => _AppSettingsScreenState();
}

class _AppSettingsScreenState extends State<AppSettingsScreen> {
  static List<_AccentSwatchOption> get _quickAccentSwatches =>
      <_AccentSwatchOption>[
        _AccentSwatchOption(
          label: 'Neon Lime Green',
          color: AnalyticsTheme.primaryLime,
        ),
        _AccentSwatchOption(
          label: 'Electric Sky Blue',
          color: AnalyticsTheme.goalBlue,
        ),
        _AccentSwatchOption(
          label: 'Signal Coral Red',
          color: AnalyticsTheme.expenseRed,
        ),
      ];

  static List<_AccentSwatchOption>
  get _allAccentSwatches => <_AccentSwatchOption>[
    ..._quickAccentSwatches,
    const _AccentSwatchOption(
      label: 'Amber Pulse',
      color: AnalyticsTheme.anomalyOrange,
    ),
    const _AccentSwatchOption(label: 'Royal Cobalt', color: Color(0xFF2563EB)),
    const _AccentSwatchOption(label: 'Violet Glow', color: Color(0xFFA855F7)),
  ];

  late final AnalyticsPreferencesController _controller;

  // Functional Daily Log Reminder state (persisted in central AppDatabase).
  bool _reminderEnabled = false;
  TimeOfDay _reminderTime = const TimeOfDay(hour: 20, minute: 0);
  bool _isUpdatingReminder = false;

  // Functional app-wide Dark Mode toggle synced with [appThemeController].
  bool get _darkModeEnabled => appThemeController.isDarkMode;

  // UI-only visual states matching the App Settings design screen.
  late _AccentSwatchOption _selectedAccent = _quickAccentSwatches.first;
  bool _notificationsAlertsEnabled = true;
  bool _gpsSuggestionsEnabled = true;
  bool _cloudAutoSyncEnabled = true;
  bool _biometricEnabled = true;

  @override
  void initState() {
    super.initState();
    _controller =
        widget.preferencesController ?? analyticsPreferencesController;
    _hydrateReminderFrom(_controller.preferences);
    if (!_controller.isLoaded) {
      unawaited(_loadPersistedPreferences());
    }
  }

  Future<void> _loadPersistedPreferences() async {
    final AnalyticsPreferences loaded = await _controller.load();
    if (!mounted) {
      return;
    }
    setState(() {
      _hydrateReminderFrom(loaded);
    });
  }

  void _hydrateReminderFrom(AnalyticsPreferences prefs) {
    _reminderEnabled = prefs.dailyReminderEnabled;
    _reminderTime = TimeOfDay(
      hour: prefs.dailyReminderHour.clamp(0, 23),
      minute: prefs.dailyReminderMinute.clamp(0, 59),
    );
  }

  String get _formattedReminderTime => AnalyticsPreferences.formatReminderTime(
    _reminderTime.hour,
    _reminderTime.minute,
  );

  String get _timeZoneSubtitleLabel {
    final Duration offset = DateTime.now().timeZoneOffset;
    if (offset == const Duration(hours: 5, minutes: 30)) {
      return 'Sri Lanka Time';
    }
    return 'Local Time';
  }

  String get _reminderSubtitle {
    if (!_reminderEnabled) {
      return 'Off · Tap time to enable daily reminder';
    }
    return 'Everyday at $_formattedReminderTime $_timeZoneSubtitleLabel';
  }

  Future<void> _turnOffDailyReminder() async {
    if (_isUpdatingReminder || !_reminderEnabled) {
      return;
    }
    setState(() {
      _isUpdatingReminder = true;
      _reminderEnabled = false;
    });
    try {
      await _controller.disableDailyLogReminder();
      if (!mounted) {
        return;
      }
      _showSnackBar('Daily log reminder turned off');
    } catch (error) {
      if (!mounted) {
        return;
      }
      _showSnackBar('Could not turn off reminder: $error', isError: true);
    } finally {
      if (mounted) {
        setState(() {
          _isUpdatingReminder = false;
        });
      }
    }
  }

  Future<void> _pickReminderTime() async {
    if (_isUpdatingReminder) {
      return;
    }

    final TimeOfDay? picked = await showTimePicker(
      context: context,
      initialTime: _reminderTime,
      helpText: 'SELECT DAILY LOG REMINDER TIME',
      confirmText: 'Set Reminder',
      cancelText: 'Cancel',
      builder: (BuildContext dialogContext, Widget? child) {
        return Theme(
          data: _buildThemedTimePickerTheme(dialogContext),
          child: child ?? const SizedBox.shrink(),
        );
      },
    );

    if (!mounted || picked == null) {
      return;
    }

    setState(() {
      _isUpdatingReminder = true;
      _reminderTime = picked;
      _reminderEnabled = true;
    });

    try {
      final result = await _controller.setDailyLogReminder(
        hour: picked.hour,
        minute: picked.minute,
      );
      if (!mounted) {
        return;
      }
      if (result.permissionDenied) {
        setState(() {
          _reminderEnabled = false;
        });
        _showSnackBar(result.message, isError: true);
      } else {
        _showSnackBar(result.message);
      }
    } catch (error) {
      if (!mounted) {
        return;
      }
      _showSnackBar('Could not schedule reminder: $error', isError: true);
    } finally {
      if (mounted) {
        setState(() {
          _isUpdatingReminder = false;
        });
      }
    }
  }

  Future<void> _openAccentColorPicker() async {
    final _AccentSwatchOption? picked =
        await showModalBottomSheet<_AccentSwatchOption>(
          context: context,
          backgroundColor: AnalyticsTheme.surface,
          shape: AnalyticsTheme.bottomSheetShape,
          builder: (BuildContext sheetContext) {
            return _AccentColorPickerSheet(
              options: _allAccentSwatches,
              selected: _selectedAccent,
            );
          },
        );
    if (!mounted || picked == null) {
      return;
    }
    setState(() {
      _selectedAccent = picked;
    });
  }

  Future<void> _openAnalyticsCustomization() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => AnalyticsCustomizationScreen(
          preferencesController: _controller,
          onNavTabSelected: widget.onNavTabSelected,
        ),
      ),
    );
  }

  Future<void> _openDashboardLayout() async {
    await Navigator.of(context).push<List<DashboardWidgetId>>(
      MaterialPageRoute<List<DashboardWidgetId>>(
        builder: (BuildContext context) => DashboardLayoutScreen(
          initialVisibleWidgets: _controller.preferences.visibleWidgets,
          preferencesController: _controller,
          onNavTabSelected: widget.onNavTabSelected,
        ),
      ),
    );
  }

  ThemeData _buildThemedTimePickerTheme(BuildContext context) {
    final ThemeData base = Theme.of(context);
    final Color surfaceElevated = AnalyticsTheme.surfaceElevated;

    return base.copyWith(
      colorScheme: base.colorScheme.copyWith(
        brightness: base.brightness,
        primary: AnalyticsTheme.primaryLime,
        onPrimary: AnalyticsTheme.onLime,
        surface: AnalyticsTheme.surface,
        onSurface: AnalyticsTheme.textPrimary,
        surfaceContainerHighest: surfaceElevated,
        outline: AnalyticsTheme.borderControl,
      ),
      timePickerTheme: TimePickerThemeData(
        backgroundColor: AnalyticsTheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: const BorderRadius.all(Radius.circular(24)),
          side: BorderSide(color: AnalyticsTheme.borderSubtle, width: 1),
        ),
        dialBackgroundColor: AnalyticsTheme.canvas,
        dialHandColor: AnalyticsTheme.primaryLime,
        dialTextColor: WidgetStateColor.resolveWith((Set<WidgetState> states) {
          if (states.contains(WidgetState.selected)) {
            return AnalyticsTheme.onLime;
          }
          return AnalyticsTheme.textPrimary;
        }),
        hourMinuteColor: WidgetStateColor.resolveWith((
          Set<WidgetState> states,
        ) {
          if (states.contains(WidgetState.selected)) {
            return AnalyticsTheme.primaryLime.withValues(alpha: 0.16);
          }
          return surfaceElevated;
        }),
        hourMinuteTextColor: WidgetStateColor.resolveWith((
          Set<WidgetState> states,
        ) {
          if (states.contains(WidgetState.selected)) {
            return AnalyticsTheme.primaryLime;
          }
          return AnalyticsTheme.textPrimary;
        }),
        hourMinuteShape: RoundedRectangleBorder(
          borderRadius: const BorderRadius.all(Radius.circular(14)),
          side: BorderSide(color: AnalyticsTheme.borderSubtle),
        ),
        dayPeriodColor: WidgetStateColor.resolveWith((Set<WidgetState> states) {
          if (states.contains(WidgetState.selected)) {
            return AnalyticsTheme.primaryLime;
          }
          return surfaceElevated;
        }),
        dayPeriodTextColor: WidgetStateColor.resolveWith((
          Set<WidgetState> states,
        ) {
          if (states.contains(WidgetState.selected)) {
            return AnalyticsTheme.onLime;
          }
          return AnalyticsTheme.textSecondary;
        }),
        dayPeriodBorderSide: BorderSide(color: AnalyticsTheme.borderControl),
        dayPeriodShape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(12)),
        ),
        entryModeIconColor: AnalyticsTheme.primaryLime,
        helpTextStyle: AnalyticsTheme.sectionHeaderStyle.copyWith(
          color: AnalyticsTheme.primaryLime,
          letterSpacing: 1.1,
        ),
        hourMinuteTextStyle: const TextStyle(
          fontSize: 42,
          fontWeight: FontWeight.w800,
          fontFeatures: AnalyticsTheme.tabularFigures,
        ),
        dayPeriodTextStyle: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
        ),
        confirmButtonStyle: TextButton.styleFrom(
          foregroundColor: AnalyticsTheme.onLime,
          backgroundColor: AnalyticsTheme.primaryLime,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          shape: const StadiumBorder(),
          textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
        ),
        cancelButtonStyle: TextButton.styleFrom(
          foregroundColor: AnalyticsTheme.textSecondary,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }

  void _showSnackBar(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: isError
              ? AnalyticsTheme.expenseRed
              : AnalyticsTheme.surface,
          shape: RoundedRectangleBorder(
            borderRadius: const BorderRadius.all(Radius.circular(14)),
            side: BorderSide(color: AnalyticsTheme.borderSubtle),
          ),
          content: Text(
            message,
            style: TextStyle(
              color: isError ? Colors.white : AnalyticsTheme.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    // Screen background color & top ambient glow
    return Scaffold(
      backgroundColor: AnalyticsTheme.canvas,
      bottomNavigationBar: widget.onNavTabSelected == null
          ? null
          : AppBottomNavBar(
              selectedTab: AppNavTab.profile,
              onTabSelected: widget.onNavTabSelected,
            ),
      body: Stack(
        children: [
          const AnalyticsTopGlowBackdrop(),
          SafeArea(
            child: CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Top bar: back button, "App Settings" title & subtitle (analytics_screen_header.dart)
                        AnalyticsActionHeader(
                          title: 'App Settings',
                          onBackPressed: widget.onBackPressed,
                        ),
                        const SizedBox(height: 6),
                        Padding(
                          padding: const EdgeInsets.only(left: 50),
                          child: Text(
                            'Application preferences, security, sync & notifications',
                            style: AnalyticsTheme.rowSubtitleStyle,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
                  sliver: SliverToBoxAdapter(
                    child: AnalyticsGroupedListCard(
                      title: 'Theme & Appearance',
                      children: [
                        _SettingsTile(
                          icon: Icons.dark_mode_outlined,
                          badgeColor: const Color(0xFF334155),
                          title: 'Dark Mode Theme',
                          subtitle: _darkModeEnabled ? 'Enabled' : 'Disabled',
                          trailing: _SettingsSwitch(
                            value: _darkModeEnabled,
                            onChanged: (bool value) {
                              setState(() {
                                appThemeController.setDarkMode(value);
                              });
                            },
                          ),
                        ),
                        _SettingsTile(
                          icon: Icons.palette_outlined,
                          badgeColor: _selectedAccent.color,
                          iconColor:
                              _selectedAccent.color ==
                                  AnalyticsTheme.primaryLime
                              ? AnalyticsTheme.onLime
                              : Colors.white,
                          title: 'Primary Accent Color',
                          subtitle: _selectedAccent.label,
                          onTap: _openAccentColorPicker,
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              for (
                                int i = 0;
                                i < _quickAccentSwatches.length;
                                i++
                              ) ...[
                                if (i > 0) const SizedBox(width: 8),
                                _AccentColorDot(
                                  color: _quickAccentSwatches[i].color,
                                  selected:
                                      _selectedAccent.color ==
                                      _quickAccentSwatches[i].color,
                                  onTap: () {
                                    setState(() {
                                      _selectedAccent = _quickAccentSwatches[i];
                                    });
                                  },
                                ),
                              ],
                            ],
                          ),
                        ),
                        _SettingsTile(
                          icon: Icons.tune_rounded,
                          badgeColor: AnalyticsTheme.incomeBadge,
                          title: 'Customize Analytics Dashboards',
                          subtitle: 'Charts, default period & reports',
                          onTap: _openAnalyticsCustomization,
                          trailing: const _RowChevron(),
                        ),
                        _SettingsTile(
                          icon: Icons.dashboard_customize_outlined,
                          badgeColor: AnalyticsTheme.exportBlue,
                          title: 'Set Layout',
                          subtitle: 'Pin and reorder dashboard graphs',
                          onTap: _openDashboardLayout,
                          trailing: const _RowChevron(),
                        ),
                      ],
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
                  sliver: SliverToBoxAdapter(
                    child: AnalyticsGroupedListCard(
                      title: 'Notifications & Reminders',
                      children: [
                        _SettingsTile(
                          icon: Icons.notifications_active_outlined,
                          badgeColor: const Color(0xFF9333EA),
                          title: 'Notifications & Alerts',
                          subtitle: 'Transaction alerts and bill due dates',
                          trailing: _SettingsSwitch(
                            key: const Key('notifications_alerts_toggle'),
                            value: _notificationsAlertsEnabled,
                            onChanged: (bool value) {
                              setState(() {
                                _notificationsAlertsEnabled = value;
                              });
                            },
                          ),
                        ),
                        _SettingsTile(
                          key: const Key('daily_reminder_time_row'),
                          icon: Icons.schedule_rounded,
                          badgeColor: AnalyticsTheme.incomeBadge,
                          title: 'Daily Log Reminder Time',
                          subtitle: _reminderSubtitle,
                          extraSubtitleWidget: _reminderEnabled
                              ? Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: GestureDetector(
                                    key: const Key('daily_reminder_turn_off'),
                                    onTap: _isUpdatingReminder
                                        ? null
                                        : _turnOffDailyReminder,
                                    // "Turn off reminder" red link text (font size & color)
                                    child: Text(
                                      'Turn off reminder',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                        color: AnalyticsTheme.expenseRed,
                                      ),
                                    ),
                                  ),
                                )
                              : null,
                          onTap: _isUpdatingReminder ? null : _pickReminderTime,
                          // Daily reminder time pill ("8:00 PM"): green when enabled, muted when off
                          trailing: _OutlinedActionPill(
                            key: const Key('daily_reminder_time_pill'),
                            label: _formattedReminderTime,
                            accentColor: _reminderEnabled
                                ? AnalyticsTheme.primaryLime
                                : AnalyticsTheme.textSecondary,
                            tabular: true,
                            onPressed: _isUpdatingReminder
                                ? null
                                : _pickReminderTime,
                          ),
                        ),
                        _SettingsTile(
                          icon: Icons.alarm_add_rounded,
                          badgeColor: const Color(0xFF0EA5E9),
                          title: 'Set Reminder',
                          subtitle: 'Set own reminders',
                          onTap: () {},
                          trailing: const _RowChevron(),
                        ),
                        _SettingsTile(
                          icon: Icons.location_on_outlined,
                          badgeColor: AnalyticsTheme.anomalyOrange,
                          title: 'GPS Location Suggestions',
                          subtitle:
                              'Notify to log expenses near malls & stores',
                          trailing: _SettingsSwitch(
                            value: _gpsSuggestionsEnabled,
                            onChanged: (bool value) {
                              setState(() {
                                _gpsSuggestionsEnabled = value;
                              });
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
                  sliver: SliverToBoxAdapter(
                    child: AnalyticsGroupedListCard(
                      title: 'Data Sync & Storage',
                      children: [
                        _SettingsTile(
                          icon: Icons.cloud_sync_outlined,
                          badgeColor: AnalyticsTheme.exportBlue,
                          title: 'Cloud Real-time Auto-Sync',
                          subtitle: 'Encrypted synchronization across devices',
                          trailing: _SettingsSwitch(
                            value: _cloudAutoSyncEnabled,
                            onChanged: (bool value) {
                              setState(() {
                                _cloudAutoSyncEnabled = value;
                              });
                            },
                          ),
                        ),
                        _SettingsTile(
                          icon: Icons.storage_rounded,
                          badgeColor: AnalyticsTheme.expenseRed,
                          title: 'Local Encrypted Database',
                          subtitle: 'SQLite · Local device storage',
                          // Delete outlined pill button (red text & border color)
                          trailing: _OutlinedActionPill(
                            label: 'Delete',
                            accentColor: AnalyticsTheme.expenseRed,
                            onPressed: () {},
                          ),
                        ),
                        _SettingsTile(
                          icon: Icons.restore_rounded,
                          badgeColor: const Color(0xFF0D9488),
                          title: 'Restore Local Data',
                          subtitle: 'Restore saved local backup',
                          // Restore outlined pill button (green text & border color)
                          trailing: _OutlinedActionPill(
                            label: 'Restore',
                            accentColor: AnalyticsTheme.primaryLime,
                            onPressed: () {},
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
                  sliver: SliverToBoxAdapter(
                    child: AnalyticsGroupedListCard(
                      title: 'Security & Privacy',
                      children: [
                        _SettingsTile(
                          icon: Icons.fingerprint_rounded,
                          badgeColor: const Color(0xFF7C3AED),
                          title: 'Biometric Face ID / Fingerprint',
                          subtitle:
                              'Require biometric confirmation to open app',
                          trailing: _SettingsSwitch(
                            value: _biometricEnabled,
                            onChanged: (bool value) {
                              setState(() {
                                _biometricEnabled = value;
                              });
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(18, 0, 18, 30),
                  sliver: SliverToBoxAdapter(
                    child: AnalyticsGroupedListCard(
                      title: 'App Information',
                      children: [
                        _SettingsTile(
                          icon: Icons.info_outline_rounded,
                          badgeColor: const Color(0xFF475569),
                          title: 'App Information',
                          subtitle: 'Learn more about application',
                          // About outlined pill button (green text & border color)
                          trailing: _OutlinedActionPill(
                            label: 'About',
                            accentColor: AnalyticsTheme.primaryLime,
                            onPressed: () {},
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AccentSwatchOption {
  const _AccentSwatchOption({required this.label, required this.color});

  final String label;
  final Color color;
}

class _SettingsTile extends StatelessWidget {
  const _SettingsTile({
    super.key,
    required this.icon,
    required this.badgeColor,
    required this.title,
    required this.subtitle,
    required this.trailing,
    this.iconColor = Colors.white,
    this.extraSubtitleWidget,
    this.onTap,
  });

  final IconData icon;
  final Color badgeColor;
  final Color iconColor;
  final String title;
  final String subtitle;
  final Widget trailing;
  final Widget? extraSubtitleWidget;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final Widget content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      child: Row(
        children: [
          // Settings row leading icon badge background & icon color
          DecoratedBox(
            decoration: BoxDecoration(
              color: badgeColor,
              borderRadius: const BorderRadius.all(
                Radius.circular(AnalyticsTheme.badgeRadius),
              ),
            ),
            child: SizedBox(
              width: 40,
              height: 40,
              child: Icon(icon, color: iconColor, size: 20),
            ),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AnalyticsTheme.rowTitleStyle.copyWith(fontSize: 14.5),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AnalyticsTheme.rowSubtitleStyle,
                ),
                ?extraSubtitleWidget,
              ],
            ),
          ),
          const SizedBox(width: 10),
          trailing,
        ],
      ),
    );

    if (onTap == null) {
      return content;
    }

    return Material(
      color: Colors.transparent,
      child: InkWell(onTap: onTap, child: content),
    );
  }
}

class _SettingsSwitch extends StatelessWidget {
  const _SettingsSwitch({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    // Settings toggle switch: ON green track/thumb & OFF neutral track/border colors
    return Switch(
      value: value,
      onChanged: onChanged,
      activeThumbColor: AnalyticsTheme.onLime,
      activeTrackColor: AnalyticsTheme.primaryLime,
      inactiveThumbColor: AnalyticsTheme.textSecondary,
      inactiveTrackColor: AnalyticsTheme.cardBorder,
      trackOutlineColor: WidgetStatePropertyAll<Color>(
        AnalyticsTheme.borderControl,
      ),
    );
  }
}

class _OutlinedActionPill extends StatelessWidget {
  const _OutlinedActionPill({
    super.key,
    required this.label,
    required this.accentColor,
    required this.onPressed,
    this.tabular = false,
  });

  final String label;
  final Color accentColor;
  final VoidCallback? onPressed;
  final bool tabular;

  @override
  Widget build(BuildContext context) {
    // Outlined pill buttons ("8:00 PM", Delete, Restore, About): tint fill, border & text size/color
    return Material(
      color: accentColor.withValues(alpha: 0.10),
      shape: StadiumBorder(
        side: BorderSide(color: accentColor.withValues(alpha: 0.85), width: 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: accentColor,
              fontFeatures: tabular ? AnalyticsTheme.tabularFigures : null,
            ),
          ),
        ),
      ),
    );
  }
}

class _AccentColorDot extends StatelessWidget {
  const _AccentColorDot({
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // Quick Primary Accent Color circular swatches & selected white/dark ring border
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        width: 24,
        height: 24,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(
            color: selected ? AnalyticsTheme.textPrimary : Colors.transparent,
            width: 2,
          ),
          boxShadow: selected
              ? <BoxShadow>[
                  BoxShadow(
                    color: color.withValues(alpha: 0.45),
                    blurRadius: 8,
                    spreadRadius: 1,
                  ),
                ]
              : null,
        ),
      ),
    );
  }
}

class _AccentColorPickerSheet extends StatelessWidget {
  const _AccentColorPickerSheet({
    required this.options,
    required this.selected,
  });

  final List<_AccentSwatchOption> options;
  final _AccentSwatchOption selected;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: AnalyticsTheme.borderControl,
                  borderRadius: const BorderRadius.all(Radius.circular(999)),
                ),
                child: const SizedBox(width: 38, height: 4),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Primary Accent Color',
              style: AnalyticsTheme.headerTitleStyle,
            ),
            const SizedBox(height: 4),
            Text(
              'Preview FinPulse accent palette',
              style: AnalyticsTheme.rowSubtitleStyle,
            ),
            const SizedBox(height: 18),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final _AccentSwatchOption option in options)
                  _AccentColorChoiceChip(
                    option: option,
                    isSelected: option.color == selected.color,
                    onTap: () => Navigator.of(context).pop(option),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _AccentColorChoiceChip extends StatelessWidget {
  const _AccentColorChoiceChip({
    required this.option,
    required this.isSelected,
    required this.onTap,
  });

  final _AccentSwatchOption option;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: isSelected
          ? option.color.withValues(alpha: 0.14)
          : AnalyticsTheme.surfaceElevated,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.all(Radius.circular(14)),
        side: BorderSide(
          color: isSelected ? option.color : AnalyticsTheme.borderSubtle,
          width: isSelected ? 1.5 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: option.color,
                  shape: BoxShape.circle,
                ),
                child: const SizedBox(width: 16, height: 16),
              ),
              const SizedBox(width: 8),
              Text(
                option.label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: isSelected
                      ? AnalyticsTheme.textPrimary
                      : AnalyticsTheme.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RowChevron extends StatelessWidget {
  const _RowChevron();

  @override
  Widget build(BuildContext context) {
    // Right arrow mark (>) color & size on settings rows
    return Icon(
      Icons.chevron_right_rounded,
      color: AnalyticsTheme.textMuted,
      size: 20,
    );
  }
}
