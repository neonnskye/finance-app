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
import 'package:finance_app/ui/core/widgets/frosted_subpage_top_bar.dart';
import 'package:finance_app/ui/features/accounts/view_models/accounts_view_model.dart';
import 'package:finance_app/ui/features/budget/view_models/monthly_budget_view_model.dart';
import 'package:finance_app/ui/features/budget/views/add_fixed_bill_view.dart';
import 'package:finance_app/ui/features/budget/views/budget_setup_view.dart';
import 'package:finance_app/ui/features/dashboard/view_models/dashboard_view_model.dart';
import 'package:finance_app/ui/features/dashboard/views/dashboard_view.dart';
import 'package:finance_app/ui/features/profile/view_models/profile_view_model.dart';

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
    id: 'acc_boc_1',
    name: 'BOC Savings',
    subtitle: 'Savings',
    color: Color(0xFF0077C8),
    currency: Currency.lkr,
    balanceMinor: 50000000,
    isPrimary: true,
  );

  final DateTime dec2026 = DateTime(2026, 12, 15, 10, 30);

  const Map<String, int> testAllocations = <String, int>{
    'bills': 3000000,
    'groceries': 2000000,
    'transport': 1500000,
    'dining': 1500000,
    'shopping': 1000000,
    'education': 1000000,
  };

  group('MonthlyBudgetViewModel fixed bill creation & variable total', () {
    test('validates fixed bill inputs, rejects duplicates/invalid amounts, and updates fixed total and remaining allocation', () async {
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
      vm.updatePlannedMonthlyIncomeFromText('450,000');

      expect(vm.validateNewFixedBillName(''), 'Bill name is required.');
      expect(
        vm.validateNewFixedBillName('Apartment Rent'),
        'A fixed bill named "Apartment Rent" already exists.',
      );
      expect(
        vm.validateNewFixedBillAmountText(''),
        'Monthly amount is required.',
      );
      expect(
        vm.validateNewFixedBillAmountText('0'),
        'Monthly amount must be greater than 0.',
      );
      expect(
        vm.validateNewFixedBillAmountText('-500'),
        'Enter a valid non-negative amount.',
      );

      final AddFixedBillResult result = vm.addFixedBill(
        name: 'Fiber Internet',
        billerName: 'SLT-Mobitel',
        rawAmount: '8,500',
        dueDayOfMonth: 10,
        categoryPreset: FixedBillPresets.options.first,
      );

      expect(result.isSuccess, isTrue);
      expect(result.bill!.name, 'Fiber Internet');
      expect(result.bill!.billerName, 'SLT-Mobitel');
      expect(result.bill!.dueDayOfMonth, 10);
      expect(result.bill!.amountMinor, 850000);
      // 190,000 + 8,500 = 198,500
      expect(vm.totalFixedBillsMinor, 19850000);
      // 450,000 - 100,000 - 198,500 = 151,500
      expect(vm.remainingToAllocateMinor, 15150000);
    });
  });

  group('BudgetSetupView variable total & AddFixedBillView navigation', () {
    testWidgets(
      'displays green Variable Expense Budgets total that updates on add/edit/delete and navigates to AddFixedBillView',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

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

        final DashboardViewModel dashboardVm = DashboardViewModel(
          transactionRepository: txRepo,
          categoryRepository: catRepo,
          accountRepository: accounts,
        );
        final AccountsViewModel accountsVm = AccountsViewModel(
          accountRepository: accounts,
        );
        final MonthlyBudgetViewModel budgetVm = MonthlyBudgetViewModel(
          transactionRepository: txRepo,
          categoryRepository: catRepo,
          accountRepository: accounts,
          categoryAllocationsMinor: testAllocations,
          clock: () => dec2026,
        );
        final ProfileViewModel profileVm = ProfileViewModel();
        addTearDown(() {
          dashboardVm.dispose();
          accountsVm.dispose();
          budgetVm.dispose();
          profileVm.dispose();
        });

        await Future.wait(<Future<void>>[
          dashboardVm.loadTransactions(),
          accountsVm.loadAccounts(),
          budgetVm.loadBudget(),
        ]);
        budgetVm.updatePlannedMonthlyIncomeFromText('450,000');

        await tester.pumpWidget(
          _wrapWithApp(
            DashboardView(
              dashboardViewModel: dashboardVm,
              accountsViewModel: accountsVm,
              monthlyBudgetViewModel: budgetVm,
              profileViewModel: profileVm,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Open BudgetSetupView and verify Variable Expense Budgets total.
        await tester.tap(find.text('Budget'));
        await tester.pumpAndSettle();
        expect(find.byType(BudgetSetupView), findsOneWidget);
        expect(find.text('Variable Expense Budgets'), findsOneWidget);
        expect(find.text('Total: LKR 100,000'), findsOneWidget);
        final Text initialVarTotal = tester.widget<Text>(
          find.text('Total: LKR 100,000'),
        );
        expect(initialVarTotal.style?.color, AppColors.lime);

        // 2. Verify variable total updates live on add, edit, and delete.
        final CreateBudgetCategoryResult created = await budgetVm
            .createBudgetCategory(
              name: 'Fitness',
              group: BudgetCategoryGroup.wants,
              iconName: 'savings',
              colorOption: BudgetCategoryPresets.colorOptions.first,
              rawAssignedAmount: '15,000',
            );
        expect(created.isSuccess, isTrue);
        await tester.pumpAndSettle();
        expect(find.text('Total: LKR 115,000'), findsOneWidget);

        await budgetVm.updateBudgetCategory(
          categoryId: created.category!.id,
          name: 'Fitness',
          group: BudgetCategoryGroup.wants,
          iconName: 'savings',
          colorOption: BudgetCategoryPresets.colorOptions.first,
          rawAssignedAmount: '20,000',
        );
        await tester.pumpAndSettle();
        expect(find.text('Total: LKR 120,000'), findsOneWidget);

        await budgetVm.deleteBudgetCategory(created.category!.id);
        await tester.pumpAndSettle();
        expect(find.text('Total: LKR 100,000'), findsOneWidget);

        // 3. Scroll to Fixed Monthly Bills heading and tap + Add New Fixed Bill.
        await tester.scrollUntilVisible(
          find.text('+ Add New Fixed Bill'),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(find.text('+ Add New Fixed Bill'));
        await tester.pumpAndSettle();
        expect(find.text('Fixed Monthly Bills'), findsOneWidget);
        expect(find.text('Update Fixed Monthly Bills'), findsNothing);
        expect(find.text('Total: LKR 190,000'), findsOneWidget);

        await tester.tap(find.text('+ Add New Fixed Bill'));
        await tester.pumpAndSettle();

        // 4. Verify AddFixedBillView fields and Back navigation.
        expect(find.byType(AddFixedBillView), findsOneWidget);
        expect(find.text('Bill Name'), findsOneWidget);
        expect(find.text('Biller / Provider Name'), findsOneWidget);
        expect(find.text('Monthly Amount'), findsOneWidget);
        expect(find.text('Due Date'), findsOneWidget);
        expect(find.text('Day 5 of every month'), findsOneWidget);
        expect(find.text('Category & Icon'), findsOneWidget);
        expect(find.text('Internet'), findsOneWidget);
        expect(find.text('Insurance'), findsOneWidget);
        expect(find.text('Rent'), findsOneWidget);
        expect(find.text('Medicine'), findsOneWidget);
        expect(find.text('Phone'), findsOneWidget);
        expect(find.text('Other'), findsOneWidget);

        await tester.tap(
          find.descendant(
            of: find.byType(FrostedSubpageTopBar),
            matching: find.byIcon(Icons.chevron_left_rounded),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(BudgetSetupView), findsOneWidget);

        // 5. Re-open AddFixedBillView, validate empty submission, then add bill.
        await tester.ensureVisible(find.text('+ Add New Fixed Bill'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('+ Add New Fixed Bill'));
        await tester.pumpAndSettle();

        final Finder submitBtn = find.byKey(
          const ValueKey<String>('submit_add_fixed_bill_button'),
        );
        await tester.ensureVisible(submitBtn);
        await tester.pumpAndSettle();
        await tester.tap(submitBtn);
        await tester.pumpAndSettle();

        expect(find.text('Bill name is required.'), findsOneWidget);
        expect(find.text('Monthly amount is required.'), findsOneWidget);

        await tester.enterText(
          find.byKey(const ValueKey<String>('add_fixed_bill_name_input')),
          'Home Internet',
        );
        await tester.enterText(
          find.byKey(const ValueKey<String>('add_fixed_bill_biller_input')),
          'SLT-Mobitel',
        );
        await tester.enterText(
          find.byKey(const ValueKey<String>('add_fixed_bill_amount_input')),
          '10,000',
        );
        await tester.ensureVisible(
          find.byKey(const ValueKey<String>('add_fixed_bill_category_phone')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey<String>('add_fixed_bill_category_phone')),
        );
        await tester.pumpAndSettle();

        await tester.ensureVisible(submitBtn);
        await tester.pumpAndSettle();
        await tester.tap(submitBtn);
        await tester.pumpAndSettle();

        // 6. Returned to BudgetSetupView with updated fixed bill, total, and remaining.
        expect(find.byType(BudgetSetupView), findsOneWidget);
        expect(find.text('Home Internet'), findsOneWidget);
        expect(find.text('Total: LKR 200,000'), findsOneWidget);
        // 450,000 - 100,000 - 200,000 = LKR 150,000
        await tester.scrollUntilVisible(
          find.text('Remaining to Allocate:'),
          -250,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('LKR 150,000'), findsOneWidget);
      },
    );
  });
}
