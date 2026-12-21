import 'dart:typed_data';

import 'package:excel_plus/excel_plus.dart';

import '../../data/models/expense_entry.dart';
import '../anomaly_detector.dart';
import '../goal_savings_calculator.dart';
import '../grouping_calculator.dart';
import '../prediction_calculator.dart';
import 'analytics_report_builder.dart';
import 'report_export_models.dart';

/// Pure-Dart generator that builds a styled, multi-sheet `.xlsx` Excel workbook
/// from an [AnalyticsReportSnapshot].
///
/// Only user-selected [ReportSection]s are added as worksheets.
class XlsxReportGenerator {
  /// Creates an [XlsxReportGenerator].
  const XlsxReportGenerator();

  static final ExcelColor _bannerBg = ExcelColor.fromHexString('#14171A');
  static final ExcelColor _limeText = ExcelColor.fromHexString('#A3F01A');
  static final ExcelColor _sectionBg = ExcelColor.fromHexString('#EEF2F6');
  static final ExcelColor _headerBg = ExcelColor.fromHexString('#1F2937');
  static final ExcelColor _zebraBg = ExcelColor.fromHexString('#F8FAFC');
  static final ExcelColor _incomeGreen = ExcelColor.fromHexString('#15803D');
  static final ExcelColor _expenseRed = ExcelColor.fromHexString('#BE123C');
  static final ExcelColor _goalBlue = ExcelColor.fromHexString('#0369A1');
  static final ExcelColor _mutedSlate = ExcelColor.fromHexString('#475569');

  static final CellStyle _titleStyle = CellStyle(
    bold: true,
    fontSize: 14,
    fontColorHex: ExcelColor.white,
    backgroundColorHex: _bannerBg,
    verticalAlign: VerticalAlign.Center,
  );

  static final CellStyle _subtitleStyle = CellStyle(
    bold: true,
    fontSize: 10,
    fontColorHex: _limeText,
    backgroundColorHex: _bannerBg,
    verticalAlign: VerticalAlign.Center,
  );

  static final CellStyle _sectionHeaderStyle = CellStyle(
    bold: true,
    fontSize: 11,
    fontColorHex: ExcelColor.fromHexString('#0F172A'),
    backgroundColorHex: _sectionBg,
    verticalAlign: VerticalAlign.Center,
  );

  static final CellStyle _tableHeaderStyle = CellStyle(
    bold: true,
    fontSize: 10,
    fontColorHex: ExcelColor.white,
    backgroundColorHex: _headerBg,
    horizontalAlign: HorizontalAlign.Left,
    verticalAlign: VerticalAlign.Center,
  );

  static final CellStyle _tableHeaderRightStyle = CellStyle(
    bold: true,
    fontSize: 10,
    fontColorHex: ExcelColor.white,
    backgroundColorHex: _headerBg,
    horizontalAlign: HorizontalAlign.Right,
    verticalAlign: VerticalAlign.Center,
  );

  static final CellStyle _mutedNoteStyle = CellStyle(
    italic: true,
    fontSize: 10,
    fontColorHex: _mutedSlate,
  );

  static CellStyle _currencyStyle({
    ExcelColor? fontColor,
    bool bold = false,
    bool zebra = false,
  }) {
    return CellStyle(
      bold: bold,
      fontSize: 10,
      fontColorHex: fontColor ?? ExcelColor.fromHexString('#0F172A'),
      backgroundColorHex: zebra ? _zebraBg : ExcelColor.none,
      horizontalAlign: HorizontalAlign.Right,
      numberFormat: NumFormat.custom(formatCode: '#,##0.00'),
    );
  }

  static CellStyle _percentStyle({bool zebra = false}) {
    return CellStyle(
      fontSize: 10,
      backgroundColorHex: zebra ? _zebraBg : ExcelColor.none,
      horizontalAlign: HorizontalAlign.Right,
      numberFormat: NumFormat.custom(formatCode: '0.0%'),
    );
  }

  static CellStyle _textStyle({
    bool bold = false,
    bool zebra = false,
    ExcelColor? fontColor,
    HorizontalAlign align = HorizontalAlign.Left,
  }) {
    return CellStyle(
      bold: bold,
      fontSize: 10,
      fontColorHex: fontColor ?? ExcelColor.fromHexString('#0F172A'),
      backgroundColorHex: zebra ? _zebraBg : ExcelColor.none,
      horizontalAlign: align,
    );
  }

