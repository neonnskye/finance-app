# AGENTS.md

Flutter app (single package, no monorepo). Entry point is `lib/main.dart`; tests live in `test/`.

## Commands

- `flutter pub get` — install dependencies
- `flutter analyze` — static analysis (`flutter_lints` via `analysis_options.yaml`)
- `dart fix --apply` — apply auto-fixes
- `dart format .` — format code
- `flutter test` — run all tests
- `flutter test test/widget_test.dart` — run a single test file
- `flutter test --plain-name "Counter increments smoke test"` — run a single test by name

## Project conventions

- **Material UI:** UI code imports `package:material_ui/material_ui.dart` (the current default Material package as of 2026), not `package:flutter/material.dart`. Your training data may predate this; don't "fix" these imports, and don't second-guess or re-verify `material_ui` APIs unless you hit an actual analyzer error.
- **Dart SDK:** `^3.14.0`. Dot-shorthand syntax (e.g. `.fromSeed(...)`, `.center`) is expected; don't downgrade it.
- **Analysis:** `android/`, `ios/`, `web/`, and `build/` are excluded and treated as generated scaffolding. App logic belongs in `lib/`.
- **Publishing:** `publish_to: 'none'`. Never run `flutter pub publish`.
- **Versions:** `pubspec.yaml` / `pubspec.lock` are the source of truth. Only read them when a task depends on a specific version.

## Tools

- **Dart and Flutter MCP server:** analysis, symbol resolution, tests, formatting, pub.dev search, `pubspec.yaml` management.
- **Context7 MCP:** current docs for third-party packages.
- **Skills:** Flutter/Dart skills (widgets, navigation, state management, testing, etc.) plus any package skills for our dependencies.

## Before coding

1. **Check for a skill** that covers the task (widgets, navigation, state management, testing, etc.). Load it and follow it.
2. **Look things up only when unsure.** If you're not certain a Flutter/Dart/package API exists or isn't deprecated, resolve it with the Dart MCP server or Context7. Don't look up APIs you already know well.
3. **Follow existing patterns.** Match the project's architecture, state management, naming, and file layout. Don't introduce a new pattern or package when an existing one covers the need.
4. **Adding a package:** check pub.dev via the Dart MCP server, then use `flutter pub add` (don't hand-edit `pubspec.yaml`).

If you can't find documentation for something, say so and ask rather than guessing.

## Code style

- Use `const` constructors and `final` locals where possible.
- Keep widgets small; extract widgets into classes, not helper methods that return widgets.
- Declare return types; avoid `dynamic`.
- Await futures, check `mounted` before using `BuildContext` after an await, and dispose controllers, streams, and subscriptions.
- No `print`; use the project's logging approach.
- Don't hand-edit generated files (`*.g.dart`, `*.freezed.dart`, etc.). Change the source and re-run code generation.
- Don't use deprecated or removed APIs.

## Verification (before finishing)

Run once at the end of the task, not after every edit:

1. `dart fix --apply`, then `dart format .`
2. `flutter analyze`: zero errors, warnings, and deprecation uses.
3. `flutter test`: all pass. Add or update tests for behavior you changed.
4. Briefly report what you ran and the results.

## Hard rules

- No `// ignore:` / `// ignore_for_file:` without a real justification, stated in a comment and in your summary.
- Don't weaken `analysis_options.yaml` (removing rules, downgrading errors, widening `exclude`).
- Don't delete or skip failing tests to get a passing run.
- Don't finish with analyzer problems or failing tests. If blocked, explain what's failing and why.
- No unrelated changes or large refactors without asking first.
