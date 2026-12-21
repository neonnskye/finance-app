import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:finance_app/features/analytics/data/export/report_file_saver.dart';
import 'package:finance_app/features/analytics/data/models/account_model.dart';
import 'package:finance_app/features/analytics/data/models/category_model.dart';
import 'package:finance_app/features/analytics/data/models/expense_entry.dart';
import 'package:finance_app/features/analytics/data/models/goal_model.dart';
import 'package:finance_app/features/analytics/data/models/income_entry.dart';
import 'package:finance_app/features/analytics/data/repositories/analytics_repository.dart';
import 'package:finance_app/features/analytics/data/sources/analytics_data_source.dart';
import 'package:finance_app/features/analytics/domain/export/report_export_models.dart';
import 'package:finance_app/features/analytics/domain/period.dart';
import 'package:finance_app/features/analytics/ui/providers/analytics_provider.dart';
import 'package:finance_app/features/analytics/ui/views/analytics_dashboard_screen.dart';
import 'package:finance_app/features/analytics/ui/views/export_reports_screen.dart';
import 'package:finance_app/ui/core/theme/app_theme.dart';

import 'helpers/mock_disk_loader.dart';

class _FakeReportFileSaver implements ReportFileSaver {
  final List<GeneratedReportFile> saved = <GeneratedReportFile>[];
  final List<GeneratedReportFile> shared = <GeneratedReportFile>[];

  @override
  Future<SavedReportResult> saveReport(GeneratedReportFile report) async {
    saved.add(report);
    return SavedReportResult(
      fileName: report.fileName,
      locationLabel: 'Downloads/${report.fileName}',
      byteLength: report.bytes.length,
      format: report.format,
      filePath: '/Downloads/${report.fileName}',
    );
  }

  @override
  Future<void> shareReport(
    GeneratedReportFile report, {
    String? subject,
    String? text,
  }) async {
    shared.add(report);
  }
}

class _LiveAccountsDataSource implements AnalyticsDataSource {
  _LiveAccountsDataSource(List<AccountModel> initial)
    : _accounts = List<AccountModel>.from(initial);

  List<AccountModel> _accounts;
  final StreamController<List<AccountModel>> _controller =
      StreamController<List<AccountModel>>.broadcast();

  Stream<List<AccountModel>> get stream => _controller.stream;

  void updateAccounts(List<AccountModel> updated) {
    _accounts = List<AccountModel>.from(updated);
    _controller.add(List<AccountModel>.unmodifiable(_accounts));
  }

  Future<void> dispose() => _controller.close();

