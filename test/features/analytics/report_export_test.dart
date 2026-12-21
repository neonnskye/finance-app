import 'dart:async';
import 'dart:convert';

import 'package:drift/native.dart';
import 'package:excel_plus/excel_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:finance_app/data/database/app_database.dart';
import 'package:finance_app/data/repositories/account_repository.dart';
import 'package:finance_app/data/repositories/transaction_repository.dart';
import 'package:finance_app/domain/models/account.dart';
import 'package:finance_app/domain/models/currency.dart';
import 'package:finance_app/domain/models/dashboard_transaction.dart';
import 'package:finance_app/domain/models/transaction_record.dart';
import 'package:finance_app/features/analytics/data/export/report_export_service.dart';
import 'package:finance_app/features/analytics/data/export/report_file_saver.dart';
import 'package:finance_app/features/analytics/data/models/account_model.dart';
import 'package:finance_app/features/analytics/data/models/category_model.dart';
import 'package:finance_app/features/analytics/data/models/expense_entry.dart';
import 'package:finance_app/features/analytics/data/models/goal_model.dart';
import 'package:finance_app/features/analytics/data/models/income_entry.dart';
import 'package:finance_app/features/analytics/data/repositories/analytics_repository.dart';
import 'package:finance_app/features/analytics/data/sources/analytics_data_source.dart';
import 'package:finance_app/features/analytics/data/sources/drift_analytics_data_source.dart';
import 'package:finance_app/features/analytics/domain/export/report_export_models.dart';
import 'package:finance_app/features/analytics/domain/period.dart';

import 'helpers/mock_disk_loader.dart';

class _EmptyDataSource implements AnalyticsDataSource {
  const _EmptyDataSource();

  @override
  Future<List<AccountModel>> getAccounts() async => const <AccountModel>[];

  @override
  Future<List<CategoryModel>> getCategories() async => const <CategoryModel>[];

  @override
  Future<List<ExpenseEntry>> getExpenses(
    DateTime fromUtc,
    DateTime toUtc,
  ) async => const <ExpenseEntry>[];

  @override
  Future<List<GoalModel>> getGoals() async => const <GoalModel>[];

  @override
  Future<List<IncomeEntry>> getIncome(DateTime fromUtc, DateTime toUtc) async =>
      const <IncomeEntry>[];

  @override
  Future<DateTime?> getLatestTransactionDateUtc() async => null;
}

class _InMemoryFileSaver implements ReportFileSaver {
  final List<GeneratedReportFile> savedReports = <GeneratedReportFile>[];
  final List<GeneratedReportFile> sharedReports = <GeneratedReportFile>[];

  @override
  Future<SavedReportResult> saveReport(GeneratedReportFile report) async {
    savedReports.add(report);
    return SavedReportResult(
      fileName: report.fileName,
      locationLabel: '/virtual/FinPulse Reports/${report.fileName}',
      byteLength: report.bytes.length,
      format: report.format,
      filePath: '/virtual/FinPulse Reports/${report.fileName}',
    );
  }

  @override
  Future<void> shareReport(
    GeneratedReportFile report, {
    String? subject,
    String? text,
  }) async {
    sharedReports.add(report);
  }
}

