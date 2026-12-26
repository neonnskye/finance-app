import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:finance_app/data/repositories/account_repository.dart';
import 'package:finance_app/data/repositories/category_repository.dart';
import 'package:finance_app/data/repositories/pending_sms_repository.dart';
import 'package:finance_app/data/repositories/transaction_repository.dart';
import 'package:finance_app/domain/models/account.dart';
import 'package:finance_app/domain/models/currency.dart';
import 'package:finance_app/domain/models/monthly_budget_summary.dart';
import 'package:finance_app/ui/core/formatters/thousands_separator_input_formatter.dart';
import 'package:finance_app/ui/core/theme/app_theme.dart';
import 'package:finance_app/ui/features/budget/view_models/monthly_budget_view_model.dart';
import 'package:finance_app/ui/features/budget/views/add_fixed_bill_view.dart';
import 'package:finance_app/ui/features/budget/views/budget_setup_view.dart';
import 'package:finance_app/ui/features/budget/views/create_budget_category_view.dart';
import 'package:finance_app/ui/features/budget/views/edit_budget_category_view.dart';

Widget _wrapWithApp(Widget child) {
  return MaterialApp(
    theme: buildAppTheme(
      colorScheme: fallbackColorScheme(brightness: Brightness.dark),
    ),
    home: child,
  );
}

TextEditingValue _edit(
  ThousandsSeparatorInputFormatter formatter, {
  required String oldText,
  required int oldCursor,
  required String newText,
  required int newCursor,
}) {
  return formatter.formatEditUpdate(
    TextEditingValue(
      text: oldText,
      selection: TextSelection.collapsed(offset: oldCursor),
    ),
    TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(offset: newCursor),
    ),
  );
}

