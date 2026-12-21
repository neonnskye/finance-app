import '../../domain/export/report_export_models.dart';
import 'report_file_saver_io.dart'
    if (dart.library.js_interop) 'report_file_saver_web.dart';

/// Platform abstraction for persisting and sharing generated report files.
///
/// Injectable in tests so export flows run purely in memory without touching
/// disk or native share dialogs.
abstract class ReportFileSaver {
  /// Saves [report] to device storage (or triggers a browser download on web).
  Future<SavedReportResult> saveReport(GeneratedReportFile report);

  /// Opens the platform share dialog (for example, WhatsApp, email, Drive)
  /// with [report] attached.
  Future<void> shareReport(
    GeneratedReportFile report, {
    String? subject,
    String? text,
  });
}

/// Returns the default platform-appropriate [ReportFileSaver].
ReportFileSaver createDefaultReportFileSaver() =>
    createPlatformReportFileSaver();
