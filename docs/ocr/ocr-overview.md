# Receipt OCR Overview

`finance_app` includes an on-device receipt scanning and OCR integration accessible from the dashboard's Quick Add card. The current scope covers capturing a receipt image, running on-device Latin text recognition, logging the recognized output to the terminal, and returning to the dashboard.

## Current Scope

1. **Dashboard Trigger** (`DashboardView` / `DashboardQuickCards`) — a camera icon button (`_ScanReceiptButton`) on `_QuickAddTransactionCard` opens `ReceiptScanView`.
2. **Image Capture** (`cunning_document_scanner`) — captures or imports a single-page receipt image with automatic edge detection and perspective warping. See [ocr-image-capture.md](ocr-image-capture.md).
3. **On-Device OCR & JSON Cache Output** (`google_mlkit_text_recognition` + `path_provider`) — runs Latin text recognition on the scanned file, logs full text, blocks, lines, and confidence scores via `debugPrint`, and saves a structured JSON file to `<cacheDir>/ocr_scans/scan_<timestamp>.json`. See [ocr-text-recognition.md](ocr-text-recognition.md).
4. **Return to Caller** (`ReceiptScanView`) — pops back to `DashboardView` when scanning is cancelled, completed, or errors (showing a `SnackBar` on error). See [ocr-ui-and-testing.md](ocr-ui-and-testing.md).

Structured receipt parsing (extracting merchant names, line items, totals, dates, or pre-filling `AddExpenseSheet`) is **not** implemented yet and is left as future work.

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
  │
  ▼
defaultOcrResultSaver(recognizedText, imagePath: path)
  │ writes <cacheDir>/ocr_scans/scan_<timestamp>.json
  ├─ throws exception ──▶ SnackBar ("Failed to scan receipt: ...") + Navigator.pop()
  │
  ▼
Navigator.pop() ──▶ back to DashboardView
```

## File Map

| Role | Path | Key Symbols |
| --- | --- | --- |
| OCR & scanner service | `lib/data/services/receipt_ocr_service.dart` | `DocumentScanner`, `OcrProcessor`, `OcrResultSaver`, `defaultDocumentScanner`, `defaultOcrProcessor`, `defaultOcrResultSaver`, `saveOcrResultToDirectory`, `recognizedTextToJson`, `printOcrResult` |
| Scanner route & UI | `lib/ui/features/ocr/views/receipt_scan_view.dart` | `ReceiptScanView`, `_ReceiptScanStage`, `_ScanStatusCard` |
| Dashboard Quick Add card | `lib/ui/features/dashboard/views/widgets/dashboard_quick_cards.dart` | `DashboardQuickCards`, `_QuickAddTransactionCard`, `_ScanReceiptButton` |
| Dashboard navigation wiring | `lib/ui/features/dashboard/views/dashboard_view.dart` | `_openReceiptScanScreen` |
| Dependencies | `pubspec.yaml` | `cunning_document_scanner: ^3.1.0`, `google_mlkit_text_recognition: ^1.0.3`, `path_provider: ^2.1.7` |
| Android platform config | `android/app/build.gradle.kts` | `minSdk = maxOf(flutter.minSdkVersion, 24)` |
| iOS platform config | `ios/Runner/Info.plist` | `NSCameraUsageDescription` |
| Scanner & OCR widget tests | `test/ui/features/ocr/receipt_scan_view_test.dart` | Unit tests for JSON serialization/saving + widget tests covering lifecycle, cancellation, logging, JSON saving, and errors |
| Dashboard entry widget tests | `test/ui/features/dashboard/views/widgets/dashboard_quick_cards_test.dart` | 4 widget tests covering tap isolation, optional callback, and navigation |

## Related Documentation

- [ocr-image-capture.md](ocr-image-capture.md) — `cunning_document_scanner` configuration, temp cache lifecycle, and Android/iOS setup.
- [ocr-text-recognition.md](ocr-text-recognition.md) — `google_mlkit_text_recognition` usage, `debugPrint` output format, and future parsing notes.
- [ocr-ui-and-testing.md](ocr-ui-and-testing.md) — Dashboard entry point, `ReceiptScanView` state machine, dependency injection, and widget test coverage.
