import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:finance_app/data/repositories/account_repository.dart';
import 'package:finance_app/data/repositories/budget_repository.dart';
import 'package:finance_app/data/repositories/category_repository.dart';
import 'package:finance_app/data/repositories/pending_sms_repository.dart';
import 'package:finance_app/data/repositories/transaction_repository.dart';
import 'package:finance_app/domain/models/account.dart';
import 'package:finance_app/domain/models/budget_template.dart';
import 'package:finance_app/domain/models/currency.dart';
import 'package:finance_app/domain/models/dashboard_transaction.dart';
import 'package:finance_app/domain/models/monthly_budget_summary.dart';
import 'package:finance_app/domain/models/transaction_record.dart';
import 'package:finance_app/ui/core/theme/app_theme.dart';
import 'package:finance_app/ui/features/budget/view_models/monthly_budget_view_model.dart';
import 'package:finance_app/ui/features/budget/views/budget_setup_view.dart';
import 'package:finance_app/ui/features/budget/views/monthly_budget_view.dart';

class _FailingBudgetRepository implements BudgetRepository {
  _FailingBudgetRepository(this._delegate);

  final BudgetRepository _delegate;
  bool failLoads = false;
  bool failWrites = false;

  @override
  Future<MonthlyBudgetPlanSnapshot?> getMonthlyBudgetPlan({
    required int year,
    required int month,
  }) async {
    if (failLoads) {
      throw StateError('Simulated budget load failure');
    }
    return _delegate.getMonthlyBudgetPlan(year: year, month: month);
  }

  @override
  Future<void> saveMonthlyIncome({
    required int year,
    required int month,
    required Currency currency,
    required int incomeMinor,
  }) async {
    if (failWrites) {
      throw StateError('Simulated budget write failure');
    }
    return _delegate.saveMonthlyIncome(
      year: year,
      month: month,
      currency: currency,
      incomeMinor: incomeMinor,
    );
  }

  @override
  Future<void> upsertCategoryAllocation({
    required int year,
    required int month,
    required Currency currency,
    required String categoryId,
    required int assignedMinor,
  }) async {
    if (failWrites) {
      throw StateError('Simulated budget write failure');
    }
    return _delegate.upsertCategoryAllocation(
      year: year,
      month: month,
      currency: currency,
      categoryId: categoryId,
      assignedMinor: assignedMinor,
    );
  }

  @override
  Future<void> deleteCategoryAllocation({
    required int year,
    required int month,
    required String categoryId,
  }) async {
    if (failWrites) {
      throw StateError('Simulated budget write failure');
    }
    return _delegate.deleteCategoryAllocation(
      year: year,
      month: month,
      categoryId: categoryId,
    );
  }

  @override
  Future<void> upsertFixedBill({
    required int year,
    required int month,
    required Currency currency,
    required FixedBillBudgetItem bill,
    int? sortOrder,
  }) async {
    if (failWrites) {
      throw StateError('Simulated budget write failure');
    }
    return _delegate.upsertFixedBill(
      year: year,
      month: month,
      currency: currency,
      bill: bill,
      sortOrder: sortOrder,
    );
  }

  @override
  Future<void> deleteFixedBill({
    required int year,
    required int month,
    required String billId,
  }) async {
    if (failWrites) {
      throw StateError('Simulated budget write failure');
    }
    return _delegate.deleteFixedBill(year: year, month: month, billId: billId);
  }

  @override
  Future<void> saveFullMonthlyPlan(MonthlyBudgetPlanSnapshot plan) async {
    if (failWrites) {
      throw StateError('Simulated budget write failure');
    }
    return _delegate.saveFullMonthlyPlan(plan);
  }

  @override
  Future<List<String>> listSavedMonthKeys() => _delegate.listSavedMonthKeys();
}

Widget _wrapWithApp(Widget child) {
  return MaterialApp(
    theme: buildAppTheme(
      colorScheme: fallbackColorScheme(brightness: Brightness.dark),
    ),
    home: child,
  );
}

