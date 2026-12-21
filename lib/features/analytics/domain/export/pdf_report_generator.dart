import 'dart:math' as math;
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../data/models/expense_entry.dart';
import '../../ui/formatters/analytics_money_formatter.dart';
import '../anomaly_detector.dart';
import '../goal_savings_calculator.dart';
import '../grouping_calculator.dart';
import '../period.dart';
import '../prediction_calculator.dart';
import 'analytics_report_builder.dart';
import 'report_export_models.dart';

/// Pure-Dart generator that produces a styled, multi-page executive PDF report
/// from an [AnalyticsReportSnapshot].
///
/// Design language follows the clean FinPulse executive report templates:
/// dark charcoal page banner (`#14171A`) with neon-lime accent (`#A3F01A`),
/// crisp white print body, rounded KPI summary cards, vector bar/line charts,
/// and paginated hairline tables.
class PdfReportGenerator {
  /// Creates a [PdfReportGenerator].
  const PdfReportGenerator();

  static const PdfColor _bannerBg = PdfColor.fromInt(0xFF14171A);
  static const PdfColor _limeAccent = PdfColor.fromInt(0xFFA3F01A);
  static const PdfColor _incomeGreen = PdfColor.fromInt(0xFF3E8E00);
  static const PdfColor _incomeBar = PdfColor.fromInt(0xFF8BE81E);
  static const PdfColor _expenseRed = PdfColor.fromInt(0xFFE1364A);
  static const PdfColor _expenseBar = PdfColor.fromInt(0xFFF05568);
  static const PdfColor _goalBlue = PdfColor.fromInt(0xFF0E94D4);
  static const PdfColor _goalBar = PdfColor.fromInt(0xFF28B5F4);
  static const PdfColor _neutralBar = PdfColor.fromInt(0xFF64748B);
  static const PdfColor _inkPrimary = PdfColor.fromInt(0xFF111827);
  static const PdfColor _inkSecondary = PdfColor.fromInt(0xFF6B7280);
  static const PdfColor _cardBg = PdfColor.fromInt(0xFFF8F9FA);
  static const PdfColor _borderLight = PdfColor.fromInt(0xFFE5E7EB);
  static const PdfColor _gridLine = PdfColor.fromInt(0xFFECEFF3);

  static const pw.EdgeInsets _contentPadding = pw.EdgeInsets.symmetric(
    horizontal: 32,
  );

  /// Generates PDF bytes for [snapshot].
  Future<Uint8List> generate(AnalyticsReportSnapshot snapshot) async {
    final pw.Document doc = pw.Document(
      title: 'FinPulse Financial Analytics Report',
      author: 'FinPulse',
      creator: 'FinPulse Analytics',
    );

    final pw.ThemeData theme = pw.ThemeData.withFont(
      base: pw.Font.helvetica(),
      bold: pw.Font.helveticaBold(),
    );

    if (snapshot.includes(ReportSection.overview)) {
      _addOverviewPage(doc, theme, snapshot);
    }
    if (snapshot.includes(ReportSection.income)) {
      _addIncomePage(doc, theme, snapshot);
    }
    if (snapshot.includes(ReportSection.expenses)) {
      _addExpensesPage(doc, theme, snapshot);
    }
    if (snapshot.includes(ReportSection.goalSavings)) {
      _addGoalsPage(doc, theme, snapshot);
    }
    if (snapshot.includes(ReportSection.expensePrediction)) {
      _addPredictionPage(doc, theme, snapshot);
    }
    if (snapshot.includes(ReportSection.spendingAnomalies)) {
      _addAnomaliesPage(doc, theme, snapshot);
    }
    if (snapshot.includes(ReportSection.transactions)) {
      _addTransactionsPage(doc, theme, snapshot);
    }

    return doc.save();
  }

  pw.PageTheme _buildPageTheme(pw.ThemeData theme) {
    return pw.PageTheme(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(0, 0, 0, 24),
      theme: theme,
    );
  }

  pw.Widget _padded(pw.Widget child, {double top = 0, double bottom = 0}) {
    return pw.Padding(
      padding: pw.EdgeInsets.fromLTRB(32, top, 32, bottom),
      child: child,
    );
  }

