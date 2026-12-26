import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' show Point;

import 'package:cunning_document_scanner/cunning_document_scanner.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:material_ui/material_ui.dart';

import 'package:finance_app/data/services/receipt_llm_parser.dart';
import 'package:finance_app/data/services/receipt_ocr_service.dart';
import 'package:finance_app/domain/models/parsed_receipt.dart';
import 'package:finance_app/ui/core/theme/app_theme.dart';
import 'package:finance_app/ui/features/ocr/views/receipt_scan_view.dart';

RecognizedText _sampleRecognizedText() {
  const Rect rect = Rect.fromLTWH(0, 0, 100, 20);
  return RecognizedText(
    text: 'KEELLS SUPER\nTOTAL 1250.00',
    blocks: [
      TextBlock(
        text: 'KEELLS SUPER',
        lines: [
          TextLine(
            text: 'KEELLS SUPER',
            elements: const [],
            boundingBox: rect,
            recognizedLanguages: const ['en'],
            cornerPoints: const [
              Point<int>(0, 0),
              Point<int>(100, 0),
              Point<int>(100, 20),
              Point<int>(0, 20),
            ],
            confidence: 0.95,
            angle: 1.5,
          ),
        ],
        boundingBox: rect,
        recognizedLanguages: const ['en'],
        cornerPoints: const [],
      ),
      TextBlock(
        text: 'TOTAL 1250.00',
        lines: [
          TextLine(
            text: 'TOTAL 1250.00',
            elements: const [],
            boundingBox: rect,
            recognizedLanguages: const ['en'],
            cornerPoints: const [],
            confidence: null,
            angle: null,
          ),
        ],
        boundingBox: rect,
        recognizedLanguages: const ['en'],
        cornerPoints: const [],
      ),
    ],
  );
}

Widget _buildLauncherApp({
  required DocumentScanner scanDocument,
  required OcrProcessor processOcr,
  OcrResultSaver? saveOcrResult,
  ReceiptParser? parseReceipt,
}) {
  return MaterialApp(
    theme: buildAppTheme(
      colorScheme: fallbackColorScheme(brightness: Brightness.dark),
    ),
    home: Builder(
      builder: (BuildContext context) {
        return Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (BuildContext context) => ReceiptScanView(
                      scanDocument: scanDocument,
                      processOcr: processOcr,
                      saveOcrResult: saveOcrResult,
                      parseReceipt: parseReceipt,
                    ),
                  ),
                );
              },
              child: const Text('Launch Scanner'),
            ),
          ),
        );
      },
    ),
  );
}

