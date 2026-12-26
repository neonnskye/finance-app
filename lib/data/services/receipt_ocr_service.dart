import 'dart:io';

import 'package:cunning_document_scanner/cunning_document_scanner.dart';
import 'package:flutter/foundation.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import 'ocr_preprocessor.dart';

typedef DocumentScanner = Future<ScanResult?> Function();
typedef OcrProcessor = Future<RecognizedText> Function(File imageFile);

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
