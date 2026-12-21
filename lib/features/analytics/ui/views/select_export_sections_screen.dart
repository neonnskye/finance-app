import 'package:material_ui/material_ui.dart';

import '../../../../ui/core/widgets/app_bottom_nav_bar.dart';
import '../../domain/export/report_export_models.dart';
import 'theme/analytics_theme.dart';
import 'widgets/analytics_header_glow.dart';

/// Module selection screen allowing the user to pick which Analytics and
/// Transaction History sections to include in an exported report.
class SelectExportSectionsScreen extends StatefulWidget {
  /// Creates a [SelectExportSectionsScreen].
  const SelectExportSectionsScreen({
    super.key,
    required this.initialSelection,
    this.onNavTabSelected,
  });

  /// Initially selected report sections.
  final Set<ReportSection> initialSelection;

  /// Optional bottom navigation bar handler.
  final ValueChanged<AppNavTab>? onNavTabSelected;

  @override
  State<SelectExportSectionsScreen> createState() =>
      _SelectExportSectionsScreenState();
}

class _SelectExportSectionsScreenState
    extends State<SelectExportSectionsScreen> {
  late Set<ReportSection> _selected;

  @override
  void initState() {
    super.initState();
    _selected = Set<ReportSection>.from(widget.initialSelection);
  }

  bool get _allSelected => _selected.length == ReportSection.values.length;

  void _toggleAll() {
    setState(() {
      if (_allSelected) {
        _selected.clear();
      } else {
        _selected = Set<ReportSection>.from(ReportSection.values);
      }
    });
  }

  void _toggleSection(ReportSection section) {
    setState(() {
      if (_selected.contains(section)) {
        _selected.remove(section);
      } else {
        _selected.add(section);
      }
    });
  }

  void _confirm() {
    if (_selected.isEmpty) {
      return;
    }
    Navigator.of(context).pop(Set<ReportSection>.unmodifiable(_selected));
  }

  static ({Color color, IconData icon}) _badgeFor(ReportSection section) {
    return switch (section) {
      ReportSection.overview => (
        color: AnalyticsTheme.incomeBadge,
        icon: Icons.pie_chart_rounded,
      ),
      ReportSection.transactions => (
        color: const Color(0xFF6366F1),
        icon: Icons.receipt_long_rounded,
      ),
      ReportSection.income => (
        color: const Color(0xFF16A34A),
        icon: Icons.trending_up_rounded,
      ),
      ReportSection.expenses => (
        color: AnalyticsTheme.expenseRed,
        icon: Icons.trending_down_rounded,
      ),
      ReportSection.goalSavings => (
        color: AnalyticsTheme.goalBlue,
        icon: Icons.track_changes_rounded,
      ),
      ReportSection.expensePrediction => (
        color: const Color(0xFFE11D48),
        icon: Icons.query_stats_rounded,
      ),
      ReportSection.spendingAnomalies => (
        color: AnalyticsTheme.anomalyOrange,
        icon: Icons.warning_amber_rounded,
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final int total = ReportSection.values.length;
    final int count = _selected.length;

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
                  padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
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
                          'Select Modules',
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
                          onTap: _toggleAll,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                            child: Text(
                              _allSelected ? 'Clear All' : 'Select All',
                              style: const TextStyle(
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
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: AnalyticsTheme.primaryLime.withValues(alpha: 0.10),
                      borderRadius: const BorderRadius.all(Radius.circular(14)),
                      border: Border.all(
                        color: AnalyticsTheme.primaryLime.withValues(
                          alpha: 0.28,
                        ),
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 11,
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.checklist_rounded,
                            size: 18,
                            color: AnalyticsTheme.primaryLime,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              '$count of $total modules selected',
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: AnalyticsTheme.primaryLime,
                                fontFeatures: AnalyticsTheme.tabularFigures,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
                    children: [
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
                                i < ReportSection.values.length;
                                i++
                              ) ...[
                                if (i > 0)
                                  const Divider(
                                    height: 1,
                                    thickness: 1,
                                    indent: 69,
                                    endIndent: 14,
                                    color: AnalyticsTheme.dividerHairline,
                                  ),
                                _ModuleSelectionRow(
                                  section: ReportSection.values[i],
                                  badge: _badgeFor(ReportSection.values[i]),
                                  selected: _selected.contains(
                                    ReportSection.values[i],
                                  ),
                                  onTap: () =>
                                      _toggleSection(ReportSection.values[i]),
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
                      onPressed: count == 0 ? null : _confirm,
                      style: FilledButton.styleFrom(
                        backgroundColor: AnalyticsTheme.primaryLime,
                        foregroundColor: AnalyticsTheme.onLime,
                        disabledBackgroundColor: AnalyticsTheme.surface,
                        disabledForegroundColor: AnalyticsTheme.textMuted,
                        shape: const RoundedRectangleBorder(
                          borderRadius: BorderRadius.all(Radius.circular(999)),
                        ),
                      ),
                      child: Text(
                        count == 0
                            ? 'Select at least one module'
                            : 'Confirm Selection',
                        style: const TextStyle(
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

class _ModuleSelectionRow extends StatelessWidget {
  const _ModuleSelectionRow({
    required this.section,
    required this.badge,
    required this.selected,
    required this.onTap,
  });

  final ReportSection section;
  final ({Color color, IconData icon}) badge;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        splashColor: AnalyticsTheme.primaryLime.withValues(alpha: 0.08),
        highlightColor: Colors.white.withValues(alpha: 0.04),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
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
                  width: AnalyticsTheme.badgeSize,
                  height: AnalyticsTheme.badgeSize,
                  child: Icon(badge.icon, color: Colors.white, size: 20),
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      section.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AnalyticsTheme.rowTitleStyle,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      section.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AnalyticsTheme.rowSubtitleStyle,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: selected
                      ? AnalyticsTheme.primaryLime
                      : Colors.transparent,
                  borderRadius: const BorderRadius.all(Radius.circular(7)),
                  border: Border.all(
                    color: selected
                        ? AnalyticsTheme.primaryLime
                        : AnalyticsTheme.textMuted,
                    width: 1.6,
                  ),
                ),
                child: selected
                    ? const Icon(
                        Icons.check_rounded,
                        size: 16,
                        color: AnalyticsTheme.onLime,
                      )
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
