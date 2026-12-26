import 'dart:io';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:finance_app/data/database/app_database.dart';
import 'package:finance_app/data/repositories/account_repository.dart';
import 'package:finance_app/data/repositories/budget_repository.dart';
import 'package:finance_app/data/repositories/category_repository.dart';
import 'package:finance_app/data/repositories/transaction_repository.dart';
import 'package:finance_app/domain/models/category.dart';
import 'package:finance_app/domain/models/currency.dart';
import 'package:finance_app/domain/models/monthly_budget_summary.dart';
import 'package:finance_app/ui/features/budget/view_models/monthly_budget_view_model.dart';

/// Creates an authentic pre-v8 (schema version 7) SQLite database populated
/// with existing accounts, categories, SMS settings, account mappings, learned
/// templates, and transactions to verify non-destructive `v7 -> v8` migration.
NativeDatabase _buildV7DatabaseExecutor() {
  return NativeDatabase.memory(
    setup: (db) {
      db.execute('PRAGMA user_version = 7;');
      db.execute('''
        CREATE TABLE account_entries (
          id TEXT NOT NULL PRIMARY KEY,
          name TEXT NOT NULL,
          subtitle TEXT,
          color INTEGER NOT NULL,
          balance REAL NOT NULL,
          balance_minor INTEGER NOT NULL DEFAULT 0,
          currency TEXT NOT NULL,
          type TEXT NOT NULL,
          transaction_count INTEGER NOT NULL DEFAULT 0,
          is_primary INTEGER NOT NULL DEFAULT 0,
          created_at INTEGER NOT NULL
        );
      ''');
      db.execute('''
        CREATE TABLE sms_sync_settings (
          id TEXT NOT NULL PRIMARY KEY,
          is_enabled INTEGER NOT NULL DEFAULT 0,
          sync_mode TEXT NOT NULL DEFAULT 'review',
          min_auto_sync_confidence REAL NOT NULL DEFAULT 0.85,
          boc_enabled INTEGER NOT NULL DEFAULT 1,
          show_post_record_alerts INTEGER NOT NULL DEFAULT 1,
          raw_sms_retention_days INTEGER NOT NULL DEFAULT 7,
          last_processed_at INTEGER,
          updated_at INTEGER NOT NULL
        );
      ''');
      db.execute('''
        CREATE TABLE sms_account_mappings (
          id TEXT NOT NULL PRIMARY KEY,
          bank_format TEXT NOT NULL,
          account_reference_normalized TEXT NOT NULL DEFAULT '',
          account_id TEXT NULL REFERENCES account_entries(id) ON DELETE CASCADE,
          target_account_type TEXT NULL,
          allow_auto_sync INTEGER NOT NULL DEFAULT 0,
          is_active INTEGER NOT NULL DEFAULT 1,
          created_at INTEGER NOT NULL,
          UNIQUE(bank_format, account_reference_normalized)
        );
      ''');
      db.execute('''
        CREATE TABLE pending_sms_transactions (
          id TEXT NOT NULL PRIMARY KEY,
          exact_fingerprint TEXT NOT NULL UNIQUE,
          notification_key TEXT NOT NULL,
          sender TEXT NOT NULL,
          bank_format TEXT NOT NULL,
          bank_name TEXT NOT NULL,
          transaction_type TEXT NOT NULL,
          amount_minor INTEGER NOT NULL,
          currency TEXT NOT NULL,
          account_reference TEXT,
          available_balance_minor INTEGER,
          description TEXT NOT NULL,
          occurred_at INTEGER NOT NULL,
          raw_sms TEXT,
          confidence REAL NOT NULL,
          validation_errors_json TEXT NOT NULL,
          validation_warnings_json TEXT NOT NULL,
          matched_account_id TEXT REFERENCES account_entries(id) ON DELETE SET NULL,
          match_confidence TEXT NOT NULL,
          is_possible_duplicate INTEGER NOT NULL DEFAULT 0,
          possible_duplicate_of_id TEXT,
          status TEXT NOT NULL DEFAULT 'pending',
          parsing_source TEXT,
          template_id TEXT,
          template_version INTEGER,
          notification_received_at INTEGER,
          created_at INTEGER NOT NULL,
          resolved_at INTEGER
        );
      ''');
      db.execute('''
        CREATE TABLE transaction_entries (
          id TEXT NOT NULL PRIMARY KEY,
          account_id TEXT NOT NULL REFERENCES account_entries(id) ON DELETE RESTRICT,
          transaction_type TEXT NOT NULL,
          amount_minor INTEGER NOT NULL,
          currency TEXT NOT NULL,
          bank_name TEXT NOT NULL,
          account_reference TEXT,
          available_balance_minor INTEGER,
          description TEXT NOT NULL,
          category TEXT NOT NULL DEFAULT 'bills',
          occurred_at INTEGER NOT NULL,
          source TEXT NOT NULL,
          pending_sms_id TEXT UNIQUE REFERENCES pending_sms_transactions(id) ON DELETE SET NULL,
          sms_dedup_key TEXT UNIQUE,
          parsing_source TEXT,
          template_id TEXT,
          template_version INTEGER,
          notification_received_at INTEGER,
          created_at INTEGER NOT NULL,
          updated_at INTEGER NOT NULL
        );
      ''');
      db.execute(
        'CREATE INDEX idx_txn_account_occurred ON transaction_entries(account_id, occurred_at);',
      );
      db.execute('''
        CREATE TABLE category_entries (
          id TEXT NOT NULL PRIMARY KEY,
          name TEXT NOT NULL,
          subtitle TEXT NOT NULL DEFAULT '',
          icon_name TEXT NOT NULL,
          color_hex TEXT NOT NULL,
          badge_background_hex TEXT,
          icon_color_hex TEXT,
          type TEXT NOT NULL,
          sort_order INTEGER NOT NULL DEFAULT 0
        );
      ''');
      db.execute('''
        CREATE TABLE learned_sms_templates (
          id TEXT NOT NULL PRIMARY KEY,
          owner_user_id TEXT NOT NULL DEFAULT 'local_user',
          associated_account_id TEXT NULL REFERENCES account_entries(id) ON DELETE SET NULL,
          template_fingerprint TEXT NOT NULL,
          bank_format TEXT NOT NULL,
          extraction_spec_json TEXT NOT NULL,
          structural_preview TEXT NOT NULL,
          template_version INTEGER NOT NULL DEFAULT 1,
          template_group_id TEXT NOT NULL,
          superseded_template_id TEXT,
          lifecycle_status TEXT NOT NULL DEFAULT 'candidate',
          source TEXT NOT NULL DEFAULT 'learned_template',
          success_count INTEGER NOT NULL DEFAULT 0,
          failure_count INTEGER NOT NULL DEFAULT 0,
          consecutive_failure_count INTEGER NOT NULL DEFAULT 0,
          created_at INTEGER NOT NULL,
          updated_at INTEGER NOT NULL,
          approved_at INTEGER,
          suspended_at INTEGER,
          retired_at INTEGER,
          UNIQUE(owner_user_id, template_fingerprint),
          UNIQUE(owner_user_id, template_group_id, template_version)
        );
      ''');
      db.execute(
        'CREATE INDEX idx_learned_templates_owner_bank_status ON learned_sms_templates(owner_user_id, bank_format, lifecycle_status);',
      );
      db.execute(
        'CREATE INDEX idx_learned_templates_bank_status ON learned_sms_templates(bank_format, lifecycle_status);',
      );
      db.execute(
        'CREATE INDEX idx_learned_templates_group_version ON learned_sms_templates(template_group_id, template_version);',
      );

      db.execute('''
        INSERT INTO account_entries
          (id, name, subtitle, color, balance, balance_minor, currency, type, transaction_count, is_primary, created_at)
        VALUES
          ('acc_v7_boc', 'Bank of Ceylon', 'Savings •••• 906', 4294309365, 250000.0, 25000000, 'lkr', 'bank', 1, 1, 1000);
      ''');
      db.execute('''
        INSERT INTO category_entries
          (id, name, subtitle, icon_name, color_hex, badge_background_hex, icon_color_hex, type, sort_order)
        VALUES
          ('groceries', 'Groceries', 'Needs', 'shopping_cart', '#22C55E', '#DCFCE7', '#15803D', 'expense', 0),
          ('savings_v7', 'Emergency Fund', 'Savings', 'savings', '#F97316', '#FFEDD5', '#C2410C', 'expense', 1);
      ''');
      db.execute('''
        INSERT INTO transaction_entries
          (id, account_id, transaction_type, amount_minor, currency, bank_name, description, category, occurred_at, source, created_at, updated_at)
        VALUES
          ('tx_v7_1', 'acc_v7_boc', 'debit', 1250000, 'LKR', 'Bank of Ceylon', 'Keells Super', 'groceries', 1796500000000, 'manual', 1000, 1000);
      ''');
    },
  );
}

