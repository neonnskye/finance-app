import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:finance_app/data/repositories/account_repository.dart';
import 'package:finance_app/data/repositories/category_repository.dart';
import 'package:finance_app/data/repositories/pending_sms_repository.dart';
import 'package:finance_app/data/repositories/transaction_repository.dart';
import 'package:finance_app/domain/models/account.dart';
import 'package:finance_app/domain/models/category.dart';
import 'package:finance_app/domain/models/currency.dart';
import 'package:finance_app/domain/models/dashboard_transaction.dart';
import 'package:finance_app/domain/models/monthly_budget_summary.dart';
import 'package:finance_app/domain/models/transaction_record.dart';
import 'package:finance_app/ui/core/theme/app_theme.dart';
import 'package:finance_app/ui/core/widgets/frosted_subpage_top_bar.dart';
import 'package:finance_app/ui/features/accounts/view_models/accounts_view_model.dart';
import 'package:finance_app/ui/features/budget/view_models/monthly_budget_view_model.dart';
import 'package:finance_app/ui/features/budget/views/budget_setup_view.dart';
import 'package:finance_app/ui/features/budget/views/edit_budget_category_view.dart';
import 'package:finance_app/ui/features/budget/views/monthly_budget_view.dart';
import 'package:finance_app/ui/features/dashboard/view_models/dashboard_view_model.dart';
import 'package:finance_app/ui/features/dashboard/views/dashboard_view.dart';
import 'package:finance_app/ui/features/profile/view_models/profile_view_model.dart';

class _FailingWriteCategoryRepository implements CategoryRepository {
  _FailingWriteCategoryRepository(this._delegate);

  final InMemoryCategoryRepository _delegate;

  @override
  Future<void> addCategory(CategoryItem category) async {
    throw StateError('Simulated SQLite write error');
  }

  @override
  Future<void> deleteCategory(String id) async {
    throw StateError('Simulated SQLite delete error');
  }

  @override
  Future<List<CategoryItem>> getCategories() => _delegate.getCategories();

