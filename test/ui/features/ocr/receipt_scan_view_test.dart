import 'dart:async';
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
  testWidgets(
    'successful scan and OCR logs output and pops back to previous route',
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

      await tester.pumpWidget(
        _buildLauncherApp(
          scanDocument: () => scanCompleter.future,
          processOcr: (File imageFile) {
            processedFile = imageFile;
            return ocrCompleter.future;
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
    'returns to previous route without running OCR when scan is null',
    (WidgetTester tester) async {
      bool ocrCalled = false;

      await tester.pumpWidget(
        _buildLauncherApp(
          scanDocument: () async => null,
          processOcr: (File imageFile) async {
            ocrCalled = true;
            return _sampleRecognizedText();
          },
        ),
      );

      await tester.tap(find.text('Launch Scanner'));
      await tester.pump();
      await tester.pumpAndSettle();

      expect(ocrCalled, isFalse);
      expect(find.byType(ReceiptScanView), findsNothing);
      expect(find.text('Launch Scanner'), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
    },
  );

  testWidgets(
    'returns to previous route without running OCR when scan images are empty',
    (WidgetTester tester) async {
      bool ocrCalled = false;

      await tester.pumpWidget(
        _buildLauncherApp(
          scanDocument: () async => const ScanResult(images: <String>[]),
          processOcr: (File imageFile) async {
            ocrCalled = true;
            return _sampleRecognizedText();
          },
        ),
      );

      await tester.tap(find.text('Launch Scanner'));
      await tester.pump();
      await tester.pumpAndSettle();

      expect(ocrCalled, isFalse);
      expect(find.byType(ReceiptScanView), findsNothing);
      expect(find.text('Launch Scanner'), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
    },
  );

  testWidgets('shows SnackBar and pops back when document scan throws', (
    WidgetTester tester,
  ) async {
    bool ocrCalled = false;

    await tester.pumpWidget(
      _buildLauncherApp(
        scanDocument: () async => throw Exception('Camera unavailable'),
        processOcr: (File imageFile) async {
          ocrCalled = true;
          return _sampleRecognizedText();
        },
      ),
    );

    await tester.tap(find.text('Launch Scanner'));
    await tester.pump();
    await tester.pumpAndSettle();

    expect(ocrCalled, isFalse);
    expect(find.byType(ReceiptScanView), findsNothing);
    expect(find.text('Launch Scanner'), findsOneWidget);
    expect(find.byType(SnackBar), findsOneWidget);
    expect(find.textContaining('Camera unavailable'), findsOneWidget);
  });

  testWidgets('shows SnackBar and pops back when OCR throws', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _buildLauncherApp(
        scanDocument: () async =>
            const ScanResult(images: ['/tmp/receipt_2.jpg']),
        processOcr: (File imageFile) async =>
            throw StateError('Recognizer failed'),
      ),
    );

    await tester.tap(find.text('Launch Scanner'));
    await tester.pump();
    await tester.pumpAndSettle();

    expect(find.byType(ReceiptScanView), findsNothing);
    expect(find.text('Launch Scanner'), findsOneWidget);
    expect(find.byType(SnackBar), findsOneWidget);
    expect(find.textContaining('Recognizer failed'), findsOneWidget);
  });

  testWidgets(
    'calls parseReceipt with preprocessed OCR text and pops cleanly on success',
    (WidgetTester tester) async {
      final List<String> loggedMessages = <String>[];
      final DebugPrintCallback originalDebugPrint = debugPrint;
      debugPrint = (String? message, {int? wrapWidth}) {
        if (message != null) {
          loggedMessages.add(message);
        }
      };

      try {
        String? receivedPreprocessedText;
        int parseCallCount = 0;

        await tester.pumpWidget(
          _buildLauncherApp(
            scanDocument: () async =>
                const ScanResult(images: ['/tmp/receipt_4.jpg']),
            processOcr: (File imageFile) async => _sampleRecognizedText(),
            parseReceipt: (String preprocessedText) async {
              parseCallCount++;
              receivedPreprocessedText = preprocessedText;
              return const ParsedReceiptResult.success(
                ParsedReceipt(
                  description: 'Grocery items',
                  merchantRow: 'r01',
                  merchant: 'Keells Super',
                  amountRow: 'r01',
                  amount: '1250.00',
                ),
                provider: 'DeepSeek',
                reasoning: 'Found total 1250.00 on r01.',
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

        final String combinedLog = loggedMessages.join('\n');
        final int reasoningHeaderIndex = combinedLog.indexOf(
          '--- Reasoning ---',
        );
        final int reasoningTextIndex = combinedLog.indexOf(
          'Found total 1250.00 on r01.',
        );
        final int jsonIndex = combinedLog.indexOf('"description": "Grocery');
        expect(reasoningHeaderIndex, isNonNegative);
        expect(reasoningTextIndex, greaterThan(reasoningHeaderIndex));
        expect(jsonIndex, greaterThan(reasoningTextIndex));

        final int closingBorderIndex = loggedMessages.indexOf(
          '=============================',
        );
        final int elapsedIndex = loggedMessages.indexWhere(
          (String message) =>
              RegExp(r'^OCR total time: \d+\.\d{2}s$').hasMatch(message),
        );
        expect(closingBorderIndex, isNonNegative);
        expect(elapsedIndex, greaterThan(closingBorderIndex));
      } finally {
        debugPrint = originalDebugPrint;
      }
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
          parseReceipt: (String preprocessedText) async {
            parseCallCount++;
            return const ParsedReceiptResult.success(
              ParsedReceipt(description: 'Grocery items'),
            );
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

  testWidgets(
    'logs reasoning before failure details and shows SnackBar when parseReceipt fails',
    (WidgetTester tester) async {
      final List<String> loggedMessages = <String>[];
      final DebugPrintCallback originalDebugPrint = debugPrint;
      debugPrint = (String? message, {int? wrapWidth}) {
        if (message != null) {
          loggedMessages.add(message);
        }
      };
      addTearDown(() => debugPrint = originalDebugPrint);

      int parseCallCount = 0;

      await tester.pumpWidget(
        _buildLauncherApp(
          scanDocument: () async =>
              const ScanResult(images: ['/tmp/receipt_6.jpg']),
          processOcr: (File imageFile) async => _sampleRecognizedText(),
          parseReceipt: (String preprocessedText) async {
            parseCallCount++;
            return const ParsedReceiptResult.failure(
              kind: .emptyResponse,
              message: 'OpenRouter returned an empty response.',
              provider: 'DeepSeek',
              reasoning: 'Still thinking about rows...',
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
        find.text('Receipt saved, but failed to parse receipt.'),
        findsOneWidget,
      );

      final String combinedLog = loggedMessages.join('\n');
      final int providerIndex = combinedLog.indexOf('Provider: DeepSeek');
      final int reasoningHeaderIndex = combinedLog.indexOf('--- Reasoning ---');
      final int reasoningTextIndex = combinedLog.indexOf(
        'Still thinking about rows...',
      );
      final int failureIndex = combinedLog.indexOf(
        'Parse failed (kind: emptyResponse)',
      );
      expect(providerIndex, isNonNegative);
      expect(reasoningHeaderIndex, greaterThan(providerIndex));
      expect(reasoningTextIndex, greaterThan(reasoningHeaderIndex));
      expect(failureIndex, greaterThan(reasoningTextIndex));
    },
  );
}
