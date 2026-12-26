# Text Preprocessing (`ocr_preprocessor.dart`)

`lib/data/services/ocr_preprocessor.dart` converts raw ML Kit `RecognizedText` into compact, row-ordered text suitable for debugging and downstream LLM extraction.

## Function Signature

```dart
String preprocessRecognizedText(
  RecognizedText recognizedText, {
  double rowThresholdFactor = 0.5,
  double lowConfidenceThreshold = 0.5,
})
```

| Parameter | Default | Purpose |
| --- | --- | --- |
| `recognizedText` | required | Raw ML Kit output; block grouping and `recognizedText.text` order are ignored. |
| `rowThresholdFactor` | `0.5` | Multiplied by median line height (clamped to `>= 0.0`) to set the max vertical distance from a row's anchor for grouping lines into the same row. |
| `lowConfidenceThreshold` | `0.5` | Non-null `line.confidence` values strictly below this threshold append `?` to the emitted segment. |

Currently called from `printOcrResult` in `lib/data/services/receipt_ocr_service.dart`, which logs the result under `Pre-processed:` and returns it to `ReceiptScanView` for downstream LLM parsing.

## Processing Pipeline

1. **Line collection**: Flattens all `TextLine`s across `recognizedText.blocks`, dropping lines where `text.trim().isEmpty`. Returns `''` if none remain.
2. **Median line height**: Computes each line's height from the left edge of `cornerPoints` (`p[3] - p[0]`) when at least 4 points are present and the edge length is positive; otherwise falls back to `boundingBox.height`. Uses the median across all kept lines.
3. **Global tilt estimation (`_estimateTiltAngle`)**: Estimates a single page tilt angle in radians (clockwise positive in image coordinates where `+y` points downward), using a three-tier fallback (preferring wider lines with width/edge length `>= medianHeight * 2.0`):
   - **Priority 1 — `line.angle`**: Median of finite `line.angle` values converted from degrees to radians (Android ML Kit populates `Text.Line.getAngle()` in degrees; iOS returns `null`).
   - **Priority 2 — `line.cornerPoints`**: Median top-edge vector angle `atan2(p[1].y - p[0].y, p[1].x - p[0].x)` when `cornerPoints.length >= 2` and the edge length is positive.
   - **Priority 3 — Legacy fallback (`0.0`)**: Uses `0.0` radians when both `angle` and `cornerPoints` are absent (for example, legacy JSON captures saved before line geometry was serialized).
4. **Deskewing & row reconstruction**:
   - Rotates each line's `boundingBox.center` by `-tiltAngle`:
     - `deskewX = cx * cosA + cy * sinA`
     - `deskewY = -cx * sinA + cy * cosA`
   - Sorts lines by `(deskewY, deskewX, originalIndex)`.
   - Assigns each line to the closest existing row whose **fixed** `anchorY` satisfies `|deskewY - row.anchorY| <= rowThreshold`; otherwise starts a new row anchored at `item.deskewY`. Using a fixed anchor prevents runaway row chaining across evenly spaced lines.
   - Sorts rows by `meanY`, and lines within each row by `(deskewX, boundingBox.left, originalIndex)`.
5. **Money-token OCR cleanup (`_cleanAmounts`)**:
   - Matches unambiguous money-like tokens with an optional case-insensitive currency prefix (`LKR`, `Rs`/`Rs.`, `USD`, `EUR`, `GBP`, `INR`, `SGD`, `AUD`) and optional `-`, integer digits/thousands groups, a separator (`.` or `,` with optional surrounding spaces), and exactly 2 fractional characters (`[0-9SOo]{2}`).
   - Leaves tokens unchanged if:
     - they look like fractional-second time strings (`:<dd>.<dd>` with no prefix, e.g. `12:30.00`),
     - total digits do not strictly exceed total OCR letters (`S`, `O`, `o`), or
     - there is no prefix and the integer part contains zero digits (e.g. `SO.OO`, `OO.00`).
   - For accepted tokens, removes whitespace inside the integer part, normalizes thousands-group `.` to `,`, maps `S -> 5` and `O`/`o -> 0`, and emits `<prefix><cleanedInt>.<cleanedDec>`.
6. **Output formatting**:
   - Emits one row per line as `r01 | seg1 | seg2`.
   - Row IDs are zero-padded to `max(2, rows.length.toString().length)` (e.g. `r01`–`r99`, `r001`–`r100`).
   - Appends `?` to any segment where `line.confidence != null && line.confidence < lowConfidenceThreshold` (leaves `null` confidence unmarked).

## Example Output

```text
r01 | KEELLS SUPER | TOTAL 1250.00
r02 | Item? | 1 | 450.00
r03 | GRAND TOTAL: 16,741.01
```

## Tests & Fixtures

- **Unit tests**: `test/data/services/ocr_preprocessor_test.dart` (18 tests covering empty/whitespace input, row rebuilding, deskew via `line.angle` and `cornerPoints`, `0.0` legacy fallback, fixed-anchor chaining prevention, money-token cleaning and non-money exclusions, confidence markers, row ID padding, and 7 fixture-based acceptance checks).
- **Sample scan fixtures**: `test/fixtures/ocr_scans/` (15 legacy JSON receipt scans captured without `angle` and `cornerPoints`). The acceptance tests verify both legacy fallback behavior (for example, `15-51-53` splits `Net Amount` and `9,574.40` without geometry) and deskewed alignment (`15-51-53` keeps them on one row when `angleOverride: -3.0` is supplied).
