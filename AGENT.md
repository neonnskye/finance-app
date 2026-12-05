# FinPulse — Team Architecture & Planning Index

## 1. Project Overview

FinPulse is a clean-restart Flutter + Dart personal budgeting app.
Each developer builds their own module independently as a working demo behind a mock data interface, without depending on unfinished code or editing other people's folders. Every module plugs into one shared Drift database later without a rewrite.

**Current progress in repo:**
- `origin/asset_mgmt` (Kevin + Leader): Material 3 dark-lime theme, Drift v1 (`account_entries`), Accounts CRUD, Dashboard, and Profile (some hardcoded UI values remain).
- `transaction` (Kavinda): Initial green `AddExpenseSheet` modal hooked to Dashboard with an empty `onConfirm` callback.
- `sms-parser` (Dharini): Complete standalone `lib/sms_parser/` demo with 7 test files (in-memory storage).
- Not started yet: Onboarding/Tutorials, Budgets, Transactions DB/NLP, Analytics (all 8 screens), OCR/Excel/PDF imports, Goals, SQLCipher, and PowerSync/Supabase.

---

## 2. Tech Stack & Database Rules

**Stack:** Flutter + Dart (`^3.14.0`, `package:material_ui/material_ui.dart`, Material 3 Dark Mode), Drift (SQLite), SQLCipher, PowerSync, Supabase PostgreSQL, App Documents (local files), Flutter Secure Storage.

**The 3 Database Rules (mandatory for every table):**
1. **UUIDs for record IDs** (`TEXT` UUID v4 primary keys — no auto-increment or hardcoded IDs).
2. **Integers for money** (`INTEGER` minor units, e.g., cents — never `REAL`/`double`/`float`).
3. **UTC timestamps** (`INTEGER` UTC epoch ms — convert to local time only when grouping or displaying).

There is **ONE** shared Drift database (`lib/data/database/app_database.dart`). Full table matrix and migration order: [docs/plans/00-shared-database.md](docs/plans/00-shared-database.md).

---

## 3. Team Ownership & Plan Links

| Person | Responsibility | Plan File | Folders Owned |
| --- | --- | --- | --- |
| **Kevin** | Onboarding, tutorials, Dashboard, Accounts & Profile | [docs/plans/kevin.md](docs/plans/kevin.md) | `lib/features/onboarding/`, `lib/ui/features/{dashboard,accounts,profile}/`, `lib/data/repositories/account_repository.dart`, `test/onboarding/` |
| **Dhar** | Zero-based budget operations, rollover & deficits *(+ `sms_parser` handoff TBD)* | [docs/plans/dhar.md](docs/plans/dhar.md) | `lib/features/budget/`, `test/budget/` *(+ existing `lib/sms_parser/`)* |
| **Dulmini** | Analytics calculations, regression predictions, anomaly detection & exports | [docs/plans/dulmini.md](docs/plans/dulmini.md) | `lib/features/analytics/`, `test/analytics/` |
| **Team leader** | OCR, Excel/PDF reading, dedupe, imports, Goals, Financial Score & DB/core gatekeeper | [docs/plans/team-leader.md](docs/plans/team-leader.md) | `lib/features/imports/`, `lib/features/goals/`, `lib/data/database/`, `lib/ui/core/`, `lib/main.dart`, `test/{imports,goals}/` |
| **Paru** | Transaction management, canonical schema, NLP categorization & recurring detection | [docs/plans/paru.md](docs/plans/paru.md) | `lib/features/transactions/`, `test/transactions/` |

- Shared Database & Migration Plan: [docs/plans/00-shared-database.md](docs/plans/00-shared-database.md)
- Flutter/Dart Coding Style & Verification Commands: [AGENTS.md](AGENTS.md)

---

## 4. Shared Team Rules

