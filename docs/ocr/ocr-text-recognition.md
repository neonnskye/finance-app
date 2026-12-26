# Text Recognition (`google_mlkit_text_recognition`)

On-device OCR is handled by [`google_mlkit_text_recognition`](https://pub.dev/packages/google_mlkit_text_recognition) (`^1.0.3` in `pubspec.yaml`), backed by Google ML Kit Text Recognition v2 on Android and Apple Vision / ML Kit on iOS.

## Implementation (`lib/data/services/receipt_ocr_service.dart`)

`defaultOcrProcessor(File imageFile)` runs text recognition on the scanned file:

```dart
Future<RecognizedText> defaultOcrProcessor(File imageFile) async {
  final InputImage inputImage = .fromFile(imageFile);
  final TextRecognizer textRecognizer = TextRecognizer(script: .latin);
  try {
    return await textRecognizer.processImage(inputImage);
  } finally {
    await textRecognizer.close();
  }
}
```

### Key Details

- **Input (`InputImage.fromFile`)**: Uses `.fromFile(imageFile)` directly from the path returned by `cunning_document_scanner`, avoiding loading raw image bytes into Dart memory.
- **Script (`TextRecognitionScript.latin`)**: Uses `script: .latin`. On Android, `com.google.mlkit:text-recognition` (Latin) is bundled by the plugin; other scripts (`chinese`, `devanagiri`, `japanese`, `korean`) are `compileOnly` in the plugin's Gradle configuration and would require adding their native dependencies to `android/app/build.gradle.kts` if needed later.
- **Resource cleanup**: `textRecognizer.close()` is always awaited in `finally` so native recognizer resources are released after every scan, even when `processImage` throws.

## Terminal Logging Format (`printOcrResult`)

Recognized text is currently written to the debug console via `debugPrint` in `printOcrResult(RecognizedText recognizedText)`:

```text
=== Receipt OCR Result ===
Full text:
<recognizedText.text>
Block count: <recognizedText.blocks.length>
Block 0: <block.text>
  Line 0 (confidence: 0.95): <line.text>
  Line 1 (confidence: n/a): <line.text>
Pre-processed:
r01 | <seg1> | <seg2>
==========================
```

- **`recognizedText.text`**: Full recognized text string.
- **`recognizedText.blocks`**: Iterated by index (`Block $i`), printing `block.text` and each child `TextLine` (`Line $j`).
- **Android vs. iOS `confidence`**: `TextLine.confidence` (along with `angle`) is populated on Android and `null` on iOS. `printOcrResult` formats non-null values with `toStringAsFixed(2)` and falls back to `'n/a'` when `null`.
- **`Pre-processed:`**: Logs the row-ordered output returned by `preprocessRecognizedText(recognizedText)`. See [ocr-preprocessing.md](ocr-preprocessing.md).

## Persistent JSON Cache Output (`defaultOcrResultSaver`)

After `printOcrResult(recognizedText)` runs, `ReceiptScanView` awaits `saveOcrResult` (defaulting to `defaultOcrResultSaver`), which persists pretty-printed JSON via `recognizedTextToJson` and `saveOcrResultToDirectory` to:

```text
<cacheDir>/ocr_scans/scan_<timestamp>.json
```

Where `<cacheDir>` is resolved via `path_provider`'s `getExternalCacheDirectories().first` on Android (with `getApplicationCacheDirectory()` fallback) and `getApplicationCacheDirectory()` on iOS/other platforms, and `<timestamp>` is a filesystem-safe ISO-8601 timestamp (e.g. `2026-04-12T10-30-45-123Z`).

Each file contains `scannedAt` (ISO-8601), `imagePath`, `text`, and `blocks` (with `text`, `boundingBox` `{left, top, right, bottom}`, and `lines`). Each serialized `TextLine` contains:

- `text` (`String`)
- `confidence` (`double?`)
- `angle` (`double?` — degrees on Android, `null` on iOS)
- `boundingBox` (`{left, top, right, bottom}`)
- `cornerPoints` (`List<{x: int, y: int}>`, serialized via `_pointToJson`; may be empty when absent)

The exact file path is also logged via `debugPrint('OCR result saved to: ${file.path}')`.

### Inspecting / Pulling Saved JSON Files

- **Android (`/Android/data/<applicationId>/cache/ocr_scans/`)**:
  - Directly accessible via Shizuku + ZArchiver, Android Studio **Device Explorer** (`/storage/emulated/0/Android/data/<applicationId>/cache/ocr_scans/`), or `adb pull` without needing `run-as`:
    ```sh
    adb pull /storage/emulated/0/Android/data/<applicationId>/cache/ocr_scans/ .
    ```
- **iOS (Xcode / Simulator Container)**:
  - On a physical device, open Xcode **Devices and Simulators**, select the app, click the gear icon -> **Download Container...**, and inspect `AppData/Library/Caches/ocr_scans/` inside the `.xcappdata` bundle.
  - On the iOS Simulator, inspect the path printed by `OCR result saved to: ...` directly on macOS.

## Notes for Future Transaction & Bill Parsing

- **Use `boundingBox` / line geometry over block order**: Receipts frequently place item descriptions on the left and prices on the right. ML Kit often groups left and right columns into separate `TextBlock` instances rather than reading row-by-row across the receipt. `preprocessRecognizedText` addresses this by deskewing with `angle` / `cornerPoints` and grouping lines by horizontal band (see [ocr-preprocessing.md](ocr-preprocessing.md)); downstream structured parsing should consume that row-ordered output or `TextLine`/`TextElement` geometry directly.
- **Performance**: On-device ML Kit recognition takes a few seconds on mobile hardware, which is why `ReceiptScanView` switches `_ScanStatusCard` to `'Processing document...'` while `processOcr` runs. If batch or multi-receipt scanning is introduced later, consider holding a single `TextRecognizer` instance in state and closing it in `dispose()` rather than creating and closing one per image.
