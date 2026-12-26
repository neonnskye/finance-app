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
import 'package:finance_app/domain/models/pending_sms_transaction.dart';
import 'package:finance_app/domain/models/transaction_record.dart';
import 'package:finance_app/ui/core/theme/app_theme.dart';
import 'package:finance_app/ui/core/widgets/frosted_subpage_top_bar.dart';
import 'package:finance_app/ui/features/accounts/view_models/accounts_view_model.dart';
import 'package:finance_app/ui/features/budget/view_models/monthly_budget_view_model.dart';
import 'package:finance_app/ui/features/budget/views/budget_setup_view.dart';
import 'package:finance_app/ui/features/budget/views/monthly_budget_view.dart';
import 'package:finance_app/ui/features/budget/views/widgets/budget_category_setup_row.dart';
import 'package:finance_app/ui/features/dashboard/view_models/dashboard_view_model.dart';
import 'package:finance_app/ui/features/dashboard/views/dashboard_view.dart';
import 'package:finance_app/ui/features/profile/view_models/profile_view_model.dart';
import 'package:finance_app/ui/features/profile/views/profile_view.dart';

class _FailingTransactionRepository implements TransactionRepository {
  _FailingTransactionRepository(this._delegate);

  final TransactionRepository _delegate;
  bool shouldFail = true;

  @override
  Future<List<TransactionRecord>> getTransactions({
    String? accountId,
    int? limit,
  }) async {
    if (shouldFail) {
      throw StateError('Simulated load failure');
    }
    return _delegate.getTransactions(accountId: accountId, limit: limit);
  }

  @override
  Future<TransactionRecord?> getById(String id) => _delegate.getById(id);

  @override
  Future<void> recordTransaction(TransactionRecord record) =>
      _delegate.recordTransaction(record);

  @override
  Future<bool> commitPendingSmsTransaction({
    required String pendingSmsId,
    required PendingSmsStatus targetStatus,
    required TransactionRecord record,
  }) => _delegate.commitPendingSmsTransaction(
    pendingSmsId: pendingSmsId,
    targetStatus: targetStatus,
    record: record,
  );

  @override
  Future<void> updateTransaction(TransactionRecord updated) =>
      _delegate.updateTransaction(updated);

  @override
  Future<void> deleteTransaction(String id) => _delegate.deleteTransaction(id);

  @override
  Future<TransactionRecord?> recordBalanceReconciliation({
    required String accountId,
    required int targetBalanceMinor,
    required String description,
    required DateTime occurredAt,
    required String transactionId,
  }) => _delegate.recordBalanceReconciliation(
    accountId: accountId,
    targetBalanceMinor: targetBalanceMinor,
    description: description,
    occurredAt: occurredAt,
    transactionId: transactionId,
  );
}

Widget _wrapWithApp(Widget home) {
  return MaterialApp(
    theme: buildAppTheme(
      colorScheme: fallbackColorScheme(brightness: Brightness.dark),
    ),
    home: home,
  );
}