void main() {
  group('recognizedTextToJson', () {
    test('serializes metadata, text, blocks, lines, and bounding boxes', () {
      final RecognizedText sample = _sampleRecognizedText();
      final DateTime scannedAt = DateTime.utc(2026, 4, 12, 10, 30, 45);

      final Map<String, Object?> json = recognizedTextToJson(
        sample,
        imagePath: '/tmp/receipt_1.jpg',
        scannedAt: scannedAt,
      );

      expect(json['scannedAt'], '2026-04-12T10:30:45.000Z');
      expect(json['imagePath'], '/tmp/receipt_1.jpg');
      expect(json['text'], 'KEELLS SUPER\nTOTAL 1250.00');

      final List<Object?> blocks = json['blocks']! as List<Object?>;
      expect(blocks, hasLength(2));

      final Map<String, Object?> firstBlock =
          blocks[0]! as Map<String, Object?>;
      expect(firstBlock['text'], 'KEELLS SUPER');
      expect(firstBlock['boundingBox'], <String, double>{
        'left': 0.0,
        'top': 0.0,
        'right': 100.0,
        'bottom': 20.0,
      });

      final List<Object?> firstBlockLines =
          firstBlock['lines']! as List<Object?>;
      expect(firstBlockLines, hasLength(1));
      final Map<String, Object?> firstLine =
          firstBlockLines[0]! as Map<String, Object?>;
      expect(firstLine['text'], 'KEELLS SUPER');
      expect(firstLine['confidence'], 0.95);
      expect(firstLine['angle'], 1.5);
      expect(firstLine['boundingBox'], <String, double>{
        'left': 0.0,
        'top': 0.0,
        'right': 100.0,
        'bottom': 20.0,
      });
      expect(firstLine['cornerPoints'], <Map<String, int>>[
        <String, int>{'x': 0, 'y': 0},
        <String, int>{'x': 100, 'y': 0},
        <String, int>{'x': 100, 'y': 20},
        <String, int>{'x': 0, 'y': 20},
      ]);

      final Map<String, Object?> secondBlock =
          blocks[1]! as Map<String, Object?>;
      final List<Object?> secondBlockLines =
          secondBlock['lines']! as List<Object?>;
      final Map<String, Object?> secondLine =
          secondBlockLines[0]! as Map<String, Object?>;
      expect(secondLine['text'], 'TOTAL 1250.00');
      expect(secondLine['confidence'], isNull);
      expect(secondLine['angle'], isNull);
      expect(secondLine['cornerPoints'], isEmpty);
    });
  });

  group('saveOcrResultToDirectory', () {
    test('creates directory recursively and writes pretty-printed JSON', () async {
      final Directory tempRoot = await Directory.systemTemp.createTemp(
        'ocr_save_test_',
      );
      addTearDown(() async {
        if (await tempRoot.exists()) {
          await tempRoot.delete(recursive: true);
        }
      });

      final Directory nestedDir = Directory(
        '${tempRoot.path}${Platform.pathSeparator}nested${Platform.pathSeparator}ocr_scans',
      );
      final DateTime scannedAt = DateTime.utc(2026, 4, 12, 10, 30, 45, 123);

      final File savedFile = await saveOcrResultToDirectory(
        _sampleRecognizedText(),
        nestedDir,
        imagePath: '/tmp/receipt_1.jpg',
        scannedAt: scannedAt,
      );

      expect(await nestedDir.exists(), isTrue);
      expect(await savedFile.exists(), isTrue);
      expect(
        savedFile.uri.pathSegments.last,
        'scan_2026-04-12T10-30-45-123Z.json',
      );

      final String rawJson = await savedFile.readAsString();
      expect(rawJson, contains('\n  "scannedAt": "2026-04-12T10:30:45.123Z"'));

      final Map<String, Object?> decoded =
          jsonDecode(rawJson) as Map<String, Object?>;
      expect(decoded['imagePath'], '/tmp/receipt_1.jpg');
      expect(decoded['text'], 'KEELLS SUPER\nTOTAL 1250.00');
      expect((decoded['blocks']! as List<Object?>), hasLength(2));
    });
  });

  testWidgets(
    'successful scan and OCR logs output, saves JSON, and pops back to previous route',
    (WidgetTester tester) async {
      final List<String> loggedMessages = <String>[];
      final DebugPrintCallback originalDebugPrint = debugPrint;
      debugPrint = (String? message, {int? wrapWidth}) {
        if (message != null) {
          loggedMessages.add(message);
        }
      };
      addTearDown(() => debugPrint = originalDebugPrint);

      final Completer<ScanResult?> scanCompleter = Completer<ScanResult?>();
      final Completer<RecognizedText> ocrCompleter =
          Completer<RecognizedText>();
      File? processedFile;
      RecognizedText? savedText;
      String? savedImagePath;
      int saveCallCount = 0;

      await tester.pumpWidget(
        _buildLauncherApp(
          scanDocument: () => scanCompleter.future,
          processOcr: (File imageFile) {
            processedFile = imageFile;
            return ocrCompleter.future;
          },
          saveOcrResult: (RecognizedText text, {String? imagePath}) async {
            saveCallCount++;
            savedText = text;
            savedImagePath = imagePath;
            return File('/tmp/ocr_scans/scan_test.json');
          },
        ),
      );

      await tester.tap(find.text('Launch Scanner'));
      await tester.pump();
      await tester.pump();

      expect(find.byType(ReceiptScanView), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('Scanning document...'), findsOneWidget);

      scanCompleter.complete(const ScanResult(images: ['/tmp/receipt_1.jpg']));
      await tester.pump();

      expect(find.text('Processing document...'), findsOneWidget);
      expect(processedFile?.path, '/tmp/receipt_1.jpg');

      final RecognizedText expectedText = _sampleRecognizedText();
      ocrCompleter.complete(expectedText);
      await tester.pumpAndSettle();

      expect(saveCallCount, 1);
      expect(savedText, same(expectedText));
      expect(savedImagePath, '/tmp/receipt_1.jpg');
      expect(find.byType(ReceiptScanView), findsNothing);
      expect(find.text('Launch Scanner'), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);

      final String combinedLog = loggedMessages.join('\n');
      expect(combinedLog, contains('KEELLS SUPER'));
      expect(combinedLog, contains('TOTAL 1250.00'));
      expect(combinedLog, contains('Block count: 2'));
      expect(combinedLog, contains('0.95'));
      expect(combinedLog, contains('n/a'));
      expect(combinedLog, contains('Pre-processed:'));
      expect(combinedLog, contains('r01 | KEELLS SUPER | TOTAL 1250.00'));
    },
  );

  testWidgets(
    'returns to previous route without running OCR or saving when scan is null',
    (WidgetTester tester) async {
      bool ocrCalled = false;
      bool saveCalled = false;

      await tester.pumpWidget(
        _buildLauncherApp(
          scanDocument: () async => null,
          processOcr: (File imageFile) async {
            ocrCalled = true;
            return _sampleRecognizedText();
          },
          saveOcrResult: (RecognizedText text, {String? imagePath}) async {
            saveCalled = true;
            return File('/tmp/ocr_scans/scan_unused.json');
          },
        ),
      );

      await tester.tap(find.text('Launch Scanner'));
      await tester.pump();
      await tester.pumpAndSettle();

      expect(ocrCalled, isFalse);
      expect(saveCalled, isFalse);
      expect(find.byType(ReceiptScanView), findsNothing);
      expect(find.text('Launch Scanner'), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
    },
  );

  testWidgets(
    'returns to previous route without running OCR or saving when scan images are empty',
    (WidgetTester tester) async {
      bool ocrCalled = false;
      bool saveCalled = false;

      await tester.pumpWidget(
        _buildLauncherApp(
          scanDocument: () async => const ScanResult(images: <String>[]),
          processOcr: (File imageFile) async {
            ocrCalled = true;
            return _sampleRecognizedText();
          },
          saveOcrResult: (RecognizedText text, {String? imagePath}) async {
            saveCalled = true;
            return File('/tmp/ocr_scans/scan_unused.json');
          },
        ),
      );

      await tester.tap(find.text('Launch Scanner'));
      await tester.pump();
      await tester.pumpAndSettle();

      expect(ocrCalled, isFalse);
      expect(saveCalled, isFalse);
      expect(find.byType(ReceiptScanView), findsNothing);
      expect(find.text('Launch Scanner'), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
    },
  );

  testWidgets('shows SnackBar and pops back when document scan throws', (
    WidgetTester tester,
  ) async {
    bool ocrCalled = false;
    bool saveCalled = false;

    await tester.pumpWidget(
      _buildLauncherApp(
        scanDocument: () async => throw Exception('Camera unavailable'),
        processOcr: (File imageFile) async {
          ocrCalled = true;
          return _sampleRecognizedText();
        },
        saveOcrResult: (RecognizedText text, {String? imagePath}) async {
          saveCalled = true;
          return File('/tmp/ocr_scans/scan_unused.json');
        },
      ),
    );

    await tester.tap(find.text('Launch Scanner'));
    await tester.pump();
    await tester.pumpAndSettle();

    expect(ocrCalled, isFalse);
    expect(saveCalled, isFalse);
    expect(find.byType(ReceiptScanView), findsNothing);
    expect(find.text('Launch Scanner'), findsOneWidget);
    expect(find.byType(SnackBar), findsOneWidget);
    expect(find.textContaining('Camera unavailable'), findsOneWidget);
  });

  testWidgets('shows SnackBar and pops back when OCR throws', (
    WidgetTester tester,
  ) async {
    bool saveCalled = false;

    await tester.pumpWidget(
      _buildLauncherApp(
        scanDocument: () async =>
            const ScanResult(images: ['/tmp/receipt_2.jpg']),
        processOcr: (File imageFile) async =>
            throw StateError('Recognizer failed'),
        saveOcrResult: (RecognizedText text, {String? imagePath}) async {
          saveCalled = true;
          return File('/tmp/ocr_scans/scan_unused.json');
        },
      ),
    );

    await tester.tap(find.text('Launch Scanner'));
    await tester.pump();
    await tester.pumpAndSettle();

    expect(saveCalled, isFalse);
    expect(find.byType(ReceiptScanView), findsNothing);
    expect(find.text('Launch Scanner'), findsOneWidget);
    expect(find.byType(SnackBar), findsOneWidget);
    expect(find.textContaining('Recognizer failed'), findsOneWidget);
  });

  testWidgets('shows SnackBar and pops back when saving OCR JSON throws', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _buildLauncherApp(
        scanDocument: () async =>
            const ScanResult(images: ['/tmp/receipt_3.jpg']),
        processOcr: (File imageFile) async => _sampleRecognizedText(),
        saveOcrResult: (RecognizedText text, {String? imagePath}) async =>
            throw const FileSystemException('Disk full'),
      ),
    );

    await tester.tap(find.text('Launch Scanner'));
    await tester.pump();
    await tester.pumpAndSettle();

    expect(find.byType(ReceiptScanView), findsNothing);
    expect(find.text('Launch Scanner'), findsOneWidget);
    expect(find.byType(SnackBar), findsOneWidget);
    expect(find.textContaining('Disk full'), findsOneWidget);
  });

  testWidgets(
    'calls parseReceipt with preprocessed OCR text and pops cleanly on success',
    (WidgetTester tester) async {
      String? receivedPreprocessedText;
      int parseCallCount = 0;

      await tester.pumpWidget(
        _buildLauncherApp(
          scanDocument: () async =>
              const ScanResult(images: ['/tmp/receipt_4.jpg']),
          processOcr: (File imageFile) async => _sampleRecognizedText(),
          saveOcrResult: (RecognizedText text, {String? imagePath}) async =>
              File('/tmp/ocr_scans/scan_4.json'),
          parseReceipt: (String preprocessedText) async {
            parseCallCount++;
            receivedPreprocessedText = preprocessedText;
            return const ParsedReceiptResult.success(
              ParsedReceipt(
                descriptionRow: 'r01',
                description: 'Groceries at Keells Super',
                amountRow: 'r01',
                amount: '1250.00',
              ),
              provider: 'DeepSeek',
            );
          },
        ),
      );

      await tester.tap(find.text('Launch Scanner'));
      await tester.pump();
      await tester.pumpAndSettle();

      expect(parseCallCount, 1);
      expect(receivedPreprocessedText, 'r01 | KEELLS SUPER | TOTAL 1250.00');
      expect(find.byType(ReceiptScanView), findsNothing);
      expect(find.text('Launch Scanner'), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
    },
  );

  testWidgets(
    'skips parseReceipt when preprocessed OCR text is empty or whitespace',
    (WidgetTester tester) async {
      int parseCallCount = 0;

      await tester.pumpWidget(
        _buildLauncherApp(
          scanDocument: () async =>
              const ScanResult(images: ['/tmp/receipt_5.jpg']),
          processOcr: (File imageFile) async =>
              RecognizedText(text: '   \n\t  ', blocks: const []),
          saveOcrResult: (RecognizedText text, {String? imagePath}) async =>
              File('/tmp/ocr_scans/scan_5.json'),
          parseReceipt: (String preprocessedText) async {
            parseCallCount++;
            return const ParsedReceiptResult.success(ParsedReceipt());
          },
        ),
      );

      await tester.tap(find.text('Launch Scanner'));
      await tester.pump();
      await tester.pumpAndSettle();

      expect(parseCallCount, 0);
      expect(find.byType(ReceiptScanView), findsNothing);
      expect(find.text('Launch Scanner'), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
    },
  );

  testWidgets('shows SnackBar and pops cleanly when parseReceipt fails', (
    WidgetTester tester,
  ) async {
    int parseCallCount = 0;

    await tester.pumpWidget(
      _buildLauncherApp(
        scanDocument: () async =>
            const ScanResult(images: ['/tmp/receipt_6.jpg']),
        processOcr: (File imageFile) async => _sampleRecognizedText(),
        saveOcrResult: (RecognizedText text, {String? imagePath}) async =>
            File('/tmp/ocr_scans/scan_6.json'),
        parseReceipt: (String preprocessedText) async {
          parseCallCount++;
          return const ParsedReceiptResult.failure(
            kind: .rateLimited,
            message: 'Too many requests',
            statusCode: 429,
          );
        },
      ),
    );

    await tester.tap(find.text('Launch Scanner'));
    await tester.pump();
    await tester.pumpAndSettle();

    expect(parseCallCount, 1);
    expect(find.byType(ReceiptScanView), findsNothing);
    expect(find.text('Launch Scanner'), findsOneWidget);
    expect(find.byType(SnackBar), findsOneWidget);
    expect(
      find.text('Receipt saved, but receipt parsing is rate limited.'),
      findsOneWidget,
    );
  });
}
