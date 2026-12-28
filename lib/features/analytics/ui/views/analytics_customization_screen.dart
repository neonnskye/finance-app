import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../ui/core/widgets/app_bottom_nav_bar.dart';
import '../../domain/models/analytics_period.dart';
import '../../domain/models/analytics_preferences.dart';
import '../../domain/period.dart';
import '../providers/analytics_preferences_controller.dart';
import 'theme/analytics_theme.dart';
import 'widgets/analytics_grouped_list_card.dart';
import 'widgets/analytics_period_toggle_bar.dart';
import 'widgets/analytics_screen_header.dart';

/// Analytics Customization screen allowing the user to configure chart styles
/// (Bar Graph, Line Trend, Dot Plot) for the Main Dashboard, Sub-Dashboards,
/// and exported PDF reports, as well as the default period and dashboard layout.
///
/// Preferences are persisted locally in Drift SQLite with UUID primary keys and
/// UTC timestamps.
class AnalyticsCustomizationScreen extends StatefulWidget {
  /// Creates an [AnalyticsCustomizationScreen].
  const AnalyticsCustomizationScreen({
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
  State<AnalyticsCustomizationScreen> createState() =>
      _AnalyticsCustomizationScreenState();
}

class _AnalyticsCustomizationScreenState
    extends State<AnalyticsCustomizationScreen> {
  late final AnalyticsPreferencesController _controller;
  late AnalyticsChartStyle _mainChartStyle;
  late PeriodType _defaultPeriod;
  late AnalyticsChartStyle _subOverallChartStyle;
  late AnalyticsChartStyle _subCategoryChartStyle;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _controller =
        widget.preferencesController ?? analyticsPreferencesController;
    _hydrateFrom(_controller.preferences);
    if (!_controller.isLoaded) {
      unawaited(_loadPersisted());
    }
  }

  Future<void> _loadPersisted() async {
    try {
      final AnalyticsPreferences loaded = await _controller.load();
      if (!mounted) {
        return;
      }
      setState(() {
        _hydrateFrom(loaded);
      });
    } catch (_) {
      // Retain default draft preferences cleanly if storage fails.
    }
  }

  void _hydrateFrom(AnalyticsPreferences prefs) {
    _mainChartStyle = prefs.mainChartStyle;
    _defaultPeriod = prefs.defaultPeriod;
    _subOverallChartStyle = prefs.subOverallChartStyle;
    _subCategoryChartStyle = prefs.subCategoryChartStyle;
  }

  AnalyticsPeriod get _uiDefaultPeriod => switch (_defaultPeriod) {
    PeriodType.week => AnalyticsPeriod.weekly,
    PeriodType.month => AnalyticsPeriod.monthly,
    PeriodType.year => AnalyticsPeriod.yearly,
  };

  Future<void> _savePreferences() async {
    if (_isSaving) {
      return;
    }
    setState(() {
      _isSaving = true;
    });
    try {
      final AnalyticsPreferences updated = _controller.preferences.copyWith(
        mainChartStyle: _mainChartStyle,
        defaultPeriod: _defaultPeriod,
        subOverallChartStyle: _subOverallChartStyle,
        subCategoryChartStyle: _subCategoryChartStyle,
      );
      await _controller.save(updated);
      if (!mounted) {
        return;
      }
      setState(() {
        _isSaving = false;
      });
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            backgroundColor: AnalyticsTheme.surface,
            content: Text(
              'Analytics preferences saved',
              style: TextStyle(color: AnalyticsTheme.textPrimary),
            ),
          ),
        );
      Navigator.of(context).maybePop(updated);
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _isSaving = false;
      });
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            backgroundColor: AnalyticsTheme.expenseRed,
            content: Text('Could not save preferences: $error'),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    // Screen background color & top ambient glow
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
            child: CustomScrollView(
              slivers: [
                // Top bar: back button & "Analytics Customization" title (analytics_screen_header.dart)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(18, 14, 18, 20),
                  sliver: SliverToBoxAdapter(
                    child: AnalyticsActionHeader(
                      title: 'Analytics Customization',
                      onBackPressed: widget.onBackPressed,
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(18, 0, 18, 20),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const AnalyticsSectionLabel(
                          title: 'Main Dashboard Customization',
                        ),
                        _ChartStyleGroupCard(
                          subtitle: 'Chart Style & Reports',
                          selected: _mainChartStyle,
                          onSelected: (AnalyticsChartStyle style) {
                            setState(() {
                              _mainChartStyle = style;
                            });
                          },
                        ),
                        const SizedBox(height: 12),
                        // Default Period card & Weekly / Monthly / Yearly toggle bar (analytics_period_toggle_bar.dart)
                        DecoratedBox(
                          decoration: AnalyticsTheme.insetBoxDecoration,
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Default Period',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: AnalyticsTheme.textSecondary,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                AnalyticsPeriodToggleBar(
                                  selectedPeriod: _uiDefaultPeriod,
                                  onPeriodSelected: (AnalyticsPeriod period) {
                                    setState(() {
                                      _defaultPeriod = switch (period) {
                                        AnalyticsPeriod.weekly =>
                                          PeriodType.week,
                                        AnalyticsPeriod.monthly =>
                                          PeriodType.month,
                                        AnalyticsPeriod.yearly =>
                                          PeriodType.year,
                                      };
                                    });
                                  },
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(18, 0, 18, 22),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const AnalyticsSectionLabel(
                          title: 'Sub Dashboard Customization',
                        ),
                        DecoratedBox(
                          decoration: AnalyticsTheme.insetBoxDecoration,
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        'Chart Style & Data Grouping',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                          color: AnalyticsTheme.textSecondary,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    // "Overall Trend" green right-side label (size & color)
                                    Text(
                                      'Overall Trend',
                                      maxLines: 1,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                        color: AnalyticsTheme.primaryLime,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                _ChartStyleRow(
                                  selected: _subOverallChartStyle,
                                  onSelected: (AnalyticsChartStyle style) {
                                    setState(() {
                                      _subOverallChartStyle = style;
                                    });
                                  },
                                ),
                                const SizedBox(height: 16),
                                // "Category Breakdown" green right-side label (size & color)
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: Text(
                                    'Category Breakdown',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: AnalyticsTheme.primaryLime,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 8),
                                _ChartStyleRow(
                                  selected: _subCategoryChartStyle,
                                  onSelected: (AnalyticsChartStyle style) {
                                    setState(() {
                                      _subCategoryChartStyle = style;
                                    });
                                  },
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(18, 4, 18, 28),
                  // Save Preferences button: green fill, text color & font size
                  sliver: SliverToBoxAdapter(
                    child: SizedBox(
                      width: double.infinity,
                      height: 54,
                      child: FilledButton(
                        onPressed: _isSaving ? null : _savePreferences,
                        style: FilledButton.styleFrom(
                          backgroundColor: AnalyticsTheme.primaryLime,
                          foregroundColor: AnalyticsTheme.onLime,
                          shape: const RoundedRectangleBorder(
                            borderRadius: BorderRadius.all(
                              Radius.circular(999),
                            ),
                          ),
                        ),
                        child: _isSaving
                            ? SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.2,
                                  color: AnalyticsTheme.onLime,
                                ),
                              )
                            : const Text(
                                'Save Preferences',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                ),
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

class _ChartStyleGroupCard extends StatelessWidget {
  const _ChartStyleGroupCard({
    required this.subtitle,
    required this.selected,
    required this.onSelected,
  });

  final String subtitle;
  final AnalyticsChartStyle selected;
  final ValueChanged<AnalyticsChartStyle> onSelected;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: AnalyticsTheme.insetBoxDecoration,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              subtitle,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AnalyticsTheme.textSecondary,
              ),
            ),
            const SizedBox(height: 10),
            _ChartStyleRow(selected: selected, onSelected: onSelected),
          ],
        ),
      ),
    );
  }
}

class _ChartStyleRow extends StatelessWidget {
  const _ChartStyleRow({required this.selected, required this.onSelected});

  final AnalyticsChartStyle selected;
  final ValueChanged<AnalyticsChartStyle> onSelected;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (int i = 0; i < AnalyticsChartStyle.values.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: _ChartStyleTile(
              style: AnalyticsChartStyle.values[i],
              selected: selected == AnalyticsChartStyle.values[i],
              onTap: () => onSelected(AnalyticsChartStyle.values[i]),
            ),
          ),
        ],
      ],
    );
  }
}

