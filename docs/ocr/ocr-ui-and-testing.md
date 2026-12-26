# OCR UI & Testing

## Dashboard Entry Point

The OCR flow is launched from the Quick Add card on the dashboard:

- **`DashboardQuickCards`** (`lib/ui/features/dashboard/views/widgets/dashboard_quick_cards.dart`) accepts an optional `VoidCallback? onScanTap` alongside the required `VoidCallback onQuickAddTap`.
- **`_QuickAddTransactionCard`** wraps the card body in `Material` + `InkWell(onTap: onTap)`. In the top `Row`, it renders the `+` circle badge on the left and conditionally renders `_ScanReceiptButton(onTap: onScanTap!)` on the right when `onScanTap != null`.
- **`_ScanReceiptButton`** is a `40x40` circular button with `Icons.camera_alt_outlined`, a `'Scan receipt'` `Tooltip`, and its own `Material` + `InkWell(onTap: onTap)`. Because it has its own `InkWell` nested inside the card's `InkWell`, tapping the camera icon triggers only `onScanTap` and does **not** bubble to `onQuickAddTap`.
- **`DashboardView`** (`lib/ui/features/dashboard/views/dashboard_view.dart`) passes `onScanTap: () => _openReceiptScanScreen(context)`, which pushes `ReceiptScanView` onto the navigator stack via `MaterialPageRoute<void>`.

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
  ▼ printOcrResult(recognizedText)
saveOcrResult(recognizedText, imagePath: imageFile.path)
  │
  ├─ saveOcrResult() throws ──▶ SnackBar + Navigator.pop()
  │
  ▼
Navigator.pop()
```

### Implementation Details

- **Post-frame trigger**: `initState` schedules `_runScanAndOcr()` inside `WidgetsBinding.instance.addPostFrameCallback` with a `_hasStarted` flag and `mounted` check so the scanner opens once after the first frame without triggering navigation or `setState` mid-build.
- **`mounted` guards**: Checked before `setState`, `Navigator.of(context).pop()`, and `ScaffoldMessenger.of(context).showSnackBar(...)` after `await` (`scanDocument()`, `processOcr()`, and `saveOcrResult()`).
- **Cancellation**: Returning `null` or an empty `ScanResult.images` pops immediately without updating state to `.processing`, calling `processOcr`, or showing a `SnackBar`.
- **Error `SnackBar` across `pop()`**: On exception in scanning, OCR, or `saveOcrResult`, `_runScanAndOcr()` calls `ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to scan receipt: $error')))` immediately before `Navigator.of(context).pop()`. Because `ScaffoldMessenger.of(context)` resolves to `MaterialApp`'s root `ScaffoldMessenger`, the `SnackBar` remains visible on the previous route (such as `DashboardView`) after `ReceiptScanView` is popped.
- **Visual structure**: Uses `Scaffold` with `AtmosphericLimeGlow`, `FrostedSubpageTopBar(title: 'Scan Receipt')`, and a centered `_ScanStatusCard` (`SquircleInsetCard` with `CircularProgressIndicator` and status label).

## Testability Pattern & Widget Tests

Platform plugins (`cunning_document_scanner` and `google_mlkit_text_recognition`) rely on native channels unavailable in `flutter_test`. To keep `ReceiptScanView` unit/widget-testable, it accepts optional injected callbacks typed in `lib/data/services/receipt_ocr_service.dart`:

- `scanDocument` (`DocumentScanner = Future<ScanResult?> Function()`) — defaults to `defaultDocumentScanner`.
- `processOcr` (`OcrProcessor = Future<RecognizedText> Function(File imageFile)`) — defaults to `defaultOcrProcessor`.
- `saveOcrResult` (`OcrResultSaver = Future<File> Function(RecognizedText recognizedText, {String? imagePath})`) — defaults to `defaultOcrResultSaver`.

### Test & Fixture Coverage (30 Tests)

1. **`test/data/services/ocr_preprocessor_test.dart` (18 unit tests)**:
   - Covers empty/whitespace inputs, block-independent row rebuilding, deskewing via `line.angle` (degrees) and `cornerPoints` fallback, `0.0` tilt fallback when geometry is absent, fixed-anchor row chaining prevention, money-token OCR cleanup and non-money exclusions, confidence `?` markers, and row ID zero-padding (`>= 100` rows).
   - Runs 7 acceptance checks against the sample scan JSON fixtures in `test/fixtures/ocr_scans/`, including verifying that `15-51-53` splits `Net Amount` and `9,574.40` without geometry (legacy JSON fallback) and joins them onto one row when `angleOverride: -3.0` is supplied.
2. **`test/fixtures/ocr_scans/` (15 JSON fixtures)**:
   - Legacy saved receipt scans captured before `angle` and `cornerPoints` were added to `recognizedTextToJson`.
3. **`test/ui/features/ocr/receipt_scan_view_test.dart` (8 tests: 2 unit + 6 widget)**:
   - Unit-tests `recognizedTextToJson` (metadata, blocks, lines, `boundingBox`, `angle`, and `cornerPoints` including `null`/empty cases) and `saveOcrResultToDirectory` (recursive directory creation and pretty-printed JSON output).
   - Uses `Completer`s for `scanDocument` and `processOcr` plus a captured `debugPrint` callback to verify `.scanning` (`'Scanning document...'`) -> `.processing` (`'Processing document...'`) transitions, `File` path forwarding, `printOcrResult` log output (including `confidence` formatting, `'n/a'` fallback, and `Pre-processed:` rows), JSON saving, route pop, and absence of `SnackBar`.
   - Verifies `scanDocument` returning `null` or an empty `images` list pops without invoking `processOcr`, saving JSON, or showing a `SnackBar`.
   - Verifies exceptions thrown by `scanDocument`, `processOcr`, or `saveOcrResult` skip downstream steps, show a `SnackBar` containing the error message, and pop back.
4. **`test/ui/features/dashboard/views/widgets/dashboard_quick_cards_test.dart` (4 widget tests)**:
   - Tapping the `'Scan receipt'` camera button invokes `onScanTap` and does not invoke `onQuickAddTap`.
   - Tapping `'Quick Add Transaction'` invokes `onQuickAddTap` and does not invoke `onScanTap`.
   - Omitting `onScanTap` hides the camera button while keeping `onQuickAddTap` functional.
   - Tapping the `'Scan receipt'` button inside `DashboardView` navigates to `ReceiptScanView` (`'Scan Receipt'`).
