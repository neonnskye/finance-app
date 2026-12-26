import 'dart:convert';
import 'dart:io';
import 'dart:math' show Point;
import 'dart:ui';

import 'package:cunning_document_scanner/cunning_document_scanner.dart';
import 'package:flutter/foundation.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:path_provider/path_provider.dart';

import 'ocr_preprocessor.dart';

typedef DocumentScanner = Future<ScanResult?> Function();
typedef OcrProcessor = Future<RecognizedText> Function(File imageFile);
typedef OcrResultSaver = Future<File> Function(
  RecognizedText recognizedText, {
  String? imagePath,
});

Future<ScanResult?> defaultDocumentScanner() {
  return CunningDocumentScanner.scanDocuments(
    noOfPages: 1,
    scannerSource: .cameraAndGallery,
  );
}

Future<RecognizedText> defaultOcrProcessor(File imageFile) async {
  final InputImage inputImage = .fromFile(imageFile);
  final TextRecognizer textRecognizer = TextRecognizer(script: .latin);
  try {
    return await textRecognizer.processImage(inputImage);
  } finally {
    await textRecognizer.close();
  }
}

String printOcrResult(RecognizedText recognizedText) {
  final String preprocessedText = preprocessRecognizedText(recognizedText);
  debugPrint('=== Receipt OCR Result ===');
  debugPrint('Full text:\n${recognizedText.text}');
  debugPrint('Block count: ${recognizedText.blocks.length}');
  for (int i = 0; i < recognizedText.blocks.length; i++) {
    final TextBlock block = recognizedText.blocks[i];
    debugPrint('Block $i: ${block.text}');
    for (int j = 0; j < block.lines.length; j++) {
      final TextLine line = block.lines[j];
      final String confidence = line.confidence?.toStringAsFixed(2) ?? 'n/a';
      debugPrint('  Line $j (confidence: $confidence): ${line.text}');
    }
  }
  debugPrint('Pre-processed:\n$preprocessedText');
  debugPrint('==========================');
  return preprocessedText;
}

Map<String, Object?> recognizedTextToJson(
  RecognizedText recognizedText, {
  String? imagePath,
  DateTime? scannedAt,
}) {
  final DateTime timestamp = scannedAt ?? DateTime.now();
  return <String, Object?>{
    'scannedAt': timestamp.toIso8601String(),
    'imagePath': imagePath,
    'text': recognizedText.text,
    'blocks': recognizedText.blocks
        .map(
          (TextBlock block) => <String, Object?>{
            'text': block.text,
            'boundingBox': _rectToJson(block.boundingBox),
            'lines': block.lines
                .map(
                  (TextLine line) => <String, Object?>{
                    'text': line.text,
                    'confidence': line.confidence,
                    'angle': line.angle,
                    'boundingBox': _rectToJson(line.boundingBox),
                    'cornerPoints': line.cornerPoints
                        .map(_pointToJson)
                        .toList(),
                  },
                )
                .toList(),
          },
        )
        .toList(),
  };
}

Map<String, int> _pointToJson(Point<int> point) {
  return <String, int>{'x': point.x, 'y': point.y};
}

Map<String, double> _rectToJson(Rect rect) {
  return <String, double>{
    'left': rect.left,
    'top': rect.top,
    'right': rect.right,
    'bottom': rect.bottom,
  };
}

Future<File> saveOcrResultToDirectory(
  RecognizedText recognizedText,
  Directory directory, {
  String? imagePath,
  DateTime? scannedAt,
}) async {
  final DateTime timestamp = scannedAt ?? DateTime.now();
  await directory.create(recursive: true);

  final String safeTimestamp = timestamp
      .toIso8601String()
      .replaceAll(':', '-')
      .replaceAll('.', '-');
  final String separator = directory.path.endsWith(Platform.pathSeparator)
      ? ''
      : Platform.pathSeparator;
  final File file = File(
    '${directory.path}${separator}scan_$safeTimestamp.json',
  );
  final String jsonContent = const JsonEncoder.withIndent('  ').convert(
    recognizedTextToJson(
      recognizedText,
      imagePath: imagePath,
      scannedAt: timestamp,
    ),
  );
  return file.writeAsString(jsonContent);
}

Future<Directory> _resolveOcrCacheDirectory() async {
  if (Platform.isAndroid) {
    final List<Directory>? externalCacheDirs =
        await getExternalCacheDirectories();
    if (externalCacheDirs != null && externalCacheDirs.isNotEmpty) {
      return externalCacheDirs.first;
    }
  }
  return getApplicationCacheDirectory();
}

Future<File> defaultOcrResultSaver(
  RecognizedText recognizedText, {
  String? imagePath,
}) async {
  final Directory cacheDir = await _resolveOcrCacheDirectory();
  final String separator = cacheDir.path.endsWith(Platform.pathSeparator)
      ? ''
      : Platform.pathSeparator;
  final Directory ocrScansDir = Directory(
    '${cacheDir.path}${separator}ocr_scans',
  );
  final File file = await saveOcrResultToDirectory(
    recognizedText,
    ocrScansDir,
    imagePath: imagePath,
  );
  debugPrint('OCR result saved to: ${file.path}');
  return file;
}
