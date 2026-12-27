# OCR UI & Testing

## Dashboard Entry Point

The OCR flow is launched from the Quick Add card on the dashboard:

- **`DashboardQuickCards`** (`lib/ui/features/dashboard/views/widgets/dashboard_quick_cards.dart`) accepts an optional `VoidCallback? onScanTap` alongside the required `VoidCallback onQuickAddTap`.
- **`_QuickAddTransactionCard`** wraps the card body in `Material` + `InkWell(onTap: onTap)`. In the top `Row`, it renders the `+` circle badge on the left and conditionally renders `_ScanReceiptButton(onTap: onScanTap!)` on the right when `onScanTap != null`.
- **`_ScanReceiptButton`** is a `40x40` circular button with `Icons.camera_alt_outlined`, a `'Scan receipt'` `Tooltip`, and its own `Material` + `InkWell(onTap: onTap)`. Because it has its own `InkWell` nested inside the card's `InkWell`, tapping the camera icon triggers only `onScanTap` and does **not** bubble to `onQuickAddTap`.
- **`DashboardView`** (`lib/ui/features/dashboard/views/dashboard_view.dart`) passes `onScanTap: () => _openReceiptScanScreen(context)`, which pushes `ReceiptScanView(parseReceipt: widget.receiptParser)` onto the navigator stack via `MaterialPageRoute<void>`.

## `ReceiptScanView` Lifecycle & State Machine

`ReceiptScanView` (`lib/ui/features/ocr/views/receipt_scan_view.dart`) is a `StatefulWidget` whose state coordinates scanning, OCR, logging, and route dismissal:

```text
initState()
  │ (addPostFrameCallback, guarded by mounted && !_hasStarted)
  ▼
[.scanning] ──▶ "Scanning document..." (_ScanStatusCard)
  │
  ├─ scanResult == null || scanResult.images.isEmpty ──▶ Navigator.pop()
  ├─ scanDocument() throws                           ──▶ SnackBar + Navigator.pop()
  │
  ▼ setState(_stage = .processing)
[.processing] ──▶ "Processing document..." (_ScanStatusCard)
  │
  ├─ processOcr() throws ──▶ SnackBar + Navigator.pop()
  │
  ▼ preprocessedText = printOcrResult(recognizedText)
[if parseReceipt != null && preprocessedText.trim().isNotEmpty]
  │
  ▼ parseResult = await parseReceipt(preprocessedText)
_logParsedReceiptResult(parseResult)
  │
  ├─ !parseResult.isSuccess ──▶ SnackBar (failure message)
  │
  ▼
Navigator.pop()
```

### Implementation Details

- **Post-frame trigger**: `initState` schedules `_runScanAndOcr()` inside `WidgetsBinding.instance.addPostFrameCallback` with a `_hasStarted` flag and `mounted` check so the scanner opens once after the first frame without triggering navigation or `setState` mid-build.
- **`mounted` guards**: Checked before `setState`, `Navigator.of(context).pop()`, and `ScaffoldMessenger.of(context).showSnackBar(...)` after `await` (`scanDocument()`, `processOcr()`, and `parseReceipt()`).
- **Cancellation**: Returning `null` or an empty `ScanResult.images` pops immediately without updating state to `.processing`, calling `processOcr`, or showing a `SnackBar`.
- **LLM parsing & logging**: When `parseReceipt` is provided and `preprocessedText` is non-empty, `OpenRouterReceiptParser` logs `--- LLM System Prompt ---` before sending the request, and `_logParsedReceiptResult` prints `Provider` (when reported), `--- Reasoning ---` (when non-blank), and either the pretty-printed `result.receipt!.toJson()` object or `Parse failed (kind: ...): ...`. If `parseReceipt` returns a failure result, `_failureSnackBarMessage` maps `ParsedReceiptFailureKind` to a `SnackBar` message before popping. See [ocr-llm-parsing.md](ocr-llm-parsing.md).
- **Error `SnackBar` across `pop()`**: On exception in scanning or OCR, `_runScanAndOcr()` calls `ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to scan receipt: $error')))` immediately before `Navigator.of(context).pop()`. Because `ScaffoldMessenger.of(context)` resolves to `MaterialApp`'s root `ScaffoldMessenger`, the `SnackBar` remains visible on the previous route (such as `DashboardView`) after `ReceiptScanView` is popped.
- **Visual structure**: Uses `Scaffold` with `AtmosphericLimeGlow`, `FrostedSubpageTopBar(title: 'Scan Receipt')`, and a centered `_ScanStatusCard` (`SquircleInsetCard` with `CircularProgressIndicator` and status label).