void main() {
  const Account lkrAccount = Account(
    id: 'acc_boc',
    name: 'Bank of Ceylon',
    subtitle: 'Savings',
    color: Color(0xFFF59E0B),
    balanceMinor: 50000000,
    currency: Currency.lkr,
    isPrimary: true,
  );

  final DateTime dec2026 = DateTime(2026, 12, 15, 10, 0);
  final DateTime nov2026 = DateTime(2026, 11, 15, 10, 0);
  final DateTime jan2027 = DateTime(2027, 1, 15, 10, 0);

  ({
    InMemoryAccountRepository accounts,
    InMemoryTransactionRepository transactions,
    InMemoryCategoryRepository categories,
    InMemoryBudgetRepository budgets,
  })
  createRepositories() {
    final InMemoryAccountRepository accounts = InMemoryAccountRepository(
      initialAccounts: const <Account>[lkrAccount],
    );
    final InMemoryTransactionRepository transactions =
        InMemoryTransactionRepository(
          accountRepository: accounts,
          pendingSmsRepository: InMemoryPendingSmsRepository(),
        );
    final InMemoryCategoryRepository categories = InMemoryCategoryRepository();
    final InMemoryBudgetRepository budgets = InMemoryBudgetRepository();
    addTearDown(categories.dispose);
    return (
      accounts: accounts,
      transactions: transactions,
      categories: categories,
      budgets: budgets,
    );
  }

  group(
    'Zero-based budget persistence & restoration (ViewModel + Repository)',
    () {
      test('saves and restores monthly income, category allocations (including savings/investments/debt), and fixed bills across ViewModel restart', () async {
        final repos = createRepositories();

        // Session 1: configure December 2026 zero-based budget.
        final MonthlyBudgetViewModel session1 = MonthlyBudgetViewModel(
          transactionRepository: repos.transactions,
          categoryRepository: repos.categories,
          accountRepository: repos.accounts,
          budgetRepository: repos.budgets,
          clock: () => dec2026,
        );
        addTearDown(session1.dispose);
        await session1.loadBudget();

        // New unconfigured month starts empty in needsIncome state.
        expect(session1.selectedMonthKey, '2026-12');
        expect(session1.effectiveMonthlyIncomeMinor, 0);
        expect(session1.totalAllocatedMinor, 0);
        expect(session1.fixedBills, isEmpty);
        expect(session1.zeroBasedBudgetState, ZeroBasedBudgetState.needsIncome);

        // 1. Save Monthly Income = LKR 300,000.
        expect(session1.updatePlannedMonthlyIncomeFromText('300,000'), isNull);
        expect(
          session1.zeroBasedBudgetState,
          ZeroBasedBudgetState.underAllocated,
        );

        // 2. Save existing variable category allocation.
        expect(
          session1.updateCategoryAllocationFromText('groceries', '60,000'),
          isNull,
        );

        // 3. Create custom categories across Savings, Investments, and Debt.
        final CreateBudgetCategoryResult savingsRes = await session1
            .createBudgetCategory(
              name: 'Emergency Reserve',
              group: BudgetCategoryGroup.savings,
              iconName: 'savings',
              colorOption: BudgetCategoryPresets.colorOptions[1], // Orange
              rawAssignedAmount: '50,000',
            );
        expect(savingsRes.isSuccess, isTrue);

        final CreateBudgetCategoryResult investRes = await session1
            .createBudgetCategory(
              name: 'Index Funds',
              group: BudgetCategoryGroup.investments,
              iconName: 'trending_up',
              colorOption: BudgetCategoryPresets.colorOptions[3], // Blue
              rawAssignedAmount: '40,000',
            );
        expect(investRes.isSuccess, isTrue);

        final CreateBudgetCategoryResult debtRes = await session1
            .createBudgetCategory(
              name: 'Car Loan',
              group: BudgetCategoryGroup.debt,
              iconName: 'credit_card',
              colorOption: BudgetCategoryPresets.colorOptions[4], // Purple
              rawAssignedAmount: '30,000',
            );
        expect(debtRes.isSuccess, isTrue);

        // 4. Add fixed monthly bill = LKR 120,000 to reach exact zero-based balance.
        final AddFixedBillResult billRes = session1.addFixedBill(
          name: 'Apartment Rent',
          billerName: 'Colombo Residences',
          rawAmount: '120,000',
          dueDayOfMonth: 5,
          categoryPreset: FixedBillPresets.options.first,
        );
        expect(billRes.isSuccess, isTrue);
        await session1.waitForPendingSaves();

        // Verify exact zero-based balance before restart:
        // 60k + 50k + 40k + 30k = 180k variable; 120k fixed; 300k total = 300k income.
        expect(session1.variableAssignedMinor, 18000000);
        expect(session1.totalFixedBillsMinor, 12000000);
        expect(session1.totalAllocatedMinor, 30000000);
        expect(session1.remainingToAllocateMinor, 0);
        expect(session1.zeroBasedBudgetState, ZeroBasedBudgetState.balanced);
        expect(session1.isZeroBasedBalanced, isTrue);

        // Session 2: brand-new ViewModel simulating app restart.
        final MonthlyBudgetViewModel session2 = MonthlyBudgetViewModel(
          transactionRepository: repos.transactions,
          categoryRepository: repos.categories,
          accountRepository: repos.accounts,
          budgetRepository: repos.budgets,
          clock: () => dec2026,
        );
        addTearDown(session2.dispose);
        await session2.loadBudget();

        expect(session2.effectiveMonthlyIncomeMinor, 30000000);
        expect(session2.variableAssignedMinor, 18000000);
        expect(session2.totalFixedBillsMinor, 12000000);
        expect(session2.totalAllocatedMinor, 30000000);
        expect(session2.remainingToAllocateMinor, 0);
        expect(session2.zeroBasedBudgetState, ZeroBasedBudgetState.balanced);

        // Confirm category metadata (name, group, icon, colour) & allocations survived.
        final CategoryBudgetProgress restoredSavings = session2
            .summary
            .categories
            .firstWhere(
              (CategoryBudgetProgress c) =>
                  c.category.id == savingsRes.category!.id,
            );
        expect(restoredSavings.category.name, 'Emergency Reserve');
        expect(
          restoredSavings.category.subtitle,
          BudgetCategoryGroup.savings.label,
        );
        expect(restoredSavings.category.iconName, 'savings');
        expect(
          restoredSavings.category.colorHex,
          BudgetCategoryPresets.colorOptions[1].colorHex,
        );
        expect(restoredSavings.assignedMinor, 5000000);

        final CategoryBudgetProgress restoredInvest = session2
            .summary
            .categories
            .firstWhere(
              (CategoryBudgetProgress c) =>
                  c.category.id == investRes.category!.id,
            );
        expect(
          restoredInvest.category.subtitle,
          BudgetCategoryGroup.investments.label,
        );
        expect(restoredInvest.assignedMinor, 4000000);

        final CategoryBudgetProgress restoredDebt = session2.summary.categories
            .firstWhere(
              (CategoryBudgetProgress c) =>
                  c.category.id == debtRes.category!.id,
            );
        expect(restoredDebt.category.subtitle, BudgetCategoryGroup.debt.label);
        expect(restoredDebt.assignedMinor, 3000000);

        // Confirm fixed bill details survived exactly once.
        expect(session2.fixedBills, hasLength(1));
        expect(session2.fixedBills.single.name, 'Apartment Rent');
        expect(session2.fixedBills.single.billerName, 'Colombo Residences');
        expect(session2.fixedBills.single.dueDayOfMonth, 5);
        expect(session2.fixedBills.single.amountMinor, 12000000);
      });

      test('persists category edits, category deletes, fixed bill updates, and fixed bill deletes', () async {
        final repos = createRepositories();

        final MonthlyBudgetViewModel vm = MonthlyBudgetViewModel(
          transactionRepository: repos.transactions,
          categoryRepository: repos.categories,
          accountRepository: repos.accounts,
          budgetRepository: repos.budgets,
          clock: () => dec2026,
        );
        addTearDown(vm.dispose);
        await vm.loadBudget();

        vm.updatePlannedMonthlyIncomeFromText('200,000');
        final CreateBudgetCategoryResult created = await vm
            .createBudgetCategory(
              name: 'Dining Out',
              group: BudgetCategoryGroup.wants,
              iconName: 'restaurant',
              colorOption: BudgetCategoryPresets.colorOptions[0],
              rawAssignedAmount: '30,000',
            );
        final AddFixedBillResult bill = vm.addFixedBill(
          name: 'Fiber Internet',
          billerName: 'SLT',
          rawAmount: '10,000',
          dueDayOfMonth: 12,
          categoryPreset: FixedBillPresets.options[1],
        );
        await vm.waitForPendingSaves();

        // Edit category name, group, colour, and allocation.
        final CreateBudgetCategoryResult edited = await vm.updateBudgetCategory(
          categoryId: created.category!.id,
          name: 'Restaurants & Cafes',
          group: BudgetCategoryGroup.savings,
          iconName: 'local_cafe',
          colorOption: BudgetCategoryPresets.colorOptions[2],
          rawAssignedAmount: '45,000',
        );
        expect(edited.isSuccess, isTrue);

        // Edit fixed bill amount.
        expect(
          vm.updateFixedBillAmountFromText(bill.bill!.id, '15,000'),
          isNull,
        );
        await vm.waitForPendingSaves();

        // Verify edits persisted on reload.
        final MonthlyBudgetViewModel afterEdit = MonthlyBudgetViewModel(
          transactionRepository: repos.transactions,
          categoryRepository: repos.categories,
          accountRepository: repos.accounts,
          budgetRepository: repos.budgets,
          clock: () => dec2026,
        );
        addTearDown(afterEdit.dispose);
        await afterEdit.loadBudget();

        final CategoryBudgetProgress editedItem = afterEdit.summary.categories
            .firstWhere(
              (CategoryBudgetProgress c) =>
                  c.category.id == created.category!.id,
            );
        expect(editedItem.category.name, 'Restaurants & Cafes');
        expect(editedItem.category.subtitle, BudgetCategoryGroup.savings.label);
        expect(editedItem.category.iconName, 'local_cafe');
        expect(
          editedItem.category.colorHex,
          BudgetCategoryPresets.colorOptions[2].colorHex,
        );
        expect(editedItem.assignedMinor, 4500000);
        expect(afterEdit.fixedBills.single.amountMinor, 1500000);
        expect(afterEdit.totalAllocatedMinor, 6000000);
        expect(afterEdit.remainingToAllocateMinor, 14000000);

        // Delete category and fixed bill.
        expect(
          await afterEdit.deleteBudgetCategory(created.category!.id),
          isNull,
        );
        expect(await afterEdit.deleteFixedBill(bill.bill!.id), isNull);
        await afterEdit.waitForPendingSaves();

        // Verify deletions persisted across restart and released full balance.
        final MonthlyBudgetViewModel afterDelete = MonthlyBudgetViewModel(
          transactionRepository: repos.transactions,
          categoryRepository: repos.categories,
          accountRepository: repos.accounts,
          budgetRepository: repos.budgets,
          clock: () => dec2026,
        );
        addTearDown(afterDelete.dispose);
        await afterDelete.loadBudget();

        expect(
          afterDelete.summary.categories.any(
            (CategoryBudgetProgress c) => c.category.id == created.category!.id,
          ),
          isFalse,
        );
        expect(afterDelete.fixedBills, isEmpty);
        expect(afterDelete.totalAllocatedMinor, 0);
        expect(afterDelete.remainingToAllocateMinor, 20000000);
      });

      test('keeps different months and years strictly isolated and starts unconfigured months cleanly empty', () async {
        final repos = createRepositories();

        final MonthlyBudgetViewModel vm = MonthlyBudgetViewModel(
          transactionRepository: repos.transactions,
          categoryRepository: repos.categories,
          accountRepository: repos.accounts,
          budgetRepository: repos.budgets,
          clock: () => dec2026,
        );
        addTearDown(vm.dispose);
        await vm.loadBudget();

        // Configure December 2026.
        expect(vm.updatePlannedMonthlyIncomeFromText('250,000'), isNull);
        expect(
          vm.updateCategoryAllocationFromText('groceries', '40,000'),
          isNull,
        );
        vm.addFixedBill(
          name: 'Dec Rent',
          rawAmount: '100,000',
          dueDayOfMonth: 1,
          categoryPreset: FixedBillPresets.options.first,
        );
        await vm.waitForPendingSaves();

        // Switch to January 2027 (new year, unconfigured): must start empty.
        await vm.selectMonthAndLoad(jan2027);
        expect(vm.selectedMonthKey, '2027-01');
        expect(vm.effectiveMonthlyIncomeMinor, 0);
        expect(vm.totalAllocatedMinor, 0);
        expect(vm.fixedBills, isEmpty);
        expect(vm.zeroBasedBudgetState, ZeroBasedBudgetState.needsIncome);

        // Configure January 2027 with completely different numbers.
        expect(vm.updatePlannedMonthlyIncomeFromText('320,000'), isNull);
        expect(
          vm.updateCategoryAllocationFromText('groceries', '55,000'),
          isNull,
        );
        vm.addFixedBill(
          name: 'Jan Rent',
          rawAmount: '110,000',
          dueDayOfMonth: 3,
          categoryPreset: FixedBillPresets.options.first,
        );
        await vm.waitForPendingSaves();

        // Switch to November 2026 (earlier month, unconfigured): starts empty.
        await vm.selectMonthAndLoad(nov2026);
        expect(vm.selectedMonthKey, '2026-11');
        expect(vm.effectiveMonthlyIncomeMinor, 0);
        expect(vm.totalAllocatedMinor, 0);
        expect(vm.fixedBills, isEmpty);
        expect(vm.zeroBasedBudgetState, ZeroBasedBudgetState.needsIncome);

        // Switch back to December 2026: original data untouched.
        await vm.selectMonthAndLoad(dec2026);
        expect(vm.effectiveMonthlyIncomeMinor, 25000000);
        expect(vm.variableAssignedMinor, 4000000);
        expect(vm.totalFixedBillsMinor, 10000000);
        expect(vm.fixedBills.map((FixedBillBudgetItem b) => b.name), [
          'Dec Rent',
        ]);
        expect(vm.remainingToAllocateMinor, 11000000);

        // Switch back to January 2027: January data untouched.
        await vm.selectMonthAndLoad(jan2027);
        expect(vm.effectiveMonthlyIncomeMinor, 32000000);
        expect(vm.variableAssignedMinor, 5500000);
        expect(vm.totalFixedBillsMinor, 11000000);
        expect(vm.fixedBills.map((FixedBillBudgetItem b) => b.name), [
          'Jan Rent',
        ]);
        expect(vm.remainingToAllocateMinor, 15500000);

        expect(await repos.budgets.listSavedMonthKeys(), <String>[
          '2026-12',
          '2027-01',
        ]);
      });

      test('prevents duplicate records on repeated saves and template applications, and does not clamp persisted over-allocation', () async {
        final repos = createRepositories();

        // Repeated saves of the same month, category, and fixed bill produce no duplicates.
        const FixedBillBudgetItem rent = FixedBillBudgetItem(
          id: 'fixed_rent',
          name: 'Apartment Rent',
          iconName: 'home',
          colorHex: '#2563EB',
          badgeBackgroundHex: '#DBEAFE',
          iconColorHex: '#1D4ED8',
          amountMinor: 10000000,
        );

        await repos.budgets.saveMonthlyIncome(
          year: 2026,
          month: 12,
          currency: Currency.lkr,
          incomeMinor: 15000000,
        );
        await repos.budgets.saveMonthlyIncome(
          year: 2026,
          month: 12,
          currency: Currency.lkr,
          incomeMinor: 12000000,
        );
        await repos.budgets.upsertCategoryAllocation(
          year: 2026,
          month: 12,
          currency: Currency.lkr,
          categoryId: 'groceries',
          assignedMinor: 4000000,
        );
        await repos.budgets.upsertCategoryAllocation(
          year: 2026,
          month: 12,
          currency: Currency.lkr,
          categoryId: 'groceries',
          assignedMinor: 5000000,
        );
        await repos.budgets.upsertFixedBill(
          year: 2026,
          month: 12,
          currency: Currency.lkr,
          bill: rent,
        );
        await repos.budgets.upsertFixedBill(
          year: 2026,
          month: 12,
          currency: Currency.lkr,
          bill: rent.copyWith(amountMinor: 9000000),
        );

        expect(await repos.budgets.listSavedMonthKeys(), <String>['2026-12']);
        final MonthlyBudgetPlanSnapshot? saved = await repos.budgets
            .getMonthlyBudgetPlan(year: 2026, month: 12);
        expect(saved, isNotNull);
        expect(saved!.monthlyIncomeMinor, 12000000);
        expect(saved.categoryAllocationsMinor, <String, int>{
          'groceries': 5000000,
        });
        expect(saved.fixedBills, hasLength(1));
        expect(saved.fixedBills.single.amountMinor, 9000000);

        // Total Assigned = 50,000 + 90,000 = 140,000 > Income 120,000 -> overAllocated (-20,000, never clamped).
        final MonthlyBudgetViewModel vm = MonthlyBudgetViewModel(
          transactionRepository: repos.transactions,
          categoryRepository: repos.categories,
          accountRepository: repos.accounts,
          budgetRepository: repos.budgets,
          clock: () => dec2026,
        );
        addTearDown(vm.dispose);
        await vm.loadBudget();

        expect(vm.totalAllocatedMinor, 14000000);
        expect(vm.remainingToAllocateMinor, -2000000);
        expect(vm.zeroBasedBudgetState, ZeroBasedBudgetState.overAllocated);
        expect(vm.isZeroBasedBalanced, isFalse);
        expect(vm.validateZeroBasedCompletion(), contains('over-allocated'));

        // Applying a template twice adds missing categories at LKR 0 without duplicates.
        final BudgetTemplate studentTemplate = BudgetTemplates.all.firstWhere(
          (BudgetTemplate t) => t.id == BudgetTemplateId.student,
        );
        expect(await vm.applyBudgetTemplate(studentTemplate), isNull);
        final int countAfterFirstApply = vm.variableExpenseBudgets.length;
        expect(await vm.applyBudgetTemplate(studentTemplate), isNull);
        expect(vm.variableExpenseBudgets.length, countAfterFirstApply);
        // Existing allocation untouched.
        expect(
          vm.variableExpenseBudgets
              .firstWhere(
                (CategoryBudgetProgress c) => c.category.id == 'groceries',
              )
              .assignedMinor,
          5000000,
        );
      });
    },
  );

  group('Budget Setup & Progress UI persistence integration', () {
    testWidgets(
      'restores saved budget consistently in BudgetSetupView and MonthlyBudgetView and isolates months in UI',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final repos = createRepositories();
        await repos.transactions.recordTransaction(
          TransactionRecord(
            id: 'tx_dec_1',
            accountId: lkrAccount.id,
            transactionType: TransactionDirection.debit,
            amountMinor: 1500000,
            currency: 'LKR',
            bankName: lkrAccount.name,
            description: 'Keells',
            category: TransactionCategory.groceries,
            categoryId: 'groceries',
            occurredAt: dec2026,
            source: TransactionSource.manual,
            createdAt: dec2026,
            updatedAt: dec2026,
          ),
        );

        // Save December 2026 budget through repository-backed ViewModel.
        final MonthlyBudgetViewModel setupVm = MonthlyBudgetViewModel(
          transactionRepository: repos.transactions,
          categoryRepository: repos.categories,
          accountRepository: repos.accounts,
          budgetRepository: repos.budgets,
          clock: () => dec2026,
        );
        addTearDown(setupVm.dispose);
        await setupVm.loadBudget();

        setupVm.updatePlannedMonthlyIncomeFromText('150,000');
        setupVm.updateCategoryAllocationFromText('groceries', '50,000');
        setupVm.addFixedBill(
          name: 'House Rent',
          rawAmount: '100,000',
          dueDayOfMonth: 5,
          categoryPreset: FixedBillPresets.options.first,
        );
        await setupVm.waitForPendingSaves();

        // Simulate restart with a fresh ViewModel connected to the same persisted repos.
        final MonthlyBudgetViewModel restoredVm = MonthlyBudgetViewModel(
          transactionRepository: repos.transactions,
          categoryRepository: repos.categories,
          accountRepository: repos.accounts,
          budgetRepository: repos.budgets,
          clock: () => dec2026,
        );
        addTearDown(restoredVm.dispose);
        await restoredVm.loadBudget();

        await tester.pumpWidget(
          _wrapWithApp(
            BudgetSetupView(viewModel: restoredVm, onViewBudgetProgress: () {}),
          ),
        );
        await tester.pumpAndSettle();

        // Balanced zero-based budget restored on BudgetSetupView.
        expect(find.text('Balanced'), findsOneWidget);
        expect(find.text('LKR 0'), findsWidgets);
        expect(find.text('Total: LKR 50,000'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('Total: LKR 100,000'),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Total: LKR 100,000'), findsOneWidget);
        expect(find.text('House Rent'), findsOneWidget);

        // Scroll back to top and navigate to next month (January 2027) -> empty state shown cleanly.
        await tester.drag(find.byType(CustomScrollView), const Offset(0, 600));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Next month'));
        await tester.pumpAndSettle();

        expect(find.text('January 2027'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('No fixed monthly bills added for this month yet.'),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        expect(
          find.text('No fixed monthly bills added for this month yet.'),
          findsOneWidget,
        );
        expect(find.text('House Rent'), findsNothing);

        // Scroll back to top and navigate back to December 2026 -> restored cleanly.
        await tester.drag(find.byType(CustomScrollView), const Offset(0, 600));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Previous month'));
        await tester.pumpAndSettle();

        expect(find.text('December 2026'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('House Rent'),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('House Rent'), findsOneWidget);

        // Open MonthlyBudgetView with the same restored ViewModel -> identical totals.
        await tester.pumpWidget(
          _wrapWithApp(MonthlyBudgetView(viewModel: restoredVm)),
        );
        await tester.pumpAndSettle();

        expect(find.text('Total Income: LKR 150,000'), findsOneWidget);
        expect(find.text('Assigned: LKR 150,000'), findsOneWidget);
        expect(find.text('LKR 15,000'), findsWidgets);
        expect(find.text('LKR 135,000'), findsOneWidget);
      },
    );

    testWidgets(
      'displays error banner when background persistence write fails',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final repos = createRepositories();
        final _FailingBudgetRepository failingRepo = _FailingBudgetRepository(
          repos.budgets,
        );

        final MonthlyBudgetViewModel vm = MonthlyBudgetViewModel(
          transactionRepository: repos.transactions,
          categoryRepository: repos.categories,
          accountRepository: repos.accounts,
          budgetRepository: failingRepo,
          clock: () => dec2026,
        );
        addTearDown(vm.dispose);
        await vm.loadBudget();

        await tester.pumpWidget(
          _wrapWithApp(
            BudgetSetupView(viewModel: vm, onViewBudgetProgress: () {}),
          ),
        );
        await tester.pumpAndSettle();

        failingRepo.failWrites = true;
        vm.updatePlannedMonthlyIncomeFromText('180,000');
        await vm.waitForPendingSaves();
        await tester.pumpAndSettle();

        expect(
          find.text('Could not save budget changes. Please try again.'),
          findsOneWidget,
        );
      },
    );
  });
}
