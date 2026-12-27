# Receipt OCR Overview

`finance_app` includes an on-device receipt scanning and OCR integration accessible from the dashboard's Quick Add card. The current scope covers capturing a receipt image, running on-device Latin text recognition, pre-processing the recognized lines into compact row-ordered text, sending that text to OpenRouter for structured extraction, logging the output (OCR text, reasoning, and parsed JSON or failure details) to the terminal, and returning to the dashboard.

## Current Scope

1. **Dashboard Trigger** (`DashboardView` / `DashboardQuickCards`) — a camera icon button (`_ScanReceiptButton`) on `_QuickAddTransactionCard` opens `ReceiptScanView`.
2. **Image Capture** (`cunning_document_scanner`) — captures or imports a single-page receipt image with automatic edge detection and perspective warping. See [ocr-image-capture.md](ocr-image-capture.md).
3. **On-Device OCR** (`google_mlkit_text_recognition`) — runs Latin text recognition on the scanned file and logs full text, blocks, lines, confidence scores, and pre-processed rows via `debugPrint`. See [ocr-text-recognition.md](ocr-text-recognition.md).
4. **Text Pre-Processing** (`ocr_preprocessor.dart`) — deskews lines using `angle` / `cornerPoints` (falling back to `0.0`), reconstructs horizontal rows (`r01 | seg1 | seg2`), cleans unambiguous money tokens, flags low-confidence segments with `?`, and returns the result from `printOcrResult`. See [ocr-preprocessing.md](ocr-preprocessing.md).
5. **LLM Receipt Parsing** (`OpenRouterReceiptParser` via `openai_dart: ^14.0.0`) — sends non-empty preprocessed OCR text to OpenRouter (`deepseek/deepseek-v4.1-flash-1017`, strict JSON Schema, `reasoning` enabled with `effort: 'low'`) using the prompt embedded from [receipt_extraction_prompt.md](receipt_extraction_prompt.md), then logs the system prompt, provider, reasoning, and parsed JSON (or failure details + `SnackBar`) to the terminal. See [ocr-llm-parsing.md](ocr-llm-parsing.md).
6. **Return to Caller** (`ReceiptScanView`) — pops back to `DashboardView` when scanning is cancelled, completed, or errors (showing a `SnackBar` on error or parse failure). See [ocr-ui-and-testing.md](ocr-ui-and-testing.md).

Persisting parsed receipts or pre-filling `AddExpenseSheet` is **not** implemented yet and is left as future work.

## End-to-End Flow

```text
DashboardView (_QuickAddTransactionCard)
  │
  │ tap _ScanReceiptButton ("Scan receipt")
  ▼
ReceiptScanView (pushed via MaterialPageRoute)
  │
  │ initState -> addPostFrameCallback
  │ stage = .scanning ("Scanning document...")
  ▼
defaultDocumentScanner() [CunningDocumentScanner.scanDocuments]
  │
  ├─ returns null or empty images ──▶ Navigator.pop()
  ├─ throws exception             ──▶ SnackBar ("Failed to scan receipt: ...") + Navigator.pop()
  │
  │ ScanResult(images: [path])
  ▼
stage = .processing ("Processing document...")
  │
  ▼
defaultOcrProcessor(File(path)) [TextRecognizer(script: .latin)]
  │
  ├─ throws exception ──▶ SnackBar ("Failed to scan receipt: ...") + Navigator.pop()
  │
  │ RecognizedText
  ▼
printOcrResult(recognizedText) [debugPrint to terminal]
  │ calls preprocessRecognizedText(recognizedText) -> "Pre-processed:\n..."
  │ returns preprocessedText
  ▼
parseReceipt(preprocessedText) [if provided and non-empty]
  │ OpenRouterReceiptParser (openai_dart ^14.0.0, deepseek/deepseek-v4.1-flash-1017, reasoning effort: 'low')
  │ logs provider, reasoning, and parsed JSON (or failure details) via debugPrint
  ├─ parse failure ──▶ SnackBar (failure message)
  │
  ▼
Navigator.pop() ──▶ back to DashboardView
```

## File Map

