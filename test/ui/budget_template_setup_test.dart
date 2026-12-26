import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:finance_app/data/repositories/account_repository.dart';
import 'package:finance_app/data/repositories/category_repository.dart';
import 'package:finance_app/data/repositories/pending_sms_repository.dart';
import 'package:finance_app/data/repositories/transaction_repository.dart';
import 'package:finance_app/domain/models/account.dart';
import 'package:finance_app/domain/models/budget_template.dart';
import 'package:finance_app/domain/models/currency.dart';
import 'package:finance_app/domain/models/monthly_budget_summary.dart';
import 'package:finance_app/ui/core/theme/app_theme.dart';
import 'package:finance_app/ui/core/widgets/app_bottom_nav_bar.dart';
import 'package:finance_app/ui/core/widgets/frosted_subpage_top_bar.dart';
import 'package:finance_app/ui/features/accounts/view_models/accounts_view_model.dart';
import 'package:finance_app/ui/features/budget/view_models/monthly_budget_view_model.dart';
import 'package:finance_app/ui/features/budget/views/budget_setup_view.dart';
import 'package:finance_app/ui/features/budget/views/budget_template_preview_view.dart';
import 'package:finance_app/ui/features/budget/views/budget_template_selection_view.dart';
import 'package:finance_app/ui/features/dashboard/view_models/dashboard_view_model.dart';
import 'package:finance_app/ui/features/dashboard/views/dashboard_view.dart';
import 'package:finance_app/ui/features/profile/view_models/profile_view_model.dart';
import 'package:finance_app/ui/features/profile/views/profile_view.dart';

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

  group('Budget Template Setup — Profile, Selection, Preview & Application', () {
    testWidgets(
      'places Budget Template Setup directly below Transaction History in Profile, displays all templates, previews 07A-07D, supports Back, and requires confirmation before applying',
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
        // Default variable (110,000) + fixed (190,000) = 300,000.
        // Setting 300,000 leaves LKR 0 remaining; template application still succeeds
        // because newly added template categories start at LKR 0.
        budgetVm.updatePlannedMonthlyIncomeFromText('300,000');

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

        // 1. Open Profile and verify Budget Template Setup is directly below Transaction History.
        await tester.tap(find.text('Profile'));
        await tester.pumpAndSettle();
        expect(find.byType(ProfileView), findsOneWidget);

        await tester.scrollUntilVisible(
          find.text('Budget Template Setup'),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Transaction History'), findsOneWidget);
        expect(find.text('Budget Template Setup'), findsOneWidget);
        expect(find.byIcon(Icons.grid_view_rounded), findsOneWidget);

        final double txHistoryY = tester
            .getTopLeft(find.text('Transaction History'))
            .dy;
        final double templateSetupY = tester
            .getTopLeft(find.text('Budget Template Setup'))
            .dy;
        expect(templateSetupY, greaterThan(txHistoryY));

        // 2. Tap Budget Template Setup -> opens BudgetTemplateSelectionView.
        await tester.ensureVisible(find.text('Budget Template Setup'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Budget Template Setup'));
        await tester.pumpAndSettle();

        expect(find.byType(BudgetTemplateSelectionView), findsOneWidget);
        expect(find.text('Budget Templates'), findsOneWidget);
        expect(find.text('Essential Budget'), findsOneWidget);
        expect(find.text('Student Budget'), findsOneWidget);
        expect(find.text('Family Budget'), findsOneWidget);
        expect(find.text('Custom Budget'), findsOneWidget);
        expect(find.textContaining('Focus'), findsNothing);
        expect(
          find.textContaining('Start with 100% user-defined categories'),
          findsNothing,
        );
        expect(
          find.text('Bills, Groceries, Transport & Savings'),
          findsOneWidget,
        );
        expect(find.text('Preview Template'), findsNothing);

        // 3. Tap Essential Budget card directly -> opens preview (07A).
        await tester.tap(
          find.byKey(const ValueKey<String>('budget_template_card_essential')),
        );
        await tester.pumpAndSettle();

        expect(find.byType(BudgetTemplatePreviewView), findsOneWidget);
        expect(find.text('Template Preview'), findsOneWidget);
        expect(find.text('Essential Budget'), findsOneWidget);
        expect(find.text('EXAMPLE ALLOCATIONS (5 CATEGORIES)'), findsOneWidget);
        expect(find.text('Bills & Utilities'), findsOneWidget);
        expect(find.text('Groceries'), findsOneWidget);
        expect(find.text('Back to Templates'), findsNothing);

        // Return to Templates via top back chevron.
        await tester.tap(
          find.descendant(
            of: find.byType(FrostedSubpageTopBar),
            matching: find.byIcon(Icons.chevron_left_rounded),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(BudgetTemplateSelectionView), findsOneWidget);

        // 4. Tap Family Budget card directly -> opens preview (07C).
        await tester.tap(
          find.byKey(const ValueKey<String>('budget_template_card_family')),
        );
        await tester.pumpAndSettle();

        expect(find.text('Family Budget'), findsOneWidget);
        expect(find.text('EXAMPLE ALLOCATIONS (6 CATEGORIES)'), findsOneWidget);
        expect(find.text('Household Bills'), findsOneWidget);
        expect(find.text('Back to Templates'), findsNothing);

        await tester.tap(
          find.descendant(
            of: find.byType(FrostedSubpageTopBar),
            matching: find.byIcon(Icons.chevron_left_rounded),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(BudgetTemplateSelectionView), findsOneWidget);

        // 5. Tap Custom Budget card directly -> opens preview (07D) empty state.
        await tester.tap(
          find.byKey(const ValueKey<String>('budget_template_card_custom')),
        );
        await tester.pumpAndSettle();

        expect(find.text('Custom Budget'), findsOneWidget);
        expect(find.text('YOUR CATEGORIES (0 CATEGORIES)'), findsOneWidget);
        expect(find.text('No categories yet'), findsOneWidget);
        expect(
          find.textContaining('Start with 100% user-defined categories'),
          findsNothing,
        );
        expect(find.text('Start Custom Budget'), findsOneWidget);
        expect(find.text('Back to Templates'), findsNothing);

        await tester.tap(
          find.descendant(
            of: find.byType(FrostedSubpageTopBar),
            matching: find.byIcon(Icons.chevron_left_rounded),
          ),
        );
        await tester.pumpAndSettle();

        // 6. Tap Student Budget card directly -> preview (07B), test Cancel, then Apply.
        await tester.tap(
          find.byKey(const ValueKey<String>('budget_template_card_student')),
        );
        await tester.pumpAndSettle();

        expect(find.text('Student Budget Template'), findsOneWidget);
        expect(find.text('Education & Courses'), findsOneWidget);

        final Finder applyBtn = find.byKey(
          const ValueKey<String>('apply_template_button'),
        );
        await tester.scrollUntilVisible(
          applyBtn,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(applyBtn);
        await tester.pumpAndSettle();
        await tester.tap(applyBtn);
        await tester.pumpAndSettle();

        // Cancel preserves existing categories.
        expect(find.text('Apply Student Budget?'), findsOneWidget);
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        expect(find.byType(BudgetTemplatePreviewView), findsOneWidget);
        expect(
          budgetVm.variableExpenseBudgets.any(
            (c) => c.category.name == 'Education & Courses',
          ),
          isFalse,
        );

        // Confirm applies Student Budget template cleanly.
        await tester.tap(applyBtn);
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey<String>('confirm_apply_template_button')),
        );
        await tester.pumpAndSettle();

        expect(find.byType(ProfileView), findsOneWidget);
        // Preserves all 6 existing categories + adds 5 Student Budget categories = 11.
        expect(
          budgetVm.variableExpenseBudgets.length,
          6 + BudgetTemplates.student.categories.length,
        );
        expect(
          budgetVm.variableExpenseBudgets.any(
            (c) => c.category.name == 'Groceries',
          ),
          isTrue,
        );
        final CategoryBudgetProgress addedEdu = budgetVm.variableExpenseBudgets
            .firstWhere((c) => c.category.name == 'Education & Courses');
        expect(addedEdu.assignedMinor, 0);
        // Variable Assigned (110,000), Unified Total Assigned (300,000),
        // Monthly Income (300,000), and Remaining (0) unchanged.
        expect(budgetVm.variableAssignedMinor, 11000000);
        expect(budgetVm.summary.totalAssignedMinor, 30000000);
        expect(budgetVm.effectiveMonthlyIncomeMinor, 30000000);
        expect(budgetVm.remainingToAllocateMinor, 0);
      },
    );

    test('applies templates even when remaining balance is zero, starts all new template categories at LKR 0, preserves existing categories/fixed bills/income, avoids duplicates, and leaves totals unchanged', () async {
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
        clock: () => dec2026,
      );
      addTearDown(vm.dispose);

      await vm.loadBudget();
      // Default variable = 110,000; default fixed = 190,000; total = 300,000.
      expect(vm.updatePlannedMonthlyIncomeFromText('315,000'), isNull);

      // 1. Add a user-created category ("Fitness", Sky Blue, LKR 15,000) to reach LKR 0 remaining.
      final CreateBudgetCategoryResult customCat = await vm
          .createBudgetCategory(
            name: 'Fitness',
            group: BudgetCategoryGroup.wants,
            iconName: 'savings',
            colorOption: BudgetCategoryPresets.colorOptions[2], // #38BDF8
            rawAssignedAmount: '15,000',
          );
      expect(customCat.isSuccess, isTrue);
      expect(vm.remainingToAllocateMinor, 0);

      final int totalAssignedBefore = vm.summary.totalAssignedMinor;
      final int incomeBefore = vm.effectiveMonthlyIncomeMinor;
      final int fixedCountBefore = vm.fixedBills.length;
      final int fixedTotalBefore = vm.totalFixedBillsMinor;

      // 2. Apply Essential Budget when remaining balance is LKR 0:
      //    Groceries and Transport already exist -> preserved, not duplicated.
      //    Missing: Bills & Utilities, Savings, Miscellaneous -> added with LKR 0.
      final String? essentialError = await vm.applyBudgetTemplate(
        BudgetTemplates.essential,
      );
      expect(essentialError, isNull);

      // Existing user-created category is completely preserved.
      final CategoryBudgetProgress preservedFitness = vm.variableExpenseBudgets
          .firstWhere((c) => c.category.id == customCat.category!.id);
      expect(preservedFitness.category.name, 'Fitness');
      expect(preservedFitness.category.iconName, 'savings');
      expect(preservedFitness.category.colorHex, '#38BDF8');
      expect(preservedFitness.assignedMinor, 1500000);

      // No duplicate Groceries or Transport created; existing assigned amounts unchanged.
      final List<CategoryBudgetProgress> groceriesMatches = vm
          .variableExpenseBudgets
          .where((c) => c.category.name.toLowerCase() == 'groceries')
          .toList();
      expect(groceriesMatches.length, 1);
      expect(groceriesMatches.first.assignedMinor, 2500000);

      final List<CategoryBudgetProgress> transportMatches = vm
          .variableExpenseBudgets
          .where((c) => c.category.name.toLowerCase() == 'transport')
          .toList();
      expect(transportMatches.length, 1);
      expect(transportMatches.first.assignedMinor, 1500000);

      // All newly added Essential categories start at LKR 0 (NOT illustrative preview amounts).
      for (final String addedName in <String>[
        'Bills & Utilities',
        'Savings',
        'Miscellaneous',
      ]) {
        final CategoryBudgetProgress added = vm.variableExpenseBudgets
            .firstWhere((c) => c.category.name == addedName);
        expect(added.assignedMinor, 0);
      }

      // Fixed bills, monthly income, Total Assigned, and Remaining to Allocate remain unchanged.
      expect(vm.fixedBills.length, fixedCountBefore);
      expect(vm.totalFixedBillsMinor, fixedTotalBefore);
      expect(vm.effectiveMonthlyIncomeMinor, incomeBefore);
      expect(vm.summary.totalAssignedMinor, totalAssignedBefore);
      expect(vm.remainingToAllocateMinor, 0);

      // 3. Apply Student Budget as well when remaining is still LKR 0 -> succeeds cleanly.
      expect(await vm.applyBudgetTemplate(BudgetTemplates.student), isNull);
      for (final BudgetTemplateCategory tplCat
          in BudgetTemplates.student.categories) {
        final CategoryBudgetProgress added = vm.variableExpenseBudgets
            .firstWhere((c) => c.category.name == tplCat.name);
        expect(added.assignedMinor, 0);
      }
      expect(vm.summary.totalAssignedMinor, totalAssignedBefore);
      expect(vm.remainingToAllocateMinor, 0);
    });

    testWidgets(
      'preserves Profile bottom navigation selection across Profile -> Budget Template Setup -> Preview and back, while main Budget highlights Budget',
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

        AppNavTab currentSelectedTab() => tester
            .widget<AppBottomNavBar>(find.byType(AppBottomNavBar))
            .selectedTab;

        // Dashboard starts with Overview selected.
        expect(currentSelectedTab(), AppNavTab.overview);

        // 1. Open Profile -> Profile tab is highlighted.
        await tester.tap(find.text('Profile'));
        await tester.pumpAndSettle();
        expect(find.byType(ProfileView), findsOneWidget);
        expect(currentSelectedTab(), AppNavTab.profile);

        // 2. Open Budget Template Setup from Profile -> Profile stays highlighted.
        await tester.scrollUntilVisible(
          find.text('Budget Template Setup'),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(find.text('Budget Template Setup'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Budget Template Setup'));
        await tester.pumpAndSettle();

        expect(find.byType(BudgetTemplateSelectionView), findsOneWidget);
        expect(currentSelectedTab(), AppNavTab.profile);

        // 3. Open a template preview -> Profile remains highlighted.
        await tester.tap(
          find.byKey(const ValueKey<String>('budget_template_card_essential')),
        );
        await tester.pumpAndSettle();
        expect(find.byType(BudgetTemplatePreviewView), findsOneWidget);
        expect(currentSelectedTab(), AppNavTab.profile);

        // 4. Navigate back from Preview -> Budget Template Setup still highlights Profile.
        await tester.tap(
          find.descendant(
            of: find.byType(FrostedSubpageTopBar),
            matching: find.byIcon(Icons.chevron_left_rounded),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(BudgetTemplateSelectionView), findsOneWidget);
        expect(currentSelectedTab(), AppNavTab.profile);

        // 5. Navigate back from Budget Template Setup -> returns to Profile with Profile highlighted.
        await tester.tap(
          find.descendant(
            of: find.byType(FrostedSubpageTopBar),
            matching: find.byIcon(Icons.chevron_left_rounded),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(ProfileView), findsOneWidget);
        expect(currentSelectedTab(), AppNavTab.profile);

        // 6. Open main Budget section -> Budget tab is highlighted as usual.
        await tester.tap(find.text('Budget'));
        await tester.pumpAndSettle();
        expect(find.byType(BudgetSetupView), findsOneWidget);
        expect(currentSelectedTab(), AppNavTab.budget);
      },
    );
  });
}
