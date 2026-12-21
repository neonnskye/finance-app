import 'dart:async';
import 'dart:js_interop';

import 'package:share_plus/share_plus.dart';
import 'package:web/web.dart' as web;

import '../../domain/export/report_export_models.dart';
import 'report_file_saver.dart';

/// Web implementation of [ReportFileSaver].
///
/// - [saveReport] creates a typed browser `Blob` and clicks a hidden
///   `<a download>` link with a delayed `URL.revokeObjectURL` cleanup so
///   Chrome/Edge/Firefox/Safari reliably display the native browser download
///   progress and save straight to the device's Downloads folder.
/// - [shareReport] opens the mobile browser's native Web Share menu (or falls
///   back to downloading on desktop browsers).
class WebReportFileSaver implements ReportFileSaver {
  /// Creates a [WebReportFileSaver].
  const WebReportFileSaver();

  @override
  Future<SavedReportResult> saveReport(GeneratedReportFile report) async {
    final web.Blob blob = web.Blob(
      <JSUint8Array>[report.bytes.toJS].toJS,
      web.BlobPropertyBag(type: report.mimeType),
    );
    final String objectUrl = web.URL.createObjectURL(blob);

    final web.HTMLAnchorElement anchor =
        web.document.createElement('a') as web.HTMLAnchorElement
          ..href = objectUrl
          ..download = report.fileName
          ..style.display = 'none';

    web.document.body?.append(anchor);
    anchor.click();
    anchor.remove();

    // Keep the Blob URL alive long enough for the browser download manager to
    // finish reading the bytes before releasing memory.
    unawaited(
      Future<void>.delayed(const Duration(seconds: 15), () {
        web.URL.revokeObjectURL(objectUrl);
      }),
    );

    return SavedReportResult(
      fileName: report.fileName,
      locationLabel: 'Downloads/${report.fileName}',
      byteLength: report.bytes.length,
      format: report.format,
    );
  }

  @override
  Future<void> shareReport(
    GeneratedReportFile report, {
    String? subject,
    String? text,
  }) async {
    await SharePlus.instance.share(
      ShareParams(
        files: <XFile>[
          XFile.fromData(
            report.bytes,
            mimeType: report.mimeType,
            name: report.fileName,
          ),
        ],
        fileNameOverrides: <String>[report.fileName],
        subject: subject ?? 'FinPulse Financial Analytics Report',
        text: text ?? 'FinPulse Analytics Report (${report.fileName})',
        downloadFallbackEnabled: true,
      ),
    );
  }
}

/// Platform factory resolved by conditional import on Flutter Web targets.
ReportFileSaver createPlatformReportFileSaver() => const WebReportFileSaver();
