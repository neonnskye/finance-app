import 'dart:typed_data';

import '../../domain/export/analytics_report_builder.dart';
import '../../domain/export/json_report_generator.dart';
import '../../domain/export/pdf_report_generator.dart';
import '../../domain/export/report_export_models.dart';
import '../../domain/export/xlsx_report_generator.dart';
import '../repositories/analytics_repository.dart';
import 'report_file_saver.dart';

/// Coordinates end-to-end Analytics report generation, saving, and sharing
/// across PDF, XLSX, and JSON formats.
class ReportExportService {
  /// Creates a [ReportExportService].
  ReportExportService({
    required AnalyticsRepository repository,
    ReportFileSaver? fileSaver,
    AnalyticsReportBuilder? reportBuilder,
    this._pdfGenerator = const PdfReportGenerator(),
    this._xlsxGenerator = const XlsxReportGenerator(),
    this._jsonGenerator = const JsonReportGenerator(),
    DateTime Function()? clock,
  }) : _reportBuilder =
           reportBuilder ??
           AnalyticsReportBuilder(repository: repository, clock: clock),
       _fileSaver = fileSaver ?? createDefaultReportFileSaver();

  final AnalyticsReportBuilder _reportBuilder;
  final ReportFileSaver _fileSaver;
  final PdfReportGenerator _pdfGenerator;
  final XlsxReportGenerator _xlsxGenerator;
  final JsonReportGenerator _jsonGenerator;

  /// Builds an [AnalyticsReportSnapshot] without encoding file bytes.
  Future<AnalyticsReportSnapshot> buildSnapshot(ReportExportConfig config) {
    return _reportBuilder.build(config);
  }

  /// Generates in-memory bytes for the requested format in [config].
  ///
  /// Throws [ArgumentError] if [config.sections] is empty.
  Future<GeneratedReportFile> generateReport(ReportExportConfig config) async {
    if (config.sections.isEmpty) {
      throw ArgumentError('Select at least one report section to export.');
    }

    final AnalyticsReportSnapshot snapshot = await _reportBuilder.build(config);
    final Uint8List bytes = switch (config.format) {
      ReportExportFormat.pdf => await _pdfGenerator.generate(snapshot),
      ReportExportFormat.xlsx => _xlsxGenerator.generate(snapshot),
      ReportExportFormat.json => _jsonGenerator.generate(snapshot),
    };

    return GeneratedReportFile(
      fileName: AnalyticsReportBuilder.buildFileName(snapshot, config.format),
      mimeType: config.format.mimeType,
      format: config.format,
      bytes: bytes,
      snapshot: snapshot,
    );
  }

  /// Generates and saves the report to device storage (or triggers a web
  /// download).
  Future<({GeneratedReportFile file, SavedReportResult saved})> generateAndSave(
    ReportExportConfig config,
  ) async {
    final GeneratedReportFile file = await generateReport(config);
    final SavedReportResult saved = await _fileSaver.saveReport(file);

    return (file: file, saved: saved);
  }

  /// Generates and opens the OS native share sheet for the report.
  Future<GeneratedReportFile> generateAndShare(
    ReportExportConfig config,
  ) async {
    final GeneratedReportFile file = await generateReport(config);
    await _fileSaver.shareReport(
      file,
      subject: 'FinPulse Analytics Report - ${file.snapshot.periodLabel}',
      text:
          'FinPulse Financial Analytics (${file.snapshot.accountLabel} · ${file.snapshot.windowRangeLabel})',
    );
    return file;
  }

  /// Shares an already generated [file] without regenerating bytes.
  Future<void> shareExisting(GeneratedReportFile file) {
    return _fileSaver.shareReport(
      file,
      subject: 'FinPulse Analytics Report - ${file.snapshot.periodLabel}',
      text:
          'FinPulse Financial Analytics (${file.snapshot.accountLabel} · ${file.snapshot.windowRangeLabel})',
    );
  }
}