| Role | Path | Key Symbols |
| --- | --- | --- |
| OCR & scanner service | `lib/data/services/receipt_ocr_service.dart` | `DocumentScanner`, `OcrProcessor`, `defaultDocumentScanner`, `defaultOcrProcessor`, `printOcrResult` |
| OCR text preprocessor | `lib/data/services/ocr_preprocessor.dart` | `preprocessRecognizedText` |
| OpenRouter config | `lib/data/services/openrouter_config.dart` | `OpenRouterConfig` |
| Receipt LLM parser | `lib/data/services/receipt_llm_parser.dart` | `ReceiptLlmParser`, `OpenRouterReceiptParser`, `DisabledReceiptLlmParser`, `ParsedReceiptResult`, `ParsedReceiptFailureKind`, `receiptExtractionSystemPrompt` |
| Parsed receipt model | `lib/domain/models/parsed_receipt.dart` | `ParsedReceipt` |
| Extraction prompt source | `docs/ocr/receipt_extraction_prompt.md` | System prompt embedded verbatim as `receiptExtractionSystemPrompt` |
| Scanner route & UI | `lib/ui/features/ocr/views/receipt_scan_view.dart` | `ReceiptScanView`, `ReceiptParser`, `_ReceiptScanStage`, `_ScanStatusCard` |
| Dashboard Quick Add card | `lib/ui/features/dashboard/views/widgets/dashboard_quick_cards.dart` | `DashboardQuickCards`, `_QuickAddTransactionCard`, `_ScanReceiptButton` |
| Dashboard navigation wiring | `lib/ui/features/dashboard/views/dashboard_view.dart` | `_openReceiptScanScreen` |
| Dependencies | `pubspec.yaml` | `cunning_document_scanner: ^3.1.0`, `google_mlkit_text_recognition: ^1.0.3`, `openai_dart: ^14.0.0` |
| Android platform config | `android/app/build.gradle.kts` | `minSdk = maxOf(flutter.minSdkVersion, 24)` |
| iOS platform config | `ios/Runner/Info.plist` | `NSCameraUsageDescription` |
| Preprocessor unit tests | `test/data/services/ocr_preprocessor_test.dart` | 18 unit tests covering empty input, deskew & row rebuilding, money-token cleanup, confidence markers, and fixture acceptance checks |
| LLM parser unit tests | `test/data/services/receipt_llm_parser_test.dart` | 23 unit tests covering config/input validation, request payload & prompt logging, JSON/refusal/empty/truncation responses, reasoning capture, and HTTP/timeout/connection error mapping |
| Parsed receipt model tests | `test/domain/models/parsed_receipt_test.dart` | 10 unit tests covering JSON/code-fence decoding, nullables, flags, 12-key ordering, validation, and strict JSON Schema |
| Sample OCR JSON fixtures | `test/fixtures/ocr_scans/` | 15 legacy receipt scan JSON files (without `angle`/`cornerPoints`) used by preprocessor tests |
| Scanner & OCR widget tests | `test/ui/features/ocr/receipt_scan_view_test.dart` | 8 widget tests covering lifecycle, cancellation, OCR logging, LLM parsing logging/skipping/failures, and errors |
| Dashboard entry widget tests | `test/ui/features/dashboard/views/widgets/dashboard_quick_cards_test.dart` | 4 widget tests covering tap isolation, optional callback, and navigation |

## Related Documentation

- [ocr-image-capture.md](ocr-image-capture.md) — `cunning_document_scanner` configuration, temp cache lifecycle, and Android/iOS setup.
- [ocr-text-recognition.md](ocr-text-recognition.md) — `google_mlkit_text_recognition` usage, `debugPrint` output format, OpenRouter parsing handoff, and performance notes.
- [ocr-preprocessing.md](ocr-preprocessing.md) — `preprocessRecognizedText` tilt estimation, row reconstruction, money-token cleanup, and output format.
- [ocr-llm-parsing.md](ocr-llm-parsing.md) — OpenRouter configuration, request setup, strict JSON Schema, error/truncation handling, and terminal debug logging.
- [receipt_extraction_prompt.md](receipt_extraction_prompt.md) — system prompt embedded into `OpenRouterReceiptParser` for structured receipt extraction.
- [ocr-ui-and-testing.md](ocr-ui-and-testing.md) — Dashboard entry point, `ReceiptScanView` state machine, dependency injection, tests, and fixtures.