void main() {
  final DateTime dec2026 = DateTime(2026, 12, 15, 10, 0);
  final DateTime nov2026 = DateTime(2026, 11, 20, 14, 0);

  const Account lkrAccount = Account(
    id: 'acc_lkr',
    name: 'Commercial Bank',
    subtitle: 'Savings',
    color: Color(0xFF0077C8),
    balanceMinor: 5000000,
    currency: Currency.lkr,
    isPrimary: true,
  );

  const Map<String, int> testAllocations = <String, int>{
    'bills': 3000000, // LKR 30,000
    'groceries': 2500000, // LKR 25,000
    'transport': 1500000, // LKR 15,000
    'dining': 1000000, // LKR 10,000
    'shopping': 1000000, // LKR 10,000
    'education': 1000000, // LKR 10,000
  };

  TransactionRecord makeTx({
    required String id,
    required TransactionDirection direction,
    required int amountMinor,
    required TransactionCategory category,
    required DateTime occurredAt,
    String currency = 'LKR',
  }) {
    return TransactionRecord(
      id: id,
      accountId: lkrAccount.id,
      transactionType: direction,
      amountMinor: amountMinor,
      currency: currency,
      bankName: lkrAccount.name,
      description: 'Test $id',
      category: category,
      categoryId: category.name,
      occurredAt: occurredAt,
      source: TransactionSource.manual,
      createdAt: occurredAt,
      updatedAt: occurredAt,
    );
  }

  group('MonthlyBudgetViewModel', () {
    test('computes monthly income, assigned, used, available, unassigned, and category progress for the selected month only', () async {
      final InMemoryAccountRepository accounts = InMemoryAccountRepository(
        initialAccounts: const [lkrAccount],
      );
      final InMemoryTransactionRepository txRepo =
          InMemoryTransactionRepository(
            accountRepository: accounts,
            pendingSmsRepository: InMemoryPendingSmsRepository(),
          );
      final InMemoryCategoryRepository catRepo = InMemoryCategoryRepository();

      await txRepo.recordTransaction(
        makeTx(
          id: 'dec_salary',
          direction: TransactionDirection.credit,
          amountMinor: 12000000, // LKR 120,000
          category: TransactionCategory.bills,
          occurredAt: dec2026,
        ),
      );
      await txRepo.recordTransaction(
        makeTx(
          id: 'dec_bills',
          direction: TransactionDirection.debit,
          amountMinor: 1500000, // LKR 15,000
          category: TransactionCategory.bills,
          occurredAt: dec2026,
        ),
      );
      await txRepo.recordTransaction(
        makeTx(
          id: 'dec_groceries',
          direction: TransactionDirection.debit,
          amountMinor: 1200000, // LKR 12,000
          category: TransactionCategory.groceries,
          occurredAt: dec2026,
        ),
      );
      // Transaction in November must NOT leak into December totals.
      await txRepo.recordTransaction(
        makeTx(
          id: 'nov_transport',
          direction: TransactionDirection.debit,
          amountMinor: 500000, // LKR 5,000
          category: TransactionCategory.transport,
          occurredAt: nov2026,
        ),
      );

      final MonthlyBudgetViewModel vm = MonthlyBudgetViewModel(
        transactionRepository: txRepo,
        categoryRepository: catRepo,
        accountRepository: accounts,
        categoryAllocationsMinor: testAllocations,
        initialFixedBills: const <FixedBillBudgetItem>[],
        clock: () => dec2026,
      );
      addTearDown(vm.dispose);

      await vm.loadBudget();

      final MonthlyBudgetSummary decSummary = vm.summary;
      expect(decSummary.year, 2026);
      expect(decSummary.month, 12);
      expect(decSummary.totalIncomeMinor, 12000000);
      expect(decSummary.totalAssignedMinor, 10000000);
      expect(decSummary.totalUsedMinor, 2700000);
      expect(decSummary.totalAvailableMinor, 7300000);
      expect(decSummary.unassignedMinor, 2000000);
      expect(decSummary.isOverBudget, isFalse);

      final CategoryBudgetProgress bills = decSummary.categories.firstWhere(
        (CategoryBudgetProgress c) => c.category.id == 'bills',
      );
      expect(bills.assignedMinor, 3000000);
      expect(bills.usedMinor, 1500000);
      expect(bills.availableMinor, 1500000);
      expect(bills.progress, closeTo(0.5, 0.001));

      // Navigate to November 2026 -> only November's LKR 5,000 appears.
      vm.selectPreviousMonth();
      expect(vm.selectedMonth, DateTime(2026, 11, 1));
      expect(vm.summary.totalIncomeMinor, 0);
      expect(vm.summary.totalUsedMinor, 500000);
      expect(vm.summary.unassignedMinor, 0);

      // Navigate across year boundary (Nov 2026 -> Dec 2026 -> Jan 2027).
      vm.selectNextMonth();
      expect(vm.selectedMonth, DateTime(2026, 12, 1));
      vm.selectNextMonth();
      expect(vm.selectedMonth, DateTime(2027, 1, 1));
      expect(vm.summary.totalUsedMinor, 0);
    });

    test('handles load error and recovers cleanly on retry', () async {
      final InMemoryAccountRepository accounts = InMemoryAccountRepository(
        initialAccounts: const [lkrAccount],
      );
      final InMemoryTransactionRepository baseRepo =
          InMemoryTransactionRepository(
            accountRepository: accounts,
            pendingSmsRepository: InMemoryPendingSmsRepository(),
          );
      final _FailingTransactionRepository failingRepo =
          _FailingTransactionRepository(baseRepo);

      final MonthlyBudgetViewModel vm = MonthlyBudgetViewModel(
        transactionRepository: failingRepo,
        accountRepository: accounts,
        clock: () => dec2026,
      );
      addTearDown(vm.dispose);

      await vm.loadBudget();
      expect(vm.hasError, isTrue);
      expect(vm.isLoading, isFalse);

      failingRepo.shouldFail = false;
      await vm.loadBudget();
      expect(vm.hasError, isFalse);
      expect(vm.isLoading, isFalse);
    });
  });

  group('MonthlyBudgetView UI & Navigation', () {
    testWidgets(
      'renders monthly budget overview, selected month/year, month navigation, category progress, and over-budget state cleanly on compact 360x740 viewport',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(360, 740);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final InMemoryAccountRepository accounts = InMemoryAccountRepository(
          initialAccounts: const [lkrAccount],
        );
        final InMemoryTransactionRepository txRepo =
            InMemoryTransactionRepository(
              accountRepository: accounts,
              pendingSmsRepository: InMemoryPendingSmsRepository(),
            );
        final InMemoryCategoryRepository catRepo = InMemoryCategoryRepository();

        await txRepo.recordTransaction(
          makeTx(
            id: 'dec_inc',
            direction: TransactionDirection.credit,
            amountMinor: 10000000, // LKR 100,000
            category: TransactionCategory.bills,
            occurredAt: dec2026,
          ),
        );
        await txRepo.recordTransaction(
          makeTx(
            id: 'dec_bills_spent',
            direction: TransactionDirection.debit,
            amountMinor: 1500000, // LKR 15,000 of 30,000
            category: TransactionCategory.bills,
            occurredAt: dec2026,
          ),
        );
        // Overspend transport: LKR 18,000 vs LKR 15,000 cap -> LKR 3,000 over budget.
        await txRepo.recordTransaction(
          makeTx(
            id: 'dec_transport_over',
            direction: TransactionDirection.debit,
            amountMinor: 1800000,
            category: TransactionCategory.transport,
            occurredAt: dec2026,
          ),
        );

        final MonthlyBudgetViewModel vm = MonthlyBudgetViewModel(
          transactionRepository: txRepo,
          categoryRepository: catRepo,
          accountRepository: accounts,
          categoryAllocationsMinor: testAllocations,
          initialFixedBills: const <FixedBillBudgetItem>[],
          clock: () => dec2026,
        );
        addTearDown(vm.dispose);
        await vm.loadBudget();

        await tester.pumpWidget(_wrapWithApp(MonthlyBudgetView(viewModel: vm)));
        await tester.pumpAndSettle();

        expect(find.text('Monthly Budget'), findsOneWidget);
        expect(find.text('December 2026'), findsOneWidget);
        expect(find.text('Total Income: LKR 100,000'), findsOneWidget);
        expect(find.text('Assigned: LKR 100,000'), findsOneWidget);
        expect(find.text('Total Used'), findsOneWidget);
        expect(find.text('LKR 33,000'), findsOneWidget);
        expect(find.text('Total Available'), findsOneWidget);
        expect(find.text('LKR 67,000'), findsOneWidget);
        expect(find.text('Unassigned'), findsOneWidget);
        expect(find.text('LKR 0'), findsOneWidget);
        expect(find.text('CATEGORY PROGRESS (6 CATEGORIES)'), findsOneWidget);
        expect(find.text('Groceries'), findsOneWidget);

        // Scroll to verify over-budget category indicator.
        await tester.scrollUntilVisible(
          find.text('over budget'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('over budget'), findsOneWidget);
        expect(find.text('LKR 3,000'), findsOneWidget);

        // Scroll back up and switch to previous month -> November 2026.
        await tester.scrollUntilVisible(
          find.byTooltip('Previous month'),
          -200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.byTooltip('Previous month'));
        await tester.pumpAndSettle();

        expect(find.text('November 2026'), findsOneWidget);
        expect(find.text('Total Income: LKR 0'), findsOneWidget);
      },
    );

    testWidgets(
      'displays error card with Retry recovery and empty-categories state cleanly',
      (WidgetTester tester) async {
        final InMemoryAccountRepository accounts = InMemoryAccountRepository(
          initialAccounts: const [lkrAccount],
        );
        final InMemoryTransactionRepository baseRepo =
            InMemoryTransactionRepository(
              accountRepository: accounts,
              pendingSmsRepository: InMemoryPendingSmsRepository(),
            );
        final _FailingTransactionRepository failingRepo =
            _FailingTransactionRepository(baseRepo);
        final InMemoryCategoryRepository emptyCatRepo =
            InMemoryCategoryRepository(
              initialCategories: const <CategoryItem>[],
            );

        final MonthlyBudgetViewModel vm = MonthlyBudgetViewModel(
          transactionRepository: failingRepo,
          categoryRepository: emptyCatRepo,
          accountRepository: accounts,
          clock: () => dec2026,
        );
        addTearDown(vm.dispose);
        await vm.loadBudget();

        await tester.pumpWidget(_wrapWithApp(MonthlyBudgetView(viewModel: vm)));
        await tester.pumpAndSettle();

        expect(
          find.text('Failed to load monthly budget data.'),
          findsOneWidget,
        );
        expect(find.widgetWithText(FilledButton, 'Retry'), findsOneWidget);

        failingRepo.shouldFail = false;
        await tester.tap(find.widgetWithText(FilledButton, 'Retry'));
        await tester.pumpAndSettle();

        expect(find.text('No budget categories yet'), findsOneWidget);
      },
    );

    testWidgets(
      'tapping Budget from Dashboard opens BudgetSetupView, View Budget Progress opens MonthlyBudgetView, and Back returns to BudgetSetupView',
      (WidgetTester tester) async {
        final InMemoryAccountRepository accounts = InMemoryAccountRepository(
          initialAccounts: const [lkrAccount],
        );
        final InMemoryTransactionRepository txRepo =
            InMemoryTransactionRepository(
              accountRepository: accounts,
              pendingSmsRepository: InMemoryPendingSmsRepository(),
            );
        final DashboardViewModel dashboardVm = DashboardViewModel(
          transactionRepository: txRepo,
          accountRepository: accounts,
        );
        final AccountsViewModel accountsVm = AccountsViewModel(
          accountRepository: accounts,
        );
        final MonthlyBudgetViewModel budgetVm = MonthlyBudgetViewModel(
          transactionRepository: txRepo,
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

        await Future.wait([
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

        // 1. Tap Budget tab -> opens BudgetSetupView (NOT MonthlyBudgetView directly).
        await tester.tap(find.text('Budget'));
        await tester.pumpAndSettle();

        expect(find.byType(BudgetSetupView), findsOneWidget);
        expect(find.byType(MonthlyBudgetView), findsNothing);
        expect(find.text('Budget Setup'), findsOneWidget);
        expect(find.text('Monthly Income'), findsOneWidget);
        expect(find.text('Remaining to Allocate:'), findsOneWidget);
        expect(find.text('Variable Expense Budgets'), findsOneWidget);
        expect(find.text('+ Add New Budget Category'), findsOneWidget);

        // 2. Edit Monthly Income -> validates invalid input and updates Remaining to Allocate.
        await tester.enterText(
          find.byKey(const ValueKey<String>('monthly_income_input')),
          'invalid',
        );
        await tester.pump();
        expect(
          find.text(
            'Enter a valid numeric amount (numbers and decimals only).',
          ),
          findsOneWidget,
        );

        await tester.enterText(
          find.byKey(const ValueKey<String>('monthly_income_input')),
          '450,000',
        );
        await tester.pump();
        expect(
          find.text(
            'Enter a valid numeric amount (numbers and decimals only).',
          ),
          findsNothing,
        );
        // 450,000 - 100,000 (variable) - 190,000 (fixed) = LKR 160,000
        expect(find.text('LKR 160,000'), findsOneWidget);

        // 3. Scroll to Fixed Bills & View Budget Progress CTA.
        await tester.scrollUntilVisible(
          find.text('View Budget Progress'),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Fixed Monthly Bills'), findsOneWidget);
        expect(find.text('Update Fixed Monthly Bills'), findsNothing);
        expect(find.text('+ Add New Fixed Bill'), findsOneWidget);
        expect(find.text('View Budget Progress'), findsOneWidget);
        expect(find.text('Add Recurring & Subscription'), findsNothing);
        expect(find.text('Base salary & extras'), findsNothing);

        // 4. Tap View Budget Progress -> navigates to existing MonthlyBudgetView.
        await tester.tap(find.text('View Budget Progress'));
        await tester.pumpAndSettle();

        expect(find.byType(MonthlyBudgetView), findsOneWidget);
        expect(find.text('Monthly Budget'), findsOneWidget);
        expect(find.text('December 2026'), findsOneWidget);
        expect(find.text('Total Income: LKR 450,000'), findsOneWidget);

        // 5. Tap Back on MonthlyBudgetView -> returns to BudgetSetupView.
        await tester.tap(
          find.descendant(
            of: find.byType(FrostedSubpageTopBar),
            matching: find.byIcon(Icons.chevron_left_rounded),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(BudgetSetupView), findsOneWidget);
        expect(find.byType(MonthlyBudgetView), findsNothing);
      },
    );

    testWidgets(
      'tapping Budget from Profile opens BudgetSetupView consistently',
      (WidgetTester tester) async {
        final InMemoryAccountRepository accounts = InMemoryAccountRepository(
          initialAccounts: const [lkrAccount],
        );
        final InMemoryTransactionRepository txRepo =
            InMemoryTransactionRepository(
              accountRepository: accounts,
              pendingSmsRepository: InMemoryPendingSmsRepository(),
            );
        final DashboardViewModel dashboardVm = DashboardViewModel(
          transactionRepository: txRepo,
          accountRepository: accounts,
        );
        final AccountsViewModel accountsVm = AccountsViewModel(
          accountRepository: accounts,
        );
        final MonthlyBudgetViewModel budgetVm = MonthlyBudgetViewModel(
          transactionRepository: txRepo,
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

        await Future.wait([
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

        // Navigate Dashboard -> Profile -> Budget tab -> BudgetSetupView.
        await tester.tap(find.text('Profile'));
        await tester.pumpAndSettle();
        expect(find.byType(ProfileView), findsOneWidget);

        await tester.tap(find.text('Budget'));
        await tester.pumpAndSettle();
        expect(find.byType(BudgetSetupView), findsOneWidget);
      },
    );

    testWidgets(
      'cleaned-up BudgetSetupView uses Dhare dark theme, month selector, overview, and minimal tappable category rows cleanly on Pixel 7 viewport',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final InMemoryAccountRepository accounts = InMemoryAccountRepository(
          initialAccounts: const [lkrAccount],
        );
        final InMemoryTransactionRepository txRepo =
            InMemoryTransactionRepository(
              accountRepository: accounts,
              pendingSmsRepository: InMemoryPendingSmsRepository(),
            );
        final InMemoryCategoryRepository catRepo = InMemoryCategoryRepository();
        addTearDown(catRepo.dispose);

        await txRepo.recordTransaction(
          makeTx(
            id: 'dec_bills_spent',
            direction: TransactionDirection.debit,
            amountMinor: 1500000, // LKR 15,000 of 30,000
            category: TransactionCategory.bills,
            occurredAt: dec2026,
          ),
        );
        await txRepo.recordTransaction(
          makeTx(
            id: 'dec_transport_over',
            direction: TransactionDirection.debit,
            amountMinor: 1800000, // LKR 18,000 of 15,000 -> Over by LKR 3,000
            category: TransactionCategory.transport,
            occurredAt: dec2026,
          ),
        );

        final MonthlyBudgetViewModel budgetVm = MonthlyBudgetViewModel(
          transactionRepository: txRepo,
          categoryRepository: catRepo,
          accountRepository: accounts,
          categoryAllocationsMinor: testAllocations,
          clock: () => dec2026,
        );
        addTearDown(budgetVm.dispose);
        await budgetVm.loadBudget();
        budgetVm.updatePlannedMonthlyIncomeFromText('450,000');

        await tester.pumpWidget(
          _wrapWithApp(
            BudgetSetupView(viewModel: budgetVm, onViewBudgetProgress: () {}),
          ),
        );
        await tester.pumpAndSettle();

        // Dhare dark NewUI canvas, clear title, month selector, prominent remaining.
        final Scaffold scaffold = tester.widget<Scaffold>(
          find.byType(Scaffold),
        );
        expect(scaffold.backgroundColor, AppColors.darkBackground);
        expect(find.text('Budget Setup'), findsOneWidget);
        expect(find.text('December 2026'), findsOneWidget);
        expect(find.text('Remaining to Allocate:'), findsOneWidget);
        expect(find.text('LKR 160,000'), findsOneWidget);
        expect(find.text('Variable: LKR 100,000'), findsOneWidget);
        expect(find.text('Fixed: LKR 190,000'), findsOneWidget);
        expect(find.text('Total: LKR 100,000'), findsOneWidget);
        final Text variableTotalWidget = tester.widget<Text>(
          find.text('Total: LKR 100,000'),
        );
        expect(variableTotalWidget.style?.color, AppColors.lime);

        // Removed helper copy, spending status, category progress bars, and recurring CTA.
        expect(find.text('Tap category to edit'), findsNothing);
        expect(find.text('Base salary & extras'), findsNothing);
        expect(find.text('Monthly cap'), findsNothing);
        expect(find.text('Add Recurring & Subscription'), findsNothing);
        expect(find.text('No spend yet'), findsNothing);
        expect(find.text('Spent LKR 15,000'), findsNothing);
        expect(find.text('Over by LKR 3,000'), findsNothing);

        // Variable category rows have no inline TextField or category progress bar,
        // while keeping category name and assigned budget amount.
        expect(
          find.descendant(
            of: find.byKey(const ValueKey<String>('var_cat_groceries')),
            matching: find.byType(TextField),
          ),
          findsNothing,
        );
        expect(
          find.descendant(
            of: find.byType(BudgetCategorySetupRow),
            matching: find.byType(LinearProgressIndicator),
          ),
          findsNothing,
        );
        expect(find.text('Bills'), findsOneWidget);
        expect(find.text('LKR 30,000'), findsOneWidget);
        expect(find.text('Groceries'), findsOneWidget);
        expect(find.text('LKR 25,000'), findsOneWidget);

        // Month navigation updates the displayed month.
        await tester.tap(find.byTooltip('Previous month'));
        await tester.pumpAndSettle();
        expect(find.text('November 2026'), findsOneWidget);
      },
    );
  });
}
