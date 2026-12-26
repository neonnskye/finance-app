import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:finance_app/data/repositories/account_repository.dart';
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
    id: 'acc_lkr_1',
    name: 'BOC Savings',
    subtitle: 'Savings',
    color: Color(0xFF0077C8),
    currency: Currency.lkr,
    balanceMinor: 50000000,
    isPrimary: true,
  );

  final DateTime dec2026 = DateTime(2026, 12, 15, 10, 0);

  const Map<String, int> testAllocations = <String, int>{
    'bills': 3000000,
    'groceries': 2000000,
    'transport': 1500000,
    'dining': 1500000,
    'shopping': 1000000,
    'education': 1000000,
  };

  group('Zero-Based Budgeting — Milestone 1 Calculation Engine', () {
    test('handles initial missing-income state without negative remaining balance and blocks finalization', () async {
      final InMemoryAccountRepository accounts = InMemoryAccountRepository(
        initialAccounts: const <Account>[lkrAccount],
      );
      final InMemoryTransactionRepository txRepo =
          InMemoryTransactionRepository(
            accountRepository: accounts,
            pendingSmsRepository: InMemoryPendingSmsRepository(),
          );
      final InMemoryCategoryRepository catRepo = InMemoryCategoryRepository();
      addTearDown(catRepo.dispose);

      final MonthlyBudgetViewModel vm = MonthlyBudgetViewModel(
        transactionRepository: txRepo,
        categoryRepository: catRepo,
        accountRepository: accounts,
        categoryAllocationsMinor: testAllocations,
        clock: () => dec2026,
      );
      addTearDown(vm.dispose);

      await vm.loadBudget();

      expect(vm.hasValidMonthlyIncome, isFalse);
      expect(vm.zeroBasedBudgetState, ZeroBasedBudgetState.needsIncome);
      expect(vm.isZeroBasedBalanced, isFalse);
      expect(vm.remainingToAllocateMinor, 0);
      expect(vm.summary.unassignedMinor, 0);
      expect(
        vm.validateZeroBasedCompletion(),
        MonthlyBudgetViewModel.missingMonthlyIncomeMessage,
      );
    });

    test('counts fixed bills exactly once and exposes identical Total Assigned across Setup and Progress', () async {
      final InMemoryAccountRepository accounts = InMemoryAccountRepository(
        initialAccounts: const <Account>[lkrAccount],
      );
      final InMemoryTransactionRepository txRepo =
          InMemoryTransactionRepository(
            accountRepository: accounts,
            pendingSmsRepository: InMemoryPendingSmsRepository(),
          );
      final InMemoryCategoryRepository catRepo = InMemoryCategoryRepository();
      addTearDown(catRepo.dispose);

      final MonthlyBudgetViewModel vm = MonthlyBudgetViewModel(
        transactionRepository: txRepo,
        categoryRepository: catRepo,
        accountRepository: accounts,
        categoryAllocationsMinor: testAllocations, // 100,000
        clock: () => dec2026,
      );
      addTearDown(vm.dispose);
      await vm.loadBudget();

      // Default fixed bills = 190,000; variable = 100,000 -> unified Total Assigned = 290,000.
      expect(vm.updatePlannedMonthlyIncomeFromText('350,000'), isNull);

      expect(vm.variableAssignedMinor, 10000000);
      expect(vm.totalFixedBillsMinor, 19000000);
      expect(vm.totalAllocatedMinor, 29000000);
      expect(vm.summary.variableAssignedMinor, 10000000);
      expect(vm.summary.fixedBillsMinor, 19000000);
      expect(vm.summary.totalAssignedMinor, 29000000);
      expect(vm.remainingToAllocateMinor, 6000000);
      expect(vm.summary.unassignedMinor, 6000000);
      expect(vm.zeroBasedBudgetState, ZeroBasedBudgetState.underAllocated);
      expect(vm.isZeroBasedBalanced, isFalse);
      expect(
        vm.validateZeroBasedCompletion(),
        'Assign the remaining LKR 60,000 to reach a zero-based budget.',
      );
    });

    test('supports savings, investments, and debt repayments in Total Assigned and transitions through underAllocated -> balanced -> overAllocated without silent clamping', () async {
      final InMemoryAccountRepository accounts = InMemoryAccountRepository(
        initialAccounts: const <Account>[lkrAccount],
      );
      final InMemoryTransactionRepository txRepo =
          InMemoryTransactionRepository(
            accountRepository: accounts,
            pendingSmsRepository: InMemoryPendingSmsRepository(),
          );
      final InMemoryCategoryRepository catRepo = InMemoryCategoryRepository();
      addTearDown(catRepo.dispose);

      // Recorded income of LKR 350,000 (without planned override).
      await txRepo.recordTransaction(
        TransactionRecord(
          id: 'tx_salary_dec',
          accountId: lkrAccount.id,
          transactionType: TransactionDirection.credit,
          amountMinor: 35000000,
          currency: Currency.lkr.code,
          bankName: lkrAccount.name,
          description: 'Monthly Salary',
          category: TransactionCategory.bills,
          categoryId: 'salary',
          occurredAt: dec2026,
          source: TransactionSource.manual,
          createdAt: dec2026,
          updatedAt: dec2026,
        ),
      );

      final MonthlyBudgetViewModel vm = MonthlyBudgetViewModel(
        transactionRepository: txRepo,
        categoryRepository: catRepo,
        accountRepository: accounts,
        categoryAllocationsMinor: testAllocations, // 100,000
        clock: () => dec2026,
      );
      addTearDown(vm.dispose);
      await vm.loadBudget();

      // Remaining = 350,000 - 100,000 - 190,000 = 60,000.
      expect(vm.zeroBasedBudgetState, ZeroBasedBudgetState.underAllocated);

      // Incrementally allocate to Savings (20k), Investments (25k), Debt Repayments (15k).
      final CreateBudgetCategoryResult savings = await vm.createBudgetCategory(
        name: 'Emergency Fund',
        group: BudgetCategoryGroup.savings,
        iconName: 'savings',
        colorOption: BudgetCategoryPresets.colorOptions[0],
        rawAssignedAmount: '20,000',
      );
      expect(savings.isSuccess, isTrue);
      expect(vm.zeroBasedBudgetState, ZeroBasedBudgetState.underAllocated);
      expect(vm.remainingToAllocateMinor, 4000000);

      final CreateBudgetCategoryResult investments = await vm
          .createBudgetCategory(
            name: 'Unit Trusts',
            group: BudgetCategoryGroup.investments,
            iconName: 'savings',
            colorOption: BudgetCategoryPresets.colorOptions[2],
            rawAssignedAmount: '25,000',
          );
      expect(investments.isSuccess, isTrue);
      expect(investments.category!.subtitle, 'Investments');
      expect(vm.remainingToAllocateMinor, 1500000);

      final CreateBudgetCategoryResult debt = await vm.createBudgetCategory(
        name: 'Student Loan',
        group: BudgetCategoryGroup.debt,
        iconName: 'payments',
        colorOption: BudgetCategoryPresets.colorOptions[4],
        rawAssignedAmount: '15,000',
      );
      expect(debt.isSuccess, isTrue);
      expect(debt.category!.subtitle, 'Debt Repayments');

      // Now strictly balanced: 160,000 variable + 190,000 fixed = 350,000 == income!
      expect(vm.variableAssignedMinor, 16000000);
      expect(vm.totalAllocatedMinor, 35000000);
      expect(vm.summary.totalAssignedMinor, 35000000);
      expect(vm.remainingToAllocateMinor, 0);
      expect(vm.zeroBasedBudgetState, ZeroBasedBudgetState.balanced);
      expect(vm.isZeroBasedBalanced, isTrue);
      expect(vm.validateZeroBasedCompletion(), isNull);

      // Over-allocation via UI/ViewModel is blocked when balanced.
      final CreateBudgetCategoryResult blocked = await vm.createBudgetCategory(
        name: 'Luxury',
        group: BudgetCategoryGroup.wants,
        iconName: 'shopping_bag',
        colorOption: BudgetCategoryPresets.colorOptions[3],
        rawAssignedAmount: '1,000',
      );
      expect(blocked.isSuccess, isFalse);
      expect(
        blocked.errorMessage,
        MonthlyBudgetViewModel.insufficientAvailableBalanceMessage,
      );

      // Redistributing: reduce Emergency Fund from 20k -> 10k, then increase Unit Trusts 25k -> 35k.
      expect(
        (await vm.updateBudgetCategory(
          categoryId: savings.category!.id,
          name: 'Emergency Fund',
          group: BudgetCategoryGroup.savings,
          iconName: 'savings',
          colorOption: BudgetCategoryPresets.colorOptions[0],
          rawAssignedAmount: '10,000',
        )).isSuccess,
        isTrue,
      );
      expect(vm.remainingToAllocateMinor, 1000000);
      expect(
        (await vm.updateBudgetCategory(
          categoryId: investments.category!.id,
          name: 'Unit Trusts',
          group: BudgetCategoryGroup.investments,
          iconName: 'savings',
          colorOption: BudgetCategoryPresets.colorOptions[2],
          rawAssignedAmount: '35,000',
        )).isSuccess,
        isTrue,
      );
      expect(vm.isZeroBasedBalanced, isTrue);

      // Budget template application still works at LKR 0 remaining and leaves balance intact.
      expect(await vm.applyBudgetTemplate(BudgetTemplates.student), isNull);
      expect(vm.isZeroBasedBalanced, isTrue);
      expect(vm.totalAllocatedMinor, 35000000);

      // If external recorded income drops (e.g. edited from 350k -> 300k),
      // over-allocation is surfaced as -LKR 50,000 rather than clamped to 0.
      await txRepo.updateTransaction(
        TransactionRecord(
          id: 'tx_salary_dec',
          accountId: lkrAccount.id,
          transactionType: TransactionDirection.credit,
          amountMinor: 30000000,
          currency: Currency.lkr.code,
          bankName: lkrAccount.name,
          description: 'Monthly Salary',
          category: TransactionCategory.bills,
          categoryId: 'salary',
          occurredAt: dec2026,
          source: TransactionSource.manual,
          createdAt: dec2026,
          updatedAt: dec2026,
        ),
      );
      await vm.loadBudget();

      expect(vm.zeroBasedBudgetState, ZeroBasedBudgetState.overAllocated);
      expect(vm.isZeroBasedBalanced, isFalse);
      expect(vm.remainingToAllocateMinor, -5000000);
      expect(vm.summary.unassignedMinor, -5000000);
      expect(
        vm.validateZeroBasedCompletion(),
        'Budget is over-allocated by LKR 50,000. Reduce allocations or increase monthly income.',
      );
    });

    testWidgets(
      'BudgetSetupView and MonthlyBudgetView display unified Total Assigned and Set income / Balanced states consistently',
      (WidgetTester tester) async {
        final InMemoryAccountRepository accounts = InMemoryAccountRepository(
          initialAccounts: const <Account>[lkrAccount],
        );
        final InMemoryTransactionRepository txRepo =
            InMemoryTransactionRepository(
              accountRepository: accounts,
              pendingSmsRepository: InMemoryPendingSmsRepository(),
            );
        final InMemoryCategoryRepository catRepo = InMemoryCategoryRepository();
        addTearDown(catRepo.dispose);

        final MonthlyBudgetViewModel vm = MonthlyBudgetViewModel(
          transactionRepository: txRepo,
          categoryRepository: catRepo,
          accountRepository: accounts,
          categoryAllocationsMinor:
              testAllocations, // 100k variable + 190k fixed = 290k
          clock: () => dec2026,
        );
        addTearDown(vm.dispose);
        await vm.loadBudget();

        // 1. Initial needsIncome state on BudgetSetupView shows "Set income" and LKR 0 (not negative).
        await tester.pumpWidget(
          _wrapWithApp(
            BudgetSetupView(viewModel: vm, onViewBudgetProgress: () {}),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Set income'), findsOneWidget);
        expect(find.text('LKR 0'), findsOneWidget);

        // 2. Enter exact LKR 290,000 income -> Balanced state.
        vm.updatePlannedMonthlyIncomeFromText('290,000');
        await tester.pumpAndSettle();
        expect(find.text('Balanced'), findsOneWidget);
        expect(find.text('Total: LKR 100,000'), findsOneWidget);

        // 3. MonthlyBudgetView shows identical unified Assigned (LKR 290,000) and Unassigned (LKR 0).
        await tester.pumpWidget(_wrapWithApp(MonthlyBudgetView(viewModel: vm)));
        await tester.pumpAndSettle();
        expect(find.text('Total Income: LKR 290,000'), findsOneWidget);
        expect(find.text('Assigned: LKR 290,000'), findsOneWidget);
        expect(find.text('Unassigned'), findsOneWidget);
        // Both Total Used and Unassigned are LKR 0.
        expect(find.text('LKR 0'), findsNWidgets(2));
      },
    );
  });
}
