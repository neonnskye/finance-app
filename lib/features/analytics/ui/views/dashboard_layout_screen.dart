import 'package:material_ui/material_ui.dart';

import '../../../../ui/core/widgets/app_bottom_nav_bar.dart';
import '../../domain/models/analytics_preferences.dart';
import '../providers/analytics_preferences_controller.dart';
import 'theme/analytics_theme.dart';
import 'widgets/analytics_header_glow.dart';
import 'widgets/analytics_inset_section.dart';

/// Dashboard Layout customization screen allowing the user to pin, hide,
/// reorder, and reset active cards/sections on the Main Financial Analytics
/// Dashboard.
class DashboardLayoutScreen extends StatefulWidget {
  /// Creates a [DashboardLayoutScreen].
  const DashboardLayoutScreen({
    super.key,
    required this.initialVisibleWidgets,
    this.preferencesController,
    this.onNavTabSelected,
  });

  /// Initial ordered list of active dashboard widgets.
  final List<DashboardWidgetId> initialVisibleWidgets;

  /// Optional controller override for direct saving if opened standalone.
  final AnalyticsPreferencesController? preferencesController;

  /// Optional bottom navigation bar handler.
  final ValueChanged<AppNavTab>? onNavTabSelected;

  @override
  State<DashboardLayoutScreen> createState() => _DashboardLayoutScreenState();
}

