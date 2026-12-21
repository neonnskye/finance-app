import 'package:material_ui/material_ui.dart';

import '../../../../ui/core/widgets/app_bottom_nav_bar.dart';
import '../../data/export/report_export_service.dart';
import '../../data/export/report_file_saver.dart';
import '../../data/models/account_model.dart';
import '../../data/repositories/analytics_repository.dart';
import '../../domain/export/report_export_models.dart';
import '../../domain/period.dart';
import '../providers/analytics_preferences_controller.dart';
import '../providers/analytics_provider.dart';
import '../providers/export_reports_controller.dart';
import 'select_export_sections_screen.dart';
import 'theme/analytics_theme.dart';
import 'widgets/analytics_header_glow.dart';
import 'widgets/analytics_inset_section.dart';
import 'widgets/analytics_minimal_period_selector.dart';

/// Export Reports screen for generating, downloading, and sharing FinPulse
/// Analytics reports in PDF, XLSX, and JSON formats.
///
/// - Uses Weekly / Monthly / Yearly tabs where tapping **Time Period** lists
///   the latest **6** weeks, **6** months, or **6** years to choose from.
/// - Accounts stay live-synced with `AppDatabase.accountEntries` so accounts
///   added or removed in the Accounts tab update here automatically.
class ExportReportsScreen extends StatefulWidget {
  /// Creates an [ExportReportsScreen].
  const ExportReportsScreen({
    super.key,
    this.provider,
    this.repository,
    this.exportService,
    this.fileSaver,
    this.accountsStream,
    this.preferencesController,
    this.clock,
    this.onBackPressed,
    this.onNavTabSelected,
  });

  /// Optional shared [AnalyticsProvider] supplying initial period, reference
  /// date, currency, and repository.
  final AnalyticsProvider? provider;

  /// Optional [AnalyticsRepository] when launched without [provider].
  final AnalyticsRepository? repository;

  /// Optional preconfigured [ReportExportService] (useful in tests).
  final ReportExportService? exportService;

  /// Optional injectable [ReportFileSaver] (useful in tests).
  final ReportFileSaver? fileSaver;

  /// Optional reactive accounts stream override (defaults to
  /// [DriftAnalyticsDataSource.watchAccounts] when backed by Drift).
  final Stream<List<AccountModel>>? accountsStream;

  /// Optional customization preferences controller supplying the user's chosen
  /// chart style for exported PDF reports.
  final AnalyticsPreferencesController? preferencesController;

  /// Optional clock for deterministic timestamps.
  final DateTime Function()? clock;

  /// Optional back press handler.
  final VoidCallback? onBackPressed;

  /// Optional bottom navigation bar handler.
  final ValueChanged<AppNavTab>? onNavTabSelected;

  @override
  State<ExportReportsScreen> createState() => _ExportReportsScreenState();
}

class _ExportReportsScreenState extends State<ExportReportsScreen> {
  late final ExportReportsController _controller;

  @override
  void initState() {
    super.initState();
    _controller = ExportReportsController(
      provider: widget.provider,
      repository: widget.repository,
      exportService: widget.exportService,
      fileSaver: widget.fileSaver,
      accountsStream: widget.accountsStream,
      preferencesController: widget.preferencesController,
      clock: widget.clock,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _openPeriodPicker() async {
    final List<PeriodRange> options = _controller.selectablePeriodRanges;

    final String pickerTitle = switch (_controller.selectedPeriodType) {
      PeriodType.week => 'Select Week',
      PeriodType.month => 'Select Month',
      PeriodType.year => 'Select Year',
    };

    final PeriodRange? chosen = await showModalBottomSheet<PeriodRange>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AnalyticsTheme.canvas,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        side: BorderSide(color: AnalyticsTheme.borderSubtle),
      ),
      builder: (BuildContext sheetContext) {
        final double maxHeight = MediaQuery.sizeOf(sheetContext).height * 0.78;
        return ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: _PickerBottomSheet<PeriodRange>(
            title: pickerTitle,
            items: options,
            selectedKey: _controller.activeRange.key,
            keyOf: (PeriodRange r) => r.key,
            titleOf: _controller.formatPeriodOptionTitle,
            subtitleOf: (PeriodRange r) =>
                switch (_controller.selectedPeriodType) {
                  PeriodType.year => 'Jan – Dec ${r.key}',
                  PeriodType.month => r.key,
                  PeriodType.week => 'Week of ${r.key}',
                },
          ),
        );
      },
    );

