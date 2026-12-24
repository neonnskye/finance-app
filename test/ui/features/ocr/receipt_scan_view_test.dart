import 'dart:async';
import 'dart:io';

import 'package:cunning_document_scanner/cunning_document_scanner.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:material_ui/material_ui.dart';

import 'package:finance_app/data/services/receipt_ocr_service.dart';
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
            cornerPoints: const [],
            confidence: 0.95,
            angle: 0,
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

      ocrCompleter.complete(_sampleRecognizedText());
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
}