void main() {
  final DateTime fixedClock = DateTime.utc(2025, 12, 28, 6, 30);

  group('ReportExportService (JSON, XLSX, PDF)', () {
    test('generates valid JSON with exact integer cents and only selected sections', () async {
      final AnalyticsRepository repository = AnalyticsRepository(
        dataSource: createDiskMockDataSource(),
      );
      final _InMemoryFileSaver saver = _InMemoryFileSaver();
      final ReportExportService service = ReportExportService(
        repository: repository,
        fileSaver: saver,
        clock: () => fixedClock,
      );

      final GeneratedReportFile file = await service.generateReport(
        ReportExportConfig(
          format: ReportExportFormat.json,
          periodType: PeriodType.month,
          referenceDateUtc: fixedClock,
          sections: const <ReportSection>{
            ReportSection.overview,
            ReportSection.transactions,
            ReportSection.expensePrediction,
            ReportSection.spendingAnomalies,
          },
        ),
      );

      expect(file.fileName, endsWith('.json'));
      expect(file.mimeType, 'application/json');
      expect(file.bytes, isNotEmpty);

      final Map<String, Object?> decoded =
          jsonDecode(utf8.decode(file.bytes)) as Map<String, Object?>;
      expect(decoded['schemaVersion'], '1.0');

      final Map<String, Object?> metadata =
          decoded['metadata']! as Map<String, Object?>;
      expect(metadata['app'], 'FinPulse');
      expect(metadata['currency'], 'LKR');
      expect(metadata['periodType'], 'month');
      expect(metadata['accountScope'], 'All Accounts');

      final Map<String, Object?> sections =
          decoded['sections']! as Map<String, Object?>;
      expect(
        sections.keys.toSet(),
        equals(<String>{
          'overview',
          'transactions',
          'expense_prediction',
          'spending_anomalies',
        }),
      );

      final Map<String, Object?> overview =
          sections['overview']! as Map<String, Object?>;
      final Map<String, Object?> totals =
          overview['windowTotals']! as Map<String, Object?>;
      expect(totals['incomeMinor'], isA<int>());
      expect(totals['expensesMinor'], isA<int>());
      expect(
        (totals['incomeMinor']! as int) -
            (totals['expensesMinor']! as int) -
            (totals['goalSavingsMinor']! as int),
        equals(totals['netSavingsMinor']),
      );

      final Map<String, Object?> txSection =
          sections['transactions']! as Map<String, Object?>;
      expect(txSection['count']! as int, greaterThan(0));
      final List<Object?> txItems = txSection['items']! as List<Object?>;
      expect(txItems.length, txSection['count']);

      final Map<String, Object?> predSection =
          sections['expense_prediction']! as Map<String, Object?>;
      expect(predSection['available'], isTrue);
      final Map<String, Object?> overallPred =
          predSection['overall']! as Map<String, Object?>;
      expect(overallPred['predictedAmountMinor']! as int, greaterThan(0));
    });

    test(
      'generates valid multi-sheet XLSX workbook matching selected sections',
      () async {
        final AnalyticsRepository repository = AnalyticsRepository(
          dataSource: createDiskMockDataSource(),
        );
        final ReportExportService service = ReportExportService(
          repository: repository,
          fileSaver: _InMemoryFileSaver(),
          clock: () => fixedClock,
        );

        final GeneratedReportFile file = await service.generateReport(
          ReportExportConfig(
            format: ReportExportFormat.xlsx,
            periodType: PeriodType.month,
            referenceDateUtc: fixedClock,
            sections: ReportSection.all,
          ),
        );

        expect(file.fileName, endsWith('.xlsx'));
        // Valid ZIP / OOXML signature starts with 'PK' (0x50, 0x4B).
        expect(file.bytes.length, greaterThan(100));
        expect(file.bytes[0], 0x50);
        expect(file.bytes[1], 0x4B);

        final Excel workbook = Excel.decodeBytes(file.bytes);
        expect(
          workbook.tables.keys.toSet(),
          equals(<String>{
            'Overview',
            'Transactions',
            'Income Analysis',
            'Expense Analysis',
            'Goal Savings',
            'Expense Prediction',
            'Spending Anomalies',
          }),
        );

        final Sheet overview = workbook['Overview'];
        expect(
          overview.cell(CellIndex.indexByString('A1')).value.toString(),
          contains('Financial Overview'),
        );
        final Sheet txSheet = workbook['Transactions'];
        expect(txSheet.maxRows, greaterThan(5));
      },
    );

    test(
      'generates valid PDF document for full dataset and empty dataset',
      () async {
        final AnalyticsRepository fullRepo = AnalyticsRepository(
          dataSource: createDiskMockDataSource(),
        );
        final ReportExportService fullService = ReportExportService(
          repository: fullRepo,
          fileSaver: _InMemoryFileSaver(),
          clock: () => fixedClock,
        );

        final GeneratedReportFile fullPdf = await fullService.generateReport(
          ReportExportConfig(
            format: ReportExportFormat.pdf,
            periodType: PeriodType.month,
            referenceDateUtc: fixedClock,
            sections: ReportSection.all,
          ),
        );
        expect(fullPdf.fileName, endsWith('.pdf'));
        expect(fullPdf.mimeType, 'application/pdf');
        final String header = ascii.decode(fullPdf.bytes.sublist(0, 5));
        expect(header, '%PDF-');
        final String tail = ascii.decode(
          fullPdf.bytes.sublist(fullPdf.bytes.length - 16),
        );
        expect(tail, contains('%%EOF'));

        final ReportExportService emptyService = ReportExportService(
          repository: const AnalyticsRepository(dataSource: _EmptyDataSource()),
          fileSaver: _InMemoryFileSaver(),
          clock: () => fixedClock,
        );
        final GeneratedReportFile emptyPdf = await emptyService.generateReport(
          ReportExportConfig(
            format: ReportExportFormat.pdf,
            periodType: PeriodType.month,
            referenceDateUtc: fixedClock,
            sections: ReportSection.all,
          ),
        );
        expect(ascii.decode(emptyPdf.bytes.sublist(0, 5)), '%PDF-');
      },
    );

    test('reads real Drift AppDatabase, filters by account, and excludes transfers', () async {
      final AppDatabase db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final DriftTransactionRepository txRepo = DriftTransactionRepository(
        database: db,
      );
      final DriftAnalyticsDataSource driftSource = DriftAnalyticsDataSource(
        database: db,
      );

      final List<AccountModel> seededAccounts = await driftSource.getAccounts();
      expect(seededAccounts.length, greaterThanOrEqualTo(2));
      final AccountModel primaryAccount = seededAccounts[0];
      final AccountModel secondaryAccount = seededAccounts[1];

      final DateTime dec10 = DateTime.utc(2025, 12, 10, 8, 0);
      final DateTime dec12 = DateTime.utc(2025, 12, 12, 8, 0);
      final DateTime dec15 = DateTime.utc(2025, 12, 15, 8, 0);

      await txRepo.recordTransaction(
        TransactionRecord(
          id: 'tx_salary',
          accountId: primaryAccount.id,
          transactionType: TransactionDirection.credit,
          amountMinor: 25000000,
          currency: 'LKR',
          bankName: primaryAccount.name,
          description: 'Monthly Salary',
          category: TransactionCategory.bills,
          categoryId: 'salary',
          occurredAt: dec10,
          source: TransactionSource.manual,
          createdAt: dec10,
          updatedAt: dec10,
        ),
      );
      await txRepo.recordTransaction(
        TransactionRecord(
          id: 'tx_groceries',
          accountId: primaryAccount.id,
          transactionType: TransactionDirection.debit,
          amountMinor: 450000,
          currency: 'LKR',
          bankName: primaryAccount.name,
          description: 'Keells Super',
          category: TransactionCategory.groceries,
          categoryId: 'groceries',
          occurredAt: dec12,
          source: TransactionSource.manual,
          createdAt: dec12,
          updatedAt: dec12,
        ),
      );
      await txRepo.recordTransaction(
        TransactionRecord(
          id: 'tx_cash_lunch',
          accountId: secondaryAccount.id,
          transactionType: TransactionDirection.debit,
          amountMinor: 150000,
          currency: 'LKR',
          bankName: secondaryAccount.name,
          description: 'Cafe Lunch',
          category: TransactionCategory.dining,
          categoryId: 'dining',
          occurredAt: dec12,
          source: TransactionSource.manual,
          createdAt: dec12,
          updatedAt: dec12,
        ),
      );
      // Transfer should be ignored by Analytics reports.
      await txRepo.recordTransaction(
        TransactionRecord(
          id: 'tx_transfer',
          accountId: primaryAccount.id,
          transactionType: TransactionDirection.debit,
          amountMinor: 5000000,
          currency: 'LKR',
          bankName: primaryAccount.name,
          description: 'Transfer to Cash',
          category: TransactionCategory.bills,
          categoryId: 'transfers',
          occurredAt: dec15,
          source: TransactionSource.manual,
          createdAt: dec15,
          updatedAt: dec15,
        ),
      );

      final AnalyticsRepository repo = AnalyticsRepository(
        dataSource: driftSource,
      );
      final _InMemoryFileSaver saver = _InMemoryFileSaver();
      final ReportExportService service = ReportExportService(
        repository: repo,
        fileSaver: saver,
        clock: () => fixedClock,
      );

      final ({GeneratedReportFile file, SavedReportResult saved}) scopedExport =
          await service.generateAndSave(
            ReportExportConfig(
              format: ReportExportFormat.json,
              periodType: PeriodType.month,
              referenceDateUtc: fixedClock,
              accountId: primaryAccount.id,
              sections: const <ReportSection>{
                ReportSection.overview,
                ReportSection.transactions,
              },
            ),
          );

      expect(saver.savedReports.length, 1);

      final Map<String, Object?> payload = jsonDecode(
        utf8.decode(scopedExport.file.bytes),
      ) as Map<String, Object?>;
      final Map<String, Object?> sections =
          payload['sections']! as Map<String, Object?>;
      final Map<String, Object?> overview =
          sections['overview']! as Map<String, Object?>;
      final Map<String, Object?> totals =
          overview['windowTotals']! as Map<String, Object?>;

      expect(totals['incomeMinor'], 25000000);
      expect(totals['expensesMinor'], 450000);

      final Map<String, Object?> txSection =
          sections['transactions']! as Map<String, Object?>;
      expect(txSection['count'], 2);

      // Also ensure PDF (both bar & line chart preferences) and XLSX succeed
      // against the live Drift DB with real category colors loaded.
      final GeneratedReportFile pdfFile = await service.generateReport(
        ReportExportConfig(
          format: ReportExportFormat.pdf,
          periodType: PeriodType.month,
          referenceDateUtc: fixedClock,
          accountId: primaryAccount.id,
          chartPreference: ReportChartPreference.bar,
        ),
      );
      expect(pdfFile.bytes.length, greaterThan(500));
      expect(pdfFile.snapshot.colorHexForCategory('groceries'), '#95EE22');
      expect(pdfFile.snapshot.colorHexForCategory('dining'), '#E11D48');
      expect(pdfFile.snapshot.colorHexForCategory('bills'), '#2563EB');

      final GeneratedReportFile linePdfFile = await service.generateReport(
        ReportExportConfig(
          format: ReportExportFormat.pdf,
          periodType: PeriodType.month,
          referenceDateUtc: fixedClock,
          accountId: primaryAccount.id,
          chartPreference: ReportChartPreference.line,
        ),
      );
      expect(ascii.decode(linePdfFile.bytes.sublist(0, 5)), '%PDF-');

      final GeneratedReportFile xlsxFile = await service.generateReport(
        ReportExportConfig(
          format: ReportExportFormat.xlsx,
          periodType: PeriodType.month,
          referenceDateUtc: fixedClock,
          accountId: primaryAccount.id,
        ),
      );
      expect(xlsxFile.bytes[0], 0x50);
      expect(xlsxFile.bytes[1], 0x4B);
    });

    test('DriftAnalyticsDataSource.watchAccounts emits updates when accounts are added or deleted', () async {
      final AppDatabase db = AppDatabase(NativeDatabase.memory());
      final DriftAccountRepository accountRepo = DriftAccountRepository(
        database: db,
      );
      final DriftAnalyticsDataSource driftSource = DriftAnalyticsDataSource(
        database: db,
      );

      final List<List<AccountModel>> snapshots = <List<AccountModel>>[];
      final StreamSubscription<List<AccountModel>> sub = driftSource
          .watchAccounts()
          .listen(snapshots.add);

      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(snapshots, isNotEmpty);

      await accountRepo.addAccount(
        const Account(
          id: 'acc_hnb_live',
          name: 'HNB Priority',
          subtitle: 'Savings',
          color: Color(0xFFA3F01A),
          balanceMinor: 1000000,
          currency: Currency.lkr,
          type: AccountType.bank,
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(
        snapshots.last.any((AccountModel a) => a.id == 'acc_hnb_live'),
        isTrue,
      );

      await accountRepo.deleteAccount('acc_hnb_live');
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(
        snapshots.last.any((AccountModel a) => a.id == 'acc_hnb_live'),
        isFalse,
      );

      await sub.cancel();
      await db.close();
    });

    test('throws ArgumentError when no report sections are selected', () async {
      final ReportExportService service = ReportExportService(
        repository: const AnalyticsRepository(dataSource: _EmptyDataSource()),
        fileSaver: _InMemoryFileSaver(),
      );

      expect(
        () => service.generateReport(
          ReportExportConfig(
            format: ReportExportFormat.json,
            periodType: PeriodType.month,
            referenceDateUtc: fixedClock,
            sections: const <ReportSection>{},
          ),
        ),
        throwsArgumentError,
      );
    });
  });
}