class _DashboardLayoutScreenState extends State<DashboardLayoutScreen> {
  late List<DashboardWidgetId> _activeWidgets;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _activeWidgets = List<DashboardWidgetId>.from(widget.initialVisibleWidgets);
  }

  List<DashboardWidgetId> get _availableToAdd => DashboardWidgetId.allAvailable
      .where((DashboardWidgetId id) => !_activeWidgets.contains(id))
      .toList(growable: false);

  void _removeWidget(DashboardWidgetId id) {
    if (_activeWidgets.length <= 1) {
      return;
    }
    setState(() {
      _activeWidgets.remove(id);
    });
  }

  void _addWidget(DashboardWidgetId id) {
    if (_activeWidgets.contains(id)) {
      return;
    }
    setState(() {
      _activeWidgets.add(id);
    });
  }

  void _moveUp(int index) {
    if (index <= 0) {
      return;
    }
    setState(() {
      final DashboardWidgetId item = _activeWidgets.removeAt(index);
      _activeWidgets.insert(index - 1, item);
    });
  }

  void _moveDown(int index) {
    if (index >= _activeWidgets.length - 1) {
      return;
    }
    setState(() {
      final DashboardWidgetId item = _activeWidgets.removeAt(index);
      _activeWidgets.insert(index + 1, item);
    });
  }

  void _resetLayout() {
    setState(() {
      _activeWidgets = List<DashboardWidgetId>.from(
        DashboardWidgetId.defaultOrder,
      );
    });
  }

  Future<void> _confirmLayout() async {
    if (_isSaving) {
      return;
    }
    final List<DashboardWidgetId> result = List<DashboardWidgetId>.unmodifiable(
      _activeWidgets,
    );
    final AnalyticsPreferencesController? controller =
        widget.preferencesController;
    if (controller != null) {
      setState(() {
        _isSaving = true;
      });
      try {
        await controller.save(
          controller.preferences.copyWith(visibleWidgets: result),
        );
      } finally {
        if (mounted) {
          setState(() {
            _isSaving = false;
          });
        }
      }
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            backgroundColor: AnalyticsTheme.surface,
            content: Text(
              'Dashboard layout saved',
              style: TextStyle(color: AnalyticsTheme.textPrimary),
            ),
          ),
        );
    }
    Navigator.of(context).pop(result);
  }

  static ({Color color, IconData icon}) _badgeFor(DashboardWidgetId id) {
    return switch (id) {
      DashboardWidgetId.cashflowTrend => (
        color: const Color(0xFF16A34A),
        icon: Icons.bar_chart_rounded,
      ),
      DashboardWidgetId.incomeGraph => (
        color: AnalyticsTheme.incomeBadge,
        icon: Icons.trending_up_rounded,
      ),
      DashboardWidgetId.expensesGraph => (
        color: AnalyticsTheme.expenseRed,
        icon: Icons.trending_down_rounded,
      ),
      DashboardWidgetId.goalsGraph => (
        color: AnalyticsTheme.goalBlue,
        icon: Icons.track_changes_rounded,
      ),
      DashboardWidgetId.predictionGraph => (
        color: const Color(0xFFE11D48),
        icon: Icons.query_stats_rounded,
      ),
      DashboardWidgetId.anomalyGraph => (
        color: AnalyticsTheme.anomalyOrange,
        icon: Icons.warning_amber_rounded,
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final List<DashboardWidgetId> hidden = _availableToAdd;

    return Scaffold(
      backgroundColor: AnalyticsTheme.canvas,
      bottomNavigationBar: widget.onNavTabSelected == null
          ? null
          : AppBottomNavBar(
              selectedTab: AppNavTab.analytics,
              onTabSelected: widget.onNavTabSelected,
            ),
      body: Stack(
        children: [
          const AnalyticsTopGlowBackdrop(),
          SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
                  child: Row(
                    children: [
                      Material(
                        color: AnalyticsTheme.controlFill,
                        shape: const RoundedRectangleBorder(
                          borderRadius: BorderRadius.all(
                            Radius.circular(AnalyticsTheme.backButtonRadius),
                          ),
                          side: BorderSide(
                            color: AnalyticsTheme.borderControl,
                            width: 1,
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () => Navigator.of(context).maybePop(),
                          child: const SizedBox(
                            width: AnalyticsTheme.backButtonSize,
                            height: AnalyticsTheme.backButtonSize,
                            child: Icon(
                              Icons.chevron_left,
                              color: AnalyticsTheme.textPrimary,
                              size: 22,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Text(
                          'Dashboard Layout',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AnalyticsTheme.headerTitleStyle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Material(
                        color: AnalyticsTheme.primaryLime,
                        borderRadius: const BorderRadius.all(
                          Radius.circular(999),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: _resetLayout,
                          child: const Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                            child: Text(
                              'Reset',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: AnalyticsTheme.onLime,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
                    children: [
                      const AnalyticsSectionLabel(
                        title: 'Pinned Dashboard Graphs',
                      ),
                      DecoratedBox(
                        decoration: AnalyticsTheme.insetBoxDecoration,
                        child: ClipRRect(
                          borderRadius: const BorderRadius.all(
                            Radius.circular(AnalyticsTheme.insetRadius),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              for (
                                int i = 0;
                                i < _activeWidgets.length;
                                i++
                              ) ...[
                                if (i > 0)
                                  const Divider(
                                    height: 1,
                                    thickness: 1,
                                    indent: 68,
                                    endIndent: 14,
                                    color: AnalyticsTheme.dividerHairline,
                                  ),
                                _ActiveLayoutRow(
                                  widgetId: _activeWidgets[i],
                                  badge: _badgeFor(_activeWidgets[i]),
                                  canMoveUp: i > 0,
                                  canMoveDown: i < _activeWidgets.length - 1,
                                  canRemove: _activeWidgets.length > 1,
                                  onMoveUp: () => _moveUp(i),
                                  onMoveDown: () => _moveDown(i),
                                  onRemove: () =>
                                      _removeWidget(_activeWidgets[i]),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 22),
                      const AnalyticsSectionLabel(
                        title: 'Sub-Analytics Graphs to Add',
                      ),
                      if (hidden.isEmpty)
                        const DecoratedBox(
                          decoration: AnalyticsTheme.insetBoxDecoration,
                          child: Padding(
                            padding: EdgeInsets.all(16),
                            child: Text(
                              'All sub-analytics graphs are pinned to your main dashboard.',
                              style: AnalyticsTheme.rowSubtitleStyle,
                            ),
                          ),
                        )
                      else
                        DecoratedBox(
                          decoration: AnalyticsTheme.insetBoxDecoration,
                          child: ClipRRect(
                            borderRadius: const BorderRadius.all(
                              Radius.circular(AnalyticsTheme.insetRadius),
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                for (int i = 0; i < hidden.length; i++) ...[
                                  if (i > 0)
                                    const Divider(
                                      height: 1,
                                      thickness: 1,
                                      indent: 68,
                                      endIndent: 14,
                                      color: AnalyticsTheme.dividerHairline,
                                    ),
                                  _HiddenLayoutRow(
                                    widgetId: hidden[i],
                                    badge: _badgeFor(hidden[i]),
                                    onAdd: () => _addWidget(hidden[i]),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 18),
                  child: SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: FilledButton(
                      onPressed: _isSaving ? null : _confirmLayout,
                      style: FilledButton.styleFrom(
                        backgroundColor: AnalyticsTheme.primaryLime,
                        foregroundColor: AnalyticsTheme.onLime,
                        shape: const RoundedRectangleBorder(
                          borderRadius: BorderRadius.all(Radius.circular(999)),
                        ),
                      ),
                      child: const Text(
                        'Apply Layout',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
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

class _ActiveLayoutRow extends StatelessWidget {
  const _ActiveLayoutRow({
    required this.widgetId,
    required this.badge,
    required this.canMoveUp,
    required this.canMoveDown,
    required this.canRemove,
    required this.onMoveUp,
    required this.onMoveDown,
    required this.onRemove,
  });

  final DashboardWidgetId widgetId;
  final ({Color color, IconData icon}) badge;
  final bool canMoveUp;
  final bool canMoveDown;
  final bool canRemove;
  final VoidCallback onMoveUp;
  final VoidCallback onMoveDown;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      child: Row(
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: badge.color,
              borderRadius: const BorderRadius.all(
                Radius.circular(AnalyticsTheme.badgeRadius),
              ),
            ),
            child: SizedBox(
              width: 38,
              height: 38,
              child: Icon(badge.icon, color: Colors.white, size: 19),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  widgetId.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AnalyticsTheme.rowTitleStyle,
                ),
                const SizedBox(height: 2),
                Text(
                  widgetId.subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AnalyticsTheme.rowSubtitleStyle,
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: canMoveUp ? onMoveUp : null,
            tooltip: 'Move up',
            visualDensity: VisualDensity.compact,
            icon: Icon(
              Icons.keyboard_arrow_up_rounded,
              size: 20,
              color: canMoveUp
                  ? AnalyticsTheme.textSecondary
                  : AnalyticsTheme.textMuted.withValues(alpha: 0.35),
            ),
          ),
          IconButton(
            onPressed: canMoveDown ? onMoveDown : null,
            tooltip: 'Move down',
            visualDensity: VisualDensity.compact,
            icon: Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 20,
              color: canMoveDown
                  ? AnalyticsTheme.textSecondary
                  : AnalyticsTheme.textMuted.withValues(alpha: 0.35),
            ),
          ),
          IconButton(
            onPressed: canRemove ? onRemove : null,
            tooltip: 'Hide widget',
            visualDensity: VisualDensity.compact,
            icon: Icon(
              Icons.remove_circle_outline_rounded,
              size: 20,
              color: canRemove
                  ? AnalyticsTheme.expenseRed
                  : AnalyticsTheme.textMuted.withValues(alpha: 0.35),
            ),
          ),
        ],
      ),
    );
  }
}

class _HiddenLayoutRow extends StatelessWidget {
  const _HiddenLayoutRow({
    required this.widgetId,
    required this.badge,
    required this.onAdd,
  });

  final DashboardWidgetId widgetId;
  final ({Color color, IconData icon}) badge;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: badge.color,
              borderRadius: const BorderRadius.all(
                Radius.circular(AnalyticsTheme.badgeRadius),
              ),
            ),
            child: SizedBox(
              width: 38,
              height: 38,
              child: Icon(badge.icon, color: Colors.white, size: 19),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  widgetId.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AnalyticsTheme.rowTitleStyle,
                ),
                const SizedBox(height: 2),
                Text(
                  widgetId.subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AnalyticsTheme.rowSubtitleStyle,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          OutlinedButton(
            onPressed: onAdd,
            style: OutlinedButton.styleFrom(
              foregroundColor: AnalyticsTheme.primaryLime,
              side: BorderSide(
                color: AnalyticsTheme.primaryLime.withValues(alpha: 0.65),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              minimumSize: const Size(0, 32),
              shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.all(Radius.circular(999)),
              ),
            ),
            child: const Text(
              '+ Add',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}
