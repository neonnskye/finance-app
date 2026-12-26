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
import 'package:finance_app/ui/features/budget/view_models/monthly_budget_view_model.dart';
import 'package:finance_app/ui/features/budget/views/monthly_budget_view.dart';

Widget _wrapWithApp(Widget child) {
  return MaterialApp(
    theme: buildAppTheme(
      colorScheme: fallbackColorScheme(brightness: Brightness.dark),
    ),
    home: child,
  );
}

Color _progressBarColorFor(WidgetTester tester, String categoryId) {
  final LinearProgressIndicator indicator = tester
      .widget<LinearProgressIndicator>(
        find.byKey(ValueKey<String>('progress_bar_$categoryId')),
      );
  return (indicator.valueColor! as AlwaysStoppedAnimation<Color>).value;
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

  group('MonthlyBudgetView category progress bar colours', () {
    testWidgets(
      'uses distinct selected category colours, allows multiple categories to share the same colour, updates immediately on colour edit, and preserves default fallback colour',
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
        // Include one category with no saved colour to verify fallback behaviour.
        final InMemoryCategoryRepository catRepo = InMemoryCategoryRepository(
          initialCategories: const <CategoryItem>[
            CategoryItem(
              id: 'legacy_no_color',
              name: 'Legacy Misc',
              iconName: 'receipt_long',
              colorHex: '',
              type: TransactionType.expense,
              sortOrder: 0,
            ),
          ],
        );
        addTearDown(catRepo.dispose);

        final MonthlyBudgetViewModel vm = MonthlyBudgetViewModel(
          transactionRepository: txRepo,
          categoryRepository: catRepo,
          accountRepository: accounts,
          categoryAllocationsMinor: const <String, int>{
            'legacy_no_color': 1000000,
          },
          clock: () => dec2026,
        );
        addTearDown(vm.dispose);
        await vm.loadBudget();
        vm.updatePlannedMonthlyIncomeFromText('450,000');

        final BudgetCategoryColorOption amberOrange =
            BudgetCategoryPresets.colorOptions[1]; // #F59E0B
        final BudgetCategoryColorOption skyBlue =
            BudgetCategoryPresets.colorOptions[2]; // #38BDF8
        final BudgetCategoryColorOption coral =
            BudgetCategoryPresets.colorOptions[4]; // #F87171

        // 1. Create Savings (Amber/Orange) and Travel (Sky Blue) with different colours.
        final CreateBudgetCategoryResult savingsResult = await vm
            .createBudgetCategory(
              name: 'Savings',
              group: BudgetCategoryGroup.savings,
              iconName: 'savings',
              colorOption: amberOrange,
              rawAssignedAmount: '30,000',
            );
        expect(savingsResult.isSuccess, isTrue);

        final CreateBudgetCategoryResult travelResult = await vm
            .createBudgetCategory(
              name: 'Travel',
              group: BudgetCategoryGroup.wants,
              iconName: 'directions_transit',
              colorOption: skyBlue,
              rawAssignedAmount: '20,000',
            );
        expect(travelResult.isSuccess, isTrue);

        // 2. Create Gifts sharing the exact same Amber/Orange colour as Savings.
        final CreateBudgetCategoryResult giftsResult = await vm
            .createBudgetCategory(
              name: 'Gifts',
              group: BudgetCategoryGroup.wants,
              iconName: 'shopping_bag',
              colorOption: amberOrange,
              rawAssignedAmount: '15,000',
            );
        expect(giftsResult.isSuccess, isTrue);

        await tester.pumpWidget(_wrapWithApp(MonthlyBudgetView(viewModel: vm)));
        await tester.pumpAndSettle();

        // Scroll to verify all 4 category progress cards.
        for (final String id in <String>[
          'legacy_no_color',
          savingsResult.category!.id,
          travelResult.category!.id,
          giftsResult.category!.id,
        ]) {
          await tester.scrollUntilVisible(
            find.byKey(ValueKey<String>('progress_bar_$id')),
            200,
            scrollable: find.byType(Scrollable).first,
          );
        }

        // Default fallback colour preserved for category without saved colour.
        expect(
          _progressBarColorFor(tester, 'legacy_no_color'),
          const Color(0xFF64748B),
        );
        // Distinct colours applied accurately.
        expect(
          _progressBarColorFor(tester, savingsResult.category!.id),
          parseCategoryHexColor(amberOrange.colorHex),
        );
        expect(
          _progressBarColorFor(tester, travelResult.category!.id),
          parseCategoryHexColor(skyBlue.colorHex),
        );
        // Shared colour reused without modification.
        expect(
          _progressBarColorFor(tester, giftsResult.category!.id),
          parseCategoryHexColor(amberOrange.colorHex),
        );

        // 3. Editing Travel's colour to Coral updates its progress bar immediately.
        final CreateBudgetCategoryResult editedTravel = await vm
            .updateBudgetCategory(
              categoryId: travelResult.category!.id,
              name: 'Travel',
              group: BudgetCategoryGroup.wants,
              iconName: 'directions_transit',
              colorOption: coral,
              rawAssignedAmount: '20,000',
            );
        expect(editedTravel.isSuccess, isTrue);
        await tester.pumpAndSettle();

        expect(
          _progressBarColorFor(tester, travelResult.category!.id),
          parseCategoryHexColor(coral.colorHex),
        );
        // Savings and Gifts remain Amber/Orange.
        expect(
          _progressBarColorFor(tester, savingsResult.category!.id),
          parseCategoryHexColor(amberOrange.colorHex),
        );
        expect(
          _progressBarColorFor(tester, giftsResult.category!.id),
          parseCategoryHexColor(amberOrange.colorHex),
        );
      },
    );
  });
}