void main() {
  final DateTime dec2026 = DateTime(2026, 12, 15, 10, 0);
  final DateTime jan2027 = DateTime(2027, 1, 15, 10, 0);

  group(
    'DriftBudgetRepository SQLite CRUD, constraints, and month isolation',
    () {
      late AppDatabase db;
      late DriftBudgetRepository budgetRepo;
      late DriftCategoryRepository categoryRepo;

      setUp(() {
        db = AppDatabase(NativeDatabase.memory(), true);
        budgetRepo = DriftBudgetRepository(database: db);
        categoryRepo = DriftCategoryRepository(database: db);
      });

      tearDown(() async {
        await db.close();
      });

      test('saves and retrieves monthly income, category allocations, and fixed bills without duplicates', () async {
        await budgetRepo.saveMonthlyIncome(
          year: 2026,
          month: 12,
          currency: Currency.lkr,
          incomeMinor: 30000000,
        );
        await budgetRepo.saveMonthlyIncome(
          year: 2026,
          month: 12,
          currency: Currency.lkr,
          incomeMinor: 35000000,
        );

        await budgetRepo.upsertCategoryAllocation(
          year: 2026,
          month: 12,
          currency: Currency.lkr,
          categoryId: 'groceries',
          assignedMinor: 4500000,
        );
        await budgetRepo.upsertCategoryAllocation(
          year: 2026,
          month: 12,
          currency: Currency.lkr,
          categoryId: 'groceries',
          assignedMinor: 5000000,
        );

        const FixedBillBudgetItem rent = FixedBillBudgetItem(
          id: 'fixed_rent',
          name: 'Apartment Rent',
          billerName: 'Colombo Towers',
          dueDayOfMonth: 5,
          categoryLabel: 'Housing',
          iconName: 'home',
          colorHex: '#2563EB',
          badgeBackgroundHex: '#DBEAFE',
          iconColorHex: '#1D4ED8',
          amountMinor: 12000000,
        );
        await budgetRepo.upsertFixedBill(
          year: 2026,
          month: 12,
          currency: Currency.lkr,
          bill: rent,
        );
        await budgetRepo.upsertFixedBill(
          year: 2026,
          month: 12,
          currency: Currency.lkr,
          bill: rent.copyWith(amountMinor: 12500000),
        );

        final MonthlyBudgetPlanSnapshot? loaded = await budgetRepo
            .getMonthlyBudgetPlan(year: 2026, month: 12);
        expect(loaded, isNotNull);
        expect(loaded!.monthKey, '2026-12');
        expect(loaded.monthlyIncomeMinor, 35000000);
        expect(loaded.categoryAllocationsMinor, <String, int>{
          'groceries': 5000000,
        });
        expect(loaded.fixedBills, hasLength(1));
        expect(loaded.fixedBills.single.name, 'Apartment Rent');
        expect(loaded.fixedBills.single.billerName, 'Colombo Towers');
        expect(loaded.fixedBills.single.dueDayOfMonth, 5);
        expect(loaded.fixedBills.single.amountMinor, 12500000);

        // Verify exact row counts in SQLite (no duplicate rows).
        final QueryRow planCount = await db
            .customSelect('SELECT COUNT(*) AS cnt FROM monthly_budget_plans')
            .getSingle();
        expect(planCount.read<int>('cnt'), 1);

        final QueryRow allocCount = await db
            .customSelect(
              'SELECT COUNT(*) AS cnt FROM monthly_category_allocations',
            )
            .getSingle();
        expect(allocCount.read<int>('cnt'), 1);

        final QueryRow billCount = await db
            .customSelect('SELECT COUNT(*) AS cnt FROM monthly_fixed_bills')
            .getSingle();
        expect(billCount.read<int>('cnt'), 1);
      });

      test('cascades category deletion to monthly_category_allocations and deletes fixed bills cleanly', () async {
        const CategoryItem customCategory = CategoryItem(
          id: 'budget_investments_custom',
          name: 'Index Funds',
          subtitle: 'Investments',
          iconName: 'trending_up',
          colorHex: '#3B82F6',
          badgeBackgroundHex: '#DBEAFE',
          iconColorHex: '#1D4ED8',
          type: TransactionType.expense,
          sortOrder: 99,
        );
        await categoryRepo.addCategory(customCategory);
        await budgetRepo.saveMonthlyIncome(
          year: 2026,
          month: 12,
          currency: Currency.lkr,
          incomeMinor: 20000000,
        );
        await budgetRepo.upsertCategoryAllocation(
          year: 2026,
          month: 12,
          currency: Currency.lkr,
          categoryId: customCategory.id,
          assignedMinor: 4000000,
        );
        await budgetRepo.upsertFixedBill(
          year: 2026,
          month: 12,
          currency: Currency.lkr,
          bill: const FixedBillBudgetItem(
            id: 'fixed_wifi',
            name: 'Fiber Internet',
            iconName: 'wifi',
            colorHex: '#22C55E',
            badgeBackgroundHex: '#DCFCE7',
            iconColorHex: '#15803D',
            amountMinor: 850000,
          ),
        );

        // Delete category from category_entries -> ON DELETE CASCADE clears allocation.
        await categoryRepo.deleteCategory(customCategory.id);
        await budgetRepo.deleteFixedBill(
          year: 2026,
          month: 12,
          billId: 'fixed_wifi',
        );

        final MonthlyBudgetPlanSnapshot? plan = await budgetRepo
            .getMonthlyBudgetPlan(year: 2026, month: 12);
        expect(plan, isNotNull);
        expect(plan!.categoryAllocationsMinor, isEmpty);
        expect(plan.fixedBills, isEmpty);
      });

      test(
        'isolates separate months and years and saves full plan atomically',
        () async {
          await budgetRepo.saveFullMonthlyPlan(
            MonthlyBudgetPlanSnapshot(
              year: 2026,
              month: 12,
              currency: Currency.lkr,
              monthlyIncomeMinor: 25000000,
              categoryAllocationsMinor: const <String, int>{
                'groceries': 5000000,
              },
              fixedBills: const <FixedBillBudgetItem>[
                FixedBillBudgetItem(
                  id: 'fixed_rent',
                  name: 'Dec Rent',
                  iconName: 'home',
                  colorHex: '#2563EB',
                  badgeBackgroundHex: '#DBEAFE',
                  iconColorHex: '#1D4ED8',
                  amountMinor: 10000000,
                ),
              ],
            ),
          );

          await budgetRepo.saveFullMonthlyPlan(
            MonthlyBudgetPlanSnapshot(
              year: 2027,
              month: 1,
              currency: Currency.lkr,
              monthlyIncomeMinor: 30000000,
              categoryAllocationsMinor: const <String, int>{'bills': 7000000},
              fixedBills: const <FixedBillBudgetItem>[
                FixedBillBudgetItem(
                  id: 'fixed_rent',
                  name: 'Jan Rent',
                  iconName: 'home',
                  colorHex: '#2563EB',
                  badgeBackgroundHex: '#DBEAFE',
                  iconColorHex: '#1D4ED8',
                  amountMinor: 11000000,
                ),
              ],
            ),
          );

          expect(await budgetRepo.listSavedMonthKeys(), <String>[
            '2026-12',
            '2027-01',
          ]);
          expect(
            await budgetRepo.getMonthlyBudgetPlan(year: 2026, month: 11),
            isNull,
          );

          final MonthlyBudgetPlanSnapshot dec = (await budgetRepo
              .getMonthlyBudgetPlan(year: 2026, month: 12))!;
          final MonthlyBudgetPlanSnapshot jan = (await budgetRepo
              .getMonthlyBudgetPlan(year: 2027, month: 1))!;

          expect(dec.monthlyIncomeMinor, 25000000);
          expect(dec.categoryAllocationsMinor, <String, int>{
            'groceries': 5000000,
          });
          expect(dec.fixedBills.single.name, 'Dec Rent');

          expect(jan.monthlyIncomeMinor, 30000000);
          expect(jan.categoryAllocationsMinor, <String, int>{'bills': 7000000});
          expect(jan.fixedBills.single.name, 'Jan Rent');
        },
      );
    },
  );

  group('File-backed SQLite reopen & zero-based restoration', () {
    test('restores saved monthly budget and zero-based calculations after closing and reopening database', () async {
      final Directory tempDir = await Directory.systemTemp.createTemp(
        'dhare_budget_persist_',
      );
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });
      final File dbFile = File('${tempDir.path}/dhare_test.sqlite');

      // Session 1: open file-backed DB, configure budget via MonthlyBudgetViewModel, close DB.
      final AppDatabase db1 = AppDatabase(NativeDatabase(dbFile), true);
      final MonthlyBudgetViewModel vm1 = MonthlyBudgetViewModel(
        transactionRepository: DriftTransactionRepository(database: db1),
        categoryRepository: DriftCategoryRepository(database: db1),
        accountRepository: DriftAccountRepository(database: db1),
        budgetRepository: DriftBudgetRepository(database: db1),
        clock: () => dec2026,
      );
      try {
        await vm1.loadBudget();

        expect(vm1.updatePlannedMonthlyIncomeFromText('220,000'), isNull);
        expect(
          vm1.updateCategoryAllocationFromText('groceries', '40,000'),
          isNull,
        );
        final CreateBudgetCategoryResult debtRes = await vm1
            .createBudgetCategory(
              name: 'Credit Card Payoff',
              group: BudgetCategoryGroup.debt,
              iconName: 'credit_card',
              colorOption: BudgetCategoryPresets.colorOptions[4],
              rawAssignedAmount: '60,000',
            );
        expect(debtRes.isSuccess, isTrue);
        final AddFixedBillResult rentRes = vm1.addFixedBill(
          name: 'Apartment Rent',
          billerName: 'Landlord',
          rawAmount: '120,000',
          dueDayOfMonth: 1,
          categoryPreset: FixedBillPresets.options.first,
        );
        expect(rentRes.isSuccess, isTrue);
        await vm1.waitForPendingSaves();
      } finally {
        vm1.dispose();
        await db1.close();
      }

      // Session 2: reopen the same SQLite file on a fresh AppDatabase & ViewModel.
      final AppDatabase db2 = AppDatabase(NativeDatabase(dbFile), true);
      addTearDown(db2.close);
      final MonthlyBudgetViewModel vm2 = MonthlyBudgetViewModel(
        transactionRepository: DriftTransactionRepository(database: db2),
        categoryRepository: DriftCategoryRepository(database: db2),
        accountRepository: DriftAccountRepository(database: db2),
        budgetRepository: DriftBudgetRepository(database: db2),
        clock: () => dec2026,
      );
      addTearDown(vm2.dispose);
      await vm2.loadBudget();

      expect(vm2.effectiveMonthlyIncomeMinor, 22000000);
      expect(vm2.variableAssignedMinor, 10000000);
      expect(vm2.totalFixedBillsMinor, 12000000);
      expect(vm2.totalAllocatedMinor, 22000000);
      expect(vm2.remainingToAllocateMinor, 0);
      expect(vm2.zeroBasedBudgetState, ZeroBasedBudgetState.balanced);
      expect(vm2.fixedBills, hasLength(1));
      expect(vm2.fixedBills.single.billerName, 'Landlord');

      // New month starts cleanly empty without affecting December 2026.
      await vm2.selectMonthAndLoad(jan2027);
      expect(vm2.effectiveMonthlyIncomeMinor, 0);
      expect(vm2.totalAllocatedMinor, 0);
      expect(vm2.fixedBills, isEmpty);
      expect(vm2.zeroBasedBudgetState, ZeroBasedBudgetState.needsIncome);
    });
  });

  group('Database migration compatibility (v7 -> v8)', () {
    test('upgrades v7 database to v8 preserving all existing accounts, categories, and transactions while enabling monthly budget persistence', () async {
      final AppDatabase db = AppDatabase(_buildV7DatabaseExecutor(), false);
      addTearDown(db.close);

      final QueryRow versionRow = await db
          .customSelect('PRAGMA user_version')
          .getSingle();
      expect(versionRow.read<int>('user_version'), 8);

      final Set<String> tables =
          (await db
                  .customSelect(
                    "SELECT name FROM sqlite_master WHERE type = 'table'",
                  )
                  .get())
              .map((QueryRow r) => r.read<String>('name'))
              .toSet();
      expect(
        tables,
        containsAll(<String>[
          'monthly_budget_plans',
          'monthly_category_allocations',
          'monthly_fixed_bills',
        ]),
      );

      final Set<String> indexes =
          (await db
                  .customSelect(
                    "SELECT name FROM sqlite_master WHERE type = 'index'",
                  )
                  .get())
              .map((QueryRow r) => r.read<String>('name'))
              .toSet();
      expect(
        indexes,
        containsAll(<String>[
          'idx_budget_allocations_month',
          'idx_budget_fixed_bills_month',
        ]),
      );

      // Existing v7 data remains intact.
      final DriftAccountRepository accountRepo = DriftAccountRepository(
        database: db,
      );
      final DriftCategoryRepository categoryRepo = DriftCategoryRepository(
        database: db,
      );
      final DriftTransactionRepository txRepo = DriftTransactionRepository(
        database: db,
      );
      expect((await accountRepo.getAccounts()).single.id, 'acc_v7_boc');
      expect((await categoryRepo.getCategories()), hasLength(2));
      expect((await txRepo.getTransactions()).single.id, 'tx_v7_1');

      // Newly created budget tables accept writes referencing migrated categories.
      final DriftBudgetRepository budgetRepo = DriftBudgetRepository(
        database: db,
      );
      await budgetRepo.saveMonthlyIncome(
        year: 2026,
        month: 12,
        currency: Currency.lkr,
        incomeMinor: 25000000,
      );
      await budgetRepo.upsertCategoryAllocation(
        year: 2026,
        month: 12,
        currency: Currency.lkr,
        categoryId: 'savings_v7',
        assignedMinor: 5000000,
      );

      final MonthlyBudgetPlanSnapshot? plan = await budgetRepo
          .getMonthlyBudgetPlan(year: 2026, month: 12);
      expect(plan, isNotNull);
      expect(plan!.monthlyIncomeMinor, 25000000);
      expect(plan.categoryAllocationsMinor['savings_v7'], 5000000);
    });
  });
}
