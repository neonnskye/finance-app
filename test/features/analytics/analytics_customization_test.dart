import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:finance_app/data/database/app_database.dart';
import 'package:finance_app/features/analytics/data/export/report_export_service.dart';
import 'package:finance_app/features/analytics/data/export/report_file_saver.dart';
import 'package:finance_app/features/analytics/data/preferences/analytics_preferences_repository.dart';
import 'package:finance_app/features/analytics/data/repositories/analytics_repository.dart';
import 'package:finance_app/features/analytics/data/sources/drift_analytics_data_source.dart';
import 'package:finance_app/features/analytics/domain/export/report_export_models.dart';
import 'package:finance_app/features/analytics/domain/models/analytics_preferences.dart';
import 'package:finance_app/features/analytics/domain/period.dart';
import 'package:finance_app/features/analytics/ui/providers/analytics_preferences_controller.dart';
import 'package:finance_app/features/analytics/ui/providers/analytics_provider.dart';
import 'package:finance_app/features/analytics/ui/views/analytics_customization_screen.dart';
import 'package:finance_app/features/analytics/ui/views/analytics_dashboard_screen.dart';
import 'package:finance_app/features/analytics/ui/views/dashboard_layout_screen.dart';
import 'package:finance_app/features/analytics/ui/views/export_reports_screen.dart';

import 'helpers/mock_disk_loader.dart';

class _CapturingReportFileSaver implements ReportFileSaver {
  GeneratedReportFile? lastSavedFile;

  @override
  Future<SavedReportResult> saveReport(GeneratedReportFile file) async {
    lastSavedFile = file;
    return SavedReportResult(
      fileName: file.fileName,
      locationLabel: 'Downloads/${file.fileName}',
      byteLength: file.bytes.length,
      format: file.format,
      filePath: 'Downloads/${file.fileName}',
    );
  }

  @override
  Future<void> shareReport(
    GeneratedReportFile file, {
    String? subject,
    String? text,
  }) async {
    lastSavedFile = file;
  }
}

