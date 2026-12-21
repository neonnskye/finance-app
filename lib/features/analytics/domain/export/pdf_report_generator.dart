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

/// Pure-Dart generator that produces FinPulse's modern editorial infographic
/// PDF report from an [AnalyticsReportSnapshot].
///
/// Layout structure across all analytics modules:
/// - Clean white A4 canvas with subtle top-right scope metadata
/// - Bold centered 2-line editorial title in FinPulse charcoal & accent color
/// - `Key Insight :` row with 2–3 rounded KPI cards strictly matching real
///   Analytics metrics
/// - Split metric list + vector chart (respecting [ReportChartPreference])
/// - Split vector donut chart + rounded pill progress bars using each
///   category's user/database hex color from `category_entries`
/// - Concise data-driven `Summary :` block and clean date + page footer
class PdfReportGenerator {
  /// Creates a [PdfReportGenerator].
  const PdfReportGenerator();

  static const PdfColor _charcoal = PdfColor.fromInt(0xFF151716);
  static const PdfColor _charcoalSoft = PdfColor.fromInt(0xFF232725);
  static const PdfColor _neonLime = PdfColor.fromInt(0xFFA3F01A);
  static const PdfColor _limeInk = PdfColor.fromInt(0xFF5C9E00);
  static const PdfColor _limeBar = PdfColor.fromInt(0xFF84E219);
  static const PdfColor _expenseRed = PdfColor.fromInt(0xFFFF455E);
  static const PdfColor _expenseInk = PdfColor.fromInt(0xFFE11D48);
  static const PdfColor _goalBlue = PdfColor.fromInt(0xFF32C5FF);
  static const PdfColor _goalInk = PdfColor.fromInt(0xFF0284C7);
  static const PdfColor _anomalyOrange = PdfColor.fromInt(0xFFFF7A2F);
  static const PdfColor _inkPrimary = PdfColor.fromInt(0xFF151716);
  static const PdfColor _inkSecondary = PdfColor.fromInt(0xFF4B5563);
  static const PdfColor _inkMuted = PdfColor.fromInt(0xFF6B7280);
  static const PdfColor _borderLight = PdfColor.fromInt(0xFFD1D5DB);
  static const PdfColor _gridLine = PdfColor.fromInt(0xFFE5E7EB);
  static const PdfColor _pillTrack = PdfColor.fromInt(0xFFE5E7EB);
  static const PdfColor _zebraBg = PdfColor.fromInt(0xFFF8FAFC);

