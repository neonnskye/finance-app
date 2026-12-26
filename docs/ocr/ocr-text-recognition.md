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

Recognized text is written to the debug console via `debugPrint` in `String printOcrResult(RecognizedText recognizedText)`, which also returns the preprocessed row-ordered text for downstream parsing:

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
- **`Pre-processed:`**: Logs and returns the row-ordered output produced by `preprocessRecognizedText(recognizedText)`. See [ocr-preprocessing.md](ocr-preprocessing.md).

## Downstream LLM Parsing (`OpenRouterReceiptParser`)

`ReceiptScanView` forwards the non-empty preprocessed string returned by `printOcrResult` to the injected `parseReceipt` callback (wired in `lib/main.dart` to `OpenRouterReceiptParser` when `OpenRouterConfig.isConfigured`, or `DisabledReceiptLlmParser` otherwise):

- **Client & model**: Uses `openai_dart` (`^14.0.0`) against `https://openrouter.ai/api/v1` with default model `deepseek/deepseek-v4.1-flash-1017`, strict JSON Schema (`ParsedReceipt.jsonSchema`), and `OpenRouterReasoning(enabled: true, effort: 'low')`.
- **Prompt**: Embeds [receipt_extraction_prompt.md](receipt_extraction_prompt.md) verbatim as `receiptExtractionSystemPrompt` in `lib/data/services/receipt_llm_parser.dart`.
- **Logging & failures**: Logs provider (if present), reasoning (if non-blank), and either the pretty-printed `ParsedReceipt.toJson()` object or failure details (`kind`, optional `statusCode`, and `message`) to the terminal, showing a `SnackBar` on failure.

## Performance & Geometry Notes

- **Use `boundingBox` / line geometry over block order**: Receipts frequently place item descriptions on the left and prices on the right. ML Kit often groups left and right columns into separate `TextBlock` instances rather than reading row-by-row across the receipt. `preprocessRecognizedText` addresses this by deskewing with `angle` / `cornerPoints` and grouping lines by horizontal band (see [ocr-preprocessing.md](ocr-preprocessing.md)) before sending the rows to the LLM.
- **Performance**: On-device ML Kit recognition takes a few seconds on mobile hardware, which is why `ReceiptScanView` switches `_ScanStatusCard` to `'Processing document...'` while `processOcr` runs. If batch or multi-receipt scanning is introduced later, consider holding a single `TextRecognizer` instance in state and closing it in `dispose()` rather than creating and closing one per image.