void main() {
  final RegExp uuidV4Regex = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
  );

  group('DriftAnalyticsPreferencesRepository (Central AppDatabase)', () {
    late AppDatabase database;
    late DriftAnalyticsPreferencesRepository repository;
    DateTime nowUtc = DateTime.utc(2026, 12, 21, 10, 0, 0);

    setUp(() {
      nowUtc = DateTime.utc(2026, 12, 21, 10, 0, 0);
      database = AppDatabase(NativeDatabase.memory(), false);
      repository = DriftAnalyticsPreferencesRepository(
        database: database,
        clock: () => nowUtc,
      );
    });

    tearDown(() async {
      await database.close();
    });

    test(
      'seeds default preferences with UUID v4 PK and UTC timestamps',
      () async {
        final AnalyticsPreferences loaded = await repository.loadPreferences();

        expect(uuidV4Regex.hasMatch(loaded.id), isTrue);
        expect(loaded.mainChartStyle, AnalyticsChartStyle.bar);
        expect(loaded.defaultPeriod, PeriodType.month);
        expect(loaded.subOverallChartStyle, AnalyticsChartStyle.line);
        expect(loaded.subCategoryChartStyle, AnalyticsChartStyle.bar);
        expect(loaded.visibleWidgets, DashboardWidgetId.defaultOrder);
        expect(loaded.createdAtUtc.isUtc, isTrue);
        expect(loaded.updatedAtUtc.isUtc, isTrue);
        expect(loaded.createdAtUtc, DateTime.utc(2026, 12, 21, 10, 0, 0));

        // Calling loadPreferences again returns the same persisted UUID row.
        final AnalyticsPreferences reloaded = await repository
            .loadPreferences();
        expect(reloaded.id, loaded.id);
      },
    );

    test(
      'persists and reloads updated chart styles, period, and layout',
      () async {
        final AnalyticsPreferences initial = await repository.loadPreferences();

        nowUtc = DateTime.utc(2026, 12, 21, 11, 30, 0);
        final AnalyticsPreferences modified = initial.copyWith(
          mainChartStyle: AnalyticsChartStyle.dotPlot,
          defaultPeriod: PeriodType.week,
          subOverallChartStyle: AnalyticsChartStyle.bar,
          subCategoryChartStyle: AnalyticsChartStyle.dotPlot,
          visibleWidgets: const <DashboardWidgetId>[
            DashboardWidgetId.cashflowTrend,
            DashboardWidgetId.expensesGraph,
            DashboardWidgetId.predictionGraph,
            DashboardWidgetId.anomalyGraph,
          ],
        );

        final AnalyticsPreferences saved = await repository.savePreferences(
          modified,
        );
        expect(saved.id, initial.id);
        expect(saved.createdAtUtc, initial.createdAtUtc);
        expect(saved.updatedAtUtc, DateTime.utc(2026, 12, 21, 11, 30, 0));

        final AnalyticsPreferences reloaded = await repository
            .loadPreferences();
        expect(reloaded.id, initial.id);
        expect(reloaded.mainChartStyle, AnalyticsChartStyle.dotPlot);
        expect(reloaded.defaultPeriod, PeriodType.week);
        expect(reloaded.subOverallChartStyle, AnalyticsChartStyle.bar);
        expect(reloaded.subCategoryChartStyle, AnalyticsChartStyle.dotPlot);
        expect(reloaded.visibleWidgets, const <DashboardWidgetId>[
          DashboardWidgetId.cashflowTrend,
          DashboardWidgetId.expensesGraph,
          DashboardWidgetId.predictionGraph,
          DashboardWidgetId.anomalyGraph,
        ]);
      },
    );

    test(
      'resetPreferences restores defaults while preserving UUID PK',
      () async {
        final AnalyticsPreferences initial = await repository.loadPreferences();
        await repository.savePreferences(
          initial.copyWith(
            mainChartStyle: AnalyticsChartStyle.line,
            defaultPeriod: PeriodType.year,
            visibleWidgets: const <DashboardWidgetId>[
              DashboardWidgetId.incomeGraph,
              DashboardWidgetId.expensesGraph,
            ],
          ),
        );

        nowUtc = DateTime.utc(2026, 12, 21, 12, 0, 0);
        final AnalyticsPreferences reset = await repository.resetPreferences();

        expect(reset.id, initial.id);
        expect(reset.mainChartStyle, AnalyticsChartStyle.bar);
        expect(reset.defaultPeriod, PeriodType.month);
        expect(reset.subOverallChartStyle, AnalyticsChartStyle.line);
        expect(reset.subCategoryChartStyle, AnalyticsChartStyle.bar);
        expect(reset.visibleWidgets, DashboardWidgetId.defaultOrder);
        expect(reset.updatedAtUtc, DateTime.utc(2026, 12, 21, 12, 0, 0));
      },
    );
    test(
      'AnalyticsProvider resolves user-chosen category colors from AppDatabase',
      () async {
        final AppDatabase seededDb = AppDatabase(NativeDatabase.memory(), true);
        addTearDown(seededDb.close);

        final AnalyticsProvider provider = AnalyticsProvider(
          repository: AnalyticsRepository(
            dataSource: DriftAnalyticsDataSource(database: seededDb),
          ),
          clock: () => DateTime.utc(2026, 12, 21),
        );
        addTearDown(provider.dispose);
        await provider.load();

        expect(provider.categoryColorFor('groceries'), const Color(0xFF95EE22));
        expect(provider.categoryColorFor('dining'), const Color(0xFFE11D48));
        expect(provider.categoryColorFor('bills'), const Color(0xFF2563EB));
        expect(provider.categoryColorFor('shopping'), const Color(0xFF22C55E));
      },
    );

    test('AnalyticsProvider dynamically resolves primary account currency from AppDatabase', () async {
      final AppDatabase customDb = AppDatabase(NativeDatabase.memory(), false);
      addTearDown(customDb.close);

      await customDb
          .into(customDb.accountEntries)
          .insert(
            AccountEntriesCompanion.insert(
              id: 'acc_eur_primary',
              name: 'Euro Main',
              color: 0xFF2563EB,
              balance: 5000.0,
              currency: 'eur',
              type: 'bank',
              isPrimary: const Value(true),
              createdAt: DateTime.utc(2026, 1, 1).millisecondsSinceEpoch,
            ),
          );

      final AnalyticsProvider provider = AnalyticsProvider(
        repository: AnalyticsRepository(
          dataSource: DriftAnalyticsDataSource(database: customDb),
        ),
        clock: () => DateTime.utc(2026, 12, 21),
      );
      addTearDown(provider.dispose);
      await provider.load();

      expect(provider.currencyCode, 'EUR');
    });
  });

  group('PDF Report Export Chart Style Sync', () {
    final DateTime anchorUtc = DateTime.utc(2026, 12, 20);
    late AnalyticsRepository repository;
    late ReportExportService exportService;

    setUp(() {
      repository = AnalyticsRepository(dataSource: createDiskMockDataSource());
      exportService = ReportExportService(
        repository: repository,
        clock: () => anchorUtc,
      );
    });

    test(
      'generates valid PDF for bar, line, and donut chart preferences',
      () async {
        for (final AnalyticsChartStyle style in AnalyticsChartStyle.values) {
          final ReportExportConfig config = ReportExportConfig(
            format: ReportExportFormat.pdf,
            periodType: PeriodType.month,
            referenceDateUtc: anchorUtc,
            chartPreference: style.toReportChartPreference(),
            subChartPreference: style.toReportChartPreference(),
          );
          final GeneratedReportFile generated = await exportService
              .generateReport(config);

          expect(generated.bytes.length, greaterThan(1000));
          expect(utf8.decode(generated.bytes.take(5).toList()), '%PDF-');
          expect(
            generated.snapshot.chartPreference,
            style.toReportChartPreference(),
          );
          expect(
            generated.snapshot.effectiveSubChartPreference,
            style.toReportChartPreference(),
          );
        }
      },
    );
  });

  group('Analytics Customization Widget Flows', () {
    final DateTime anchorUtc = DateTime.utc(2025, 11, 20);

    testWidgets(
      'customizes chart style, period, and dashboard layout end-to-end',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final AnalyticsRepository repo = AnalyticsRepository(
          dataSource: createDiskMockDataSource(),
        );
        final AnalyticsProvider provider = AnalyticsProvider(
          repository: repo,
          initialPeriod: PeriodType.month,
          clock: () => anchorUtc,
        );
        await provider.load();

        final AnalyticsPreferencesController prefsController =
            AnalyticsPreferencesController(
              repository: InMemoryAnalyticsPreferencesRepository(),
            );
        await prefsController.load();

        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData.dark(),
            home: AnalyticsDashboardScreen(
              provider: provider,
              preferencesController: prefsController,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Initially displays BarChart and Goal Savings row.
        expect(find.text('Goal Savings'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.byType(BarChart),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.byType(BarChart), findsOneWidget);

        // Scroll back to top and open Analytics Customization from the tune button.
        await tester.drag(find.byType(Scrollable).first, const Offset(0, 400));
        await tester.pumpAndSettle();
        await tester.tap(find.byIcon(Icons.tune_rounded));
        await tester.pumpAndSettle();
        expect(find.byType(AnalyticsCustomizationScreen), findsOneWidget);

        // Switch Main Dashboard chart style to Dot Plot.
        await tester.tap(find.text('Dot Plot').first);
        await tester.pumpAndSettle();

        // Switch Default Period to Weekly.
        await tester.tap(find.text('Weekly'));
        await tester.pumpAndSettle();

        // Open Dashboard Layout screen and pin Income Trend graph.
        await tester.tap(find.text('Dashboard Layout'));
        await tester.pumpAndSettle();
        expect(find.byType(DashboardLayoutScreen), findsOneWidget);

        // Default has 1 pinned graph (Income vs Expenses) and 5 available to add.
        expect(
          find.byIcon(Icons.remove_circle_outline_rounded),
          findsOneWidget,
        );
        expect(find.text('+ Add'), findsNWidgets(5));
        await tester.tap(find.text('+ Add').first);
        await tester.pumpAndSettle();
        expect(
          find.byIcon(Icons.remove_circle_outline_rounded),
          findsNWidgets(2),
        );

        // Apply layout and return to Analytics Customization.
        await tester.tap(find.text('Apply Layout'));
        await tester.pumpAndSettle();
        expect(find.byType(AnalyticsCustomizationScreen), findsOneWidget);

        // Scroll to Save Preferences button and tap it.
        await tester.scrollUntilVisible(
          find.text('Save Preferences'),
          300,
          scrollable: find
              .descendant(
                of: find.byType(AnalyticsCustomizationScreen),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        await tester.tap(find.text('Save Preferences'));
        await tester.pumpAndSettle();

        // Back on AnalyticsDashboardScreen: navigation rows stay visible and
        // both Cashflow Trend + pinned Income Trend graph render in Donut Ring!
        expect(find.byType(AnalyticsDashboardScreen), findsOneWidget);
        expect(
          prefsController.preferences.mainChartStyle,
          AnalyticsChartStyle.dotPlot,
        );
        expect(prefsController.preferences.defaultPeriod, PeriodType.week);
        expect(prefsController.preferences.visibleWidgets, const [
          DashboardWidgetId.cashflowTrend,
          DashboardWidgetId.incomeGraph,
        ]);
        expect(provider.selectedPeriod, PeriodType.week);
        // Breakdown & Insights navigation rows ALWAYS remain available.
        expect(find.text('Goal Savings'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('INCOME TREND'),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('INCOME TREND'), findsOneWidget);
        expect(find.byType(ScatterChart), findsAtLeastNWidgets(1));
        await tester.scrollUntilVisible(
          find.text('Export Reports'),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Expenses prediction'), findsOneWidget);
        expect(find.text('Anomaly Detection'), findsOneWidget);
        expect(find.text('Export Reports'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('DashboardLayoutScreen Reset restores default pinned graph', (
      WidgetTester tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      List<DashboardWidgetId>? result;

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: Builder(
            builder: (BuildContext context) {
              return Scaffold(
                body: Center(
                  child: FilledButton(
                    onPressed: () async {
                      result = await Navigator.of(context)
                          .push<List<DashboardWidgetId>>(
                            MaterialPageRoute<List<DashboardWidgetId>>(
                              builder: (BuildContext _) =>
                                  const DashboardLayoutScreen(
                                    initialVisibleWidgets: <DashboardWidgetId>[
                                      DashboardWidgetId.incomeGraph,
                                      DashboardWidgetId.expensesGraph,
                                      DashboardWidgetId.predictionGraph,
                                    ],
                                  ),
                            ),
                          );
                    },
                    child: const Text('Open Layout'),
                  ),
                ),
              );
            },
          ),
        ),
      );

      await tester.tap(find.text('Open Layout'));
      await tester.pumpAndSettle();
      expect(
        find.byIcon(Icons.remove_circle_outline_rounded),
        findsNWidgets(3),
      );

      await tester.tap(find.text('Reset'));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.remove_circle_outline_rounded), findsOneWidget);

      await tester.tap(find.text('Apply Layout'));
      await tester.pumpAndSettle();
      expect(result, DashboardWidgetId.defaultOrder);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'ExportReportsScreen applies saved chart preferences to exported PDF',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final AnalyticsRepository repo = AnalyticsRepository(
          dataSource: createDiskMockDataSource(),
        );
        final _CapturingReportFileSaver saver = _CapturingReportFileSaver();
        final AnalyticsPreferencesController prefsController =
            AnalyticsPreferencesController(
              repository: InMemoryAnalyticsPreferencesRepository(),
            );
        await prefsController.load();
        await prefsController.save(
          prefsController.preferences.copyWith(
            mainChartStyle: AnalyticsChartStyle.dotPlot,
            subOverallChartStyle: AnalyticsChartStyle.line,
          ),
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData.dark(),
            home: ExportReportsScreen(
              repository: repo,
              fileSaver: saver,
              preferencesController: prefsController,
              clock: () => anchorUtc,
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.text('Generate & Download Report'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.text('Generate & Download Report'));
        await tester.pumpAndSettle();

        expect(saver.lastSavedFile, isNotNull);
        expect(
          saver.lastSavedFile!.snapshot.chartPreference,
          ReportChartPreference.dotPlot,
        );
        expect(
          saver.lastSavedFile!.snapshot.effectiveSubChartPreference,
          ReportChartPreference.line,
        );
        expect(
          utf8.decode(saver.lastSavedFile!.bytes.take(5).toList()),
          '%PDF-',
        );
        expect(tester.takeException(), isNull);
      },
    );
  });
}