    if (!mounted || chosen == null) {
      return;
    }
    _controller.selectPeriodRange(chosen);
  }

  Future<void> _openAccountPicker() async {
    await _controller.refreshAccounts();
    if (!mounted) {
      return;
    }

    final List<AccountModel> accounts = _controller.accounts;
    final List<({String? id, String name, String subtitle})> options = [
      (
        id: null,
        name: 'All Accounts',
        subtitle: '${accounts.length} linked account(s)',
      ),
      for (final AccountModel a in accounts)
        (
          id: a.id,
          name: a.name,
          subtitle: _controller.formatAccountTypeLabel(a.type),
        ),
    ];

    final ({String? id, String name, String subtitle})? chosen =
        await showModalBottomSheet<
          ({String? id, String name, String subtitle})
        >(
          context: context,
          isScrollControlled: true,
          backgroundColor: AnalyticsTheme.canvas,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            side: BorderSide(color: AnalyticsTheme.borderSubtle),
          ),
          builder: (BuildContext sheetContext) {
            final double maxHeight =
                MediaQuery.sizeOf(sheetContext).height * 0.72;
            return ConstrainedBox(
              constraints: BoxConstraints(maxHeight: maxHeight),
              child:
                  _PickerBottomSheet<
                    ({String? id, String name, String subtitle})
                  >(
                    title: 'Select Account',
                    items: options,
                    selectedKey: _controller.selectedAccountId ?? '__ALL__',
                    keyOf: (item) => item.id ?? '__ALL__',
                    titleOf: (item) => item.name,
                    subtitleOf: (item) => item.subtitle,
                  ),
            );
          },
        );

    if (!mounted || chosen == null) {
      return;
    }
    _controller.selectAccount(chosen.id);
  }

  Future<void> _openSelectSections() async {
    final Set<ReportSection>? updated = await Navigator.of(context)
        .push<Set<ReportSection>>(
          MaterialPageRoute<Set<ReportSection>>(
            builder: (BuildContext context) => SelectExportSectionsScreen(
              initialSelection: _controller.selectedSections,
              onNavTabSelected: widget.onNavTabSelected,
            ),
          ),
        );

    if (!mounted || updated == null || updated.isEmpty) {
      return;
    }
    _controller.updateSelectedSections(updated);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _controller,
      builder: (BuildContext context, Widget? child) {
        final bool busy = _controller.isBusy;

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
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
                      sliver: SliverToBoxAdapter(
                        child: AnalyticsHeaderGlow(
                          title: 'Export Reports',
                          onBackPressed: widget.onBackPressed,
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
                              title: 'Choose Export Format',
                            ),
                            DecoratedBox(
                              decoration: AnalyticsTheme.insetBoxDecoration,
                              child: Padding(
                                padding: const EdgeInsets.all(10),
                                child: Row(
                                  children: [
                                    for (
                                      int i = 0;
                                      i < ReportExportFormat.values.length;
                                      i++
                                    ) ...[
                                      if (i > 0) const SizedBox(width: 8),
                                      Expanded(
                                        child: _FormatTile(
                                          format: ReportExportFormat.values[i],
                                          selected:
                                              _controller.selectedFormat ==
                                              ReportExportFormat.values[i],
                                          onTap: busy
                                              ? null
                                              : () => _controller.selectFormat(
                                                  ReportExportFormat.values[i],
                                                ),
                                        ),
                                      ),
                                    ],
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
                              title: 'Export Scope & Filters',
                            ),
                            AnalyticsMinimalPeriodSelector(
                              selectedPeriod: _controller.uiPeriod,
                              onPeriodSelected:
                                  _controller.selectPeriodGranularity,
                            ),
                            const SizedBox(height: 12),
                            DecoratedBox(
                              decoration: AnalyticsTheme.insetBoxDecoration,
                              child: ClipRRect(
                                borderRadius: const BorderRadius.all(
                                  Radius.circular(AnalyticsTheme.insetRadius),
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    _ScopeFilterRow(
                                      label: 'Time Period',
                                      subtitle: _controller.windowRangeLabel,
                                      value: _controller.activePeriodLabel,
                                      onTap: busy ? null : _openPeriodPicker,
                                    ),
                                    const Divider(
                                      height: 1,
                                      thickness: 1,
                                      indent: 16,
                                      endIndent: 16,
                                      color: AnalyticsTheme.dividerHairline,
                                    ),
                                    _ScopeFilterRow(
                                      label: 'Accounts',
                                      subtitle: _controller.isLoadingMeta
                                          ? 'Loading accounts...'
                                          : '${_controller.accounts.length} synced account(s)',
                                      value: _controller.selectedAccountLabel,
                                      onTap: busy || _controller.isLoadingMeta
                                          ? null
                                          : _openAccountPicker,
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
                              title: 'Included Report Sections',
                            ),
                            DecoratedBox(
                              decoration: BoxDecoration(
                                color: AnalyticsTheme.surface,
                                borderRadius: const BorderRadius.all(
                                  Radius.circular(AnalyticsTheme.insetRadius),
                                ),
                                border: Border.all(
                                  color: AnalyticsTheme.primaryLime.withValues(
                                    alpha: 0.40,
                                  ),
                                  width: 1,
                                ),
                              ),
                              child: ClipRRect(
                                borderRadius: const BorderRadius.all(
                                  Radius.circular(AnalyticsTheme.insetRadius),
                                ),
                                child: Material(
                                  color: Colors.transparent,
                                  child: InkWell(
                                    onTap: busy ? null : _openSelectSections,
                                    splashColor: AnalyticsTheme.primaryLime
                                        .withValues(alpha: 0.10),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 15,
                                        vertical: 15,
                                      ),
                                      child: Row(
                                        children: [
                                          DecoratedBox(
                                            decoration: BoxDecoration(
                                              color: AnalyticsTheme.primaryLime
                                                  .withValues(alpha: 0.15),
                                              borderRadius:
                                                  const BorderRadius.all(
                                                    Radius.circular(12),
                                                  ),
                                            ),
                                            child: const SizedBox(
                                              width: 40,
                                              height: 40,
                                              child: Icon(
                                                Icons.tune_rounded,
                                                color:
                                                    AnalyticsTheme.primaryLime,
                                                size: 20,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 13),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                const Text(
                                                  'Select Analysis to Export',
                                                  style: TextStyle(
                                                    fontSize: 15,
                                                    fontWeight: FontWeight.w700,
                                                    color: AnalyticsTheme
                                                        .primaryLime,
                                                  ),
                                                ),
                                                const SizedBox(height: 2),
                                                Text(
                                                  _controller
                                                      .sectionsSummaryText,
                                                  style: AnalyticsTheme
                                                      .rowSubtitleStyle,
                                                ),
                                              ],
                                            ),
                                          ),
                                          const Icon(
                                            Icons.chevron_right_rounded,
                                            color: AnalyticsTheme.primaryLime,
                                            size: 22,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (_controller.errorMessage != null)
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
                        sliver: SliverToBoxAdapter(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: AnalyticsTheme.expenseRed.withValues(
                                alpha: 0.12,
                              ),
                              borderRadius: const BorderRadius.all(
                                Radius.circular(14),
                              ),
                              border: Border.all(
                                color: AnalyticsTheme.expenseRed.withValues(
                                  alpha: 0.45,
                                ),
                              ),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(13),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.error_outline_rounded,
                                    color: AnalyticsTheme.expenseRed,
                                    size: 20,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      _controller.errorMessage!,
                                      style: const TextStyle(
                                        fontSize: 13,
                                        color: AnalyticsTheme.textPrimary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    if (_controller.lastSavedResult != null &&
                        _controller.lastGeneratedFile != null)
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
                        sliver: SliverToBoxAdapter(
                          child: _ExportSuccessCard(
                            saved: _controller.lastSavedResult!,
                            file: _controller.lastGeneratedFile!,
                            onShare: busy ? null : _controller.shareReport,
                          ),
                        ),
                      ),
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(18, 6, 18, 28),
                      sliver: SliverToBoxAdapter(
                        child: Column(
                          children: [
                            SizedBox(
                              width: double.infinity,
                              height: 54,
                              child: FilledButton.icon(
                                onPressed: busy
                                    ? null
                                    : _controller.generateAndDownload,
                                style: FilledButton.styleFrom(
                                  backgroundColor: AnalyticsTheme.primaryLime,
                                  foregroundColor: AnalyticsTheme.onLime,
                                  disabledBackgroundColor: AnalyticsTheme
                                      .primaryLime
                                      .withValues(alpha: 0.45),
                                  shape: const RoundedRectangleBorder(
                                    borderRadius: BorderRadius.all(
                                      Radius.circular(999),
                                    ),
                                  ),
                                ),
                                icon: _controller.isExporting
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2.2,
                                          color: AnalyticsTheme.onLime,
                                        ),
                                      )
                                    : const Icon(
                                        Icons.download_rounded,
                                        size: 20,
                                      ),
                                label: Text(
                                  _controller.isExporting
                                      ? 'Downloading...'
                                      : 'Generate & Download Report',
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            SizedBox(
                              width: double.infinity,
                              height: 52,
                              child: OutlinedButton.icon(
                                onPressed: busy
                                    ? null
                                    : _controller.shareReport,
                                style: OutlinedButton.styleFrom(
                                  backgroundColor: AnalyticsTheme.surface,
                                  foregroundColor: AnalyticsTheme.textPrimary,
                                  side: const BorderSide(
                                    color: AnalyticsTheme.borderControl,
                                  ),
                                  shape: const RoundedRectangleBorder(
                                    borderRadius: BorderRadius.all(
                                      Radius.circular(999),
                                    ),
                                  ),
                                ),
                                icon: _controller.isSharing
                                    ? const SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: AnalyticsTheme.primaryLime,
                                        ),
                                      )
                                    : const Icon(Icons.share_rounded, size: 19),
                                label: Text(
                                  _controller.isSharing
                                      ? 'Sharing...'
                                      : 'Share Report',
                                  style: const TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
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
      },
    );
  }
}

class _FormatTile extends StatelessWidget {
  const _FormatTile({
    required this.format,
    required this.selected,
    required this.onTap,
  });

  final ReportExportFormat format;
  final bool selected;
  final VoidCallback? onTap;

  ({Color badgeColor, IconData icon}) _visuals() {
    return switch (format) {
      ReportExportFormat.pdf => (
        badgeColor: const Color(0xFFE11D48),
        icon: Icons.picture_as_pdf_rounded,
      ),
      ReportExportFormat.xlsx => (
        badgeColor: const Color(0xFF15803D),
        icon: Icons.table_chart_rounded,
      ),
      ReportExportFormat.json => (
        badgeColor: const Color(0xFF2563EB),
        icon: Icons.data_object_rounded,
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final ({Color badgeColor, IconData icon}) visuals = _visuals();

    return Material(
      color: selected
          ? AnalyticsTheme.primaryLime.withValues(alpha: 0.08)
          : const Color(0xFF1B1E1C),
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
        splashColor: AnalyticsTheme.primaryLime.withValues(alpha: 0.12),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 12, 10, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: visuals.badgeColor,
                      borderRadius: const BorderRadius.all(Radius.circular(9)),
                    ),
                    child: SizedBox(
                      width: 34,
                      height: 34,
                      child: Icon(visuals.icon, color: Colors.white, size: 18),
                    ),
                  ),
                  if (selected)
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        color: AnalyticsTheme.primaryLime,
                        shape: BoxShape.circle,
                      ),
                      child: SizedBox(
                        width: 20,
                        height: 20,
                        child: Icon(
                          Icons.check_rounded,
                          size: 14,
                          color: AnalyticsTheme.onLime,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                format.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: AnalyticsTheme.textPrimary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                format.subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w500,
                  color: selected
                      ? AnalyticsTheme.primaryLime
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

class _ScopeFilterRow extends StatelessWidget {
  const _ScopeFilterRow({
    required this.label,
    required this.subtitle,
    required this.value,
    required this.onTap,
  });

  final String label;
  final String subtitle;
  final String value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(label, style: AnalyticsTheme.rowTitleStyle),
                    if (subtitle.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AnalyticsTheme.rowSubtitleStyle,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 12),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 165),
                child: Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AnalyticsTheme.primaryLime,
                    fontFeatures: AnalyticsTheme.tabularFigures,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              const Icon(
                Icons.chevron_right_rounded,
                size: 19,
                color: AnalyticsTheme.textMuted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ExportSuccessCard extends StatelessWidget {
  const _ExportSuccessCard({
    required this.saved,
    required this.file,
    required this.onShare,
  });

  final SavedReportResult saved;
  final GeneratedReportFile file;
  final VoidCallback? onShare;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AnalyticsTheme.primaryLime.withValues(alpha: 0.08),
        borderRadius: const BorderRadius.all(
          Radius.circular(AnalyticsTheme.insetRadius),
        ),
        border: Border.all(
          color: AnalyticsTheme.primaryLime.withValues(alpha: 0.35),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            const DecoratedBox(
              decoration: BoxDecoration(
                color: AnalyticsTheme.primaryLime,
                shape: BoxShape.circle,
              ),
              child: SizedBox(
                width: 30,
                height: 30,
                child: Icon(
                  Icons.download_done_rounded,
                  color: AnalyticsTheme.onLime,
                  size: 18,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Downloaded (${file.formattedSize})',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: AnalyticsTheme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    saved.locationLabel,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AnalyticsTheme.rowSubtitleStyle,
                  ),
                ],
              ),
            ),
            if (onShare != null)
              IconButton(
                onPressed: onShare,
                tooltip: 'Share report',
                icon: const Icon(
                  Icons.share_rounded,
                  color: AnalyticsTheme.primaryLime,
                  size: 20,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _PickerBottomSheet<T> extends StatelessWidget {
  const _PickerBottomSheet({
    required this.title,
    required this.items,
    required this.selectedKey,
    required this.keyOf,
    required this.titleOf,
    required this.subtitleOf,
  });

  final String title;
  final List<T> items;
  final String selectedKey;
  final String Function(T) keyOf;
  final String Function(T) titleOf;
  final String Function(T) subtitleOf;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: AnalyticsTheme.textMuted.withValues(alpha: 0.5),
                  borderRadius: const BorderRadius.all(Radius.circular(999)),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 12),
              child: Text(title, style: AnalyticsTheme.headerTitleStyle),
            ),
            Flexible(
              child: DecoratedBox(
                decoration: AnalyticsTheme.insetBoxDecoration,
                child: ClipRRect(
                  borderRadius: const BorderRadius.all(
                    Radius.circular(AnalyticsTheme.insetRadius),
                  ),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: items.length,
                    separatorBuilder: (BuildContext context, int index) =>
                        const Divider(
                          height: 1,
                          thickness: 1,
                          indent: 16,
                          endIndent: 16,
                          color: AnalyticsTheme.dividerHairline,
                        ),
                    itemBuilder: (BuildContext context, int index) {
                      final T item = items[index];
                      final bool isSelected = keyOf(item) == selectedKey;
                      return Material(
                        color: isSelected
                            ? AnalyticsTheme.primaryLime.withValues(alpha: 0.08)
                            : Colors.transparent,
                        child: InkWell(
                          onTap: () => Navigator.of(context).pop(item),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 13,
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        titleOf(item),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 14.5,
                                          fontWeight: isSelected
                                              ? FontWeight.w700
                                              : FontWeight.w600,
                                          color: isSelected
                                              ? AnalyticsTheme.primaryLime
                                              : AnalyticsTheme.textPrimary,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        subtitleOf(item),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: AnalyticsTheme.rowSubtitleStyle,
                                      ),
                                    ],
                                  ),
                                ),
                                if (isSelected) ...[
                                  const SizedBox(width: 10),
                                  const Icon(
                                    Icons.check_circle_rounded,
                                    color: AnalyticsTheme.primaryLime,
                                    size: 20,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