  /// Generates `.xlsx` workbook bytes for [snapshot].
  Uint8List generate(AnalyticsReportSnapshot snapshot) {
    final Excel excel = Excel.createExcel();
    final List<String> createdSheets = <String>[];

    if (snapshot.includes(ReportSection.overview)) {
      _buildOverviewSheet(excel, snapshot);
      createdSheets.add('Overview');
    }
    if (snapshot.includes(ReportSection.transactions)) {
      _buildTransactionsSheet(excel, snapshot);
      createdSheets.add('Transactions');
    }
    if (snapshot.includes(ReportSection.income)) {
      _buildIncomeSheet(excel, snapshot);
      createdSheets.add('Income Analysis');
    }
    if (snapshot.includes(ReportSection.expenses)) {
      _buildExpensesSheet(excel, snapshot);
      createdSheets.add('Expense Analysis');
    }
    if (snapshot.includes(ReportSection.goalSavings)) {
      _buildGoalsSheet(excel, snapshot);
      createdSheets.add('Goal Savings');
    }
    if (snapshot.includes(ReportSection.expensePrediction)) {
      _buildPredictionSheet(excel, snapshot);
      createdSheets.add('Expense Prediction');
    }
    if (snapshot.includes(ReportSection.spendingAnomalies)) {
      _buildAnomaliesSheet(excel, snapshot);
      createdSheets.add('Spending Anomalies');
    }

    if (createdSheets.isNotEmpty) {
      excel.setDefaultSheet(createdSheets.first);
      if (excel.tables.containsKey('Sheet1') &&
          !createdSheets.contains('Sheet1')) {
        excel.delete('Sheet1');
      }
    }

    final List<int>? bytes = excel.encode();
    if (bytes == null || bytes.isEmpty) {
      throw StateError('Failed to encode FinPulse XLSX report.');
    }
    return Uint8List.fromList(bytes);
  }

