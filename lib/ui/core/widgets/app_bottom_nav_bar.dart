import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

enum AppNavTab { overview, budget, analytics, goals, profile }

class AppBottomNavBar extends StatelessWidget {
  const AppBottomNavBar({
    super.key,
    required this.selectedTab,
    this.onTabSelected,
  });

  final AppNavTab selectedTab;
  final ValueChanged<AppNavTab>? onTabSelected;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final bool isDark = colorScheme.brightness == Brightness.dark;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colorScheme.surface,
        border: Border(
          top: BorderSide(
            color: isDark
                ? Colors.white.withValues(alpha: 0.08)
                : colorScheme.outlineVariant,
          ),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: AppSpacing.sm,
          ),
          child: Row(
            children: [
              Expanded(
                child: _NavItem(
                  icon: Icons.home_rounded,
                  label: 'Overview',
                  selected: selectedTab == AppNavTab.overview,
                  onTap: () => onTabSelected?.call(AppNavTab.overview),
                ),
              ),
              Expanded(
                child: _NavItem(
                  icon: Icons.schedule_rounded,
                  label: 'Budget',
                  selected: selectedTab == AppNavTab.budget,
                  onTap: () => onTabSelected?.call(AppNavTab.budget),
                ),
              ),
              Expanded(
                child: _NavItem(
                  icon: Icons.bar_chart_rounded,
                  label: 'Analytics',
                  selected: selectedTab == AppNavTab.analytics,
                  onTap: () => onTabSelected?.call(AppNavTab.analytics),
                ),
              ),
              Expanded(
                child: _NavItem(
                  icon: Icons.track_changes_rounded,
                  label: 'Goals',
                  selected: selectedTab == AppNavTab.goals,
                  onTap: () => onTabSelected?.call(AppNavTab.goals),
                ),
              ),
              Expanded(
                child: _NavItem(
                  icon: Icons.person_outline_rounded,
                  label: 'Profile',
                  selected: selectedTab == AppNavTab.profile,
                  onTap: () => onTabSelected?.call(AppNavTab.profile),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          DecoratedBox(
            decoration: ShapeDecoration(
              color: selected
                  ? colorScheme.primary.withValues(alpha: 0.16)
                  : Colors.transparent,
              shape: const StadiumBorder(),
            ),
            child: SizedBox(
              width: 52,
              height: 32,
              child: Icon(
                icon,
                color: selected
                    ? colorScheme.primary
                    : colorScheme.onSurfaceVariant,
                size: 22,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textTheme.labelSmall?.copyWith(
              color: selected
                  ? colorScheme.primary
                  : colorScheme.onSurfaceVariant,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}
