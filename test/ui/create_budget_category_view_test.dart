import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:finance_app/data/repositories/account_repository.dart';
import 'package:finance_app/data/repositories/category_repository.dart';
import 'package:finance_app/data/repositories/pending_sms_repository.dart';
import 'package:finance_app/data/repositories/transaction_repository.dart';
import 'package:finance_app/domain/models/account.dart';
import 'package:finance_app/domain/models/category.dart';
import 'package:finance_app/domain/models/currency.dart';
import 'package:finance_app/domain/models/monthly_budget_summary.dart';
import 'package:finance_app/ui/core/theme/app_theme.dart';
import 'package:finance_app/ui/core/widgets/frosted_subpage_top_bar.dart';
import 'package:finance_app/ui/features/accounts/view_models/accounts_view_model.dart';
import 'package:finance_app/ui/features/budget/view_models/monthly_budget_view_model.dart';
import 'package:finance_app/ui/features/budget/views/budget_setup_view.dart';
import 'package:finance_app/ui/features/budget/views/create_budget_category_view.dart';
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
  Future<void> deleteCategory(String id) => _delegate.deleteCategory(id);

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

  group('MonthlyBudgetViewModel category creation', () {
    test('persists new category, updates variable budgets and Remaining to Allocate', () async {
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

      final CreateBudgetCategoryResult result = await vm.createBudgetCategory(
        name: 'Fitness',
        group: BudgetCategoryGroup.wants,
        iconName: 'savings',
        colorOption: BudgetCategoryPresets.colorOptions[2],
        rawAssignedAmount: '15,000',
      );

      expect(result.isSuccess, isTrue);
      expect(result.category, isNotNull);
      expect(result.category!.name, 'Fitness');
      expect(result.category!.subtitle, 'Wants');
      expect(result.category!.iconName, 'savings');
      expect(result.category!.icon, Icons.savings_rounded);
      expect(result.category!.colorHex, '#38BDF8');

      // Persisted in CategoryRepository.
      final List<CategoryItem> persisted = await catRepo.getCategories();
      expect(
        persisted.any((CategoryItem c) => c.id == result.category!.id),
        isTrue,
      );

      // Immediately reflected in ViewModel variable budgets & Remaining to Allocate.
      final CategoryBudgetProgress createdEntry = vm.variableExpenseBudgets
          .firstWhere(
            (CategoryBudgetProgress p) => p.category.id == result.category!.id,
          );
      expect(createdEntry.assignedMinor, 1500000);
      expect(vm.remainingToAllocateMinor, 14500000);
    });

    test('rejects blank name, duplicate name (case-insensitive), and invalid amounts', () async {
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

      expect(vm.validateNewCategoryName('   '), 'Category name is required.');
      expect(
        vm.validateNewCategoryName('groceries'),
        'A budget category named "groceries" already exists.',
      );
      expect(
        vm.validateNewCategoryName('GROCERIES'),
        'A budget category named "GROCERIES" already exists.',
      );
      expect(
        vm.validateNewCategoryAmountText(''),
        'Assigned amount is required.',
      );
      expect(
        vm.validateNewCategoryAmountText('-500'),
        'Enter a valid non-negative amount.',
      );
      expect(
        vm.validateNewCategoryAmountText('abc'),
        'Enter a valid non-negative amount.',
      );

      final CreateBudgetCategoryResult duplicateResult = await vm
          .createBudgetCategory(
            name: 'Education',
            group: BudgetCategoryGroup.needs,
            iconName: 'school',
            colorOption: BudgetCategoryPresets.colorOptions.first,
            rawAssignedAmount: '10,000',
          );
      expect(duplicateResult.isSuccess, isFalse);
      expect(duplicateResult.errorMessage, contains('already exists'));
    });

    test(
      'handles repository write failure cleanly without corrupting state',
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
        final _FailingWriteCategoryRepository failingCatRepo =
            _FailingWriteCategoryRepository(baseCatRepo);

        final MonthlyBudgetViewModel vm = MonthlyBudgetViewModel(
          transactionRepository: txRepo,
          categoryRepository: failingCatRepo,
          accountRepository: accounts,
          categoryAllocationsMinor: testAllocations,
          clock: () => dec2026,
        );
        addTearDown(vm.dispose);
        await vm.loadBudget();
        vm.updatePlannedMonthlyIncomeFromText('450,000');

        final int countBefore = vm.variableExpenseBudgets.length;
        final CreateBudgetCategoryResult result = await vm.createBudgetCategory(
          name: 'Travel',
          group: BudgetCategoryGroup.wants,
          iconName: 'directions_transit',
          colorOption: BudgetCategoryPresets.colorOptions.first,
          rawAssignedAmount: '12,000',
        );

        expect(result.isSuccess, isFalse);
        expect(
          result.errorMessage,
          'Could not save category. Please try again.',
        );
        expect(vm.variableExpenseBudgets.length, countBefore);
      },
    );
  });

  group('CreateBudgetCategoryView UI & Budget Setup integration', () {
    testWidgets(
      'navigates from BudgetSetupView, validates inputs, supports Back, saves new category, updates Remaining to Allocate, and persists across Budget Progress navigation',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(390, 844);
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

        // 1. Dashboard -> BudgetSetupView.
        await tester.tap(find.text('Budget'));
        await tester.pumpAndSettle();
        expect(find.byType(BudgetSetupView), findsOneWidget);
        expect(find.text('LKR 160,000'), findsOneWidget);

        // 2. Tap "+ Add New Budget Category" -> CreateBudgetCategoryView.
        await tester.scrollUntilVisible(
          find.text('+ Add New Budget Category'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(find.text('+ Add New Budget Category'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('+ Add New Budget Category'));
        await tester.pumpAndSettle();

        expect(find.byType(CreateBudgetCategoryView), findsOneWidget);
        expect(find.text('Available to Assign:'), findsOneWidget);
        expect(find.text('LKR 160,000'), findsOneWidget);
        expect(find.text('Category Information'), findsOneWidget);
        expect(find.text('Budget Allocation'), findsOneWidget);

        // Verify all 6 Figma icons are present.
        expect(
          find.byKey(const ValueKey<String>('category_icon_school')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey<String>('category_icon_receipt_long')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey<String>('category_icon_shopping_cart')),
          findsOneWidget,
        );
        expect(
          find.byKey(
            const ValueKey<String>('category_icon_directions_transit'),
          ),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey<String>('category_icon_savings')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey<String>('category_icon_shopping_bag')),
          findsOneWidget,
        );

        // 3. Test Back navigation returns cleanly to BudgetSetupView.
        await tester.tap(
          find.descendant(
            of: find.byType(FrostedSubpageTopBar),
            matching: find.byIcon(Icons.chevron_left_rounded),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(BudgetSetupView), findsOneWidget);
        expect(find.byType(CreateBudgetCategoryView), findsNothing);

        // 4. Re-open CreateBudgetCategoryView and verify validation errors.
        await tester.tap(find.text('+ Add New Budget Category'));
        await tester.pumpAndSettle();

        final Finder submitBtn = find.byKey(
          const ValueKey<String>('submit_create_category_button'),
        );
        await tester.scrollUntilVisible(
          submitBtn,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(submitBtn);
        await tester.pumpAndSettle();
        await tester.tap(submitBtn);
        await tester.pumpAndSettle();

        expect(find.text('Category name is required.'), findsOneWidget);
        expect(find.text('Assigned amount is required.'), findsOneWidget);

        // Duplicate name + invalid amount.
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey<String>('create_category_name_input')),
          -200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.enterText(
          find.byKey(const ValueKey<String>('create_category_name_input')),
          'Groceries',
        );
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey<String>('create_category_amount_input')),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.enterText(
          find.byKey(const ValueKey<String>('create_category_amount_input')),
          'abc',
        );
        await tester.scrollUntilVisible(
          submitBtn,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(submitBtn);
        await tester.pumpAndSettle();
        await tester.tap(submitBtn);
        await tester.pumpAndSettle();

        expect(
          find.text('A budget category named "Groceries" already exists.'),
          findsOneWidget,
        );
        expect(find.text('Enter a valid non-negative amount.'), findsOneWidget);

        // 5. Enter valid category: Emergency Fund, Savings group, Savings icon, Sky color, LKR 15,000.
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey<String>('create_category_name_input')),
          -200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.enterText(
          find.byKey(const ValueKey<String>('create_category_name_input')),
          'Emergency Fund',
        );
        await tester.tap(
          find.byKey(const ValueKey<String>('category_group_savings')),
        );
        await tester.tap(
          find.byKey(const ValueKey<String>('category_icon_savings')),
        );
        await tester.tap(
          find.byKey(const ValueKey<String>('category_color_sky')),
        );
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey<String>('create_category_amount_input')),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.enterText(
          find.byKey(const ValueKey<String>('create_category_amount_input')),
          '15,000',
        );
        await tester.scrollUntilVisible(
          submitBtn,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(submitBtn);
        await tester.pumpAndSettle();
        await tester.tap(submitBtn);
        await tester.pumpAndSettle();

        // 6. Returned to BudgetSetupView with new category and updated Remaining to Allocate.
        expect(find.byType(BudgetSetupView), findsOneWidget);
        expect(find.text('Emergency Fund'), findsOneWidget);
        expect(find.byIcon(Icons.savings_rounded), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('Remaining to Allocate:'),
          -250,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('LKR 145,000'), findsOneWidget);

        // 7. Navigate to View Budget Progress and verify category persists there too.
        await tester.scrollUntilVisible(
          find.text('View Budget Progress'),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.text('View Budget Progress'));
        await tester.pumpAndSettle();

        expect(find.byType(MonthlyBudgetView), findsOneWidget);
        expect(find.text('CATEGORY PROGRESS (7 CATEGORIES)'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('Emergency Fund'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Emergency Fund'), findsOneWidget);
        expect(find.byIcon(Icons.savings_rounded), findsOneWidget);

        // 8. Navigate Back to BudgetSetupView and verify category is still present.
        await tester.scrollUntilVisible(
          find.byType(FrostedSubpageTopBar),
          -300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(
          find.descendant(
            of: find.byType(FrostedSubpageTopBar),
            matching: find.byIcon(Icons.chevron_left_rounded),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(BudgetSetupView), findsOneWidget);
        expect(find.text('Emergency Fund'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('Remaining to Allocate:'),
          -300,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('LKR 145,000'), findsOneWidget);
      },
    );
  });
}
