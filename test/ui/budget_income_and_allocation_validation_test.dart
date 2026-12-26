import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:finance_app/data/repositories/account_repository.dart';
import 'package:finance_app/data/repositories/category_repository.dart';
import 'package:finance_app/data/repositories/pending_sms_repository.dart';
import 'package:finance_app/data/repositories/transaction_repository.dart';
import 'package:finance_app/domain/models/account.dart';
import 'package:finance_app/domain/models/currency.dart';
import 'package:finance_app/domain/models/monthly_budget_summary.dart';
import 'package:finance_app/ui/core/theme/app_theme.dart';
import 'package:finance_app/ui/features/budget/view_models/monthly_budget_view_model.dart';
import 'package:finance_app/ui/features/budget/views/budget_setup_view.dart';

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

  // Total variable allocations = LKR 100,000; default fixed bills = LKR 190,000.
  // Combined existing allocations = LKR 290,000 (29,000,000 minor units).
  const Map<String, int> testAllocations = <String, int>{
    'bills': 3000000,
    'groceries': 2000000,
    'transport': 1500000,
    'dining': 1500000,
    'shopping': 1000000,
    'education': 1000000,
  };

  Future<MonthlyBudgetViewModel> createViewModel() async {
    final InMemoryAccountRepository accounts = InMemoryAccountRepository(
      initialAccounts: const <Account>[lkrAccount],
    );
    final InMemoryTransactionRepository txRepo = InMemoryTransactionRepository(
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
    return vm;
  }

  group('Monthly Income validation & Remaining to Allocate business logic', () {
    test('rejects alphabetic, symbol, negative, zero, and malformed decimal monthly income without mutating state', () async {
      final MonthlyBudgetViewModel vm = await createViewModel();

      // Start from a valid income above existing LKR 290,000 allocations.
      expect(vm.updatePlannedMonthlyIncomeFromText('450,000'), isNull);
      expect(vm.effectiveMonthlyIncomeMinor, 45000000);
      expect(vm.remainingToAllocateMinor, 16000000);

      // Blank input rejected.
      expect(
        vm.updatePlannedMonthlyIncomeFromText('   '),
        'Monthly income is required.',
      );

      // Alphabetic and invalid symbol inputs rejected.
      expect(
        vm.updatePlannedMonthlyIncomeFromText('abc'),
        'Enter a valid numeric amount (numbers and decimals only).',
      );
      expect(
        vm.updatePlannedMonthlyIncomeFromText('LKR 450,000'),
        'Enter a valid numeric amount (numbers and decimals only).',
      );
      expect(
        vm.updatePlannedMonthlyIncomeFromText('450,000\$'),
        'Enter a valid numeric amount (numbers and decimals only).',
      );
      expect(
        vm.updatePlannedMonthlyIncomeFromText('450@000'),
        'Enter a valid numeric amount (numbers and decimals only).',
      );

      // Negative signs and zero rejected.
      expect(
        vm.updatePlannedMonthlyIncomeFromText('-450000'),
        'Monthly income must be greater than 0.',
      );
      expect(
        vm.updatePlannedMonthlyIncomeFromText('0'),
        'Monthly income must be greater than 0.',
      );
      expect(
        vm.updatePlannedMonthlyIncomeFromText('0.00'),
        'Monthly income must be greater than 0.',
      );

      // Too many decimal digits rejected for 2-decimal LKR.
      expect(
        vm.updatePlannedMonthlyIncomeFromText('450000.125'),
        'Enter a valid numeric amount (up to 2 decimal places).',
      );

      // Valid income remained intact and non-negative throughout.
      expect(vm.effectiveMonthlyIncomeMinor, 45000000);
      expect(vm.remainingToAllocateMinor, 16000000);
    });

    test(
      'supports valid decimal monthly income using exact integer minor units',
      () async {
        final MonthlyBudgetViewModel vm = await createViewModel();

        expect(vm.updatePlannedMonthlyIncomeFromText('350,000.75'), isNull);
        expect(vm.effectiveMonthlyIncomeMinor, 35000075);
        // 350,000.75 - 100,000.00 - 190,000.00 = 60,000.75 (6,000,075 minor)
        expect(vm.remainingToAllocateMinor, 6000075);
      },
    );

    test('rejects monthly income lower than existing allocations so Remaining to Allocate never becomes negative', () async {
      final MonthlyBudgetViewModel vm = await createViewModel();

      expect(vm.updatePlannedMonthlyIncomeFromText('350,000'), isNull);
      expect(vm.remainingToAllocateMinor, 6000000);

      final String? error = vm.updatePlannedMonthlyIncomeFromText('250,000');
      expect(
        error,
        'Monthly income cannot be less than total allocations (LKR 290,000).',
      );
      // Previous valid income is preserved; remaining never goes negative.
      expect(vm.effectiveMonthlyIncomeMinor, 35000000);
      expect(vm.remainingToAllocateMinor, 6000000);
      expect(vm.remainingToAllocateMinor >= 0, isTrue);

      // Exact match to existing allocations (Remaining = 0) is allowed.
      expect(vm.updatePlannedMonthlyIncomeFromText('290,000'), isNull);
      expect(vm.remainingToAllocateMinor, 0);
    });

    test('prevents adding a variable category or fixed bill beyond remaining allocatable income', () async {
      final MonthlyBudgetViewModel vm = await createViewModel();

      expect(vm.updatePlannedMonthlyIncomeFromText('310,000'), isNull);
      // Remaining = 310,000 - 100,000 - 190,000 = LKR 20,000.
      expect(vm.remainingToAllocateMinor, 2000000);

      // 1. Adding a category beyond LKR 20,000 is rejected.
      final CreateBudgetCategoryResult catOverResult = await vm
          .createBudgetCategory(
            name: 'Travel',
            group: BudgetCategoryGroup.wants,
            iconName: 'savings',
            colorOption: BudgetCategoryPresets.colorOptions.first,
            rawAssignedAmount: '25,000',
          );
      expect(catOverResult.isSuccess, isFalse);
      expect(
        catOverResult.errorMessage,
        'Exceeds available allocation (max LKR 20,000).',
      );
      expect(vm.remainingToAllocateMinor, 2000000);

      // 2. Adding a fixed bill beyond LKR 20,000 is rejected.
      final AddFixedBillResult billOverResult = vm.addFixedBill(
        name: 'Fiber Internet',
        billerName: 'SLT-Mobitel',
        rawAmount: '25,000',
        dueDayOfMonth: 5,
        categoryPreset: FixedBillPresets.options.first,
      );
      expect(billOverResult.isSuccess, isFalse);
      expect(
        billOverResult.errorMessage,
        'Exceeds available allocation (max LKR 20,000).',
      );
      expect(vm.remainingToAllocateMinor, 2000000);

      // 3. Editing an existing fixed bill beyond remaining is rejected.
      // Rent is 120,000; max allowed = 120,000 + 20,000 = 140,000.
      expect(
        vm.updateFixedBillAmountFromText('fixed_rent', '150,000'),
        'Exceeds available allocation (max LKR 140,000).',
      );
      expect(vm.remainingToAllocateMinor, 2000000);

      // 4. Adding within the remaining LKR 20,000 succeeds cleanly.
      final AddFixedBillResult billOk = vm.addFixedBill(
        name: 'Fiber Internet',
        billerName: 'SLT-Mobitel',
        rawAmount: '12,000',
        dueDayOfMonth: 5,
        categoryPreset: FixedBillPresets.options.first,
      );
      expect(billOk.isSuccess, isTrue);
      expect(vm.remainingToAllocateMinor, 800000);

      final CreateBudgetCategoryResult catOk = await vm.createBudgetCategory(
        name: 'Travel',
        group: BudgetCategoryGroup.wants,
        iconName: 'savings',
        colorOption: BudgetCategoryPresets.colorOptions.first,
        rawAssignedAmount: '8,000',
      );
      expect(catOk.isSuccess, isTrue);
      expect(vm.remainingToAllocateMinor, 0);
      expect(vm.remainingToAllocateMinor >= 0, isTrue);
    });

    testWidgets(
      'BudgetSetupView shows inline validation errors for alphabetic, negative, zero, and under-allocated Monthly Income',
      (WidgetTester tester) async {
        final MonthlyBudgetViewModel vm = await createViewModel();
        expect(vm.updatePlannedMonthlyIncomeFromText('450,000'), isNull);

        await tester.pumpWidget(
          _wrapWithApp(
            BudgetSetupView(viewModel: vm, onViewBudgetProgress: () {}),
          ),
        );
        await tester.pumpAndSettle();

        final Finder incomeField = find.byKey(
          const ValueKey<String>('monthly_income_input'),
        );

        await tester.enterText(incomeField, 'abc');
        await tester.pump();
        expect(
          find.text(
            'Enter a valid numeric amount (numbers and decimals only).',
          ),
          findsOneWidget,
        );

        await tester.enterText(incomeField, '-1000');
        await tester.pump();
        expect(
          find.text('Monthly income must be greater than 0.'),
          findsOneWidget,
        );

        await tester.enterText(incomeField, '0');
        await tester.pump();
        expect(
          find.text('Monthly income must be greater than 0.'),
          findsOneWidget,
        );

        await tester.enterText(incomeField, '200,000');
        await tester.pump();
        expect(
          find.text(
            'Monthly income cannot be less than total allocations (LKR 290,000).',
          ),
          findsOneWidget,
        );
        // Remaining to Allocate still shows previous valid LKR 160,000.
        expect(find.text('LKR 160,000'), findsOneWidget);

        await tester.enterText(incomeField, '300,000.50');
        await tester.pump();
        expect(
          find.text(
            'Monthly income cannot be less than total allocations (LKR 290,000).',
          ),
          findsNothing,
        );
        expect(vm.remainingToAllocateMinor, 1000050);
      },
    );

    test('blocks creating categories before entering a valid monthly income (even for 0 amount)', () async {
      final MonthlyBudgetViewModel vm = await createViewModel();
      expect(vm.hasValidMonthlyIncome, isFalse);

      final CreateBudgetCategoryResult zeroIncomePositive = await vm
          .createBudgetCategory(
            name: 'Fitness',
            group: BudgetCategoryGroup.wants,
            iconName: 'savings',
            colorOption: BudgetCategoryPresets.colorOptions.first,
            rawAssignedAmount: '5,000',
          );
      expect(zeroIncomePositive.isSuccess, isFalse);
      expect(
        zeroIncomePositive.errorMessage,
        MonthlyBudgetViewModel.missingMonthlyIncomeMessage,
      );

      final CreateBudgetCategoryResult zeroIncomeZero = await vm
          .createBudgetCategory(
            name: 'Fitness',
            group: BudgetCategoryGroup.wants,
            iconName: 'savings',
            colorOption: BudgetCategoryPresets.colorOptions.first,
            rawAssignedAmount: '0',
          );
      expect(zeroIncomeZero.isSuccess, isFalse);
      expect(
        zeroIncomeZero.errorMessage,
        MonthlyBudgetViewModel.missingMonthlyIncomeMessage,
      );
    });

    test('shows exact insufficient available balance message when remaining is zero, supports editing with current allocation excluded, and releases balance on delete', () async {
      final MonthlyBudgetViewModel vm = await createViewModel();

      // Allocate exactly the full income: 100,000 variable + 190,000 fixed = 290,000.
      expect(vm.updatePlannedMonthlyIncomeFromText('290,000'), isNull);
      expect(vm.remainingToAllocateMinor, 0);

      // Adding another category with a positive allocation is rejected with the exact message.
      final CreateBudgetCategoryResult zeroRemainingCat = await vm
          .createBudgetCategory(
            name: 'Fitness',
            group: BudgetCategoryGroup.wants,
            iconName: 'savings',
            colorOption: BudgetCategoryPresets.colorOptions.first,
            rawAssignedAmount: '5,000',
          );
      expect(zeroRemainingCat.isSuccess, isFalse);
      expect(
        zeroRemainingCat.errorMessage,
        'Insufficient available balance. You have no remaining amount to allocate.',
      );
      expect(vm.remainingToAllocateMinor, 0);

      // Adding a fixed bill when remaining is zero is also rejected with the exact message.
      final AddFixedBillResult zeroRemainingBill = vm.addFixedBill(
        name: 'Fiber Internet',
        billerName: 'SLT-Mobitel',
        rawAmount: '5,000',
        dueDayOfMonth: 5,
        categoryPreset: FixedBillPresets.options.first,
      );
      expect(zeroRemainingBill.isSuccess, isFalse);
      expect(
        zeroRemainingBill.errorMessage,
        'Insufficient available balance. You have no remaining amount to allocate.',
      );
      expect(vm.remainingToAllocateMinor, 0);

      // Editing an existing category excludes its current allocation (groceries = 20,000):
      // keeping 20,000 or reducing to 15,000 succeeds; increasing to 25,000 is rejected.
      expect(vm.maxAllocatableForCategoryMinor('groceries'), 2000000);
      final CreateBudgetCategoryResult overEdit = await vm.updateBudgetCategory(
        categoryId: 'groceries',
        name: 'Groceries',
        group: BudgetCategoryGroup.needs,
        iconName: 'shopping_cart',
        colorOption: BudgetCategoryPresets.colorOptions.first,
        rawAssignedAmount: '25,000',
      );
      expect(overEdit.isSuccess, isFalse);
      expect(
        overEdit.errorMessage,
        'Exceeds available allocation (max LKR 20,000).',
      );

      final CreateBudgetCategoryResult reducedEdit = await vm
          .updateBudgetCategory(
            categoryId: 'groceries',
            name: 'Groceries',
            group: BudgetCategoryGroup.needs,
            iconName: 'shopping_cart',
            colorOption: BudgetCategoryPresets.colorOptions.first,
            rawAssignedAmount: '15,000',
          );
      expect(reducedEdit.isSuccess, isTrue);
      // 5,000 released immediately.
      expect(vm.remainingToAllocateMinor, 500000);

      // Deleting a category ('shopping' = 10,000) releases its balance immediately.
      final String? deleteError = await vm.deleteBudgetCategory('shopping');
      expect(deleteError, isNull);
      expect(vm.remainingToAllocateMinor, 1500000);
      expect(vm.remainingToAllocateMinor >= 0, isTrue);

      // Now creating a new category within the released LKR 15,000 succeeds.
      final CreateBudgetCategoryResult createdAfterRelease = await vm
          .createBudgetCategory(
            name: 'Fitness',
            group: BudgetCategoryGroup.wants,
            iconName: 'savings',
            colorOption: BudgetCategoryPresets.colorOptions.first,
            rawAssignedAmount: '15,000',
          );
      expect(createdAfterRelease.isSuccess, isTrue);
      expect(vm.remainingToAllocateMinor, 0);
    });

    testWidgets(
      'BudgetSetupView blocks opening Create Budget Category before valid Monthly Income is entered and displays LKR 0 when fully allocated',
      (WidgetTester tester) async {
        final MonthlyBudgetViewModel vm = await createViewModel();
        bool addCategoryInvoked = false;

        await tester.pumpWidget(
          _wrapWithApp(
            BudgetSetupView(
              viewModel: vm,
              onViewBudgetProgress: () {},
              onAddBudgetCategory: () => addCategoryInvoked = true,
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.text('+ Add New Budget Category'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(find.text('+ Add New Budget Category'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('+ Add New Budget Category'));
        await tester.pumpAndSettle();

        expect(addCategoryInvoked, isFalse);
        expect(
          find.text(MonthlyBudgetViewModel.missingMonthlyIncomeMessage),
          findsWidgets,
        );

        // Enter exact full allocation income (LKR 290,000) -> displays LKR 0.
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey<String>('monthly_income_input')),
          -200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.enterText(
          find.byKey(const ValueKey<String>('monthly_income_input')),
          '290,000',
        );
        await tester.pumpAndSettle();

        expect(find.text('LKR 0'), findsOneWidget);
        expect(vm.remainingToAllocateMinor, 0);
      },
    );
  });
}
