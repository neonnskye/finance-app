import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cunning_document_scanner/cunning_document_scanner.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../data/services/receipt_llm_parser.dart';
import '../../../../data/services/receipt_ocr_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/atmospheric_lime_glow.dart';
import '../../../core/widgets/frosted_subpage_top_bar.dart';
import '../../../core/widgets/squircle_inset_card.dart';

typedef ReceiptParser = Future<ParsedReceiptResult> Function(
  String preprocessedText,
);

enum _ReceiptScanStage { scanning, processing }

class ReceiptScanView extends StatefulWidget {
  const ReceiptScanView({
    super.key,
    this.scanDocument,
    this.processOcr,
    this.parseReceipt,
  });

  final DocumentScanner? scanDocument;
  final OcrProcessor? processOcr;
  final ReceiptParser? parseReceipt;

  @override
  State<ReceiptScanView> createState() => _ReceiptScanViewState();
}

class _ReceiptScanViewState extends State<ReceiptScanView> {
  _ReceiptScanStage _stage = .scanning;
  bool _hasStarted = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _hasStarted) {
        return;
      }
      _hasStarted = true;
      unawaited(_runScanAndOcr());
    });
  }

  Future<void> _runScanAndOcr() async {
    final DocumentScanner scanDocument =
        widget.scanDocument ?? defaultDocumentScanner;
    final OcrProcessor processOcr = widget.processOcr ?? defaultOcrProcessor;
    final ReceiptParser? parseReceipt = widget.parseReceipt;

    try {
      final ScanResult? scanResult = await scanDocument();
      if (!mounted) {
        return;
      }
      if (scanResult == null || scanResult.images.isEmpty) {
        Navigator.of(context).pop();
        return;
      }

      setState(() {
        _stage = .processing;
      });

      final Stopwatch stopwatch = Stopwatch()..start();
      try {
        final File imageFile = File(scanResult.images.first);
        final RecognizedText recognizedText = await processOcr(imageFile);
        final String preprocessedText = printOcrResult(recognizedText);

        if (!mounted) {
          return;
        }

        if (parseReceipt != null && preprocessedText.trim().isNotEmpty) {
          final ParsedReceiptResult parseResult = await parseReceipt(
            preprocessedText,
          );
          _logParsedReceiptResult(parseResult);
          if (!mounted) {
            return;
          }
          if (!parseResult.isSuccess) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(_failureSnackBarMessage(parseResult))),
            );
          }
        }
      } finally {
        stopwatch.stop();
        final double seconds = stopwatch.elapsedMilliseconds / 1000.0;
        debugPrint('OCR total time: ${seconds.toStringAsFixed(2)}s');
      }

      Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Failed to scan receipt: $error')));
      Navigator.of(context).pop();
    }
  }

  void _logParsedReceiptResult(ParsedReceiptResult result) {
    debugPrint('=== Parsed Receipt Result ===');
    if (result.provider != null) {
      debugPrint('Provider: ${result.provider}');
    }
    if (result.reasoning != null && result.reasoning!.trim().isNotEmpty) {
      debugPrint('--- Reasoning ---');
      debugPrint(result.reasoning!);
      debugPrint('-----------------');
    }
    if (result.isSuccess) {
      debugPrint(
        const JsonEncoder.withIndent('  ').convert(result.receipt!.toJson()),
      );
    } else {
      final String kind = result.failureKind?.name ?? 'unknown';
      final String statusPart = result.statusCode != null
          ? ', statusCode: ${result.statusCode}'
          : '';
      final String message = result.errorMessage ?? 'Unknown error';
      debugPrint('Parse failed (kind: $kind$statusPart): $message');
    }
    debugPrint('=============================');
  }

  String _failureSnackBarMessage(ParsedReceiptResult result) {
    return switch (result.failureKind) {
      .missingApiKey => 'Receipt saved. OpenRouter API key is not configured.',
      .authentication =>
        'Receipt saved, but receipt parsing authentication failed.',
      .insufficientCredits =>
        'Receipt saved, but OpenRouter credits are insufficient.',
      .rateLimited => 'Receipt saved, but receipt parsing is rate limited.',
      .timeout => 'Receipt saved, but receipt parsing timed out.',
      .connection => 'Receipt saved, but could not connect to parse receipt.',
      _ => 'Receipt saved, but failed to parse receipt.',
    };
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final String statusText = switch (_stage) {
      .scanning => 'Scanning document...',
      .processing => 'Processing document...',
    };

    return Scaffold(
      backgroundColor: colorScheme.surface,
      body: Stack(
        children: [
          const AtmosphericLimeGlow(height: 280, alpha: 0.24),
          SafeArea(
            child: Padding(
              padding: const .all(AppSpacing.md),
              child: Column(
                children: [
                  const FrostedSubpageTopBar(title: 'Scan Receipt'),
                  Expanded(
                    child: Center(
                      child: _ScanStatusCard(statusText: statusText),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ScanStatusCard extends StatelessWidget {
  const _ScanStatusCard({required this.statusText});

  final String statusText;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colorScheme = Theme.of(context).colorScheme;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return SquircleInsetCard(
      child: Padding(
        padding: const .symmetric(
          horizontal: AppSpacing.xl,
          vertical: AppSpacing.lg,
        ),
        child: Column(
          mainAxisSize: .min,
          children: [
            CircularProgressIndicator(color: colorScheme.primary),
            const SizedBox(height: AppSpacing.md),
            Text(
              statusText,
              textAlign: .center,
              style: textTheme.titleMedium?.copyWith(
                color: colorScheme.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