class _ChartStyleTile extends StatelessWidget {
  const _ChartStyleTile({
    required this.style,
    required this.selected,
    required this.onTap,
  });

  final AnalyticsChartStyle style;
  final bool selected;
  final VoidCallback onTap;

  ({IconData icon, Color color}) _iconData() {
    // Bar Graph, Line Trend & Dot Plot icon colors
    return switch (style) {
      AnalyticsChartStyle.bar => (
        icon: Icons.bar_chart_rounded,
        color: AnalyticsTheme.primaryLime,
      ),
      AnalyticsChartStyle.line => (
        icon: Icons.show_chart_rounded,
        color: AnalyticsTheme.goalBlue,
      ),
      AnalyticsChartStyle.dotPlot => (
        icon: Icons.scatter_plot_rounded,
        color: const Color(0xFFA855F7),
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final ({IconData icon, Color color}) iconInfo = _iconData();

    // Chart style tile: selected green tint/border, checkmark circle & label color
    return Material(
      color: selected
          ? AnalyticsTheme.primaryLime.withValues(alpha: 0.08)
          : AnalyticsTheme.surfaceElevated,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.all(Radius.circular(14)),
        side: BorderSide(
          color: selected
              ? AnalyticsTheme.primaryLime
              : AnalyticsTheme.borderSubtle,
          width: selected ? 1.5 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 12, 10, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Icon(iconInfo.icon, color: iconInfo.color, size: 22),
                  if (selected)
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: AnalyticsTheme.primaryLime,
                        shape: BoxShape.circle,
                      ),
                      child: SizedBox(
                        width: 18,
                        height: 18,
                        child: Icon(
                          Icons.check_rounded,
                          size: 13,
                          color: AnalyticsTheme.onLime,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                style.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: selected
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