1. **Branching:** Each person works on their own `test/<name>-<feature>` branch created from the agreed shared development branch.
2. **Strict folder ownership:** Never edit files inside another person's folder. Use interfaces and small integration PRs.
3. **Mock data behind interfaces only:** Never hardcode mock lists or numbers directly inside UI widgets or ViewModels.
4. **No unapproved DB edits:** All new Drift tables need leader approval and merge sequentially (v2 -> v7) per [00-shared-database.md](docs/plans/00-shared-database.md).
5. **Verify before PR:** Run `dart fix --apply`, `dart format .`, `flutter analyze`, and `flutter test` (see [AGENTS.md](AGENTS.md)).

---

## 5. Combined Open Questions (Owner / Leader to Confirm)

### Shared & Database ([00-shared-database.md](docs/plans/00-shared-database.md))
1. **Agreed dev branch:** Will everyone branch from `dev` or `main` (and when do `asset_mgmt`, `transaction`, and `sms-parser` merge in)? *(Team leader)*
2. **Minor units & currency casing:** Use 1/100 minor units (cents) for all currencies including LKR, and standardize currency codes to uppercase `'LKR'` or lowercase `'lkr'`? *(Team leader & Paru)*
3. **Sync columns:** Include `user_id`, `created_at_utc`, `updated_at_utc`, and `deleted_at_utc` on every synced table starting at v2? *(Team leader)*
4. **Goal link storage:** Store `goal_id` on `transactions`, only in `goal_contributions`, or both? *(Paru, Team leader, Dulmini)*

### Kevin ([kevin.md](docs/plans/kevin.md))
5. **Cashback on Dashboard:** Keep `cashback_minor` in `transactions`, or remove cashback from Dashboard tiles? *(Kevin & Paru)*
6. **CRIB vs Financial Score:** Bind Profile's CRIB Score stat to Team leader's FinPulse Financial Score? *(Kevin & Team leader)*
7. **Bank import confirmation & Budget tab:** Who owns the shared import confirmation screen, and where does `AccountsView` live once `AppNavTab.budget` opens Dhar's Budget screen? *(Kevin, Dhar, Team leader)*

### Dhar ([dhar.md](docs/plans/dhar.md))
8. **`lib/sms_parser/` handoff:** Does Dharini's completed `lib/sms_parser/` stay under Dhar, move to Team leader's `imports`, or feed Paru's `transactions` directly? *(Dhar, Team leader, Paru)*
9. **Deficit rollover & income pool:** Carry negative category balances into next month or deduct from next month's "Ready to Assign"? Auto-fill `total_income_minor` from transactions or allow manual planned income? *(Dhar)*
10. **Templates & shared budgets:** Are shared budgets (multi-user RLS) in MVP or Phase 2, and do templates store fixed minor amounts or percentages? *(Dhar & Team leader)*

### Dulmini ([dulmini.md](docs/plans/dulmini.md))
11. **Missing Analytics designs:** Where are the design images for the 8 Analytics screens (`design/` folder is missing from the repo)? *(Dulmini & Team leader)*
12. **Anomaly SD formula & multi-currency:** Use population SD (`÷ n`) or sample SD (`÷ (n - 1)`), and filter analytics to one selected currency or apply FX conversion? *(Dulmini & Team leader)*
13. **Chart/export packages & App Settings:** Approve `fl_chart`, `pdf`, `excel`, `csv`? Confirm whether Dulmini or Kevin owns Daily Check-ins and App Settings. *(Dulmini, Kevin, Team leader)*

### Paru ([paru.md](docs/plans/paru.md))
14. **`transaction` branch (`KAVINDA`) & transfers:** Confirm Kavinda's role with Paru and moving `add_expense_sheet.dart` into `lib/features/transactions/`. Should transfers use `to_account_id` or two linked rows? *(Paru & Team leader)*
15. **NLP & extended scope:** Is on-device Naive Bayes / weighted token scoring enough for MVP (vs TFLite), and are `debts`, `reminders`, and `investments` MVP or Phase 2? *(Paru & Team leader)*

### Team Leader ([team-leader.md](docs/plans/team-leader.md))
16. **Packages, platforms & cloud setup:** Approve OCR/Excel/PDF packages, confirm whether Goals & Financial Score stay under Team leader, confirm mobile-only vs Web for SQLCipher, and share Supabase/PowerSync timeline. *(Team leader)*