  void _writeBanner(
    Sheet sheet,
    String title,
    AnalyticsReportSnapshot snapshot,
    int columnCount,
  ) {
    final int lastCol = columnCount - 1;
    sheet.merge(
      CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 0),
      CellIndex.indexByColumnRow(columnIndex: lastCol, rowIndex: 0),
      customValue: TextCellValue('FinPulse · $title'),
    );
    sheet.merge(
      CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 1),
      CellIndex.indexByColumnRow(columnIndex: lastCol, rowIndex: 1),
      customValue: TextCellValue(
        '${snapshot.accountLabel}  |  ${snapshot.windowRangeLabel}  |  ${snapshot.currencyCode}  |  Generated ${AnalyticsReportBuilder.formatColomboDateTime(snapshot.generatedAtUtc)}',
      ),
    );
    for (int c = 0; c <= lastCol; c++) {
      sheet
              .cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 0))
              .cellStyle =
          _titleStyle;
      sheet
              .cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 1))
              .cellStyle =
          _subtitleStyle;
    }
    sheet.setRowHeight(0, 28);
    sheet.setRowHeight(1, 20);
  }

  void _writeSectionTitle(Sheet sheet, int row, String label, int columnCount) {
    sheet.merge(
      CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: row),
      CellIndex.indexByColumnRow(columnIndex: columnCount - 1, rowIndex: row),
      customValue: TextCellValue(label),
    );
    for (int c = 0; c < columnCount; c++) {
      sheet
              .cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: row))
              .cellStyle =
          _sectionHeaderStyle;
    }
    sheet.setRowHeight(row, 22);
  }

  void _writeHeaders(
    Sheet sheet,
    int row,
    List<String> headers, {
    Set<int> rightAlignedColumns = const <int>{},
  }) {
    for (int c = 0; c < headers.length; c++) {
      sheet.updateCell(
        CellIndex.indexByColumnRow(columnIndex: c, rowIndex: row),
        TextCellValue(headers[c]),
        cellStyle: rightAlignedColumns.contains(c)
            ? _tableHeaderRightStyle
            : _tableHeaderStyle,
      );
    }
    sheet.setRowHeight(row, 22);
  }

  void _buildOverviewSheet(Excel excel, AnalyticsReportSnapshot snapshot) {
    final Sheet sheet = excel['Overview'];
    final String cur = snapshot.currencyCode;
    _writeBanner(sheet, 'Financial Overview', snapshot, 5);

    int row = 3;
    _writeSectionTitle(sheet, row++, 'Window Summary ($cur)', 5);
    _writeHeaders(
      sheet,
      row++,
      <String>['Metric', 'Amount ($cur)', 'Amount (Minor Cents)', 'Scope', ''],
      rightAlignedColumns: const <int>{1, 2},
    );

    final List<(String, int, ExcelColor)> kpis = <(String, int, ExcelColor)>[
      ('Total Income', snapshot.windowSummary.totalIncome, _incomeGreen),
      ('Total Expenses', snapshot.windowSummary.totalExpenses, _expenseRed),
      ('Goal Savings', snapshot.windowSummary.totalGoalSavings, _goalBlue),
      (
        'Net Cash Flow',
        snapshot.windowSummary.netSavings,
        snapshot.windowSummary.netSavings >= 0 ? _incomeGreen : _expenseRed,
      ),
    ];

    for (int i = 0; i < kpis.length; i++) {
      final (String label, int minor, ExcelColor color) = kpis[i];
      final bool zebra = i.isOdd;
      sheet.updateCell(
        CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: row),
        TextCellValue(label),
        cellStyle: _textStyle(bold: true, zebra: zebra),
      );
      sheet.updateCell(
        CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: row),
        DoubleCellValue(minor / 100.0),
        cellStyle: _currencyStyle(fontColor: color, bold: true, zebra: zebra),
      );
      sheet.updateCell(
        CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: row),
        IntCellValue(minor),
        cellStyle: _textStyle(
          zebra: zebra,
          align: HorizontalAlign.Right,
          fontColor: _mutedSlate,
        ),
      );
      sheet.updateCell(
        CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: row),
        TextCellValue(snapshot.windowRangeLabel),
        cellStyle: _textStyle(zebra: zebra, fontColor: _mutedSlate),
      );
      row++;
    }

    row++;
    _writeSectionTitle(sheet, row++, 'Period-by-Period Cash Flow ($cur)', 5);
    _writeHeaders(
      sheet,
      row++,
      <String>[
        'Period',
        'Income ($cur)',
        'Expenses ($cur)',
        'Goal Savings ($cur)',
        'Net Savings ($cur)',
      ],
      rightAlignedColumns: const <int>{1, 2, 3, 4},
    );

    for (int i = 0; i < snapshot.periodSeries.length; i++) {
      final PeriodGroupedSummary p = snapshot.periodSeries[i];
      final bool zebra = i.isOdd;
      sheet.updateCell(
        CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: row),
        TextCellValue('${p.label} (${p.periodKey})'),
        cellStyle: _textStyle(bold: true, zebra: zebra),
      );
      sheet.updateCell(
        CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: row),
        DoubleCellValue(p.summary.totalIncome / 100.0),
        cellStyle: _currencyStyle(fontColor: _incomeGreen, zebra: zebra),
      );
      sheet.updateCell(
        CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: row),
        DoubleCellValue(p.summary.totalExpenses / 100.0),
        cellStyle: _currencyStyle(fontColor: _expenseRed, zebra: zebra),
      );
      sheet.updateCell(
        CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: row),
        DoubleCellValue(p.summary.totalGoalSavings / 100.0),
        cellStyle: _currencyStyle(fontColor: _goalBlue, zebra: zebra),
      );
      sheet.updateCell(
        CellIndex.indexByColumnRow(columnIndex: 4, rowIndex: row),
        DoubleCellValue(p.summary.netSavings / 100.0),
        cellStyle: _currencyStyle(
          fontColor: p.summary.netSavings >= 0 ? _incomeGreen : _expenseRed,
          bold: true,
          zebra: zebra,
        ),
      );
      row++;
    }

    sheet.setColumnWidth(0, 24);
    sheet.setColumnWidth(1, 18);
    sheet.setColumnWidth(2, 18);
    sheet.setColumnWidth(3, 20);
    sheet.setColumnWidth(4, 20);
  }

  void _buildTransactionsSheet(Excel excel, AnalyticsReportSnapshot snapshot) {
    final Sheet sheet = excel['Transactions'];
    final String cur = snapshot.currencyCode;
    _writeBanner(sheet, 'Transaction History', snapshot, 8);

    int row = 3;
    _writeHeaders(
      sheet,
      row++,
      <String>[
        'Date (Asia/Colombo)',
        'Type',
        'Description',
        'Category',
        'Account',
        'Currency',
        'Amount ($cur)',
        'Amount (Minor)',
      ],
      rightAlignedColumns: const <int>{6, 7},
    );

    if (snapshot.transactions.isEmpty) {
      sheet.updateCell(
        CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: row),
        TextCellValue('No transactions recorded in this reporting window.'),
        cellStyle: _mutedNoteStyle,
      );
    } else {
      for (int i = 0; i < snapshot.transactions.length; i++) {
        final ReportTransactionItem tx = snapshot.transactions[i];
        final bool zebra = i.isOdd;
        final ExcelColor amountColor = tx.isCredit ? _incomeGreen : _expenseRed;

        sheet.updateCell(
          CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: row),
          TextCellValue(
            AnalyticsReportBuilder.formatColomboDateTime(tx.occurredAtUtc),
          ),
          cellStyle: _textStyle(zebra: zebra),
        );
        sheet.updateCell(
          CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: row),
          TextCellValue(tx.typeLabel),
          cellStyle: _textStyle(
            bold: true,
            zebra: zebra,
            fontColor: amountColor,
          ),
        );
        sheet.updateCell(
          CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: row),
          TextCellValue(tx.description),
          cellStyle: _textStyle(zebra: zebra),
        );
        sheet.updateCell(
          CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: row),
          TextCellValue(tx.categoryName),
          cellStyle: _textStyle(zebra: zebra),
        );
        sheet.updateCell(
          CellIndex.indexByColumnRow(columnIndex: 4, rowIndex: row),
          TextCellValue(tx.accountName),
          cellStyle: _textStyle(zebra: zebra),
        );
        sheet.updateCell(
          CellIndex.indexByColumnRow(columnIndex: 5, rowIndex: row),
          TextCellValue(cur),
          cellStyle: _textStyle(zebra: zebra, align: HorizontalAlign.Center),
        );
        sheet.updateCell(
          CellIndex.indexByColumnRow(columnIndex: 6, rowIndex: row),
          DoubleCellValue(tx.signedAmountMinor / 100.0),
          cellStyle: _currencyStyle(
            fontColor: amountColor,
            bold: true,
            zebra: zebra,
          ),
        );
        sheet.updateCell(
          CellIndex.indexByColumnRow(columnIndex: 7, rowIndex: row),
          IntCellValue(tx.signedAmountMinor),
          cellStyle: _textStyle(
            zebra: zebra,
            align: HorizontalAlign.Right,
            fontColor: _mutedSlate,
          ),
        );
        row++;
      }
    }

    sheet.setColumnWidth(0, 20);
    sheet.setColumnWidth(1, 11);
    sheet.setColumnWidth(2, 28);
    sheet.setColumnWidth(3, 18);
    sheet.setColumnWidth(4, 18);
    sheet.setColumnWidth(5, 10);
    sheet.setColumnWidth(6, 16);
    sheet.setColumnWidth(7, 16);
  }

  void _buildIncomeSheet(Excel excel, AnalyticsReportSnapshot snapshot) {
    final Sheet sheet = excel['Income Analysis'];
    final String cur = snapshot.currencyCode;
    final int total = snapshot.windowSummary.totalIncome;
    _writeBanner(sheet, 'Income Analysis', snapshot, 4);

    int row = 3;
    _writeSectionTitle(sheet, row++, 'Income Streams Breakdown', 4);
    _writeHeaders(
      sheet,
      row++,
      <String>['Income Stream', 'Amount ($cur)', 'Share', 'Amount (Minor)'],
      rightAlignedColumns: const <int>{1, 2, 3},
    );

    if (snapshot.incomeByMethod.isEmpty) {
      sheet.updateCell(
        CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: row++),
        TextCellValue('No income entries recorded in this window.'),
        cellStyle: _mutedNoteStyle,
      );
    } else {
      for (int i = 0; i < snapshot.incomeByMethod.length; i++) {
        final IncomeMethodTotal m = snapshot.incomeByMethod[i];
        final bool zebra = i.isOdd;
        sheet.updateCell(
          CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: row),
          TextCellValue(AnalyticsReportBuilder.formatDisplayLabel(m.method)),
          cellStyle: _textStyle(bold: true, zebra: zebra),
        );
        sheet.updateCell(
          CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: row),
          DoubleCellValue(m.totalAmount / 100.0),
          cellStyle: _currencyStyle(fontColor: _incomeGreen, zebra: zebra),
        );
        sheet.updateCell(
          CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: row),
          DoubleCellValue(total > 0 ? m.totalAmount / total : 0.0),
          cellStyle: _percentStyle(zebra: zebra),
        );
        sheet.updateCell(
          CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: row),
          IntCellValue(m.totalAmount),
          cellStyle: _textStyle(
            zebra: zebra,
            align: HorizontalAlign.Right,
            fontColor: _mutedSlate,
          ),
        );
        row++;
      }
    }

    row++;
    _writeSectionTitle(sheet, row++, 'Income Trend by Period', 4);
    _writeHeaders(
      sheet,
      row++,
      <String>['Period', 'Period Key', 'Income ($cur)', 'Amount (Minor)'],
      rightAlignedColumns: const <int>{2, 3},
    );
    for (int i = 0; i < snapshot.periodSeries.length; i++) {
      final PeriodGroupedSummary p = snapshot.periodSeries[i];
      final bool zebra = i.isOdd;
      sheet.updateCell(
        CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: row),
        TextCellValue(p.label),
        cellStyle: _textStyle(bold: true, zebra: zebra),
      );
      sheet.updateCell(
        CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: row),
        TextCellValue(p.periodKey),
        cellStyle: _textStyle(zebra: zebra, fontColor: _mutedSlate),
      );
      sheet.updateCell(
        CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: row),
        DoubleCellValue(p.summary.totalIncome / 100.0),
        cellStyle: _currencyStyle(fontColor: _incomeGreen, zebra: zebra),
      );
      sheet.updateCell(
        CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: row),
        IntCellValue(p.summary.totalIncome),
        cellStyle: _textStyle(
          zebra: zebra,
          align: HorizontalAlign.Right,
          fontColor: _mutedSlate,
        ),
      );
      row++;
    }

    sheet.setColumnWidth(0, 24);
    sheet.setColumnWidth(1, 18);
    sheet.setColumnWidth(2, 16);
    sheet.setColumnWidth(3, 18);
  }

  void _buildExpensesSheet(Excel excel, AnalyticsReportSnapshot snapshot) {
    final Sheet sheet = excel['Expense Analysis'];
    final String cur = snapshot.currencyCode;
    final int total = snapshot.windowSummary.totalExpenses;
    _writeBanner(sheet, 'Expense Analysis', snapshot, 4);

    int row = 3;
    _writeSectionTitle(sheet, row++, 'Spending by Category', 4);
    _writeHeaders(
      sheet,
      row++,
      <String>['Category', 'Amount ($cur)', 'Share', 'Amount (Minor)'],
      rightAlignedColumns: const <int>{1, 2, 3},
    );

    if (snapshot.expensesByCategory.isEmpty) {
      sheet.updateCell(
        CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: row++),
        TextCellValue('No expense entries recorded in this window.'),
        cellStyle: _mutedNoteStyle,
      );
    } else {
      for (int i = 0; i < snapshot.expensesByCategory.length; i++) {
        final CategoryTotal c = snapshot.expensesByCategory[i];
        final bool zebra = i.isOdd;
        sheet.updateCell(
          CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: row),
          TextCellValue(
            AnalyticsReportBuilder.formatDisplayLabel(c.categoryName),
          ),
          cellStyle: _textStyle(bold: true, zebra: zebra),
        );
        sheet.updateCell(
          CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: row),
          DoubleCellValue(c.totalAmount / 100.0),
          cellStyle: _currencyStyle(fontColor: _expenseRed, zebra: zebra),
        );
        sheet.updateCell(
          CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: row),
          DoubleCellValue(total > 0 ? c.totalAmount / total : 0.0),
          cellStyle: _percentStyle(zebra: zebra),
        );
        sheet.updateCell(
          CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: row),
          IntCellValue(c.totalAmount),
          cellStyle: _textStyle(
            zebra: zebra,
            align: HorizontalAlign.Right,
            fontColor: _mutedSlate,
          ),
        );
        row++;
      }
    }

    row++;
    _writeSectionTitle(sheet, row++, 'Expenses Trend by Period', 4);
    _writeHeaders(
      sheet,
      row++,
      <String>['Period', 'Period Key', 'Expenses ($cur)', 'Amount (Minor)'],
      rightAlignedColumns: const <int>{2, 3},
    );
    for (int i = 0; i < snapshot.periodSeries.length; i++) {
      final PeriodGroupedSummary p = snapshot.periodSeries[i];
      final bool zebra = i.isOdd;
      sheet.updateCell(
        CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: row),
        TextCellValue(p.label),
        cellStyle: _textStyle(bold: true, zebra: zebra),
      );
      sheet.updateCell(
        CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: row),
        TextCellValue(p.periodKey),
        cellStyle: _textStyle(zebra: zebra, fontColor: _mutedSlate),
      );
      sheet.updateCell(
        CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: row),
        DoubleCellValue(p.summary.totalExpenses / 100.0),
        cellStyle: _currencyStyle(fontColor: _expenseRed, zebra: zebra),
      );
      sheet.updateCell(
        CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: row),
        IntCellValue(p.summary.totalExpenses),
        cellStyle: _textStyle(
          zebra: zebra,
          align: HorizontalAlign.Right,
          fontColor: _mutedSlate,
        ),
      );
      row++;
    }

    sheet.setColumnWidth(0, 24);
    sheet.setColumnWidth(1, 18);
    sheet.setColumnWidth(2, 16);
    sheet.setColumnWidth(3, 18);
  }

  void _buildGoalsSheet(Excel excel, AnalyticsReportSnapshot snapshot) {
    final Sheet sheet = excel['Goal Savings'];
    final String cur = snapshot.currencyCode;
    _writeBanner(sheet, 'Goal Savings Analysis', snapshot, 5);

    int row = 3;
    _writeSectionTitle(sheet, row++, 'Savings Goals Progress', 5);
    _writeHeaders(
      sheet,
      row++,
      <String>[
        'Goal',
        'Saved ($cur)',
        'Target ($cur)',
        'Remaining ($cur)',
        'Progress',
      ],
      rightAlignedColumns: const <int>{1, 2, 3, 4},
    );

    if (snapshot.goalProgress.isEmpty) {
      sheet.updateCell(
        CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: row),
        TextCellValue('No active savings goals available yet.'),
        cellStyle: _mutedNoteStyle,
      );
    } else {
      for (int i = 0; i < snapshot.goalProgress.length; i++) {
        final GoalProgress g = snapshot.goalProgress[i];
        final bool zebra = i.isOdd;
        sheet.updateCell(
          CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: row),
          TextCellValue(g.goal.name),
          cellStyle: _textStyle(bold: true, zebra: zebra),
        );
        sheet.updateCell(
          CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: row),
          DoubleCellValue(g.totalContributed / 100.0),
          cellStyle: _currencyStyle(fontColor: _goalBlue, zebra: zebra),
        );
        sheet.updateCell(
          CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: row),
          DoubleCellValue(g.goal.targetAmount / 100.0),
          cellStyle: _currencyStyle(zebra: zebra),
        );
        sheet.updateCell(
          CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: row),
          DoubleCellValue(g.remainingAmount / 100.0),
          cellStyle: _currencyStyle(fontColor: _mutedSlate, zebra: zebra),
        );
        sheet.updateCell(
          CellIndex.indexByColumnRow(columnIndex: 4, rowIndex: row),
          DoubleCellValue(g.progressRatio.clamp(0.0, 1.0)),
          cellStyle: _percentStyle(zebra: zebra),
        );
        row++;
      }
    }

    sheet.setColumnWidth(0, 26);
    sheet.setColumnWidth(1, 18);
    sheet.setColumnWidth(2, 18);
    sheet.setColumnWidth(3, 18);
    sheet.setColumnWidth(4, 14);
  }

  void _buildPredictionSheet(Excel excel, AnalyticsReportSnapshot snapshot) {
    final Sheet sheet = excel['Expense Prediction'];
    final String cur = snapshot.currencyCode;
    _writeBanner(sheet, 'Expenses Prediction', snapshot, 5);

    int row = 3;
    final PredictionReport? report = snapshot.predictionReport;
    if (report == null ||
        report.overall.method == PredictionMethod.insufficientData) {
      sheet.updateCell(
        CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: row),
        TextCellValue(
          'At least 1 completed historical month is required to generate an expense prediction.',
        ),
        cellStyle: _mutedNoteStyle,
      );
      sheet.setColumnWidth(0, 32);
      return;
    }

    final ExpensePrediction overall = report.overall;
    _writeSectionTitle(
      sheet,
      row++,
      'Overall Forecast · ${report.targetMonthKey}',
      5,
    );
    _writeHeaders(
      sheet,
      row++,
      <String>[
        'Scope',
        'Finalized Forecast ($cur)',
        '90% Range Low ($cur)',
        '90% Range High ($cur)',
        'Months Used',
      ],
      rightAlignedColumns: const <int>{1, 2, 3, 4},
    );

    sheet.updateCell(
      CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: row),
      TextCellValue('All Outflows'),
      cellStyle: _textStyle(bold: true),
    );
    sheet.updateCell(
      CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: row),
      DoubleCellValue(overall.predictedAmount / 100.0),
      cellStyle: _currencyStyle(fontColor: _expenseRed, bold: true),
    );
    sheet.updateCell(
      CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: row),
      DoubleCellValue((overall.rangeMin ?? overall.predictedAmount) / 100.0),
      cellStyle: _currencyStyle(fontColor: _mutedSlate),
    );
    sheet.updateCell(
      CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: row),
      DoubleCellValue((overall.rangeMax ?? overall.predictedAmount) / 100.0),
      cellStyle: _currencyStyle(fontColor: _mutedSlate),
    );
    sheet.updateCell(
      CellIndex.indexByColumnRow(columnIndex: 4, rowIndex: row),
      IntCellValue(overall.monthsUsed),
      cellStyle: _textStyle(align: HorizontalAlign.Right),
    );
    row += 2;

    _writeSectionTitle(sheet, row++, 'Category-Wise Forecast', 5);
    _writeHeaders(
      sheet,
      row++,
      <String>[
        'Category',
        'Finalized Forecast ($cur)',
        '90% Range Low ($cur)',
        '90% Range High ($cur)',
        'Method',
      ],
      rightAlignedColumns: const <int>{1, 2, 3},
    );

    final List<MapEntry<String, ExpensePrediction>> sorted =
        report.byCategory.entries.toList()..sort(
          (a, b) => b.value.predictedAmount.compareTo(a.value.predictedAmount),
        );

    for (int i = 0; i < sorted.length; i++) {
      final MapEntry<String, ExpensePrediction> entry = sorted[i];
      final ExpensePrediction pred = entry.value;
      final bool zebra = i.isOdd;
      sheet.updateCell(
        CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: row),
        TextCellValue(AnalyticsReportBuilder.formatDisplayLabel(entry.key)),
        cellStyle: _textStyle(bold: true, zebra: zebra),
      );
      sheet.updateCell(
        CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: row),
        DoubleCellValue(pred.predictedAmount / 100.0),
        cellStyle: _currencyStyle(fontColor: _expenseRed, zebra: zebra),
      );
      sheet.updateCell(
        CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: row),
        DoubleCellValue((pred.rangeMin ?? pred.predictedAmount) / 100.0),
        cellStyle: _currencyStyle(fontColor: _mutedSlate, zebra: zebra),
      );
      sheet.updateCell(
        CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: row),
        DoubleCellValue((pred.rangeMax ?? pred.predictedAmount) / 100.0),
        cellStyle: _currencyStyle(fontColor: _mutedSlate, zebra: zebra),
      );
      sheet.updateCell(
        CellIndex.indexByColumnRow(columnIndex: 4, rowIndex: row),
        TextCellValue(_methodLabel(pred.method)),
        cellStyle: _textStyle(zebra: zebra, fontColor: _mutedSlate),
      );
      row++;
    }

    sheet.setColumnWidth(0, 24);
    sheet.setColumnWidth(1, 22);
    sheet.setColumnWidth(2, 20);
    sheet.setColumnWidth(3, 20);
    sheet.setColumnWidth(4, 24);
  }

  void _buildAnomaliesSheet(Excel excel, AnalyticsReportSnapshot snapshot) {
    final Sheet sheet = excel['Spending Anomalies'];
    final String cur = snapshot.currencyCode;
    _writeBanner(sheet, 'Spending Anomaly Analysis', snapshot, 6);

    int row = 3;
    _writeSectionTitle(
      sheet,
      row++,
      'Detected Anomalies (Modified Z-Score)',
      6,
    );
    _writeHeaders(
      sheet,
      row++,
      <String>[
        'Period',
        'Category',
        'Baseline Median ($cur)',
        'Actual Spend ($cur)',
        'Anomaly Amount ($cur)',
        'Modified Z-Score',
      ],
      rightAlignedColumns: const <int>{2, 3, 4, 5},
    );

    if (snapshot.anomalies.isEmpty) {
      sheet.updateCell(
        CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: row),
        TextCellValue(
          'No spending anomalies detected in this reporting window.',
        ),
        cellStyle: _mutedNoteStyle,
      );
    } else {
      for (int i = 0; i < snapshot.anomalies.length; i++) {
        final SpendingAnomaly a = snapshot.anomalies[i];
        final bool zebra = i.isOdd;
        sheet.updateCell(
          CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: row),
          TextCellValue(a.periodKey),
          cellStyle: _textStyle(bold: true, zebra: zebra),
        );
        sheet.updateCell(
          CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: row),
          TextCellValue(
            AnalyticsReportBuilder.formatDisplayLabel(a.categoryName),
          ),
          cellStyle: _textStyle(zebra: zebra),
        );
        sheet.updateCell(
          CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: row),
          DoubleCellValue(a.expected / 100.0),
          cellStyle: _currencyStyle(fontColor: _mutedSlate, zebra: zebra),
        );
        sheet.updateCell(
          CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: row),
          DoubleCellValue(a.actual / 100.0),
          cellStyle: _currencyStyle(zebra: zebra),
        );
        sheet.updateCell(
          CellIndex.indexByColumnRow(columnIndex: 4, rowIndex: row),
          DoubleCellValue(a.displayAmount / 100.0),
          cellStyle: _currencyStyle(
            fontColor: _expenseRed,
            bold: true,
            zebra: zebra,
          ),
        );
        sheet.updateCell(
          CellIndex.indexByColumnRow(columnIndex: 5, rowIndex: row),
          TextCellValue(
            a.modifiedZScore == null
                ? 'Ratio (>1.5x)'
                : 'M = ${a.modifiedZScore!.toStringAsFixed(2)}',
          ),
          cellStyle: _textStyle(zebra: zebra, align: HorizontalAlign.Right),
        );
        row++;
      }

      row++;
      _writeSectionTitle(sheet, row++, 'Flagged Anomaly Transactions', 6);
      _writeHeaders(
        sheet,
        row++,
        <String>[
          'Period',
          'Date',
          'Category',
          'Merchant',
          'Amount ($cur)',
          'Flag Type',
        ],
        rightAlignedColumns: const <int>{4},
      );

      int txRowIdx = 0;
      for (final SpendingAnomaly a in snapshot.anomalies) {
        for (final ExpenseEntry tx in a.displayTransactions) {
          final bool zebra = txRowIdx.isOdd;
          txRowIdx++;
          sheet.updateCell(
            CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: row),
            TextCellValue(a.periodKey),
            cellStyle: _textStyle(zebra: zebra),
          );
          sheet.updateCell(
            CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: row),
            TextCellValue(AnalyticsReportBuilder.formatColomboDate(tx.spentAt)),
            cellStyle: _textStyle(zebra: zebra),
          );
          sheet.updateCell(
            CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: row),
            TextCellValue(
              AnalyticsReportBuilder.formatDisplayLabel(a.categoryName),
            ),
            cellStyle: _textStyle(zebra: zebra),
          );
          sheet.updateCell(
            CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: row),
            TextCellValue(tx.merchant),
            cellStyle: _textStyle(bold: true, zebra: zebra),
          );
          sheet.updateCell(
            CellIndex.indexByColumnRow(columnIndex: 4, rowIndex: row),
            DoubleCellValue(tx.amount / 100.0),
            cellStyle: _currencyStyle(fontColor: _expenseRed, zebra: zebra),
          );
          sheet.updateCell(
            CellIndex.indexByColumnRow(columnIndex: 5, rowIndex: row),
            TextCellValue(
              a.singleTransactionOutlierIds.contains(tx.id)
                  ? 'Single-Tx Spike'
                  : 'Category Spike',
            ),
            cellStyle: _textStyle(zebra: zebra, fontColor: _mutedSlate),
          );
          row++;
        }
      }
    }

    sheet.setColumnWidth(0, 14);
    sheet.setColumnWidth(1, 20);
    sheet.setColumnWidth(2, 20);
    sheet.setColumnWidth(3, 24);
    sheet.setColumnWidth(4, 20);
    sheet.setColumnWidth(5, 18);
  }

  static String _methodLabel(PredictionMethod method) {
    return switch (method) {
      PredictionMethod.shrunkLinearRegression => 'Shrunk Linear Regression',
      PredictionMethod.linearRegression => 'Linear Regression',
      PredictionMethod.simulation => 'Monte Carlo Simulation',
      PredictionMethod.averageFallback => 'Historical Average',
      PredictionMethod.insufficientData => 'Insufficient Data',
    };
  }
}
