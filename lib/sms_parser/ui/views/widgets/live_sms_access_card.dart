import 'package:material_ui/material_ui.dart';

import '../../../../ui/core/theme/app_theme.dart';

/// Compact card displaying Android Notification Access status and quick
/// controls to open system settings, refresh status, and enable app alerts.
class LiveSmsAccessCard extends StatelessWidget {
  /// Creates a [LiveSmsAccessCard].
  const LiveSmsAccessCard({
    super.key,
    required this.isNotificationAccessEnabled,
    required this.areAppNotificationsEnabled,
    required this.isChecking,
    required this.onOpenSettingsPressed,
    required this.onRefreshPressed,
    required this.onRequestAppNotificationsPressed,
  });

  /// Whether Android Notification Listener access is granted.
  final bool isNotificationAccessEnabled;

  /// Whether Dhare can post confirmation notifications on this device.
  final bool areAppNotificationsEnabled;

  /// Whether a status check is currently running.
  final bool isChecking;

  /// Callback to open Android Notification Access settings.
  final VoidCallback onOpenSettingsPressed;

  /// Callback to manually refresh permission status.
  final VoidCallback onRefreshPressed;

  /// Callback to request Android `POST_NOTIFICATIONS` permission.
  final VoidCallback onRequestAppNotificationsPressed;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    final Color statusColor = isNotificationAccessEnabled
        ? colorScheme.primary
        : colorScheme.secondary;
    final String statusLabel = isChecking
        ? 'Checking...'
        : (isNotificationAccessEnabled ? 'Active' : 'Off');

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHigh,
        borderRadius: const BorderRadius.all(Radius.circular(16)),
        border: Border.all(
          color: isNotificationAccessEnabled
              ? colorScheme.primary.withValues(alpha: 0.45)
              : colorScheme.outlineVariant,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  isNotificationAccessEnabled
                      ? Icons.notifications_active_outlined
                      : Icons.notifications_off_outlined,
                  color: statusColor,
                  size: 20,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    'Live SMS Listener',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.titleSmall?.copyWith(
                      color: colorScheme.onSurface,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.16),
                    borderRadius: const BorderRadius.all(Radius.circular(999)),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    child: Text(
                      statusLabel,
                      style: textTheme.labelSmall?.copyWith(
                        color: statusColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                IconButton(
                  onPressed: isChecking ? null : onRefreshPressed,
                  tooltip: 'Refresh notification access',
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                    Icons.refresh_rounded,
                    size: 18,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                FilledButton.tonal(
                  onPressed: onOpenSettingsPressed,
                  style: FilledButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  child: Text(
                    isNotificationAccessEnabled ? 'Settings' : 'Enable',
                  ),
                ),
              ],
            ),
            if (isNotificationAccessEnabled && !areAppNotificationsEnabled) ...[
              const SizedBox(height: AppSpacing.xs),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Allow Dhare notifications to show Review/Dismiss alerts.',
                      style: textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  TextButton(
                    onPressed: onRequestAppNotificationsPressed,
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    child: const Text('Allow Alerts'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