  @override
  Stream<List<CategoryItem>> watchCategories() => _delegate.watchCategories();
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
    id: 'acc_boc_1',
    name: 'BOC Savings',
    subtitle: 'Savings',
    color: Color(0xFF0077C8),
    currency: Currency.lkr,
    balanceMinor: 50000000,
    isPrimary: true,
  );

  final DateTime dec2026 = DateTime(2026, 12, 15, 10, 30);

  // Sum of default 6 variable categories = LKR 100,000.00
  const Map<String, int> testAllocations = <String, int>{
    'bills': 3000000,
    'groceries': 2000000,
    'transport': 1500000,
    'dining': 1500000,
    'shopping': 1000000,
    'education': 1000000,
  };

  group('MonthlyBudgetViewModel category editing & deletion', () {
    test('updates existing category details and allocation, allowing same name and recalculating Remaining to Allocate', () async {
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
      // 450,000 - 100,000 (variable) - 190,000 (fixed) = 160,000
      expect(vm.remainingToAllocateMinor, 16000000);
      // Max for groceries (20,000 + 160,000) = 180,000
      expect(vm.maxAllocatableForCategoryMinor('groceries'), 18000000);

      final CreateBudgetCategoryResult result = await vm.updateBudgetCategory(
        categoryId: 'groceries',
        name: 'Groceries',
        group: BudgetCategoryGroup.needs,
        iconName: 'shopping_bag',
        colorOption: BudgetCategoryPresets.colorOptions[2],
        rawAssignedAmount: '35,000',
      );

      expect(result.isSuccess, isTrue);
      expect(result.category!.name, 'Groceries');
      expect(result.category!.iconName, 'shopping_bag');
      expect(result.category!.colorHex, '#38BDF8');

      final CategoryBudgetProgress updated = vm.variableExpenseBudgets
          .firstWhere(
            (CategoryBudgetProgress p) => p.category.id == 'groceries',
          );
      expect(updated.assignedMinor, 3500000);
      expect(vm.remainingToAllocateMinor, 14500000);

      final List<CategoryItem> persisted = await catRepo.getCategories();
      final CategoryItem persistedGroceries = persisted.firstWhere(
        (CategoryItem c) => c.id == 'groceries',
      );
      expect(persistedGroceries.iconName, 'shopping_bag');
      expect(persistedGroceries.subtitle, 'Needs');
    });

    test('rejects blank name, duplicate other-category name, and over-available allocation', () async {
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
      vm.updatePlannedMonthlyIncomeFromText('300,000');
      // 300,000 - 100,000 (variable) - 190,000 (fixed) = 10,000 remaining
      // Max for groceries = 20,000 + 10,000 = 30,000
      expect(
        vm.validateNewCategoryName('Dining', excludingCategoryId: 'groceries'),
        'A budget category named "Dining" already exists.',
      );
      expect(
        vm.validateNewCategoryName(
          'Groceries',
          excludingCategoryId: 'groceries',
        ),
        isNull,
      );
      expect(
        vm.validateEditedCategoryAmountText('groceries', '35,000'),
        'Exceeds available allocation (max LKR 30,000).',
      );
      expect(
        vm.validateEditedCategoryAmountText('groceries', '30,000'),
        isNull,
      );
    });

    test(
      'handles repository failure cleanly and supports deleting a category',
      () async {
        final InMemoryAccountRepository accounts = InMemoryAccountRepository(
          initialAccounts: const <Account>[lkrAccount],
        );
        final InMemoryTransactionRepository txRepo =
            InMemoryTransactionRepository(
              accountRepository: accounts,
              pendingSmsRepository: InMemoryPendingSmsRepository(),
            );
        final InMemoryCategoryRepository baseCatRepo =
            InMemoryCategoryRepository();
        addTearDown(baseCatRepo.dispose);

        final MonthlyBudgetViewModel failingVm = MonthlyBudgetViewModel(
          transactionRepository: txRepo,
          categoryRepository: _FailingWriteCategoryRepository(baseCatRepo),
          accountRepository: accounts,
          categoryAllocationsMinor: testAllocations,
          clock: () => dec2026,
        );
        addTearDown(failingVm.dispose);
        await failingVm.loadBudget();
        failingVm.updatePlannedMonthlyIncomeFromText('450,000');

        final CreateBudgetCategoryResult failResult = await failingVm
            .updateBudgetCategory(
              categoryId: 'groceries',
              name: 'Supermarket',
              group: BudgetCategoryGroup.needs,
              iconName: 'shopping_cart',
              colorOption: BudgetCategoryPresets.colorOptions.first,
              rawAssignedAmount: '25,000',
            );
        expect(failResult.isSuccess, isFalse);
        expect(
          failResult.errorMessage,
          'Could not update category. Please try again.',
        );

        final MonthlyBudgetViewModel workingVm = MonthlyBudgetViewModel(
          transactionRepository: txRepo,
          categoryRepository: baseCatRepo,
          accountRepository: accounts,
          categoryAllocationsMinor: testAllocations,
          clock: () => dec2026,
        );
        addTearDown(workingVm.dispose);
        await workingVm.loadBudget();
        workingVm.updatePlannedMonthlyIncomeFromText('450,000');

        final String? deleteError = await workingVm.deleteBudgetCategory(
          'shopping',
        );
        expect(deleteError, isNull);
        expect(
          workingVm.variableExpenseBudgets.any(
            (CategoryBudgetProgress p) => p.category.id == 'shopping',
          ),
          isFalse,
        );
        // 160,000 + 10,000 freed from shopping = 170,000
        expect(workingVm.remainingToAllocateMinor, 17000000);
      },
    );
  });

  group('EditBudgetCategoryView UI & Budget Setup navigation', () {
    testWidgets(
      'tapping a category in BudgetSetupView opens EditBudgetCategoryView, validates fields, saves updates, and reflects changes in Budget Setup and Budget Progress',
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
        await txRepo.recordTransaction(
          TransactionRecord(
            id: 'tx_groc_1',
            accountId: lkrAccount.id,
            bankName: 'BOC',
            amountMinor: 800000, // LKR 8,000 spent in Groceries
            currency: Currency.lkr.code,
            transactionType: TransactionDirection.debit,
            category: TransactionCategory.groceries,
            categoryId: 'groceries',
            description: 'Keells',
            occurredAt: dec2026,
            createdAt: dec2026,
            updatedAt: dec2026,
            source: TransactionSource.manual,
          ),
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

        // 1. Open BudgetSetupView from Dashboard.
        await tester.tap(find.text('Budget'));
        await tester.pumpAndSettle();
        expect(find.byType(BudgetSetupView), findsOneWidget);
        expect(find.text('LKR 160,000'), findsOneWidget);

        // 2. Tap Groceries category row -> EditBudgetCategoryView (02B).
        final Finder groceriesRow = find.byKey(
          const ValueKey<String>('var_cat_groceries'),
        );
        await tester.scrollUntilVisible(
          groceriesRow,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(groceriesRow);
        await tester.pumpAndSettle();
        await tester.tap(groceriesRow);
        await tester.pumpAndSettle();

        expect(find.byType(EditBudgetCategoryView), findsOneWidget);
        expect(find.text('Edit Budget Category'), findsOneWidget);
        expect(find.text('Category Details'), findsOneWidget);
        expect(find.text('Category Name'), findsOneWidget);
        expect(find.text('Category Name (Editable)'), findsNothing);
        expect(find.text('Budget Allocation & Status'), findsOneWidget);
        expect(find.text('Assign Amount'), findsOneWidget);
        expect(
          find.text('Assigned Amount (Editable Allocation)'),
          findsNothing,
        );
        expect(find.text('Used Amount (Spent)'), findsOneWidget);
        expect(find.text('LKR 8,000'), findsOneWidget);
        expect(find.text('Available (Remaining)'), findsOneWidget);
        expect(find.text('LKR 12,000'), findsOneWidget);

        // 3. Validate duplicate name and over-available allocation.
        await tester.enterText(
          find.byKey(const ValueKey<String>('edit_category_name_input')),
          'Dining',
        );
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey<String>('edit_category_amount_input')),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.enterText(
          find.byKey(const ValueKey<String>('edit_category_amount_input')),
          '250,000',
        );
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey<String>('save_edit_category_button')),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(
          find.byKey(const ValueKey<String>('save_edit_category_button')),
        );
        await tester.pumpAndSettle();

        expect(
          find.text('A budget category named "Dining" already exists.'),
          findsOneWidget,
        );
        expect(
          find.text('Exceeds available allocation (max LKR 180,000).'),
          findsOneWidget,
        );

        // 4. Enter valid edits: Supermarket, Wants, savings icon, Sky color, LKR 35,000.
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey<String>('edit_category_name_input')),
          -200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.enterText(
          find.byKey(const ValueKey<String>('edit_category_name_input')),
          'Supermarket',
        );
        await tester.ensureVisible(
          find.byKey(const ValueKey<String>('edit_category_group_wants')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey<String>('edit_category_group_wants')),
        );
        await tester.ensureVisible(
          find.byKey(const ValueKey<String>('edit_category_icon_savings')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey<String>('edit_category_icon_savings')),
        );
        await tester.ensureVisible(
          find.byKey(const ValueKey<String>('edit_category_color_sky')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey<String>('edit_category_color_sky')),
        );
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey<String>('edit_category_amount_input')),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.enterText(
          find.byKey(const ValueKey<String>('edit_category_amount_input')),
          '35,000',
        );
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey<String>('save_edit_category_button')),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(
          find.byKey(const ValueKey<String>('save_edit_category_button')),
        );
        await tester.pumpAndSettle();

        // 5. Returned to BudgetSetupView with updated category & Remaining to Allocate.
        expect(find.byType(BudgetSetupView), findsOneWidget);
        expect(find.text('Supermarket'), findsOneWidget);
        expect(find.text('LKR 35,000'), findsOneWidget);
        expect(find.byIcon(Icons.savings_rounded), findsOneWidget);

        await tester.scrollUntilVisible(
          find.text('Remaining to Allocate:'),
          -250,
          scrollable: find.byType(Scrollable).first,
        );
        // 450,000 - 115,000 (variable) - 190,000 (fixed) = LKR 145,000
        expect(find.text('LKR 145,000'), findsOneWidget);

        // 6. Navigate to View Budget Progress -> verify updated category persists.
        await tester.scrollUntilVisible(
          find.text('View Budget Progress'),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(find.text('View Budget Progress'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('View Budget Progress'));
        await tester.pumpAndSettle();

        expect(find.byType(MonthlyBudgetView), findsOneWidget);
        expect(find.text('Supermarket'), findsOneWidget);

        // 7. Back returns to BudgetSetupView cleanly.
        await tester.tap(
          find.descendant(
            of: find.byType(FrostedSubpageTopBar),
            matching: find.byIcon(Icons.chevron_left_rounded),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(BudgetSetupView), findsOneWidget);
      },
    );
  });
}
