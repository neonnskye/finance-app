# AGENTS.md

Flutter app (single package, no monorepo). Entry point is `lib/main.dart`; tests live in `test/`.
Follow these rules on every task. When docs and your memory disagree, the docs win.

## Commands

- `flutter pub get` — install dependencies (run before anything else after cloning)
- `flutter analyze` — static analysis (uses `flutter_lints` via `analysis_options.yaml`)
- `dart fix --dry-run` / `dart fix --apply` — preview / apply auto-fixes
- `dart format .` — format code
- `flutter test` — run all tests
- `flutter test test/widget_test.dart` — run a single test file
- `flutter test --plain-name "Counter increments smoke test"` — run a single test by name

## Project conventions and gotchas

- UI code imports `package:material_ui/material_ui.dart` — NOT `package:flutter/material.dart`. This is an intentional dependency (`material_ui: ^1.1.0` in `pubspec.yaml`); don't "fix" these imports or the app breaks.
- Dart SDK constraint is `^3.14.0`; the code uses newer dot-shorthand syntax (e.g. `.fromSeed(...)`, `.center`), so don't downgrade syntax for older Dart.
- `analysis_options.yaml` excludes `android/`, `ios/`, `web/`, and `build/` from analysis — treat those as generated/platform scaffolding; app logic belongs in `lib/`.
- Package is `publish_to: 'none'` — never `flutter pub publish`.

## Tools available

- **Dart and Flutter MCP server**: analysis, symbol resolution, tests, formatting, pub.dev search, `pubspec.yaml` management, and runtime inspection.
- **Context7 MCP**: current documentation for third-party packages.
- **Skills**: Flutter and Dart skills (widgets, navigation, responsive design, state management, testing, dependency resolution, static analysis fixes), plus any package skills installed for our dependencies.

## 1. Before writing or changing any code

1. **Check versions.** Read `pubspec.yaml` and `pubspec.lock` for the SDK and package versions in use. Never assume an API exists or has not changed.
2. **Check for a skill.** If a skill covers the task (widgets, navigation, state management, testing, etc.), load it and follow it.
3. **Verify SDK APIs.** For any Flutter or Dart symbol you are not certain about, use the Dart MCP server to resolve its signature and documentation. Do not rely on memory.
4. **Verify package APIs.** For any third-party package, query Context7 for documentation matching the version in `pubspec.lock` before using it. If the package ships a skill, prefer that.
5. **`material_ui` caveat.** Most online docs and examples assume `package:flutter/material.dart`. For anything imported from `material_ui`, resolve the symbol with the Dart MCP server against the installed package rather than copying from general Flutter docs, and confirm the API actually exists there.
6. **Prefer current APIs.** Never use deprecated or removed APIs. If you are unsure whether something is deprecated, look it up.
7. **Follow existing patterns.** Match the project's architecture, state management approach, naming, and file layout. Do not introduce a new pattern or package when an existing one covers the need.
8. **Dependencies.** Before adding a package, search pub.dev through the Dart MCP server, check maintenance status and compatibility, and add it with `flutter pub add` rather than editing `pubspec.yaml` by hand.

If you cannot find documentation for something, say so and ask rather than guessing.

## 2. While writing code

- Use `const` constructors and `final` locals wherever possible.
- Keep widgets small and composable; extract widgets into classes, not helper methods that return widgets.
- Always declare return types and avoid `dynamic`.
- Handle async properly: await futures, check `mounted` before using `BuildContext` after an await, and dispose controllers, streams, and subscriptions.
- Do not use `print`. Use the project's logging approach.
- Do not hand-edit generated files (`*.g.dart`, `*.freezed.dart`, etc.). Change the source and re-run code generation.
- When modifying Flutter widgets and an app is running, trigger hot reload to confirm the change works.

## 3. Verification (required before finishing any task)

1. Run the analyzer through the Dart MCP server (or `flutter analyze`). Result must be zero errors, zero warnings, and zero deprecated API uses.
2. Try `dart fix --dry-run`, then `dart fix --apply` for auto-fixable issues, and re-run analysis.
3. Run `dart format .`.
4. Run the relevant tests (and add or update tests for the behavior you changed). All must pass.
5. Report what you ran and the results. Do not claim success without having run these checks.

## 4. Hard rules

- Do not suppress a lint or error with `// ignore:` or `// ignore_for_file:` unless there is a real justification, and state that justification in a comment and in your summary.
- Do not weaken `analysis_options.yaml` (removing rules, downgrading errors, widening `exclude`) to make problems disappear.
- Do not delete or skip failing tests to get a passing run.
- Do not finish a task with analyzer problems or failing tests. If you are blocked, explain what is failing and why.
- Do not make unrelated changes or large refactors outside the scope of the request without asking first.