  /// Fallback FinPulse palette used only when a category has no `colorHex`
  /// stored in `category_entries` (for example, legacy mock datasets).
  static const List<PdfColor> _fallbackPalette = <PdfColor>[
    PdfColor.fromInt(0xFF84E219),
    PdfColor.fromInt(0xFF151716),
    PdfColor.fromInt(0xFFFF455E),
    PdfColor.fromInt(0xFF32C5FF),
    PdfColor.fromInt(0xFFFF7A2F),
    PdfColor.fromInt(0xFF64748B),
    PdfColor.fromInt(0xFF22C55E),
    PdfColor.fromInt(0xFFFBBF24),
  ];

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
      margin: const pw.EdgeInsets.fromLTRB(38, 28, 38, 26),
      theme: theme,
    );
  }

  // ---- Shared Editorial Chrome ----

  pw.Widget _buildTopMeta(AnalyticsReportSnapshot snapshot, {String? period}) {
    final String span = period ?? snapshot.windowRangeLabel;
    final String meta =
        '${_ascii(snapshot.accountLabel)}   /   ${_ascii(span)}   /   ${_ascii(snapshot.currencyCode)}';
    return pw.Container(
      alignment: pw.Alignment.centerRight,
      padding: const pw.EdgeInsets.only(bottom: 12),
      child: pw.Text(
        meta,
        style: pw.TextStyle(
          color: _inkMuted,
          fontSize: 9,
          fontWeight: pw.FontWeight.bold,
        ),
      ),
    );
  }

  pw.Widget _buildEditorialTitle({
    required String line1,
    required String line2,
    required PdfColor accentColor,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 22),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          pw.Text(
            _ascii(line1),
            textAlign: pw.TextAlign.center,
            style: pw.TextStyle(
              color: _charcoal,
              fontSize: 27,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
          pw.SizedBox(height: 1),
          pw.Text(
            _ascii(line2),
            textAlign: pw.TextAlign.center,
            style: pw.TextStyle(
              color: accentColor,
              fontSize: 27,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  pw.Widget _buildKeyInsightRow(
    List<({String label, String value, PdfColor valueColor, bool darkFill})>
    cards,
  ) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 24),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          pw.SizedBox(
            width: 102,
            child: pw.Text(
              'Key\nInsight :',
              style: pw.TextStyle(
                color: _charcoal,
                fontSize: 19,
                fontWeight: pw.FontWeight.bold,
                lineSpacing: 2,
              ),
            ),
          ),
          pw.SizedBox(width: 10),
          pw.Expanded(
            child: pw.Row(
              children: [
                for (int i = 0; i < cards.length; i++) ...[
                  if (i > 0) pw.SizedBox(width: 9),
                  pw.Expanded(
                    child: pw.Container(
                      padding: const pw.EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 11,
                      ),
                      decoration: pw.BoxDecoration(
                        color: cards[i].darkFill ? _charcoal : PdfColors.white,
                        borderRadius: const pw.BorderRadius.all(
                          pw.Radius.circular(12),
                        ),
                        border: pw.Border.all(color: _charcoal, width: 1.3),
                      ),
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.center,
                        children: [
                          pw.Text(
                            _ascii(cards[i].label),
                            maxLines: 1,
                            style: pw.TextStyle(
                              color: cards[i].darkFill
                                  ? const PdfColor.fromInt(0xFFD1D5DB)
                                  : _inkSecondary,
                              fontSize: 8.8,
                              fontWeight: pw.FontWeight.bold,
                            ),
                          ),
                          pw.SizedBox(height: 5),
                          pw.Text(
                            _ascii(cards[i].value),
                            maxLines: 1,
                            style: pw.TextStyle(
                              color: cards[i].valueColor,
                              fontSize: 15,
                              fontWeight: pw.FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  pw.Widget _buildSectionHeading(String title) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 11),
      child: pw.Text(
        _ascii(title),
        style: pw.TextStyle(
          color: _charcoal,
          fontSize: 13.5,
          fontWeight: pw.FontWeight.bold,
        ),
      ),
    );
  }

  pw.Widget _buildMetricList(
    List<({PdfColor dotColor, String name, String value, String tag})> rows,
  ) {
    if (rows.isEmpty) {
      return _emptyBox('No data available in this period.');
    }
    return pw.Column(
      children: [
        for (int i = 0; i < rows.length; i++)
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(vertical: 7.5),
            decoration: const pw.BoxDecoration(
              border: pw.Border(
                bottom: pw.BorderSide(color: _borderLight, width: 0.7),
              ),
            ),
            child: pw.Row(
              children: [
                pw.Container(
                  width: 7,
                  height: 7,
                  decoration: pw.BoxDecoration(
                    color: rows[i].dotColor,
                    shape: pw.BoxShape.circle,
                  ),
                ),
                pw.SizedBox(width: 7),
                pw.Expanded(
                  flex: 5,
                  child: pw.Text(
                    _ascii(rows[i].name),
                    maxLines: 1,
                    style: pw.TextStyle(
                      color: _inkPrimary,
                      fontSize: 9.5,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ),
                pw.Expanded(
                  flex: 4,
                  child: pw.Text(
                    _ascii(rows[i].value),
                    maxLines: 1,
                    textAlign: pw.TextAlign.right,
                    style: const pw.TextStyle(
                      color: _inkSecondary,
                      fontSize: 9.2,
                    ),
                  ),
                ),
                if (rows[i].tag.isNotEmpty) ...[
                  pw.SizedBox(width: 8),
                  pw.SizedBox(
                    width: 44,
                    child: pw.Text(
                      _ascii(rows[i].tag),
                      maxLines: 1,
                      textAlign: pw.TextAlign.right,
                      style: pw.TextStyle(
                        color: _inkPrimary,
                        fontSize: 8.8,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }

  pw.Widget _buildSummaryBlock(String text) {
    return pw.Container(
      margin: const pw.EdgeInsets.only(top: 16),
      padding: const pw.EdgeInsets.only(top: 12),
      decoration: const pw.BoxDecoration(
        border: pw.Border(top: pw.BorderSide(color: _gridLine, width: 0.9)),
      ),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.SizedBox(
            width: 96,
            child: pw.Text(
              'Summary :',
              style: pw.TextStyle(
                color: _charcoal,
                fontSize: 12,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
          ),
          pw.SizedBox(width: 10),
          pw.Expanded(
            child: pw.Text(
              _ascii(text),
              style: const pw.TextStyle(
                color: _inkSecondary,
                fontSize: 9.3,
                lineSpacing: 3,
              ),
            ),
          ),
        ],
      ),
    );
  }

  pw.Widget _buildFooter(
    pw.Context context,
    AnalyticsReportSnapshot snapshot,
    String sectionLabel,
  ) {
    final String dateStr = _ascii(
      AnalyticsReportBuilder.formatColomboDate(snapshot.generatedAtUtc),
    );
    return pw.Padding(
      padding: const pw.EdgeInsets.only(top: 10),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            _ascii('FinPulse - $sectionLabel'),
            style: const pw.TextStyle(color: _inkMuted, fontSize: 8),
          ),
          pw.Text(
            '$dateStr  -  Page ${context.pageNumber} of ${context.pagesCount}',
            style: const pw.TextStyle(color: _inkMuted, fontSize: 8),
          ),
        ],
      ),
    );
  }

  pw.Widget _emptyBox(String message) {
    return pw.Container(
      width: double.infinity,
      padding: const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 18),
      decoration: pw.BoxDecoration(
        color: _zebraBg,
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(10)),
        border: pw.Border.all(color: _gridLine, width: 0.8),
      ),
      child: pw.Center(
        child: pw.Text(
          _ascii(message),
          style: const pw.TextStyle(color: _inkMuted, fontSize: 9.5),
        ),
      ),
    );
  }

  // ---- Vector Charts (Bar, Line, Donut, Pill Bars) ----

  pw.Widget _buildGroupedBarChart(
    List<PeriodGroupedSummary> series, {
    required ReportChartPreference preference,
  }) {
    if (series.isEmpty) {
      return _emptyBox('No period series data available.');
    }
    if (preference == ReportChartPreference.dotPlot) {
      return _buildDotPlotChart(
        rows: [
          for (final PeriodGroupedSummary p in series)
            (
              label: p.label,
              trackFromZero: false,
              dots: [
                (amountMinor: p.summary.totalIncome, color: _limeBar),
                (amountMinor: p.summary.totalExpenses, color: _expenseRed),
              ],
            ),
        ],
        legend: [
          (color: _limeBar, label: 'Income'),
          (color: _expenseRed, label: 'Expenses'),
        ],
      );
    }
    if (preference == ReportChartPreference.line) {
      return _buildLineChart(
        points: series
            .map(
              (PeriodGroupedSummary p) =>
                  (label: p.label, amountMinor: p.summary.totalIncome),
            )
            .toList(growable: false),
        lineColor: _limeBar,
        legendLabel: 'Income Trend',
      );
    }

    int maxVal = 0;
    for (final PeriodGroupedSummary p in series) {
      maxVal = math.max(maxVal, p.summary.totalIncome);
      maxVal = math.max(maxVal, p.summary.totalExpenses);
    }
    if (maxVal <= 0) {
      return _emptyBox('No cashflow recorded in this window.');
    }

    const double maxBarHeight = 112;
    return pw.Column(
      children: [
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.center,
          children: [
            _legendChip(_limeBar, 'Income'),
            pw.SizedBox(width: 14),
            _legendChip(_charcoal, 'Expenses'),
          ],
        ),
        pw.SizedBox(height: 8),
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: [
            _yAxisLabels(maxVal, maxBarHeight),
            pw.SizedBox(width: 6),
            pw.Expanded(
              child: pw.SizedBox(
                height: maxBarHeight + 18,
                child: pw.Stack(
                  children: [
                    pw.Padding(
                      padding: const pw.EdgeInsets.only(bottom: 18),
                      child: pw.Column(
                        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                        children: [
                          for (int i = 0; i < 4; i++)
                            pw.Container(
                              height: 0.6,
                              color: i == 3 ? _borderLight : _gridLine,
                            ),
                        ],
                      ),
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
                                  mainAxisAlignment:
                                      pw.MainAxisAlignment.center,
                                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                                  children: [
                                    pw.Container(
                                      width: 11,
                                      height: _barHeight(
                                        series[i].summary.totalIncome,
                                        maxVal,
                                        maxBarHeight,
                                      ),
                                      decoration: pw.BoxDecoration(
                                        color: i == series.length - 1
                                            ? _neonLime
                                            : _limeBar,
                                        borderRadius:
                                            const pw.BorderRadius.vertical(
                                              top: pw.Radius.circular(3),
                                            ),
                                      ),
                                    ),
                                    pw.SizedBox(width: 2.5),
                                    pw.Container(
                                      width: 11,
                                      height: _barHeight(
                                        series[i].summary.totalExpenses,
                                        maxVal,
                                        maxBarHeight,
                                      ),
                                      decoration: const pw.BoxDecoration(
                                        color: _charcoal,
                                        borderRadius: pw.BorderRadius.vertical(
                                          top: pw.Radius.circular(3),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                pw.SizedBox(height: 5),
                                pw.Text(
                                  _ascii(series[i].label),
                                  style: pw.TextStyle(
                                    fontSize: 7.8,
                                    color: i == series.length - 1
                                        ? _charcoal
                                        : _inkMuted,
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
            ),
          ],
        ),
      ],
    );
  }

  pw.Widget _buildSingleSeriesChart({
    required List<
      ({String label, int amountMinor, PdfColor color, bool outline})
    >
    bars,
    required ReportChartPreference preference,
    required PdfColor primaryLegendColor,
    required String primaryLegendLabel,
    PdfColor? secondaryLegendColor,
    String? secondaryLegendLabel,
  }) {
    if (bars.isEmpty) {
      return _emptyBox('No chart data available.');
    }
    if (preference == ReportChartPreference.dotPlot) {
      return _buildDotPlotChart(
        rows: [
          for (final b in bars)
            (
              label: b.label,
              trackFromZero: true,
              dots: [(amountMinor: b.amountMinor, color: b.color)],
            ),
        ],
        legend: [
          (color: primaryLegendColor, label: primaryLegendLabel),
          if (secondaryLegendColor != null && secondaryLegendLabel != null)
            (color: secondaryLegendColor, label: secondaryLegendLabel),
        ],
      );
    }
    if (preference == ReportChartPreference.line) {
      return _buildLineChart(
        points: bars
            .map((b) => (label: b.label, amountMinor: b.amountMinor))
            .toList(growable: false),
        lineColor: secondaryLegendColor ?? primaryLegendColor,
        legendLabel: secondaryLegendLabel ?? primaryLegendLabel,
      );
    }

    int maxVal = 0;
    for (final b in bars) {
      maxVal = math.max(maxVal, b.amountMinor);
    }
    if (maxVal <= 0) {
      return _emptyBox('No non-zero values in this window.');
    }

    const double maxBarHeight = 112;
    return pw.Column(
      children: [
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.center,
          children: [
            _legendChip(primaryLegendColor, primaryLegendLabel),
            if (secondaryLegendColor != null &&
                secondaryLegendLabel != null) ...[
              pw.SizedBox(width: 14),
              _legendChip(secondaryLegendColor, secondaryLegendLabel),
            ],
          ],
        ),
        pw.SizedBox(height: 8),
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: [
            _yAxisLabels(maxVal, maxBarHeight),
            pw.SizedBox(width: 6),
            pw.Expanded(
              child: pw.SizedBox(
                height: maxBarHeight + 18,
                child: pw.Stack(
                  children: [
                    pw.Padding(
                      padding: const pw.EdgeInsets.only(bottom: 18),
                      child: pw.Column(
                        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                        children: [
                          for (int i = 0; i < 4; i++)
                            pw.Container(
                              height: 0.6,
                              color: i == 3 ? _borderLight : _gridLine,
                            ),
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
                                pw.Container(
                                  width: 24,
                                  height: _barHeight(
                                    bars[i].amountMinor,
                                    maxVal,
                                    maxBarHeight,
                                  ),
                                  decoration: pw.BoxDecoration(
                                    color: bars[i].color,
                                    borderRadius:
                                        const pw.BorderRadius.vertical(
                                          top: pw.Radius.circular(4),
                                        ),
                                    border: bars[i].outline
                                        ? pw.Border.all(
                                            color: _charcoal,
                                            width: 1.0,
                                          )
                                        : null,
                                  ),
                                ),
                                pw.SizedBox(height: 5),
                                pw.Text(
                                  _ascii(bars[i].label),
                                  style: pw.TextStyle(
                                    fontSize: 7.8,
                                    color: i == bars.length - 1
                                        ? _charcoal
                                        : _inkMuted,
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
            ),
          ],
        ),
      ],
    );
  }

  pw.Widget _buildLineChart({
    required List<({String label, int amountMinor})> points,
    required PdfColor lineColor,
    required String legendLabel,
  }) {
    int maxVal = 0;
    for (final p in points) {
      maxVal = math.max(maxVal, p.amountMinor);
    }
    if (maxVal <= 0) {
      return _emptyBox('No non-zero values in this window.');
    }

    const double chartHeight = 110;
    return pw.Column(
      children: [
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.center,
          children: [_legendChip(lineColor, legendLabel)],
        ),
        pw.SizedBox(height: 8),
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            _yAxisLabels(maxVal, chartHeight),
            pw.SizedBox(width: 6),
            pw.Expanded(
              child: pw.Column(
                children: [
                  pw.SizedBox(
                    width: double.infinity,
                    height: chartHeight,
                    child: pw.CustomPaint(
                      painter: (PdfGraphics canvas, PdfPoint size) {
                        canvas.setStrokeColor(_gridLine);
                        canvas.setLineWidth(0.6);
                        for (int g = 0; g < 4; g++) {
                          final double y = 8 + (size.y - 16) * (g / 3.0);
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
                          final double y = 10 + ratio * (size.y - 20);
                          coords.add(PdfPoint(x, y));
                        }

                        if (coords.length > 1) {
                          canvas.setStrokeColor(lineColor);
                          canvas.setLineWidth(2.2);
                          canvas.moveTo(coords.first.x, coords.first.y);
                          for (int i = 1; i < coords.length; i++) {
                            canvas.lineTo(coords[i].x, coords[i].y);
                          }
                          canvas.strokePath();
                        }

                        for (final PdfPoint pt in coords) {
                          canvas.setFillColor(PdfColors.white);
                          canvas.drawEllipse(pt.x, pt.y, 4.0, 4.0);
                          canvas.fillPath();
                          canvas.setFillColor(lineColor);
                          canvas.drawEllipse(pt.x, pt.y, 2.8, 2.8);
                          canvas.fillPath();
                        }
                      },
                    ),
                  ),
                  pw.SizedBox(height: 5),
                  pw.Row(
                    children: [
                      for (int i = 0; i < points.length; i++)
                        pw.Expanded(
                          child: pw.Center(
                            child: pw.Text(
                              _ascii(points[i].label),
                              style: pw.TextStyle(
                                fontSize: 7.8,
                                color: i == points.length - 1
                                    ? _charcoal
                                    : _inkMuted,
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
            ),
          ],
        ),
      ],
    );
  }

  /// Vector horizontal Dot / Dumbbell Plot drawn with `PdfGraphics`: vertical
  /// amount gridlines, left period labels, soft gray range connector strips,
  /// crisp colored circular dots, and bottom compact amount axis ticks.
  pw.Widget _buildDotPlotChart({
    required List<
      ({
        String label,
        bool trackFromZero,
        List<({int amountMinor, PdfColor color})> dots,
      })
    >
    rows,
    required List<({PdfColor color, String label})> legend,
  }) {
    if (rows.isEmpty) {
      return _emptyBox('No chart data available.');
    }
    int maxVal = 0;
    for (final row in rows) {
      for (final dot in row.dots) {
        if (dot.amountMinor > maxVal) {
          maxVal = dot.amountMinor;
        }
      }
    }
    if (maxVal <= 0) {
      return _emptyBox('No non-zero values in this window.');
    }

    const double rowH = 20;
    final double plotH = math.max(96, rows.length * rowH);
    const PdfColor trackGray = PdfColor.fromInt(0xFFE5E7EB);

    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        if (legend.isNotEmpty) ...[
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.center,
            children: [
              for (int i = 0; i < legend.length; i++) ...[
                if (i > 0) pw.SizedBox(width: 14),
                _legendChip(legend[i].color, legend[i].label),
              ],
            ],
          ),
          pw.SizedBox(height: 8),
        ],
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.SizedBox(
              width: 34,
              height: plotH,
              child: pw.Column(
                mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  for (final row in rows)
                    pw.Text(
                      _ascii(row.label),
                      maxLines: 1,
                      style: const pw.TextStyle(
                        fontSize: 7.8,
                        color: _inkSecondary,
                      ),
                    ),
                ],
              ),
            ),
            pw.SizedBox(width: 6),
            pw.Expanded(
              child: pw.Column(
                children: [
                  pw.SizedBox(
                    width: double.infinity,
                    height: plotH,
                    child: pw.CustomPaint(
                      painter: (PdfGraphics canvas, PdfPoint size) {
                        // Subtle vertical gridlines across 4 intervals.
                        canvas.setStrokeColor(_gridLine);
                        canvas.setLineWidth(0.6);
                        for (int g = 0; g <= 4; g++) {
                          final double x = size.x * (g / 4.0);
                          canvas.drawLine(x, 0, x, size.y);
                          canvas.strokePath();
                        }

                        final int count = rows.length;
                        for (int i = 0; i < count; i++) {
                          final row = rows[i];
                          if (row.dots.isEmpty) {
                            continue;
                          }
                          // PDF Y increases upward: row 0 is at top.
                          final double cy =
                              size.y - ((i + 0.5) / count) * size.y;

                          double minV = row.trackFromZero ? 0 : double.infinity;
                          double maxV = 0;
                          for (final d in row.dots) {
                            final double v = d.amountMinor.toDouble();
                            if (v < minV) {
                              minV = v;
                            }
                            if (v > maxV) {
                              maxV = v;
                            }
                          }
                          if (minV.isFinite && maxV > minV) {
                            final double x1 = (minV / maxVal) * size.x;
                            final double x2 = (maxV / maxVal) * size.x;
                            canvas.setFillColor(trackGray);
                            canvas.drawRRect(
                              x1,
                              cy - 2.6,
                              math.max(1, x2 - x1),
                              5.2,
                              2.6,
                              2.6,
                            );
                            canvas.fillPath();
                          }

                          for (final d in row.dots) {
                            final double cx = (d.amountMinor / maxVal) * size.x;
                            canvas.setFillColor(d.color);
                            canvas.drawEllipse(cx, cy, 3.6, 3.6);
                            canvas.fillPath();
                          }
                        }
                      },
                    ),
                  ),
                  pw.SizedBox(height: 5),
                  pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    children: [
                      for (int g = 0; g <= 4; g++)
                        pw.Text(
                          g == 0
                              ? '0'
                              : _ascii(
                                  AnalyticsMoneyFormatter.formatCompact(
                                    ((maxVal * g) / 4).round(),
                                  ),
                                ),
                          style: const pw.TextStyle(
                            fontSize: 7.2,
                            color: _inkMuted,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  /// Vector donut chart drawn cleanly with `PdfGraphics` arc wedges + clean
  /// compact legend rows underneath.
  pw.Widget _buildDonutChart(
    List<({String label, int amountMinor, PdfColor color})> slices,
  ) {
    final List<({String label, int amountMinor, PdfColor color})> nonZero =
        slices.where((s) => s.amountMinor > 0).toList(growable: false);
    final int total = nonZero.fold<int>(
      0,
      (int s, item) => s + item.amountMinor,
    );
    if (nonZero.isEmpty || total <= 0) {
      return _emptyBox('No share distribution yet.');
    }

    // Group tail slices beyond top 5 into 'Other' for crisp readability.
    final List<({String label, int amountMinor, PdfColor color})> display;
    if (nonZero.length > 5) {
      final int otherSum = nonZero
          .skip(4)
          .fold<int>(0, (int s, item) => s + item.amountMinor);
      display = [
        ...nonZero.take(4),
        (
          label: 'Other',
          amountMinor: otherSum,
          color: const PdfColor.fromInt(0xFF94A3B8),
        ),
      ];
    } else {
      display = nonZero;
    }

    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      children: [
        pw.SizedBox(
          width: 132,
          height: 132,
          child: pw.CustomPaint(
            painter: (PdfGraphics canvas, PdfPoint size) {
              final double cx = size.x / 2;
              final double cy = size.y / 2;
              final double outerR = math.min(cx, cy) - 2;
              final double innerR = outerR * 0.50;

              double startAngle = math.pi / 2;
              for (final slice in display) {
                final double sweep = (slice.amountMinor / total) * 2 * math.pi;
                final double endAngle = startAngle - sweep;
                _drawDonutWedge(
                  canvas,
                  cx: cx,
                  cy: cy,
                  outerR: outerR,
                  innerR: innerR,
                  startAngle: startAngle,
                  endAngle: endAngle,
                  color: slice.color,
                );
                startAngle = endAngle;
              }
            },
          ),
        ),
        pw.SizedBox(height: 10),
        pw.Wrap(
          spacing: 10,
          runSpacing: 5,
          alignment: pw.WrapAlignment.center,
          children: [
            for (final slice in display)
              pw.Row(
                mainAxisSize: pw.MainAxisSize.min,
                children: [
                  pw.Container(
                    width: 7,
                    height: 7,
                    decoration: pw.BoxDecoration(
                      color: slice.color,
                      shape: pw.BoxShape.circle,
                    ),
                  ),
                  pw.SizedBox(width: 4),
                  pw.Text(
                    _ascii(
                      '${slice.label} ${_sharePct(slice.amountMinor, total)}',
                    ),
                    style: pw.TextStyle(
                      fontSize: 8.2,
                      color: _inkPrimary,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ],
              ),
          ],
        ),
      ],
    );
  }

  /// Rounded pill progress bars inspired by the user's approved infographic
  /// reference.
  pw.Widget _buildPillBars(
    List<({String label, double ratio, String statText, PdfColor fillColor})>
    items,
  ) {
    if (items.isEmpty) {
      return _emptyBox('No breakdown items available.');
    }
    return pw.Column(
      children: [
        for (int i = 0; i < items.length; i++) ...[
          if (i > 0) pw.SizedBox(height: 9),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children: [
              pw.Expanded(
                child: pw.LayoutBuilder(
                  builder:
                      (pw.Context context, pw.BoxConstraints? constraints) {
                        final double maxW = constraints?.maxWidth ?? 180;
                        final double clampedRatio = items[i].ratio.clamp(
                          0.18,
                          1.0,
                        );
                        final double fillW = math.max(36, maxW * clampedRatio);
                        final bool lightText =
                            clampedRatio >= 0.48 &&
                            _isDarkColor(items[i].fillColor);
                        return pw.Container(
                          height: 24,
                          width: maxW,
                          decoration: const pw.BoxDecoration(
                            color: _pillTrack,
                            borderRadius: pw.BorderRadius.all(
                              pw.Radius.circular(12),
                            ),
                          ),
                          child: pw.Stack(
                            alignment: pw.Alignment.centerLeft,
                            children: [
                              pw.Container(
                                width: fillW,
                                height: 24,
                                decoration: pw.BoxDecoration(
                                  color: items[i].fillColor,
                                  borderRadius: const pw.BorderRadius.all(
                                    pw.Radius.circular(12),
                                  ),
                                ),
                              ),
                              pw.Padding(
                                padding: const pw.EdgeInsets.symmetric(
                                  horizontal: 10,
                                ),
                                child: pw.Text(
                                  _ascii(items[i].label),
                                  maxLines: 1,
                                  style: pw.TextStyle(
                                    color: lightText
                                        ? PdfColors.white
                                        : _charcoal,
                                    fontSize: 8.8,
                                    fontWeight: pw.FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                ),
              ),
              pw.SizedBox(width: 9),
              pw.SizedBox(
                width: 46,
                child: pw.Text(
                  _ascii(items[i].statText),
                  maxLines: 1,
                  textAlign: pw.TextAlign.right,
                  style: pw.TextStyle(
                    color: _inkSecondary,
                    fontSize: 10.5,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  pw.Widget _legendChip(PdfColor color, String label) {
    return pw.Row(
      mainAxisSize: pw.MainAxisSize.min,
      children: [
        pw.Container(
          width: 6.5,
          height: 6.5,
          decoration: pw.BoxDecoration(color: color, shape: pw.BoxShape.circle),
        ),
        pw.SizedBox(width: 4),
        pw.Text(
          _ascii(label),
          style: pw.TextStyle(
            color: _inkSecondary,
            fontSize: 8,
            fontWeight: pw.FontWeight.bold,
          ),
        ),
      ],
    );
  }

  pw.Widget _yAxisLabels(int maxVal, double height) {
    return pw.SizedBox(
      width: 28,
      height: height,
      child: pw.Column(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        crossAxisAlignment: pw.CrossAxisAlignment.end,
        children: [
          pw.Text(
            _ascii(AnalyticsMoneyFormatter.formatCompact(maxVal)),
            style: const pw.TextStyle(color: _inkMuted, fontSize: 7.2),
          ),
          pw.Text(
            _ascii(AnalyticsMoneyFormatter.formatCompact((maxVal * 2) ~/ 3)),
            style: const pw.TextStyle(color: _inkMuted, fontSize: 7.2),
          ),
          pw.Text(
            _ascii(AnalyticsMoneyFormatter.formatCompact(maxVal ~/ 3)),
            style: const pw.TextStyle(color: _inkMuted, fontSize: 7.2),
          ),
          pw.Text(
            '0',
            style: const pw.TextStyle(color: _inkMuted, fontSize: 7.2),
          ),
        ],
      ),
    );
  }

  // ---- Individual Module Pages ----

  void _addOverviewPage(
    pw.Document doc,
    pw.ThemeData theme,
    AnalyticsReportSnapshot snapshot,
  ) {
    final String cur = snapshot.currencyCode;
    final int income = snapshot.windowSummary.totalIncome;
    final int expenses = snapshot.windowSummary.totalExpenses;
    final int goals = snapshot.windowSummary.totalGoalSavings;

    final List<({PdfColor dotColor, String name, String value, String tag})>
    periodRows = [
      for (int i = 0; i < snapshot.periodSeries.length; i++)
        (
          dotColor: i.isEven ? _limeBar : _charcoal,
          name: snapshot.periodSeries[i].label,
          value: AnalyticsMoneyFormatter.formatAmount(
            snapshot.periodSeries[i].summary.totalIncome,
          ),
          tag:
              '-${AnalyticsMoneyFormatter.formatCompact(snapshot.periodSeries[i].summary.totalExpenses)}',
        ),
    ];

    final List<({String label, int amountMinor, PdfColor color})> donutSlices =
        [
          (label: 'Income', amountMinor: income, color: _neonLime),
          (label: 'Expenses', amountMinor: expenses, color: _charcoal),
          (label: 'Goals', amountMinor: goals, color: _goalBlue),
        ];

    final List<
      ({String label, double ratio, String statText, PdfColor fillColor})
    >
    driverPills = [
      for (int i = 0; i < math.min(4, snapshot.expensesByCategory.length); i++)
        (
          label: AnalyticsReportBuilder.formatDisplayLabel(
            snapshot.expensesByCategory[i].categoryName,
          ),
          ratio: expenses > 0
              ? snapshot.expensesByCategory[i].totalAmount / expenses
              : 0.0,
          statText: _sharePct(
            snapshot.expensesByCategory[i].totalAmount,
            expenses,
          ),
          fillColor: _categoryColor(
            snapshot,
            snapshot.expensesByCategory[i].categoryName,
            i,
          ),
        ),
    ];

    final String topExpenseNote = snapshot.expensesByCategory.isEmpty
        ? 'No expense categories were recorded in this window.'
        : '${AnalyticsReportBuilder.formatDisplayLabel(snapshot.expensesByCategory.first.categoryName)} was the largest spending category at '
              '${AnalyticsMoneyFormatter.formatWithCode(snapshot.expensesByCategory.first.totalAmount, cur)}.';

    doc.addPage(
      pw.MultiPage(
        pageTheme: _buildPageTheme(theme),
        header: (pw.Context context) => _buildTopMeta(snapshot),
        footer: (pw.Context context) =>
            _buildFooter(context, snapshot, 'Financial Overview'),
        build: (pw.Context context) => [
          _buildEditorialTitle(
            line1: 'Financial Overview',
            line2: 'Performance Report',
            accentColor: _limeInk,
          ),
          _buildKeyInsightRow([
            (
              label: 'Total Income',
              value: AnalyticsMoneyFormatter.formatAmount(income),
              valueColor: _neonLime,
              darkFill: true,
            ),
            (
              label: 'Total Expenses',
              value: AnalyticsMoneyFormatter.formatAmount(expenses),
              valueColor: _expenseInk,
              darkFill: false,
            ),
            (
              label: 'Goal Savings',
              value: AnalyticsMoneyFormatter.formatAmount(goals),
              valueColor: _goalInk,
              darkFill: false,
            ),
          ]),
          _buildSectionHeading('Cashflow Breakdown :'),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(flex: 10, child: _buildMetricList(periodRows)),
              pw.SizedBox(width: 22),
              pw.Expanded(
                flex: 12,
                child: _buildGroupedBarChart(
                  snapshot.periodSeries,
                  preference: snapshot.chartPreference,
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 22),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    _buildSectionHeading('Allocation by Type :'),
                    _buildDonutChart(donutSlices),
                  ],
                ),
              ),
              pw.SizedBox(width: 22),
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    _buildSectionHeading('Top Expense Categories :'),
                    _buildPillBars(driverPills),
                  ],
                ),
              ),
            ],
          ),
          _buildSummaryBlock(
            'Across ${snapshot.windowRangeLabel}, recorded inflows totaled '
            '${AnalyticsMoneyFormatter.formatWithCode(income, cur)} against '
            '${AnalyticsMoneyFormatter.formatWithCode(expenses, cur)} in outflows '
            'and ${AnalyticsMoneyFormatter.formatWithCode(goals, cur)} allocated '
            'to savings goals. $topExpenseNote',
          ),
        ],
      ),
    );
  }

  void _addIncomePage(
    pw.Document doc,
    pw.ThemeData theme,
    AnalyticsReportSnapshot snapshot,
  ) {
    final String cur = snapshot.currencyCode;
    final int total = snapshot.windowSummary.totalIncome;
    final IncomeMethodTotal? top = snapshot.incomeByMethod.isEmpty
        ? null
        : snapshot.incomeByMethod.first;

    final List<({PdfColor dotColor, String name, String value, String tag})>
    streamRows = [
      for (int i = 0; i < math.min(6, snapshot.incomeByMethod.length); i++)
        (
          dotColor: _categoryColor(
            snapshot,
            snapshot.incomeByMethod[i].method,
            i,
          ),
          name: AnalyticsReportBuilder.formatDisplayLabel(
            snapshot.incomeByMethod[i].method,
          ),
          value: AnalyticsMoneyFormatter.formatAmount(
            snapshot.incomeByMethod[i].totalAmount,
          ),
          tag: _sharePct(snapshot.incomeByMethod[i].totalAmount, total),
        ),
    ];

    int peakIncome = 0;
    for (final PeriodGroupedSummary p in snapshot.periodSeries) {
      peakIncome = math.max(peakIncome, p.summary.totalIncome);
    }

    final List<({String label, int amountMinor, PdfColor color, bool outline})>
    bars = [
      for (final PeriodGroupedSummary p in snapshot.periodSeries)
        (
          label: p.label,
          amountMinor: p.summary.totalIncome,
          color: (peakIncome > 0 && p.summary.totalIncome == peakIncome)
              ? _neonLime
              : _charcoalSoft,
          outline: peakIncome > 0 && p.summary.totalIncome == peakIncome,
        ),
    ];

    final List<({String label, int amountMinor, PdfColor color})> slices = [
      for (int i = 0; i < snapshot.incomeByMethod.length; i++)
        (
          label: AnalyticsReportBuilder.formatDisplayLabel(
            snapshot.incomeByMethod[i].method,
          ),
          amountMinor: snapshot.incomeByMethod[i].totalAmount,
          color: _categoryColor(snapshot, snapshot.incomeByMethod[i].method, i),
        ),
    ];

    final List<
      ({String label, double ratio, String statText, PdfColor fillColor})
    >
    pills = [
      for (int i = 0; i < math.min(4, snapshot.incomeByMethod.length); i++)
        (
          label: AnalyticsReportBuilder.formatDisplayLabel(
            snapshot.incomeByMethod[i].method,
          ),
          ratio: total > 0 ? snapshot.incomeByMethod[i].totalAmount / total : 0,
          statText: _sharePct(snapshot.incomeByMethod[i].totalAmount, total),
          fillColor: _categoryColor(
            snapshot,
            snapshot.incomeByMethod[i].method,
            i,
          ),
        ),
    ];

    doc.addPage(
      pw.MultiPage(
        pageTheme: _buildPageTheme(theme),
        header: (pw.Context context) => _buildTopMeta(snapshot),
        footer: (pw.Context context) =>
            _buildFooter(context, snapshot, 'Income Analytics'),
        build: (pw.Context context) => [
          _buildEditorialTitle(
            line1: 'Income Analytics',
            line2: 'Inflows Report',
            accentColor: _limeInk,
          ),
          _buildKeyInsightRow([
            (
              label: 'Total Income',
              value: AnalyticsMoneyFormatter.formatAmount(total),
              valueColor: _neonLime,
              darkFill: true,
            ),
            (
              label: 'Income Streams',
              value: '${snapshot.incomeByMethod.length}',
              valueColor: _charcoal,
              darkFill: false,
            ),
            (
              label: 'Top Stream',
              value: top == null
                  ? '0'
                  : AnalyticsMoneyFormatter.formatCompact(top.totalAmount),
              valueColor: _limeInk,
              darkFill: false,
            ),
          ]),
          _buildSectionHeading('Income by Stream :'),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(flex: 10, child: _buildMetricList(streamRows)),
              pw.SizedBox(width: 22),
              pw.Expanded(
                flex: 12,
                child: _buildSingleSeriesChart(
                  bars: bars,
                  preference: snapshot.effectiveSubChartPreference,
                  primaryLegendColor: _charcoalSoft,
                  primaryLegendLabel: 'Period Income',
                  secondaryLegendColor: _neonLime,
                  secondaryLegendLabel: 'Highest Period',
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 22),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    _buildSectionHeading('Share by Stream :'),
                    _buildDonutChart(slices),
                  ],
                ),
              ),
              pw.SizedBox(width: 22),
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    _buildSectionHeading('Top Income Sources :'),
                    _buildPillBars(pills),
                  ],
                ),
              ),
            ],
          ),
          _buildSummaryBlock(
            total == 0
                ? 'No income transactions were recorded during ${snapshot.windowRangeLabel}.'
                : 'Total recorded income reached ${AnalyticsMoneyFormatter.formatWithCode(total, cur)} across '
                      '${snapshot.incomeByMethod.length} stream(s). '
                      '${top != null ? '${AnalyticsReportBuilder.formatDisplayLabel(top.method)} led inflows at ${_sharePct(top.totalAmount, total)} (${AnalyticsMoneyFormatter.formatWithCode(top.totalAmount, cur)}).' : ''}',
          ),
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
    final CategoryTotal? top = snapshot.expensesByCategory.isEmpty
        ? null
        : snapshot.expensesByCategory.first;

    final List<({PdfColor dotColor, String name, String value, String tag})>
    catRows = [
      for (int i = 0; i < math.min(6, snapshot.expensesByCategory.length); i++)
        (
          dotColor: _categoryColor(
            snapshot,
            snapshot.expensesByCategory[i].categoryName,
            i,
          ),
          name: AnalyticsReportBuilder.formatDisplayLabel(
            snapshot.expensesByCategory[i].categoryName,
          ),
          value: AnalyticsMoneyFormatter.formatAmount(
            snapshot.expensesByCategory[i].totalAmount,
          ),
          tag: _sharePct(snapshot.expensesByCategory[i].totalAmount, total),
        ),
    ];

    int peakSpend = 0;
    for (final PeriodGroupedSummary p in snapshot.periodSeries) {
      peakSpend = math.max(peakSpend, p.summary.totalExpenses);
    }

    final List<({String label, int amountMinor, PdfColor color, bool outline})>
    bars = [
      for (final PeriodGroupedSummary p in snapshot.periodSeries)
        (
          label: p.label,
          amountMinor: p.summary.totalExpenses,
          color: (peakSpend > 0 && p.summary.totalExpenses == peakSpend)
              ? _expenseRed
              : _charcoalSoft,
          outline: false,
        ),
    ];

    final List<({String label, int amountMinor, PdfColor color})> slices = [
      for (int i = 0; i < snapshot.expensesByCategory.length; i++)
        (
          label: AnalyticsReportBuilder.formatDisplayLabel(
            snapshot.expensesByCategory[i].categoryName,
          ),
          amountMinor: snapshot.expensesByCategory[i].totalAmount,
          color: _categoryColor(
            snapshot,
            snapshot.expensesByCategory[i].categoryName,
            i,
          ),
        ),
    ];

    final List<
      ({String label, double ratio, String statText, PdfColor fillColor})
    >
    pills = [
      for (int i = 0; i < math.min(4, snapshot.expensesByCategory.length); i++)
        (
          label: AnalyticsReportBuilder.formatDisplayLabel(
            snapshot.expensesByCategory[i].categoryName,
          ),
          ratio: total > 0
              ? snapshot.expensesByCategory[i].totalAmount / total
              : 0,
          statText: _sharePct(
            snapshot.expensesByCategory[i].totalAmount,
            total,
          ),
          fillColor: _categoryColor(
            snapshot,
            snapshot.expensesByCategory[i].categoryName,
            i,
          ),
        ),
    ];

    doc.addPage(
      pw.MultiPage(
        pageTheme: _buildPageTheme(theme),
        header: (pw.Context context) => _buildTopMeta(snapshot),
        footer: (pw.Context context) =>
            _buildFooter(context, snapshot, 'Expense Analytics'),
        build: (pw.Context context) => [
          _buildEditorialTitle(
            line1: 'Expense Analytics',
            line2: 'Spending Report',
            accentColor: _expenseRed,
          ),
          _buildKeyInsightRow([
            (
              label: 'Total Expenses',
              value: AnalyticsMoneyFormatter.formatAmount(total),
              valueColor: _expenseRed,
              darkFill: true,
            ),
            (
              label: 'Categories',
              value: '${snapshot.expensesByCategory.length}',
              valueColor: _charcoal,
              darkFill: false,
            ),
            (
              label: 'Peak Period',
              value: AnalyticsMoneyFormatter.formatCompact(peakSpend),
              valueColor: _expenseInk,
              darkFill: false,
            ),
          ]),
          _buildSectionHeading('Spending by Top Categories :'),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(flex: 10, child: _buildMetricList(catRows)),
              pw.SizedBox(width: 22),
              pw.Expanded(
                flex: 12,
                child: _buildSingleSeriesChart(
                  bars: bars,
                  preference: snapshot.effectiveSubChartPreference,
                  primaryLegendColor: _charcoalSoft,
                  primaryLegendLabel: 'Period Spend',
                  secondaryLegendColor: _expenseRed,
                  secondaryLegendLabel: 'Highest Spend',
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 22),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    _buildSectionHeading('Share by Category :'),
                    _buildDonutChart(slices),
                  ],
                ),
              ),
              pw.SizedBox(width: 22),
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    _buildSectionHeading('Category Share Bars :'),
                    _buildPillBars(pills),
                  ],
                ),
              ),
            ],
          ),
          _buildSummaryBlock(
            total == 0
                ? 'No expense transactions were recorded during ${snapshot.windowRangeLabel}.'
                : 'Total outflows across ${snapshot.windowRangeLabel} reached '
                      '${AnalyticsMoneyFormatter.formatWithCode(total, cur)} across '
                      '${snapshot.expensesByCategory.length} categories. '
                      '${top != null ? '${AnalyticsReportBuilder.formatDisplayLabel(top.categoryName)} represented the highest share at ${_sharePct(top.totalAmount, total)} (${AnalyticsMoneyFormatter.formatWithCode(top.totalAmount, cur)}).' : ''}',
          ),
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
    final int totalTarget = snapshot.goalProgress.fold<int>(
      0,
      (int sum, GoalProgress g) => sum + g.goal.targetAmount,
    );

    final List<({PdfColor dotColor, String name, String value, String tag})>
    goalRows = [
      for (int i = 0; i < math.min(6, snapshot.goalProgress.length); i++)
        (
          dotColor: i.isEven ? _goalBlue : _charcoal,
          name: snapshot.goalProgress[i].goal.name,
          value: AnalyticsMoneyFormatter.formatAmount(
            snapshot.goalProgress[i].totalContributed,
          ),
          tag:
              '${(snapshot.goalProgress[i].progressRatio * 100.0).toStringAsFixed(0)}%',
        ),
    ];

    final List<({String label, int amountMinor, PdfColor color, bool outline})>
    bars = [
      for (final PeriodGroupedSummary p in snapshot.periodSeries)
        (
          label: p.label,
          amountMinor: p.summary.totalGoalSavings,
          color: _goalBlue,
          outline: false,
        ),
    ];

    final List<({String label, int amountMinor, PdfColor color})> slices = [
      for (int i = 0; i < snapshot.goalProgress.length; i++)
        (
          label: snapshot.goalProgress[i].goal.name,
          amountMinor: snapshot.goalProgress[i].totalContributed,
          color: _fallbackPalette[i % _fallbackPalette.length],
        ),
    ];

    final List<
      ({String label, double ratio, String statText, PdfColor fillColor})
    >
    pills = [
      for (int i = 0; i < math.min(4, snapshot.goalProgress.length); i++)
        (
          label: snapshot.goalProgress[i].goal.name,
          ratio: snapshot.goalProgress[i].progressRatio,
          statText:
              '${(snapshot.goalProgress[i].progressRatio * 100.0).toStringAsFixed(0)}%',
          fillColor: i.isEven ? _goalBlue : _charcoal,
        ),
    ];

    doc.addPage(
      pw.MultiPage(
        pageTheme: _buildPageTheme(theme),
        header: (pw.Context context) => _buildTopMeta(snapshot),
        footer: (pw.Context context) =>
            _buildFooter(context, snapshot, 'Goal Savings Analytics'),
        build: (pw.Context context) => [
          _buildEditorialTitle(
            line1: 'Goal Savings',
            line2: 'Progress Report',
            accentColor: _goalInk,
          ),
          _buildKeyInsightRow([
            (
              label: 'Total Saved',
              value: AnalyticsMoneyFormatter.formatAmount(totalSaved),
              valueColor: _goalBlue,
              darkFill: true,
            ),
            (
              label: 'Total Target',
              value: AnalyticsMoneyFormatter.formatAmount(totalTarget),
              valueColor: _charcoal,
              darkFill: false,
            ),
            (
              label: 'Active Goals',
              value: '${snapshot.goalProgress.length}',
              valueColor: _goalInk,
              darkFill: false,
            ),
          ]),
          _buildSectionHeading('Goal Progress & Contributions :'),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(flex: 10, child: _buildMetricList(goalRows)),
              pw.SizedBox(width: 22),
              pw.Expanded(
                flex: 12,
                child: _buildSingleSeriesChart(
                  bars: bars,
                  preference: snapshot.effectiveSubChartPreference,
                  primaryLegendColor: _goalBlue,
                  primaryLegendLabel: 'Goal Contributions',
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 22),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    _buildSectionHeading('Allocation by Goal :'),
                    _buildDonutChart(slices),
                  ],
                ),
              ),
              pw.SizedBox(width: 22),
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    _buildSectionHeading('Target Completion :'),
                    _buildPillBars(pills),
                  ],
                ),
              ),
            ],
          ),
          _buildSummaryBlock(
            snapshot.goalProgress.isEmpty
                ? 'No active savings goals are currently configured in the database.'
                : 'Across ${snapshot.goalProgress.length} active savings goal(s), '
                      '${AnalyticsMoneyFormatter.formatWithCode(totalSaved, cur)} has been '
                      'saved toward combined targets of ${AnalyticsMoneyFormatter.formatWithCode(totalTarget, cur)}.',
          ),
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

    final String targetMonthShort = report == null
        ? snapshot.periodLabel
        : PeriodHelper.labelForKey(report.targetMonthKey, PeriodType.month);

    doc.addPage(
      pw.MultiPage(
        pageTheme: _buildPageTheme(theme),
        header: (pw.Context context) => _buildTopMeta(
          snapshot,
          period: report == null
              ? snapshot.periodLabel
              : 'Target: ${report.targetMonthKey}',
        ),
        footer: (pw.Context context) =>
            _buildFooter(context, snapshot, 'Expense Prediction'),
        build: (pw.Context context) {
          if (!hasForecast) {
            return [
              _buildEditorialTitle(
                line1: 'Expense Prediction',
                line2: 'Forecast Report',
                accentColor: _limeInk,
              ),
              _emptyBox(
                'At least 1 completed prior month of expenses is required to forecast next month.',
              ),
            ];
          }

          final ExpensePrediction overall = report.overall;
          final List<MapEntry<String, ExpensePrediction>> sortedCategories =
              report.byCategory.entries.toList()..sort(
                (a, b) =>
                    b.value.predictedAmount.compareTo(a.value.predictedAmount),
              );

          final int catTotal = sortedCategories.fold<int>(
            0,
            (int sum, MapEntry<String, ExpensePrediction> e) =>
                sum + e.value.predictedAmount,
          );

          final List<
            ({PdfColor dotColor, String name, String value, String tag})
          >
          catRows = [
            for (int i = 0; i < math.min(6, sortedCategories.length); i++)
              (
                dotColor: _categoryColor(snapshot, sortedCategories[i].key, i),
                name: AnalyticsReportBuilder.formatDisplayLabel(
                  sortedCategories[i].key,
                ),
                value: AnalyticsMoneyFormatter.formatAmount(
                  sortedCategories[i].value.predictedAmount,
                ),
                tag: _sharePct(
                  sortedCategories[i].value.predictedAmount,
                  catTotal,
                ),
              ),
          ];

          final List<
            ({String label, int amountMinor, PdfColor color, bool outline})
          >
          bars = [
            for (final PeriodGroupedSummary p in snapshot.predictionPast5Months)
              (
                label: p.label,
                amountMinor: p.summary.totalExpenses,
                color: _charcoalSoft,
                outline: false,
              ),
            (
              label: '$targetMonthShort*',
              amountMinor: overall.predictedAmount,
              color: _neonLime,
              outline: true,
            ),
          ];

          final List<({String label, int amountMinor, PdfColor color})> slices =
              [
                for (int i = 0; i < sortedCategories.length; i++)
                  (
                    label: AnalyticsReportBuilder.formatDisplayLabel(
                      sortedCategories[i].key,
                    ),
                    amountMinor: sortedCategories[i].value.predictedAmount,
                    color: _categoryColor(snapshot, sortedCategories[i].key, i),
                  ),
              ];

          final List<
            ({String label, double ratio, String statText, PdfColor fillColor})
          >
          pills = [
            for (int i = 0; i < math.min(4, sortedCategories.length); i++)
              (
                label: AnalyticsReportBuilder.formatDisplayLabel(
                  sortedCategories[i].key,
                ),
                ratio: catTotal > 0
                    ? sortedCategories[i].value.predictedAmount / catTotal
                    : 0,
                statText: AnalyticsMoneyFormatter.formatCompact(
                  sortedCategories[i].value.predictedAmount,
                ),
                fillColor: _categoryColor(snapshot, sortedCategories[i].key, i),
              ),
          ];

          return [
            _buildEditorialTitle(
              line1: 'Expense Prediction',
              line2: 'Forecast Report',
              accentColor: _limeInk,
            ),
            // Strictly 2 Key Insight cards (no invented 90% range box).
            _buildKeyInsightRow([
              (
                label: 'Expected $targetMonthShort',
                value: AnalyticsMoneyFormatter.formatAmount(
                  overall.predictedAmount,
                ),
                valueColor: _neonLime,
                darkFill: true,
              ),
              (
                label: 'History Used',
                value: '${overall.monthsUsed} mo',
                valueColor: _charcoal,
                darkFill: false,
              ),
            ]),
            _buildSectionHeading(
              'Past 5 Months Actuals vs. $targetMonthShort Forecast :',
            ),
            pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Expanded(flex: 10, child: _buildMetricList(catRows)),
                pw.SizedBox(width: 22),
                pw.Expanded(
                  flex: 12,
                  child: _buildSingleSeriesChart(
                    bars: bars,
                    preference: snapshot.effectiveSubChartPreference,
                    primaryLegendColor: _charcoalSoft,
                    primaryLegendLabel: 'Past 5 Months',
                    secondaryLegendColor: _neonLime,
                    secondaryLegendLabel: '$targetMonthShort* Forecast',
                  ),
                ),
              ],
            ),
            pw.SizedBox(height: 22),
            pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      _buildSectionHeading('Forecast Mix :'),
                      _buildDonutChart(slices),
                    ],
                  ),
                ),
                pw.SizedBox(width: 22),
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      _buildSectionHeading('Predicted Category Load :'),
                      _buildPillBars(pills),
                    ],
                  ),
                ),
              ],
            ),
            _buildSummaryBlock(
              'Using ${overall.monthsUsed} completed month(s) of history, '
              '${_predictionMethodName(overall.method)} projects $targetMonthShort '
              'total expenses at ${AnalyticsMoneyFormatter.formatWithCode(overall.predictedAmount, cur)}. '
              '${sortedCategories.isNotEmpty ? '${AnalyticsReportBuilder.formatDisplayLabel(sortedCategories.first.key)} is the largest forecasted category at ${AnalyticsMoneyFormatter.formatWithCode(sortedCategories.first.value.predictedAmount, cur)}.' : ''}',
            ),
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
    final int totalAnomaly = snapshot.totalAnomalyAmountMinor;

    final Map<String, int> anomalyTotalByPeriod = <String, int>{};
    final Map<String, int> anomalyByCategory = <String, int>{};
    final Map<String, int> merchantTotals = <String, int>{};
    final Map<String, String> merchantCategory = <String, String>{};

    for (final SpendingAnomaly a in snapshot.anomalies) {
      anomalyTotalByPeriod[a.periodKey] =
          (anomalyTotalByPeriod[a.periodKey] ?? 0) + a.displayAmount;
      anomalyByCategory[a.categoryName] =
          (anomalyByCategory[a.categoryName] ?? 0) + a.displayAmount;
      for (final ExpenseEntry tx in a.displayTransactions) {
        final String key = tx.merchant.trim().isEmpty
            ? 'Expense'
            : tx.merchant.trim();
        merchantTotals[key] = (merchantTotals[key] ?? 0) + tx.amount;
        merchantCategory[key] = a.categoryName;
      }
    }

    final List<({PdfColor dotColor, String name, String value, String tag})>
    anomalyRows = [
      for (int i = 0; i < math.min(6, snapshot.anomalies.length); i++)
        (
          dotColor: _categoryColor(
            snapshot,
            snapshot.anomalies[i].categoryName,
            i,
          ),
          name:
              '${PeriodHelper.labelForKey(snapshot.anomalies[i].periodKey, snapshot.anomalies[i].periodType)} - '
              '${AnalyticsReportBuilder.formatDisplayLabel(snapshot.anomalies[i].categoryName)}',
          value: AnalyticsMoneyFormatter.formatAmount(
            snapshot.anomalies[i].displayAmount,
          ),
          tag: snapshot.anomalies[i].modifiedZScore != null
              ? 'M=${snapshot.anomalies[i].modifiedZScore!.toStringAsFixed(1)}'
              : '>1.5x',
        ),
    ];

    final List<({String label, int amountMinor, PdfColor color, bool outline})>
    bars = [
      for (final PeriodGroupedSummary p in snapshot.periodSeries)
        (
          label: p.label,
          amountMinor: p.summary.totalExpenses,
          color: (anomalyTotalByPeriod[p.periodKey] ?? 0) > 0
              ? _expenseRed
              : _charcoalSoft,
          outline: false,
        ),
    ];

    final List<MapEntry<String, int>> sortedCatAnom =
        anomalyByCategory.entries.toList()
          ..sort((a, b) => b.value.compareTo(a.value));

    final List<({String label, int amountMinor, PdfColor color})> slices = [
      for (int i = 0; i < sortedCatAnom.length; i++)
        (
          label: AnalyticsReportBuilder.formatDisplayLabel(
            sortedCatAnom[i].key,
          ),
          amountMinor: sortedCatAnom[i].value,
          color: _categoryColor(snapshot, sortedCatAnom[i].key, i),
        ),
    ];

    final List<MapEntry<String, int>> sortedMerchants =
        merchantTotals.entries.toList()
          ..sort((a, b) => b.value.compareTo(a.value));
    final int maxMerchant = sortedMerchants.isEmpty
        ? 0
        : sortedMerchants.first.value;

    final List<
      ({String label, double ratio, String statText, PdfColor fillColor})
    >
    merchantPills = [
      for (int i = 0; i < math.min(4, sortedMerchants.length); i++)
        (
          label: sortedMerchants[i].key,
          ratio: maxMerchant > 0 ? sortedMerchants[i].value / maxMerchant : 0,
          statText: AnalyticsMoneyFormatter.formatCompact(
            sortedMerchants[i].value,
          ),
          fillColor: _categoryColor(
            snapshot,
            merchantCategory[sortedMerchants[i].key] ?? '',
            i,
          ),
        ),
    ];

    final String baselineLabel = switch (snapshot.periodType) {
      PeriodType.week => '6 wk',
      PeriodType.month => '4 mo',
      PeriodType.year => '3 yr',
    };

    doc.addPage(
      pw.MultiPage(
        pageTheme: _buildPageTheme(theme),
        header: (pw.Context context) => _buildTopMeta(snapshot),
        footer: (pw.Context context) =>
            _buildFooter(context, snapshot, 'Spending Anomaly Analysis'),
        build: (pw.Context context) => [
          _buildEditorialTitle(
            line1: 'Spending Anomaly',
            line2: 'Detection Report',
            accentColor: _expenseRed,
          ),
          _buildKeyInsightRow([
            (
              label: 'Anomaly Spend',
              value: AnalyticsMoneyFormatter.formatAmount(totalAnomaly),
              valueColor: _expenseRed,
              darkFill: true,
            ),
            (
              label: 'Alerts Flagged',
              value: '${snapshot.anomalies.length}',
              valueColor: _charcoal,
              darkFill: false,
            ),
            (
              label: 'MAD Window',
              value: baselineLabel,
              valueColor: _charcoal,
              darkFill: false,
            ),
          ]),
          _buildSectionHeading('Flagged Periods & Category Spikes :'),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(flex: 10, child: _buildMetricList(anomalyRows)),
              pw.SizedBox(width: 22),
              pw.Expanded(
                flex: 12,
                child: _buildSingleSeriesChart(
                  bars: bars,
                  preference: snapshot.effectiveSubChartPreference,
                  primaryLegendColor: _charcoalSoft,
                  primaryLegendLabel: 'Normal',
                  secondaryLegendColor: _expenseRed,
                  secondaryLegendLabel: 'Anomaly Period',
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 22),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    _buildSectionHeading('Anomalies by Category :'),
                    _buildDonutChart(slices),
                  ],
                ),
              ),
              pw.SizedBox(width: 22),
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    _buildSectionHeading('Top Flagged Merchants :'),
                    _buildPillBars(merchantPills),
                  ],
                ),
              ),
            ],
          ),
          _buildSummaryBlock(
            snapshot.anomalies.isEmpty
                ? 'Rolling-window Modified Z-Score (MAD) found no unusual spending spikes during ${snapshot.windowRangeLabel}.'
                : 'Rolling-window Modified Z-Score (MAD, threshold M > 3.5) flagged '
                      '${snapshot.anomalies.length} spending spike(s) totaling '
                      '${AnalyticsMoneyFormatter.formatWithCode(totalAnomaly, cur)} across '
                      '${snapshot.windowRangeLabel}. '
                      '${sortedCatAnom.isNotEmpty ? '${AnalyticsReportBuilder.formatDisplayLabel(sortedCatAnom.first.key)} accounted for ${_sharePct(sortedCatAnom.first.value, totalAnomaly)} of anomalous spend.' : ''}',
          ),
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
        header: (pw.Context context) => _buildTopMeta(snapshot),
        footer: (pw.Context context) =>
            _buildFooter(context, snapshot, 'Transaction History'),
        build: (pw.Context context) => [
          _buildEditorialTitle(
            line1: 'Transaction History',
            line2: 'Account Ledger',
            accentColor: _limeInk,
          ),
          _buildKeyInsightRow([
            (
              label: 'Transactions',
              value: '${items.length}',
              valueColor: _neonLime,
              darkFill: true,
            ),
            (
              label: 'Total Credits',
              value: AnalyticsMoneyFormatter.formatAmount(
                snapshot.transactionsCreditTotalMinor,
              ),
              valueColor: _limeInk,
              darkFill: false,
            ),
            (
              label: 'Total Debits',
              value: AnalyticsMoneyFormatter.formatAmount(
                snapshot.transactionsDebitTotalMinor,
              ),
              valueColor: _expenseInk,
              darkFill: false,
            ),
          ]),
          if (items.isEmpty)
            _emptyBox('No transactions recorded in this reporting window.')
          else
            pw.TableHelper.fromTextArray(
              border: const pw.TableBorder(
                horizontalInside: pw.BorderSide(color: _gridLine, width: 0.6),
                bottom: pw.BorderSide(color: _borderLight, width: 0.8),
              ),
              headerStyle: pw.TextStyle(
                color: PdfColors.white,
                fontSize: 8.5,
                fontWeight: pw.FontWeight.bold,
              ),
              headerDecoration: const pw.BoxDecoration(color: _charcoal),
              cellStyle: const pw.TextStyle(color: _inkPrimary, fontSize: 8.5),
              oddRowDecoration: const pw.BoxDecoration(color: _zebraBg),
              cellPadding: const pw.EdgeInsets.symmetric(
                horizontal: 6,
                vertical: 5.5,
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
        ],
      ),
    );
  }

  // ---- Color & Geometry Helpers ----

  /// Resolves the category's user/database color from `category_entries`
  /// (`colorHex`), falling back cleanly to the FinPulse semantic palette.
  static PdfColor _categoryColor(
    AnalyticsReportSnapshot snapshot,
    String categoryKey,
    int fallbackIndex,
  ) {
    final String? hex = snapshot.colorHexForCategory(categoryKey);
    final PdfColor? parsed = _parseHexColor(hex);
    if (parsed != null) {
      return parsed;
    }

    // Semantic fallback for standard categories when mock JSON lacks hex colors.
    final String normalized = categoryKey.trim().toLowerCase();
    if (normalized.contains('grocer') || normalized.contains('food')) {
      return const PdfColor.fromInt(0xFF95EE22);
    }
    if (normalized.contains('shop')) {
      return const PdfColor.fromInt(0xFF22C55E);
    }
    if (normalized.contains('educat')) {
      return const PdfColor.fromInt(0xFFFBBF24);
    }
    if (normalized.contains('din')) {
      return const PdfColor.fromInt(0xFFE11D48);
    }
    if (normalized.contains('bill') || normalized.contains('util')) {
      return const PdfColor.fromInt(0xFF2563EB);
    }
    if (normalized.contains('trans')) {
      return const PdfColor.fromInt(0xFF64748B);
    }
    if (normalized.contains('salary') || normalized.contains('income')) {
      return _limeBar;
    }
    if (normalized.contains('free')) {
      return _goalBlue;
    }
    if (normalized.contains('anom')) {
      return _anomalyOrange;
    }

    return _fallbackPalette[fallbackIndex % _fallbackPalette.length];
  }

  static PdfColor? _parseHexColor(String? rawHex) {
    if (rawHex == null) {
      return null;
    }
    String hex = rawHex.trim().replaceFirst('#', '');
    if (hex.length == 6) {
      hex = 'FF$hex';
    }
    if (hex.length != 8) {
      return null;
    }
    final int? value = int.tryParse(hex, radix: 16);
    if (value == null) {
      return null;
    }
    return PdfColor.fromInt(value);
  }

  static bool _isDarkColor(PdfColor color) {
    final double luminance =
        0.299 * color.red + 0.587 * color.green + 0.114 * color.blue;
    return luminance < 0.52;
  }

  static void _drawDonutWedge(
    PdfGraphics canvas, {
    required double cx,
    required double cy,
    required double outerR,
    required double innerR,
    required double startAngle,
    required double endAngle,
    required PdfColor color,
  }) {
    final double sweep = (startAngle - endAngle).abs();
    if (sweep < 0.001) {
      return;
    }
    final int steps = math.max(8, (sweep / (2 * math.pi) * 72).ceil());

    canvas.setFillColor(color);
    for (int i = 0; i <= steps; i++) {
      final double t = i / steps;
      final double angle = startAngle + (endAngle - startAngle) * t;
      final double x = cx + outerR * math.cos(angle);
      final double y = cy + outerR * math.sin(angle);
      if (i == 0) {
        canvas.moveTo(x, y);
      } else {
        canvas.lineTo(x, y);
      }
    }
    for (int i = steps; i >= 0; i--) {
      final double t = i / steps;
      final double angle = startAngle + (endAngle - startAngle) * t;
      final double x = cx + innerR * math.cos(angle);
      final double y = cy + innerR * math.sin(angle);
      canvas.lineTo(x, y);
    }
    canvas.closePath();
    canvas.fillPath();
  }

  static double _barHeight(int value, int maxVal, double maxHeight) {
    if (value <= 0 || maxVal <= 0) {
      return 3;
    }
    return math.max(4, (value / maxVal) * maxHeight);
  }

  static String _sharePct(int part, int total) {
    if (total <= 0) {
      return '0%';
    }
    final double pct = (part / total) * 100.0;
    return pct >= 10
        ? '${pct.toStringAsFixed(0)}%'
        : '${pct.toStringAsFixed(1)}%';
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

  /// Replaces non-WinAnsi characters so built-in Helvetica never emits font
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
