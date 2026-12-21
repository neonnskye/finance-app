import 'dart:io';

import 'package:file_saver/file_saver.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../domain/export/report_export_models.dart';
import 'report_file_saver.dart';

/// Native (Android, iOS, Windows, macOS, Linux) implementation of
/// [ReportFileSaver].
///
/// - **Android:** Saves straight into the public **Downloads** root folder via
///   Android MediaStore so the file immediately appears in the phone's
///   **Files → Downloads** and **Recent** views. If MediaStore is unavailable
///   (for example, Android 9 without legacy storage permission), opens
///   Android's system Save-to-Files picker (`saveAs`).
/// - **iOS:** Opens the native **Save to Files** picker (`saveAs`), falling
///   back to app Documents visible in the Files app (`saveFile`).
/// - **Desktop (Windows/macOS/Linux):** Writes directly into the user's
///   **Downloads** root folder with collision-safe naming.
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
    return _saveOnDesktop(report);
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

  Future<SavedReportResult> _saveOnDesktop(GeneratedReportFile report) async {
    final Directory targetDir =
        await getDownloadsDirectory() ??
        await getApplicationDocumentsDirectory();
    if (!await targetDir.exists()) {
      await targetDir.create(recursive: true);
    }

    final File file = await _uniqueFile(targetDir, report.fileName);
    await file.writeAsBytes(report.bytes, flush: true);

    final String savedName = file.uri.pathSegments.isEmpty
        ? report.fileName
        : file.uri.pathSegments.last;
    return SavedReportResult(
      fileName: savedName,
      locationLabel: file.path,
      byteLength: report.bytes.length,
      format: report.format,
      filePath: file.path,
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

  Future<File> _uniqueFile(Directory dir, String fileName) async {
    final String sep = Platform.pathSeparator;
    final File initial = File('${dir.path}$sep$fileName');
    if (!await initial.exists()) {
      return initial;
    }

    final int dotIdx = fileName.lastIndexOf('.');
    final String stem = dotIdx > 0 ? fileName.substring(0, dotIdx) : fileName;
    final String ext = dotIdx > 0 ? fileName.substring(dotIdx) : '';

    for (int i = 1; i <= 999; i++) {
      final File candidate = File('${dir.path}$sep$stem ($i)$ext');
      if (!await candidate.exists()) {
        return candidate;
      }
    }
    return initial;
  }
}

/// Platform factory resolved by conditional import on native targets.
ReportFileSaver createPlatformReportFileSaver() => const IoReportFileSaver();
