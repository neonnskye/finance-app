# AGENTS.md

Flutter app (single package, no monorepo). Entry point is `lib/main.dart`; tests live in `test/`.

## Commands

- `flutter pub get` — install dependencies (run before anything else after cloning)
- `flutter analyze` — static analysis (uses `flutter_lints` via `analysis_options.yaml`)
- `flutter test` — run all tests
- `flutter test test/widget_test.dart` — run a single test file
- `flutter test --plain-name "Counter increments smoke test"` — run a single test by name

## Conventions and gotchas

- UI code imports `package:material_ui/material_ui.dart` — NOT `package:flutter/material.dart`. This is an intentional dependency (`material_ui: ^1.1.0` in `pubspec.yaml`); don't "fix" these imports or the app breaks.
- Dart SDK constraint is `^3.14.0`; the code uses newer dot-shorthand syntax (e.g. `.fromSeed(...)`, `.center`), so don't downgrade syntax for older Dart.
- `analysis_options.yaml` excludes `android/`, `ios/`, `web/`, and `build/` from analysis — treat those as generated/platform scaffolding; app logic belongs in `lib/`.
- Package is `publish_to: 'none'` — never `flutter pub publish`.