  pw.Widget _buildHeaderBanner({
    required AnalyticsReportSnapshot snapshot,
    required String title,
    required String subtitle,
  }) {
    final String meta =
        '${_ascii(snapshot.accountLabel)}   /   ${_ascii(snapshot.periodLabel)}   /   ${_ascii(snapshot.currencyCode)}';
    return pw.Container(
      width: double.infinity,
      color: _bannerBg,
      margin: const pw.EdgeInsets.only(bottom: 18),
      padding: const pw.EdgeInsets.fromLTRB(32, 20, 32, 20),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                'Financial Analytics',
                style: pw.TextStyle(
                  color: _limeAccent,
                  fontSize: 10,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.Text(
                meta,
                style: pw.TextStyle(
                  color: PdfColors.white,
                  fontSize: 9.5,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 10),
          pw.Text(
            _ascii(title),
            style: pw.TextStyle(
              color: PdfColors.white,
              fontSize: 21,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
          pw.SizedBox(height: 4),
          pw.Text(
            _ascii(subtitle),
            style: const pw.TextStyle(
              color: PdfColor.fromInt(0xFFB4BDC6),
              fontSize: 10,
            ),
          ),
        ],
      ),
    );
  }

  pw.Widget _buildFooter(pw.Context context, AnalyticsReportSnapshot snapshot) {
    final String generated = _ascii(
      AnalyticsReportBuilder.formatColomboDate(snapshot.generatedAtUtc),
    );
    return pw.Padding(
      padding: const pw.EdgeInsets.fromLTRB(32, 10, 32, 0),
      child: pw.Column(
        mainAxisSize: pw.MainAxisSize.min,
        children: [
          pw.Divider(color: _borderLight, thickness: 0.7),
          pw.SizedBox(height: 6),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                'FinPulse Analytics Report',
                style: pw.TextStyle(
                  color: _inkPrimary,
                  fontSize: 8.5,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.Text(
                'Generated $generated   |   Page ${context.pageNumber} of ${context.pagesCount}',
                style: const pw.TextStyle(color: _inkSecondary, fontSize: 8.5),
              ),
            ],
          ),
        ],
      ),
    );
  }

  pw.Widget _sectionHeading(
    String title, {
    required PdfColor dotColor,
    String? trailing,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.fromLTRB(32, 0, 32, 10),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Row(
            children: [
              pw.Container(
                width: 6,
                height: 6,
                decoration: pw.BoxDecoration(
                  color: dotColor,
                  shape: pw.BoxShape.circle,
                ),
              ),
              pw.SizedBox(width: 7),
              pw.Text(
                _ascii(title),
                style: pw.TextStyle(
                  color: _inkPrimary,
                  fontSize: 13,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
            ],
          ),
          if (trailing != null && trailing.isNotEmpty)
            pw.Text(
              _ascii(trailing),
              style: pw.TextStyle(
                color: _inkPrimary,
                fontSize: 10.5,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
        ],
      ),
    );
  }

  pw.Widget _kpiBannerCard({
    required String label,
    required String value,
    required PdfColor valueColor,
    String? subtext,
  }) {
    return _padded(
      pw.Container(
        width: double.infinity,
        padding: const pw.EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        decoration: pw.BoxDecoration(
          color: _cardBg,
          borderRadius: const pw.BorderRadius.all(pw.Radius.circular(10)),
          border: pw.Border.all(color: _borderLight, width: 0.8),
        ),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          crossAxisAlignment: pw.CrossAxisAlignment.center,
          children: [
            pw.Expanded(
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    _ascii(label),
                    style: pw.TextStyle(
                      color: _inkPrimary,
                      fontSize: 11,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  if (subtext != null && subtext.isNotEmpty) ...[
                    pw.SizedBox(height: 3),
                    pw.Text(
                      _ascii(subtext),
                      style: const pw.TextStyle(
                        color: _inkSecondary,
                        fontSize: 9,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            pw.SizedBox(width: 12),
            pw.Text(
              _ascii(value),
              style: pw.TextStyle(
                color: valueColor,
                fontSize: 18,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
      bottom: 20,
    );
  }

  pw.Widget _kpiSmallCard({
    required String label,
    required String value,
    required PdfColor valueColor,
  }) {
    return pw.Expanded(
      child: pw.Container(
        padding: const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: pw.BoxDecoration(
          color: _cardBg,
          borderRadius: const pw.BorderRadius.all(pw.Radius.circular(10)),
          border: pw.Border.all(color: _borderLight, width: 0.8),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(
              _ascii(label),
              style: pw.TextStyle(
                color: _inkPrimary,
                fontSize: 9.5,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
            pw.SizedBox(height: 6),
            pw.Text(
              _ascii(value),
              style: pw.TextStyle(
                color: valueColor,
                fontSize: 16,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Emits individual top-level row widgets so [pw.MultiPage] can paginate
  /// seamlessly across pages without overflowing.
  List<pw.Widget> _keyValueRows(
    List<(String, String)> rows, {
    PdfColor? valueColor,
  }) {
    return <pw.Widget>[
      for (int i = 0; i < rows.length; i++)
        pw.Padding(
          padding: _contentPadding,
          child: pw.Container(
            padding: const pw.EdgeInsets.symmetric(vertical: 6.5),
            decoration: pw.BoxDecoration(
              border: i < rows.length - 1
                  ? const pw.Border(
                      bottom: pw.BorderSide(color: _borderLight, width: 0.6),
                    )
                  : null,
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Expanded(
                  child: pw.Text(
                    _ascii(rows[i].$1),
                    style: const pw.TextStyle(
                      color: _inkPrimary,
                      fontSize: 9.8,
                    ),
                  ),
                ),
                pw.SizedBox(width: 12),
                pw.Text(
                  _ascii(rows[i].$2),
                  style: pw.TextStyle(
                    color: valueColor ?? _inkPrimary,
                    fontSize: 9.8,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        ),
    ];
  }

  // ---- Vector Charts ----

  pw.Widget _buildGroupedIncomeExpenseChart(List<PeriodGroupedSummary> series) {
    if (series.isEmpty) {
      return _emptyNotice('No period series data available.');
    }
    int maxVal = 0;
    for (final PeriodGroupedSummary p in series) {
      maxVal = math.max(maxVal, p.summary.totalIncome);
      maxVal = math.max(maxVal, p.summary.totalExpenses);
    }
    if (maxVal <= 0) {
      return _emptyNotice('No income or expense activity in this window.');
    }

    const double maxBarHeight = 110;
    return _padded(
      pw.SizedBox(
        height: maxBarHeight + 24,
        child: pw.Stack(
          children: [
            pw.Column(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                for (int i = 0; i < 4; i++)
                  pw.Container(height: 0.6, color: _gridLine),
              ],
            ),
            pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                for (int i = 0; i < series.length; i++)
                  pw.Expanded(
                    child: pw.Column(
                      mainAxisAlignment: pw.MainAxisAlignment.end,
                      children: [
                        pw.Row(
                          mainAxisAlignment: pw.MainAxisAlignment.center,
                          crossAxisAlignment: pw.CrossAxisAlignment.end,
                          children: [
                            pw.Container(
                              width: 14,
                              height: _barHeight(
                                series[i].summary.totalIncome,
                                maxVal,
                                maxBarHeight,
                              ),
                              decoration: const pw.BoxDecoration(
                                color: _incomeBar,
                                borderRadius: pw.BorderRadius.vertical(
                                  top: pw.Radius.circular(3),
                                ),
                              ),
                            ),
                            pw.SizedBox(width: 4),
                            pw.Container(
                              width: 14,
                              height: _barHeight(
                                series[i].summary.totalExpenses,
                                maxVal,
                                maxBarHeight,
                              ),
                              decoration: const pw.BoxDecoration(
                                color: _expenseBar,
                                borderRadius: pw.BorderRadius.vertical(
                                  top: pw.Radius.circular(3),
                                ),
                              ),
                            ),
                          ],
                        ),
                        pw.SizedBox(height: 6),
                        pw.Text(
                          _ascii(series[i].label),
                          style: pw.TextStyle(
                            fontSize: 8.5,
                            color: i == series.length - 1
                                ? _inkPrimary
                                : _inkSecondary,
                            fontWeight: i == series.length - 1
                                ? pw.FontWeight.bold
                                : pw.FontWeight.normal,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
      top: 4,
      bottom: 20,
    );
  }

  pw.Widget _buildSingleBarChart({
    required List<({String label, int amountMinor, PdfColor color})> bars,
  }) {
    if (bars.isEmpty) {
      return _emptyNotice('No chart data available.');
    }
    int maxVal = 0;
    for (final b in bars) {
      maxVal = math.max(maxVal, b.amountMinor);
    }
    if (maxVal <= 0) {
      return _emptyNotice('No values recorded in this window.');
    }

    const double maxBarHeight = 92;
    return _padded(
      pw.SizedBox(
        height: maxBarHeight + 36,
        child: pw.Stack(
          children: [
            pw.Padding(
              padding: const pw.EdgeInsets.only(top: 14, bottom: 18),
              child: pw.Column(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  for (int i = 0; i < 4; i++)
                    pw.Container(height: 0.6, color: _gridLine),
                ],
              ),
            ),
            pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                for (int i = 0; i < bars.length; i++)
                  pw.Expanded(
                    child: pw.Column(
                      mainAxisAlignment: pw.MainAxisAlignment.end,
                      children: [
                        pw.Text(
                          _ascii(
                            AnalyticsMoneyFormatter.formatCompact(
                              bars[i].amountMinor,
                            ),
                          ),
                          style: pw.TextStyle(
                            fontSize: 8,
                            color: _inkPrimary,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                        pw.SizedBox(height: 4),
                        pw.Container(
                          width: 24,
                          height: _barHeight(
                            bars[i].amountMinor,
                            maxVal,
                            maxBarHeight,
                          ),
                          decoration: pw.BoxDecoration(
                            color: bars[i].color,
                            borderRadius: const pw.BorderRadius.vertical(
                              top: pw.Radius.circular(3.5),
                            ),
                          ),
                        ),
                        pw.SizedBox(height: 6),
                        pw.Text(
                          _ascii(bars[i].label),
                          style: pw.TextStyle(
                            fontSize: 8.5,
                            color: i == bars.length - 1
                                ? _inkPrimary
                                : _inkSecondary,
                            fontWeight: i == bars.length - 1
                                ? pw.FontWeight.bold
                                : pw.FontWeight.normal,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
      bottom: 20,
    );
  }

  pw.Widget _buildLineTrendChart({
    required List<({String label, int amountMinor})> points,
    required PdfColor lineColor,
  }) {
    if (points.isEmpty) {
      return _emptyNotice('No trend data available.');
    }
    int maxVal = 0;
    for (final p in points) {
      maxVal = math.max(maxVal, p.amountMinor);
    }
    if (maxVal <= 0) {
      return _emptyNotice('No non-zero values recorded in this window.');
    }

    const double chartHeight = 92;
    return _padded(
      pw.Column(
        children: [
          pw.Row(
            children: [
              for (final p in points)
                pw.Expanded(
                  child: pw.Center(
                    child: pw.Text(
                      _ascii(
                        AnalyticsMoneyFormatter.formatCompact(p.amountMinor),
                      ),
                      style: pw.TextStyle(
                        fontSize: 8,
                        color: _inkPrimary,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          pw.SizedBox(height: 6),
          pw.SizedBox(
            width: double.infinity,
            height: chartHeight,
            child: pw.CustomPaint(
              painter: (PdfGraphics canvas, PdfPoint size) {
                canvas.setStrokeColor(_gridLine);
                canvas.setLineWidth(0.6);
                for (int g = 0; g < 4; g++) {
                  final double y = 10 + (size.y - 20) * (g / 3.0);
                  canvas.drawLine(0, y, size.x, y);
                  canvas.strokePath();
                }

                final int count = points.length;
                final List<PdfPoint> coords = <PdfPoint>[];
                for (int i = 0; i < count; i++) {
                  final double x = count == 1
                      ? size.x / 2
                      : (size.x / count) * (i + 0.5);
                  final double ratio = points[i].amountMinor / maxVal;
                  final double y = 12 + ratio * (size.y - 24);
                  coords.add(PdfPoint(x, y));
                }

                if (coords.length > 1) {
                  canvas.setStrokeColor(lineColor);
                  canvas.setLineWidth(2.0);
                  canvas.moveTo(coords.first.x, coords.first.y);
                  for (int i = 1; i < coords.length; i++) {
                    canvas.lineTo(coords[i].x, coords[i].y);
                  }
                  canvas.strokePath();
                }

                for (final PdfPoint pt in coords) {
                  canvas.setFillColor(PdfColors.white);
                  canvas.drawEllipse(pt.x, pt.y, 4.2, 4.2);
                  canvas.fillPath();
                  canvas.setFillColor(lineColor);
                  canvas.drawEllipse(pt.x, pt.y, 3.0, 3.0);
                  canvas.fillPath();
                }
              },
            ),
          ),
          pw.SizedBox(height: 6),
          pw.Row(
            children: [
              for (int i = 0; i < points.length; i++)
                pw.Expanded(
                  child: pw.Center(
                    child: pw.Text(
                      _ascii(points[i].label),
                      style: pw.TextStyle(
                        fontSize: 8.5,
                        color: i == points.length - 1
                            ? _inkPrimary
                            : _inkSecondary,
                        fontWeight: i == points.length - 1
                            ? pw.FontWeight.bold
                            : pw.FontWeight.normal,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
      bottom: 20,
    );
  }

  pw.Widget _emptyNotice(String message) {
    return _padded(
      pw.Container(
        width: double.infinity,
        padding: const pw.EdgeInsets.symmetric(horizontal: 16, vertical: 18),
        decoration: pw.BoxDecoration(
          color: _cardBg,
          borderRadius: const pw.BorderRadius.all(pw.Radius.circular(10)),
          border: pw.Border.all(color: _borderLight, width: 0.8),
        ),
        child: pw.Center(
          child: pw.Text(
            _ascii(message),
            style: const pw.TextStyle(color: _inkSecondary, fontSize: 10),
          ),
        ),
      ),
      bottom: 16,
    );
  }

  // ---- Individual Pages ----

  void _addOverviewPage(
    pw.Document doc,
    pw.ThemeData theme,
    AnalyticsReportSnapshot snapshot,
  ) {
    final String cur = snapshot.currencyCode;
    doc.addPage(
      pw.MultiPage(
        pageTheme: _buildPageTheme(theme),
        header: (pw.Context context) => _buildHeaderBanner(
          snapshot: snapshot,
          title: 'Financial Overview',
          subtitle:
              'Dashboard figures and cashflow trends (${snapshot.windowRangeLabel})',
        ),
        footer: (pw.Context context) => _buildFooter(context, snapshot),
        build: (pw.Context context) => [
          _padded(
            pw.Row(
              children: [
                _kpiSmallCard(
                  label: 'Income ($cur)',
                  value: AnalyticsMoneyFormatter.formatAmount(
                    snapshot.windowSummary.totalIncome,
                  ),
                  valueColor: _incomeGreen,
                ),
                pw.SizedBox(width: 12),
                _kpiSmallCard(
                  label: 'Expenses ($cur)',
                  value: AnalyticsMoneyFormatter.formatAmount(
                    snapshot.windowSummary.totalExpenses,
                  ),
                  valueColor: _expenseRed,
                ),
                pw.SizedBox(width: 12),
                _kpiSmallCard(
                  label: 'Goal Savings ($cur)',
                  value: AnalyticsMoneyFormatter.formatAmount(
                    snapshot.windowSummary.totalGoalSavings,
                  ),
                  valueColor: _goalBlue,
                ),
              ],
            ),
            bottom: 20,
          ),
          _sectionHeading(
            'Income vs. Expenses',
            dotColor: _incomeBar,
            trailing:
                'Net: ${AnalyticsMoneyFormatter.formatWithCode(snapshot.windowSummary.netSavings, cur)}',
          ),
          _buildGroupedIncomeExpenseChart(snapshot.periodSeries),
          _padded(_buildOverviewSeriesTable(snapshot.periodSeries, cur)),
        ],
      ),
    );
  }

  pw.Widget _buildOverviewSeriesTable(
    List<PeriodGroupedSummary> series,
    String currency,
  ) {
    return pw.Table(
      border: const pw.TableBorder(
        horizontalInside: pw.BorderSide(color: _borderLight, width: 0.6),
        bottom: pw.BorderSide(color: _borderLight, width: 0.6),
      ),
      columnWidths: const <int, pw.TableColumnWidth>{
        0: pw.FlexColumnWidth(1.5),
        1: pw.FlexColumnWidth(1.2),
        2: pw.FlexColumnWidth(1.2),
        3: pw.FlexColumnWidth(1.2),
      },
      children: [
        pw.TableRow(
          children: [
            _tableHeaderCell('Period'),
            _tableHeaderCell(
              'Income ($currency)',
              align: pw.TextAlign.right,
              color: _incomeGreen,
            ),
            _tableHeaderCell(
              'Expenses ($currency)',
              align: pw.TextAlign.right,
              color: _expenseRed,
            ),
            _tableHeaderCell('Net ($currency)', align: pw.TextAlign.right),
          ],
        ),
        for (final PeriodGroupedSummary p in series)
          pw.TableRow(
            children: [
              _tableBodyCell(p.label, bold: true),
              _tableBodyCell(
                AnalyticsMoneyFormatter.formatAmount(p.summary.totalIncome),
                align: pw.TextAlign.right,
                color: _incomeGreen,
                bold: true,
              ),
              _tableBodyCell(
                AnalyticsMoneyFormatter.formatAmount(p.summary.totalExpenses),
                align: pw.TextAlign.right,
                color: _expenseRed,
                bold: true,
              ),
              _tableBodyCell(
                AnalyticsMoneyFormatter.formatAmount(p.summary.netSavings),
                align: pw.TextAlign.right,
                bold: true,
              ),
            ],
          ),
      ],
    );
  }

  void _addIncomePage(
    pw.Document doc,
    pw.ThemeData theme,
    AnalyticsReportSnapshot snapshot,
  ) {
    final String cur = snapshot.currencyCode;
    final int total = snapshot.windowSummary.totalIncome;
    doc.addPage(
      pw.MultiPage(
        pageTheme: _buildPageTheme(theme),
        header: (pw.Context context) => _buildHeaderBanner(
          snapshot: snapshot,
          title: 'Income Analysis',
          subtitle: snapshot.windowRangeLabel,
        ),
        footer: (pw.Context context) => _buildFooter(context, snapshot),
        build: (pw.Context context) => [
          _kpiBannerCard(
            label: 'Reported Total Income',
            subtext: snapshot.windowRangeLabel,
            value: AnalyticsMoneyFormatter.formatWithCode(total, cur),
            valueColor: _incomeGreen,
          ),
          _sectionHeading('Period Trend', dotColor: _incomeBar),
          _buildLineTrendChart(
            points: snapshot.periodSeries
                .map(
                  (PeriodGroupedSummary p) =>
                      (label: p.label, amountMinor: p.summary.totalIncome),
                )
                .toList(growable: false),
            lineColor: _incomeBar,
          ),
          _sectionHeading('Income Streams', dotColor: _incomeBar),
          if (snapshot.incomeByMethod.isEmpty)
            _emptyNotice('No income recorded in this window.')
          else
            ..._keyValueRows([
              for (final IncomeMethodTotal m in snapshot.incomeByMethod)
                (
                  '${AnalyticsReportBuilder.formatDisplayLabel(m.method)} (${_share(m.totalAmount, total)})',
                  AnalyticsMoneyFormatter.formatWithCode(m.totalAmount, cur),
                ),
            ], valueColor: _incomeGreen),
        ],
      ),
    );
  }

  void _addExpensesPage(
    pw.Document doc,
    pw.ThemeData theme,
    AnalyticsReportSnapshot snapshot,
  ) {
    final String cur = snapshot.currencyCode;
    final int total = snapshot.windowSummary.totalExpenses;
    doc.addPage(
      pw.MultiPage(
        pageTheme: _buildPageTheme(theme),
        header: (pw.Context context) => _buildHeaderBanner(
          snapshot: snapshot,
          title: 'Expense Analysis',
          subtitle: snapshot.windowRangeLabel,
        ),
        footer: (pw.Context context) => _buildFooter(context, snapshot),
        build: (pw.Context context) => [
          _kpiBannerCard(
            label: 'Reported Total Expenses',
            subtext: snapshot.windowRangeLabel,
            value: AnalyticsMoneyFormatter.formatWithCode(total, cur),
            valueColor: _expenseRed,
          ),
          _sectionHeading('Spending Trend', dotColor: _expenseBar),
          _buildLineTrendChart(
            points: snapshot.periodSeries
                .map(
                  (PeriodGroupedSummary p) =>
                      (label: p.label, amountMinor: p.summary.totalExpenses),
                )
                .toList(growable: false),
            lineColor: _expenseBar,
          ),
          _sectionHeading('Expense Categories', dotColor: _expenseBar),
          if (snapshot.expensesByCategory.isEmpty)
            _emptyNotice('No expenses recorded in this window.')
          else
            ..._keyValueRows([
              for (final CategoryTotal c in snapshot.expensesByCategory)
                (
                  '${AnalyticsReportBuilder.formatDisplayLabel(c.categoryName)} (${_share(c.totalAmount, total)})',
                  AnalyticsMoneyFormatter.formatWithCode(c.totalAmount, cur),
                ),
            ], valueColor: _expenseRed),
        ],
      ),
    );
  }

  void _addGoalsPage(
    pw.Document doc,
    pw.ThemeData theme,
    AnalyticsReportSnapshot snapshot,
  ) {
    final String cur = snapshot.currencyCode;
    final int totalSaved = snapshot.goalProgress.fold<int>(
      0,
      (int sum, GoalProgress g) => sum + g.totalContributed,
    );
    doc.addPage(
      pw.MultiPage(
        pageTheme: _buildPageTheme(theme),
        header: (pw.Context context) => _buildHeaderBanner(
          snapshot: snapshot,
          title: 'Goal Savings Analysis',
          subtitle: snapshot.windowRangeLabel,
        ),
        footer: (pw.Context context) => _buildFooter(context, snapshot),
        build: (pw.Context context) => [
          _kpiBannerCard(
            label: 'Total Contributed to Goals',
            value: AnalyticsMoneyFormatter.formatWithCode(totalSaved, cur),
            valueColor: _goalBlue,
          ),
          _sectionHeading('Period Contributions', dotColor: _goalBar),
          _buildSingleBarChart(
            bars: snapshot.periodSeries
                .map(
                  (PeriodGroupedSummary p) => (
                    label: p.label,
                    amountMinor: p.summary.totalGoalSavings,
                    color: _goalBar,
                  ),
                )
                .toList(growable: false),
          ),
          _sectionHeading('Saved / Target', dotColor: _goalBar),
          if (snapshot.goalProgress.isEmpty)
            _emptyNotice(
              'No active savings goals are configured in the database yet.',
            )
          else
            ..._keyValueRows([
              for (final GoalProgress g in snapshot.goalProgress)
                (
                  '${g.goal.name} (${(g.progressRatio * 100.0).toStringAsFixed(0)}%)',
                  '${AnalyticsMoneyFormatter.formatAmount(g.totalContributed)} / '
                      '${AnalyticsMoneyFormatter.formatAmount(g.goal.targetAmount)} $cur',
                ),
            ], valueColor: _goalBlue),
        ],
      ),
    );
  }

  void _addPredictionPage(
    pw.Document doc,
    pw.ThemeData theme,
    AnalyticsReportSnapshot snapshot,
  ) {
    final String cur = snapshot.currencyCode;
    final PredictionReport? report = snapshot.predictionReport;
    final bool hasForecast =
        report != null &&
        report.overall.method != PredictionMethod.insufficientData;

    final String targetMonthLabel = report == null
        ? snapshot.periodLabel
        : PeriodHelper.labelForKey(report.targetMonthKey, PeriodType.month);

    doc.addPage(
      pw.MultiPage(
        pageTheme: _buildPageTheme(theme),
        header: (pw.Context context) => _buildHeaderBanner(
          snapshot: snapshot,
          title: 'Expense Prediction',
          subtitle: 'Shrunk Linear Regression & Monte Carlo 90% Range',
        ),
        footer: (pw.Context context) => _buildFooter(context, snapshot),
        build: (pw.Context context) {
          if (!hasForecast) {
            return [
              _emptyNotice(
                'At least 1 completed prior month of expenses is needed to forecast spending.',
              ),
            ];
          }

          final ExpensePrediction overall = report.overall;
          final List<({String label, int amountMinor, PdfColor color})> bars = [
            for (final PeriodGroupedSummary p in snapshot.predictionPast5Months)
              (
                label: p.label,
                amountMinor: p.summary.totalExpenses,
                color: _goalBar,
              ),
            (
              label: '$targetMonthLabel*',
              amountMinor: overall.predictedAmount,
              color: _expenseBar,
            ),
          ];

          final List<MapEntry<String, ExpensePrediction>> sortedCategories =
              report.byCategory.entries.toList()..sort(
                (a, b) =>
                    b.value.predictedAmount.compareTo(a.value.predictedAmount),
              );

          return [
            _kpiBannerCard(
              label: 'Expected $targetMonthLabel Expense',
              subtext: overall.hasRange
                  ? '90% Range: ${AnalyticsMoneyFormatter.formatWithCode(overall.rangeMin!, cur)} to ${AnalyticsMoneyFormatter.formatAmount(overall.rangeMax!)}'
                  : 'Based on ${overall.monthsUsed} completed month(s)',
              value: AnalyticsMoneyFormatter.formatWithCode(
                overall.predictedAmount,
                cur,
              ),
              valueColor: _expenseRed,
            ),
            _sectionHeading(
              'Actuals and Forecast',
              dotColor: _goalBar,
              trailing: '$targetMonthLabel Forecast',
            ),
            _buildSingleBarChart(bars: bars),
            _sectionHeading('Forecast Details', dotColor: _expenseBar),
            ..._keyValueRows([
              ('Target Month', report.targetMonthKey),
              ('Completed Months Used', '${overall.monthsUsed}'),
              if (overall.hasRange)
                (
                  'Monte Carlo 90% Range',
                  '${AnalyticsMoneyFormatter.formatWithCode(overall.rangeMin!, cur)} - ${AnalyticsMoneyFormatter.formatAmount(overall.rangeMax!)}',
                ),
              ('Model', _predictionMethodName(overall.method)),
            ]),
            if (sortedCategories.isNotEmpty) ...[
              pw.SizedBox(height: 16),
              _sectionHeading('Category Forecasts', dotColor: _expenseBar),
              ..._keyValueRows([
                for (final MapEntry<String, ExpensePrediction> entry
                    in sortedCategories)
                  (
                    AnalyticsReportBuilder.formatDisplayLabel(entry.key),
                    AnalyticsMoneyFormatter.formatWithCode(
                      entry.value.predictedAmount,
                      cur,
                    ),
                  ),
              ], valueColor: _expenseRed),
            ],
          ];
        },
      ),
    );
  }

  void _addAnomaliesPage(
    pw.Document doc,
    pw.ThemeData theme,
    AnalyticsReportSnapshot snapshot,
  ) {
    final String cur = snapshot.currencyCode;
    final Map<String, int> anomalyTotalByPeriod = <String, int>{};
    for (final SpendingAnomaly a in snapshot.anomalies) {
      anomalyTotalByPeriod[a.periodKey] =
          (anomalyTotalByPeriod[a.periodKey] ?? 0) + a.displayAmount;
    }

    final List<({String label, int amountMinor, PdfColor color})> bars = [
      for (final PeriodGroupedSummary p in snapshot.periodSeries)
        (
          label: p.label,
          amountMinor: p.summary.totalExpenses,
          color: (anomalyTotalByPeriod[p.periodKey] ?? 0) > 0
              ? _expenseBar
              : _neutralBar,
        ),
    ];

    doc.addPage(
      pw.MultiPage(
        pageTheme: _buildPageTheme(theme),
        header: (pw.Context context) => _buildHeaderBanner(
          snapshot: snapshot,
          title: 'Spending Anomaly Analysis',
          subtitle:
              'Rolling-Window Modified Z-Score (MAD) - ${snapshot.windowRangeLabel}',
        ),
        footer: (pw.Context context) => _buildFooter(context, snapshot),
        build: (pw.Context context) => [
          _kpiBannerCard(
            label: 'Total Anomalous Spending',
            subtext: '${snapshot.anomalies.length} alert(s) detected',
            value: AnalyticsMoneyFormatter.formatWithCode(
              snapshot.totalAnomalyAmountMinor,
              cur,
            ),
            valueColor: _expenseRed,
          ),
          _sectionHeading(
            'Period Spending (Red = Anomaly Detected)',
            dotColor: _expenseBar,
          ),
          _buildSingleBarChart(bars: bars),
          _sectionHeading(
            'Detected Anomalies',
            dotColor: _expenseBar,
            trailing: '${snapshot.anomalies.length} flagged',
          ),
          if (snapshot.anomalies.isEmpty)
            _emptyNotice(
              'No unusual spending spikes detected in this reporting window.',
            )
          else ...[
            ..._keyValueRows([
              for (final SpendingAnomaly a in snapshot.anomalies)
                (
                  '${a.periodKey} - ${AnalyticsReportBuilder.formatDisplayLabel(a.categoryName)} '
                      '(median ${AnalyticsMoneyFormatter.formatAmount(a.expected)}'
                      '${a.modifiedZScore != null ? ', M=${a.modifiedZScore!.toStringAsFixed(1)}' : ''})',
                  AnalyticsMoneyFormatter.formatWithCode(a.displayAmount, cur),
                ),
            ], valueColor: _expenseRed),
            pw.SizedBox(height: 16),
            _sectionHeading('Flagged Transactions', dotColor: _expenseBar),
            ..._keyValueRows([
              for (final SpendingAnomaly a in snapshot.anomalies)
                for (final ExpenseEntry tx in a.displayTransactions.take(6))
                  (
                    '${tx.merchant} (${AnalyticsReportBuilder.formatDisplayLabel(a.categoryName)}, '
                        '${AnalyticsReportBuilder.formatColomboDate(tx.spentAt)})',
                    AnalyticsMoneyFormatter.formatWithCode(tx.amount, cur),
                  ),
            ], valueColor: _expenseRed),
          ],
        ],
      ),
    );
  }

  void _addTransactionsPage(
    pw.Document doc,
    pw.ThemeData theme,
    AnalyticsReportSnapshot snapshot,
  ) {
    final String cur = snapshot.currencyCode;
    final List<ReportTransactionItem> items = snapshot.transactions;

    doc.addPage(
      pw.MultiPage(
        pageTheme: _buildPageTheme(theme),
        maxPages: 100,
        header: (pw.Context context) => _buildHeaderBanner(
          snapshot: snapshot,
          title: 'Transaction History',
          subtitle:
              '${snapshot.windowRangeLabel} (${items.length} transaction${items.length == 1 ? '' : 's'})',
        ),
        footer: (pw.Context context) => _buildFooter(context, snapshot),
        build: (pw.Context context) => [
          _padded(
            pw.Row(
              children: [
                _kpiSmallCard(
                  label: 'Transactions',
                  value: '${items.length}',
                  valueColor: _inkPrimary,
                ),
                pw.SizedBox(width: 12),
                _kpiSmallCard(
                  label: 'Credits ($cur)',
                  value: AnalyticsMoneyFormatter.formatAmount(
                    snapshot.transactionsCreditTotalMinor,
                  ),
                  valueColor: _incomeGreen,
                ),
                pw.SizedBox(width: 12),
                _kpiSmallCard(
                  label: 'Debits ($cur)',
                  value: AnalyticsMoneyFormatter.formatAmount(
                    snapshot.transactionsDebitTotalMinor,
                  ),
                  valueColor: _expenseRed,
                ),
              ],
            ),
            bottom: 16,
          ),
          if (items.isEmpty)
            _emptyNotice('No transactions recorded in this reporting window.')
          else
            pw.Padding(
              padding: _contentPadding,
              child: pw.TableHelper.fromTextArray(
                border: const pw.TableBorder(
                  horizontalInside: pw.BorderSide(
                    color: _borderLight,
                    width: 0.5,
                  ),
                  bottom: pw.BorderSide(color: _borderLight, width: 0.6),
                ),
                headerStyle: pw.TextStyle(
                  color: PdfColors.white,
                  fontSize: 8.5,
                  fontWeight: pw.FontWeight.bold,
                ),
                headerDecoration: const pw.BoxDecoration(color: _bannerBg),
                cellStyle: const pw.TextStyle(
                  color: _inkPrimary,
                  fontSize: 8.5,
                ),
                oddRowDecoration: const pw.BoxDecoration(color: _cardBg),
                cellPadding: const pw.EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 5,
                ),
                columnWidths: const <int, pw.TableColumnWidth>{
                  0: pw.FlexColumnWidth(1.3),
                  1: pw.FlexColumnWidth(2.1),
                  2: pw.FlexColumnWidth(1.4),
                  3: pw.FlexColumnWidth(1.2),
                  4: pw.FlexColumnWidth(1.4),
                },
                cellAlignments: const <int, pw.Alignment>{
                  0: pw.Alignment.centerLeft,
                  1: pw.Alignment.centerLeft,
                  2: pw.Alignment.centerLeft,
                  3: pw.Alignment.centerLeft,
                  4: pw.Alignment.centerRight,
                },
                headers: <String>[
                  'Date',
                  'Description',
                  'Category',
                  'Account',
                  'Amount ($cur)',
                ],
                data: <List<String>>[
                  for (final ReportTransactionItem tx in items)
                    <String>[
                      _ascii(
                        AnalyticsReportBuilder.formatColomboDate(
                          tx.occurredAtUtc,
                        ),
                      ),
                      _ascii(tx.description),
                      _ascii(tx.categoryName),
                      _ascii(tx.accountName),
                      _ascii(
                        '${tx.isCredit ? '+' : '-'}${AnalyticsMoneyFormatter.formatAmount(tx.amountMinor)}',
                      ),
                    ],
                ],
              ),
            ),
        ],
      ),
    );
  }

  pw.Widget _tableHeaderCell(
    String text, {
    pw.TextAlign align = pw.TextAlign.left,
    PdfColor color = _inkPrimary,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 7),
      child: pw.Text(
        _ascii(text),
        textAlign: align,
        style: pw.TextStyle(
          color: color,
          fontSize: 9.5,
          fontWeight: pw.FontWeight.bold,
        ),
      ),
    );
  }

  pw.Widget _tableBodyCell(
    String text, {
    pw.TextAlign align = pw.TextAlign.left,
    PdfColor color = _inkPrimary,
    bool bold = false,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 7),
      child: pw.Text(
        _ascii(text),
        textAlign: align,
        style: pw.TextStyle(
          color: color,
          fontSize: 9.5,
          fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
        ),
      ),
    );
  }

  static double _barHeight(int value, int maxVal, double maxHeight) {
    if (value <= 0 || maxVal <= 0) {
      return 3;
    }
    return math.max(4, (value / maxVal) * maxHeight);
  }

  static String _share(int part, int total) {
    if (total <= 0) {
      return '0.0%';
    }
    return '${((part / total) * 100.0).toStringAsFixed(1)}%';
  }

  static String _predictionMethodName(PredictionMethod method) {
    return switch (method) {
      PredictionMethod.shrunkLinearRegression => 'Shrunk Linear Regression',
      PredictionMethod.linearRegression => 'Linear Regression',
      PredictionMethod.simulation => 'Monte Carlo Simulation',
      PredictionMethod.averageFallback => 'Historical Average',
      PredictionMethod.insufficientData => 'Insufficient Data',
    };
  }

  /// Replaces non-WinAnsi characters so built-in Helvetica never throws font
  /// glyph warnings on any platform.
  static String _ascii(String input) {
    return input
        .replaceAll('\u2013', '-')
        .replaceAll('\u2014', '-')
        .replaceAll('\u00B7', '-')
        .replaceAll('\u2022', '-')
        .replaceAll('\u2018', "'")
        .replaceAll('\u2019', "'")
        .replaceAll('\u201C', '"')
        .replaceAll('\u201D', '"')
        .replaceAll(RegExp(r'[^\x20-\x7E]'), '');
  }
}
