import 'dart:io';

import 'package:file_saver/file_saver.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../domain/export/report_export_models.dart';
import 'report_file_saver.dart';

/// Mobile (Android and iOS) implementation of [ReportFileSaver].
///
/// - **Android:** Saves straight into the public **Downloads** root folder via
///   Android MediaStore so the file immediately appears in the phone's
///   **Files → Downloads** and **Recent** views. If MediaStore is unavailable
///   (for example, Android 9 without legacy storage permission), opens
///   Android's system Save-to-Files picker (`saveAs`).
/// - **iOS:** Opens the native **Save to Files** picker (`saveAs`), falling
///   back to app Documents visible in the Files app (`saveFile`).
/// - **Share:** Writes a temporary copy and invokes the native OS share menu.
class IoReportFileSaver implements ReportFileSaver {
  /// Creates an [IoReportFileSaver].
  const IoReportFileSaver();

  @override
  Future<SavedReportResult> saveReport(GeneratedReportFile report) async {
    final String baseName = _stripExtension(report.fileName);
    final MimeType mime = _mimeTypeFor(report.format);

    if (Platform.isAndroid) {
      return _saveOnAndroid(report, baseName, mime);
    }
    if (Platform.isIOS) {
      return _saveOnIos(report, baseName, mime);
    }
    throw UnsupportedError(
      'Report saving is only supported on Android, iOS, and Web.',
    );
  }

  Future<SavedReportResult> _saveOnAndroid(
    GeneratedReportFile report,
    String baseName,
    MimeType mime,
  ) async {
    try {
      // Save directly into the public Download/ root (no hidden subfolder) so
      // it immediately appears at the top of Android's Files -> Downloads.
      final String? savedUri = await FileSaver.instance.saveToDownloads(
        name: baseName,
        bytes: report.bytes,
        fileExtension: report.format.extension,
        mimeType: mime,
      );
      if (savedUri != null && savedUri.isNotEmpty) {
        return SavedReportResult(
          fileName: report.fileName,
          locationLabel: 'Downloads/${report.fileName}',
          byteLength: report.bytes.length,
          format: report.format,
          filePath: savedUri,
        );
      }
    } catch (_) {
      // Fall through to Android's native Save-to-Files picker so the file is
      // never hidden inside app-private Android/data storage.
    }

    final String? pickedPath = await FileSaver.instance.saveAs(
      name: baseName,
      bytes: report.bytes,
      fileExtension: report.format.extension,
      mimeType: mime,
    );
    if (pickedPath == null || pickedPath.isEmpty) {
      throw StateError('Download cancelled by user.');
    }
    return SavedReportResult(
      fileName: report.fileName,
      locationLabel: 'Saved to Files (${report.fileName})',
      byteLength: report.bytes.length,
      format: report.format,
      filePath: pickedPath,
    );
  }

  Future<SavedReportResult> _saveOnIos(
    GeneratedReportFile report,
    String baseName,
    MimeType mime,
  ) async {
    try {
      final String? pickedPath = await FileSaver.instance.saveAs(
        name: baseName,
        bytes: report.bytes,
        fileExtension: report.format.extension,
        mimeType: mime,
      );
      if (pickedPath != null && pickedPath.isNotEmpty) {
        return SavedReportResult(
          fileName: report.fileName,
          locationLabel: 'Saved to Files (${report.fileName})',
          byteLength: report.bytes.length,
          format: report.format,
          filePath: pickedPath,
        );
      }
    } catch (_) {
      // Fall back to Files-visible app Documents directory.
    }

    final String savedPath = await FileSaver.instance.saveFile(
      name: baseName,
      bytes: report.bytes,
      fileExtension: report.format.extension,
      mimeType: mime,
    );
    return SavedReportResult(
      fileName: report.fileName,
      locationLabel: 'Saved to Files (On My iPhone)',
      byteLength: report.bytes.length,
      format: report.format,
      filePath: savedPath,
    );
  }

  @override
  Future<void> shareReport(
    GeneratedReportFile report, {
    String? subject,
    String? text,
  }) async {
    final Directory tempDir = await getTemporaryDirectory();
    final File tempFile = File(
      '${tempDir.path}${Platform.pathSeparator}${report.fileName}',
    );
    await tempFile.writeAsBytes(report.bytes, flush: true);

    await SharePlus.instance.share(
      ShareParams(
        files: <XFile>[
          XFile(
            tempFile.path,
            mimeType: report.mimeType,
            name: report.fileName,
          ),
        ],
        fileNameOverrides: <String>[report.fileName],
        subject: subject ?? 'FinPulse Financial Analytics Report',
        text: text ?? 'FinPulse Analytics Report (${report.fileName})',
      ),
    );
  }

  static MimeType _mimeTypeFor(ReportExportFormat format) {
    return switch (format) {
      ReportExportFormat.pdf => MimeType.pdf,
      ReportExportFormat.xlsx => MimeType.microsoftExcel,
      ReportExportFormat.json => MimeType.json,
    };
  }

  static String _stripExtension(String fileName) {
    final int dotIndex = fileName.lastIndexOf('.');
    return dotIndex > 0 ? fileName.substring(0, dotIndex) : fileName;
  }
}

/// Platform factory resolved by conditional import on mobile targets.
ReportFileSaver createPlatformReportFileSaver() => const IoReportFileSaver();