void main() {
  group('ThousandsSeparatorInputFormatter unit tests', () {
    const ThousandsSeparatorInputFormatter strictFormatter =
        ThousandsSeparatorInputFormatter(allowNegative: false);
    const ThousandsSeparatorInputFormatter passthroughFormatter =
        ThousandsSeparatorInputFormatter(
          allowNegative: false,
          allowInvalidPassthrough: true,
        );

    test(
      'formats numbers of different digit lengths and decimals in real time',
      () {
        expect(
          _edit(
            strictFormatter,
            oldText: '',
            oldCursor: 0,
            newText: '1',
            newCursor: 1,
          ),
          const TextEditingValue(
            text: '1',
            selection: TextSelection.collapsed(offset: 1),
          ),
        );
        expect(
          _edit(
            strictFormatter,
            oldText: '12',
            oldCursor: 2,
            newText: '123',
            newCursor: 3,
          ),
          const TextEditingValue(
            text: '123',
            selection: TextSelection.collapsed(offset: 3),
          ),
        );
        expect(
          _edit(
            strictFormatter,
            oldText: '100',
            oldCursor: 3,
            newText: '1000',
            newCursor: 4,
          ),
          const TextEditingValue(
            text: '1,000',
            selection: TextSelection.collapsed(offset: 5),
          ),
        );
        expect(
          _edit(
            strictFormatter,
            oldText: '2,500',
            oldCursor: 5,
            newText: '2,5000',
            newCursor: 6,
          ),
          const TextEditingValue(
            text: '25,000',
            selection: TextSelection.collapsed(offset: 6),
          ),
        );
        expect(
          _edit(
            strictFormatter,
            oldText: '100,000',
            oldCursor: 7,
            newText: '100,0000',
            newCursor: 8,
          ),
          const TextEditingValue(
            text: '1,000,000',
            selection: TextSelection.collapsed(offset: 9),
          ),
        );
        expect(
          _edit(
            strictFormatter,
            oldText: '',
            oldCursor: 0,
            newText: '1234567890.50',
            newCursor: 13,
          ),
          const TextEditingValue(
            text: '1,234,567,890.50',
            selection: TextSelection.collapsed(offset: 16),
          ),
        );
      },
    );

    test(
      'preserves logical cursor offset when inserting digits in the middle',
      () {
        // "10|,000" -> insert "5" -> "105|,000" (cursor stays at 3, not end).
        final TextEditingValue insertBeforeComma = _edit(
          strictFormatter,
          oldText: '10,000',
          oldCursor: 2,
          newText: '105,000',
          newCursor: 3,
        );
        expect(insertBeforeComma.text, '105,000');
        expect(insertBeforeComma.selection.baseOffset, 3);

        // "1|00,000" -> insert "2" -> "1,2|00,000" (cursor advances across new comma to 3).
        final TextEditingValue insertCausingShift = _edit(
          strictFormatter,
          oldText: '100,000',
          oldCursor: 1,
          newText: '1200,000',
          newCursor: 2,
        );
        expect(insertCausingShift.text, '1,200,000');
        expect(insertCausingShift.selection.baseOffset, 3);

        // "|1,000" -> insert "2" at start -> "2|1,000" (cursor at 1).
        final TextEditingValue insertAtStart = _edit(
          strictFormatter,
          oldText: '1,000',
          oldCursor: 0,
          newText: '21,000',
          newCursor: 1,
        );
        expect(insertAtStart.text, '21,000');
        expect(insertAtStart.selection.baseOffset, 1);
      },
    );

    test('handles deleting digits in the middle and around comma positions cleanly', () {
      // Backspace right after a comma: "12,|345" -> deletes '2' -> "1|,345" (cursor 1).
      final TextEditingValue backspaceAfterComma = _edit(
        strictFormatter,
        oldText: '12,345',
        oldCursor: 3,
        newText: '12345',
        newCursor: 2,
      );
      expect(backspaceAfterComma.text, '1,345');
      expect(backspaceAfterComma.selection.baseOffset, 1);

      // Forward delete right before a comma: "12|,345" -> deletes '3' -> "1,2|45" (cursor 3).
      final TextEditingValue deleteBeforeComma = _edit(
        strictFormatter,
        oldText: '12,345',
        oldCursor: 2,
        newText: '12345',
        newCursor: 2,
      );
      expect(deleteBeforeComma.text, '1,245');
      expect(deleteBeforeComma.selection.baseOffset, 3);

      // Deleting a middle digit: "1,23|4,567" -> backspace '3' -> "12|4,567" (cursor 2).
      final TextEditingValue deleteMiddleDigit = _edit(
        strictFormatter,
        oldText: '1,234,567',
        oldCursor: 4,
        newText: '1,24,567',
        newCursor: 3,
      );
      expect(deleteMiddleDigit.text, '124,567');
      expect(deleteMiddleDigit.selection.baseOffset, 2);

      // Deleting below 4 digits removes comma cleanly: "1,000|" -> "100|".
      final TextEditingValue deleteBelowThousand = _edit(
        strictFormatter,
        oldText: '1,000',
        oldCursor: 5,
        newText: '1,00',
        newCursor: 4,
      );
      expect(deleteBelowThousand.text, '100');
      expect(deleteBelowThousand.selection.baseOffset, 3);

      // Deleting inside fractional part keeps cursor in fractional part: "12,345.6|7" -> "12,345.|7".
      final TextEditingValue deleteDecimalDigit = _edit(
        strictFormatter,
        oldText: '12,345.67',
        oldCursor: 8,
        newText: '12,345.7',
        newCursor: 7,
      );
      expect(deleteDecimalDigit.text, '12,345.7');
      expect(deleteDecimalDigit.selection.baseOffset, 7);
    });

    test('preserves cursor when replacing selected text in the middle', () {
      // Replace "[,34]" in "12,345" with "9" -> OS passes "1295" (cursor 3) -> "1,29|5" (cursor 4).
      final TextEditingValue replaceSelection = strictFormatter
          .formatEditUpdate(
            const TextEditingValue(
              text: '12,345',
              selection: TextSelection(baseOffset: 2, extentOffset: 5),
            ),
            const TextEditingValue(
              text: '1295',
              selection: TextSelection.collapsed(offset: 3),
            ),
          );
      expect(replaceSelection.text, '1,295');
      expect(replaceSelection.selection.baseOffset, 4);

      // Replace "[,234,]" in "1,234,567" with "88" -> "188|,567" (cursor 3).
      final TextEditingValue replaceMultiDigit = strictFormatter
          .formatEditUpdate(
            const TextEditingValue(
              text: '1,234,567',
              selection: TextSelection(baseOffset: 1, extentOffset: 6),
            ),
            const TextEditingValue(
              text: '188567',
              selection: TextSelection.collapsed(offset: 3),
            ),
          );
      expect(replaceMultiDigit.text, '188,567');
      expect(replaceMultiDigit.selection.baseOffset, 3);
    });

    test('handles empty input, invalid characters, leading zeros, and comma-free parsing safely', () {
      expect(
        _edit(
          strictFormatter,
          oldText: '1',
          oldCursor: 1,
          newText: '',
          newCursor: 0,
        ).text,
        '',
      );

      // Strict mode blocks letters and minus sign when allowNegative is false.
      expect(
        _edit(
          strictFormatter,
          oldText: '1,000',
          oldCursor: 5,
          newText: '1,000a',
          newCursor: 6,
        ).text,
        '1,000',
      );
      expect(
        _edit(
          strictFormatter,
          oldText: '',
          oldCursor: 0,
          newText: '-500',
          newCursor: 4,
        ).text,
        '',
      );

      // Passthrough mode preserves invalid text for field-level inline validators.
      expect(
        _edit(
          passthroughFormatter,
          oldText: '1,000',
          oldCursor: 5,
          newText: 'abc',
          newCursor: 3,
        ).text,
        'abc',
      );

      // Leading-zero stripping preserves cursor cleanly.
      const ThousandsSeparatorInputFormatter zeroStripFormatter =
          ThousandsSeparatorInputFormatter(
            allowNegative: false,
            stripLeadingZeros: true,
          );
      final TextEditingValue stripped = _edit(
        zeroStripFormatter,
        oldText: '0',
        oldCursor: 1,
        newText: '05',
        newCursor: 2,
      );
      expect(stripped.text, '5');
      expect(stripped.selection.baseOffset, 1);

      // Parsing strips commas cleanly into double and integer minor units.
      expect(
        ThousandsSeparatorInputFormatter.stripFormatting('1,000,000.50'),
        '1000000.50',
      );
      expect(ThousandsSeparatorInputFormatter.parse('25,000.75'), 25000.75);
      expect(
        Currency.lkr.tryParseMinorUnits(
          ThousandsSeparatorInputFormatter.stripFormatting('1,000,000.50'),
        ),
        100000050,
      );
    });
  });

  group('Real-time comma formatting across Budget monetary inputs', () {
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

    Future<MonthlyBudgetViewModel> createViewModel() async {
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
      return vm;
    }

    testWidgets(
      'formats Monthly Income and Fixed Bill inline inputs in real time on BudgetSetupView and stores exact minor units',
      (WidgetTester tester) async {
        final MonthlyBudgetViewModel vm = await createViewModel();

        await tester.pumpWidget(
          _wrapWithApp(
            BudgetSetupView(viewModel: vm, onViewBudgetProgress: () {}),
          ),
        );
        await tester.pumpAndSettle();

        final Finder incomeFinder = find.byKey(
          const ValueKey<String>('monthly_income_input'),
        );
        await tester.enterText(incomeFinder, '1000000');
        await tester.pump();

        final TextField incomeField = tester.widget<TextField>(incomeFinder);
        expect(incomeField.controller!.text, '1,000,000');
        expect(vm.effectiveMonthlyIncomeMinor, 100000000);

        // Fixed Monthly Bill inline input row formats real-time commas too.
        final Finder rentRow = find.byKey(
          const ValueKey<String>('fixed_bill_fixed_rent'),
        );
        await tester.scrollUntilVisible(
          rentRow,
          250,
          scrollable: find.byType(Scrollable).first,
        );
        final Finder rentTextField = find.descendant(
          of: rentRow,
          matching: find.byType(TextField),
        );
        await tester.enterText(rentTextField, '125000');
        await tester.pump();

        expect(
          tester.widget<TextField>(rentTextField).controller!.text,
          '125,000',
        );
        expect(
          vm.fixedBills.firstWhere((b) => b.id == 'fixed_rent').amountMinor,
          12500000,
        );
      },
    );

    testWidgets(
      'formats Assign Amount in CreateBudgetCategoryView, EditBudgetCategoryView, and Monthly Amount in AddFixedBillView in real time',
      (WidgetTester tester) async {
        final MonthlyBudgetViewModel vm = await createViewModel();
        vm.updatePlannedMonthlyIncomeFromText('500000');

        // 1. CreateBudgetCategoryView
        await tester.pumpWidget(
          _wrapWithApp(CreateBudgetCategoryView(viewModel: vm)),
        );
        await tester.pumpAndSettle();
        final Finder createAmountFinder = find.byKey(
          const ValueKey<String>('create_category_amount_input'),
        );
        await tester.scrollUntilVisible(
          createAmountFinder,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.enterText(createAmountFinder, '25000');
        await tester.pump();
        expect(
          tester.widget<TextField>(createAmountFinder).controller!.text,
          '25,000',
        );

        // 2. EditBudgetCategoryView
        final CategoryBudgetProgress groceries = vm.variableExpenseBudgets
            .firstWhere((c) => c.category.id == 'groceries');
        await tester.pumpWidget(
          _wrapWithApp(
            EditBudgetCategoryView(viewModel: vm, initialProgress: groceries),
          ),
        );
        await tester.pumpAndSettle();
        final Finder editAmountFinder = find.byKey(
          const ValueKey<String>('edit_category_amount_input'),
        );
        await tester.scrollUntilVisible(
          editAmountFinder,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.enterText(editAmountFinder, '35000.50');
        await tester.pump();
        expect(
          tester.widget<TextField>(editAmountFinder).controller!.text,
          '35,000.50',
        );

        // 3. AddFixedBillView
        await tester.pumpWidget(_wrapWithApp(AddFixedBillView(viewModel: vm)));
        await tester.pumpAndSettle();
        final Finder billAmountFinder = find.byKey(
          const ValueKey<String>('add_fixed_bill_amount_input'),
        );
        await tester.enterText(billAmountFinder, '12500');
        await tester.pump();
        expect(
          tester.widget<TextField>(billAmountFinder).controller!.text,
          '12,500',
        );
      },
    );
  });
}