  @override
  Future<List<AccountModel>> getAccounts() async =>
      List<AccountModel>.unmodifiable(_accounts);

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

Widget _wrapApp(Widget home) {
  return MaterialApp(
    theme: buildAppTheme(
      colorScheme: fallbackColorScheme(brightness: Brightness.dark),
    ),
    home: home,
  );
}

void main() {
  final DateTime fixedClock = DateTime.utc(2025, 12, 28, 6, 30);

  testWidgets(
    'ExportReportsScreen shows Weekly/Monthly/Yearly tabs with 6-item period picker, updates modules, downloads and shares',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final AnalyticsRepository repository = AnalyticsRepository(
        dataSource: createDiskMockDataSource(),
      );
      final AnalyticsProvider provider = AnalyticsProvider(
        repository: repository,
        initialReferenceUtc: fixedClock,
      );
      addTearDown(provider.dispose);
      await provider.load();

      final _FakeReportFileSaver fakeSaver = _FakeReportFileSaver();

      await tester.pumpWidget(
        _wrapApp(
          ExportReportsScreen(
            provider: provider,
            fileSaver: fakeSaver,
            clock: () => fixedClock,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Export Reports'), findsOneWidget);
      expect(find.text('Weekly'), findsOneWidget);
      expect(find.text('Monthly'), findsOneWidget);
      expect(find.text('Yearly'), findsOneWidget);
      expect(find.text('December 2025'), findsOneWidget);

      // Open Monthly Time Period picker -> lists exactly 6 months (Jul..Dec 2025).
      await tester.tap(find.text('Time Period'));
      await tester.pumpAndSettle();
      expect(find.text('Select Month'), findsOneWidget);
      expect(find.text('November 2025'), findsOneWidget);
      expect(find.text('July 2025'), findsOneWidget);
      expect(find.text('June 2025'), findsNothing);

      await tester.tap(find.text('November 2025'));
      await tester.pumpAndSettle();
      expect(find.text('November 2025'), findsOneWidget);

      // Switch to Yearly -> picker lists 6 years (2020..2025).
      await tester.tap(find.text('Yearly'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Time Period'));
      await tester.pumpAndSettle();
      expect(find.text('Select Year'), findsOneWidget);
      expect(find.text('2020'), findsOneWidget);
      expect(find.text('2019'), findsNothing);

      await tester.tap(find.text('2024'));
      await tester.pumpAndSettle();
      expect(find.text('2024'), findsOneWidget);

      // Select modules screen flow.
      await tester.tap(find.text('Select Analysis to Export'));
      await tester.pumpAndSettle();

      expect(find.text('Select Modules'), findsOneWidget);
      expect(find.text('7 of 7 modules selected'), findsOneWidget);

      await tester.tap(find.text('Goal Savings Analysis'));
      await tester.pumpAndSettle();
      expect(find.text('6 of 7 modules selected'), findsOneWidget);

      await tester.tap(find.text('Confirm Selection'));
      await tester.pumpAndSettle();
      expect(find.text('6 of 7 modules selected'), findsOneWidget);

      // Switch to Weekly, XLSX, and download.
      await tester.tap(find.text('Weekly'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Excel (.XLSX)'));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Generate & Download Report'),
        200,
      );
      await tester.tap(find.text('Generate & Download Report'));
      await tester.pumpAndSettle();

      expect(fakeSaver.saved.length, 1);
      expect(fakeSaver.saved.single.format, ReportExportFormat.xlsx);
      expect(fakeSaver.saved.single.snapshot.periodType, PeriodType.week);
      expect(fakeSaver.saved.single.snapshot.periodSeries.length, 6);
      expect(find.textContaining('Downloaded ('), findsOneWidget);

      // Switch to JSON and trigger Share.
      await tester.scrollUntilVisible(find.text('JSON Data'), -200);
      await tester.tap(find.text('JSON Data'));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(find.text('Share Report'), 200);
      await tester.tap(find.text('Share Report'));
      await tester.pumpAndSettle();

      expect(fakeSaver.shared.length, 1);
      expect(fakeSaver.shared.single.format, ReportExportFormat.json);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'ExportReportsScreen live-syncs accounts when accounts are added or removed',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final _LiveAccountsDataSource liveSource = _LiveAccountsDataSource(
        const <AccountModel>[
          AccountModel(id: 'acc_boc', name: 'BOC', type: 'bank'),
        ],
      );
      addTearDown(liveSource.dispose);

      await tester.pumpWidget(
        _wrapApp(
          ExportReportsScreen(
            repository: AnalyticsRepository(dataSource: liveSource),
            accountsStream: liveSource.stream,
            fileSaver: _FakeReportFileSaver(),
            clock: () => fixedClock,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Add a new bank account dynamically.
      liveSource.updateAccounts(const <AccountModel>[
        AccountModel(id: 'acc_boc', name: 'BOC', type: 'bank'),
        AccountModel(id: 'acc_hnb', name: 'HNB Priority', type: 'bank'),
      ]);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Accounts'));
      await tester.pumpAndSettle();
      expect(find.text('HNB Priority'), findsOneWidget);

      await tester.tap(find.text('HNB Priority'));
      await tester.pumpAndSettle();
      expect(find.text('HNB Priority'), findsOneWidget);

      // Remove HNB Priority; selection should automatically reset to All Accounts.
      liveSource.updateAccounts(const <AccountModel>[
        AccountModel(id: 'acc_boc', name: 'BOC', type: 'bank'),
      ]);
      await tester.pumpAndSettle();

      expect(find.text('HNB Priority'), findsNothing);
      expect(find.text('All Accounts'), findsOneWidget);
    },
  );

  testWidgets('AnalyticsDashboardScreen navigates to ExportReportsScreen', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final AnalyticsRepository repository = AnalyticsRepository(
      dataSource: createDiskMockDataSource(),
    );
    final AnalyticsProvider provider = AnalyticsProvider(
      repository: repository,
      initialReferenceUtc: fixedClock,
    );
    addTearDown(provider.dispose);
    await provider.load();

    await tester.pumpWidget(
      _wrapApp(AnalyticsDashboardScreen(provider: provider)),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text('Export Reports'), 250);
    await tester.tap(find.text('Export Reports'));
    await tester.pumpAndSettle();

    expect(find.byType(ExportReportsScreen), findsOneWidget);
    expect(find.text('Generate & Download Report'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