## Testability Pattern & Widget Tests

Platform plugins (`cunning_document_scanner` and `google_mlkit_text_recognition`) rely on native channels unavailable in `flutter_test`, and `OpenRouterReceiptParser` calls the network. To keep `ReceiptScanView` unit/widget-testable, it accepts optional injected callbacks:

- `scanDocument` (`DocumentScanner = Future<ScanResult?> Function()`, from `lib/data/services/receipt_ocr_service.dart`) — defaults to `defaultDocumentScanner`.
- `processOcr` (`OcrProcessor = Future<RecognizedText> Function(File imageFile)`, from `lib/data/services/receipt_ocr_service.dart`) — defaults to `defaultOcrProcessor`.
- `parseReceipt` (`ReceiptParser = Future<ParsedReceiptResult> Function(String preprocessedText)`, from `lib/ui/features/ocr/views/receipt_scan_view.dart`) — optional; `DashboardView` forwards `widget.receiptParser`, which `lib/main.dart` wires to `OpenRouterReceiptParser` when configured or `DisabledReceiptLlmParser` otherwise.

### Test & Fixture Coverage (63 Tests)

1. **`test/data/services/ocr_preprocessor_test.dart` (18 unit tests)**:
   - Covers empty/whitespace inputs, block-independent row rebuilding, deskewing via `line.angle` (degrees) and `cornerPoints` fallback, `0.0` tilt fallback when geometry is absent, fixed-anchor row chaining prevention, money-token OCR cleanup and non-money exclusions, confidence `?` markers, and row ID zero-padding (`>= 100` rows).
   - Runs 7 acceptance checks against the sample scan JSON fixtures in `test/fixtures/ocr_scans/`, including verifying that `15-51-53` splits `Net Amount` and `9,574.40` without geometry (legacy JSON fallback) and joins them onto one row when `angleOverride: -3.0` is supplied.
2. **`test/data/services/receipt_llm_parser_test.dart` (23 unit tests)**:
   - Covers missing API key and empty input guards, request URL/headers/payload, `--- LLM System Prompt ---` logging before the LLM call, valid and code-fenced JSON parsing, refusal/empty/invalid responses, `finish_reason: length` truncation handling, `reasoning_content`/`reasoning`/`reasoning_details` extraction, and HTTP `401`/`402`/`429`/`500`, timeout, and connection error mapping.
3. **`test/domain/models/parsed_receipt_test.dart` (10 unit tests)**:
   - Covers `fromJson`/`fromRawJson`, code-fence stripping, nullable fields, `flags`, exact 12-key order matching [receipt_extraction_prompt.md](receipt_extraction_prompt.md), type validation, and strict JSON Schema.
4. **`test/fixtures/ocr_scans/` (15 JSON fixtures)**:
   - Legacy receipt scans captured without `angle` and `cornerPoints`.
5. **`test/ui/features/ocr/receipt_scan_view_test.dart` (8 widget tests)**:
   - Uses `Completer`s for `scanDocument` and `processOcr` plus a captured `debugPrint` callback to verify `.scanning` (`'Scanning document...'`) -> `.processing` (`'Processing document...'`) transitions, `File` path forwarding, `printOcrResult` log output (including `confidence` formatting, `'n/a'` fallback, and `Pre-processed:` rows), route pop, and absence of `SnackBar`.
   - Verifies `scanDocument` returning `null` or an empty `images` list pops without invoking `processOcr` or showing a `SnackBar`.
   - Verifies exceptions thrown by `scanDocument` or `processOcr` skip downstream steps, show a `SnackBar` containing the error message, and pop back.
   - Verifies `parseReceipt` receives preprocessed OCR text, logs reasoning before parsed JSON on success, is skipped when OCR text is empty/whitespace, and logs provider/reasoning before failure details plus shows a `SnackBar` on parse failure.
6. **`test/ui/features/dashboard/views/widgets/dashboard_quick_cards_test.dart` (4 widget tests)**:
   - Tapping the `'Scan receipt'` camera button invokes `onScanTap` and does not invoke `onQuickAddTap`.
   - Tapping `'Quick Add Transaction'` invokes `onQuickAddTap` and does not invoke `onScanTap`.
   - Omitting `onScanTap` hides the camera button while keeping `onQuickAddTap` functional.
   - Tapping the `'Scan receipt'` button inside `DashboardView` navigates to `ReceiptScanView` (`'Scan Receipt'`).
