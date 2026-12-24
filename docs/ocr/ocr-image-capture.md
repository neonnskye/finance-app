# Image Capture (`cunning_document_scanner`)

Document capture is handled by [`cunning_document_scanner`](https://pub.dev/packages/cunning_document_scanner) (`^3.1.0` in `pubspec.yaml`), which provides automatic document corner/edge detection and perspective warping before passing the resulting image to ML Kit.

## Configuration (`lib/data/services/receipt_ocr_service.dart`)

`defaultDocumentScanner()` wraps `CunningDocumentScanner.scanDocuments`:

```dart
Future<ScanResult?> defaultDocumentScanner() {
  return CunningDocumentScanner.scanDocuments(
    noOfPages: 1,
    scannerSource: .cameraAndGallery,
  );
}
```

### Configuration Choices

- **`noOfPages: 1`**: Restricts each capture to a single page since receipts are processed one image at a time.
  - On Android's scanner and the iOS photo picker, the single-page limit is enforced interactively.
  - On the iOS document camera and Android gallery picker, extra pages beyond `1` are dropped by the plugin.
- **`scannerSource: .cameraAndGallery`** (`ScannerSource.cameraAndGallery` via Dart dot-shorthand): Allows the user to either capture a receipt with the camera or import an existing receipt photo from the device gallery.
- **Output (`ScanResult?`)**:
  - Returns `null` (or a `ScanResult` with an empty `images` list) when the user cancels; `ReceiptScanView` pops back immediately without running OCR or showing an error.
  - On success, `scanResult.images.first` holds the file path to the cropped, perspective-corrected image, which is wrapped in `File(scanResult.images.first)` and passed to `OcrProcessor`.

## Temp Cache Lifecycle

- `cunning_document_scanner` writes scanned images into a plugin-owned temporary cache directory.
- `finance_app` does **not** persist scanned receipt images or manually delete temp files after `printOcrResult` completes.
- If explicit cache cleanup is needed later (for example, after structured parsing finishes or on app/session cleanup), call `CunningDocumentScanner.cleanCache()`.

## Platform Requirements

- **Android (`android/app/build.gradle.kts`)**:
  - `minSdk = maxOf(flutter.minSdkVersion, 24)` — raised to ensure at least API 24 as required by `cunning_document_scanner`.
- **iOS (`ios/Runner/Info.plist`)**:
  - `NSCameraUsageDescription`: `"Take a photo for OCR recognition."` — required by iOS when opening the camera scanner.
  - `ios/Runner.xcodeproj/project.pbxproj` sets `IPHONEOS_DEPLOYMENT_TARGET = 15.0` (above the plugin's minimum requirement of iOS 13).
