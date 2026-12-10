import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:finance_app/data/database/app_database.dart';
import 'package:finance_app/data/repositories/account_repository.dart';
import 'package:finance_app/domain/models/account.dart';
import 'package:finance_app/domain/models/currency.dart';
import 'package:finance_app/ui/core/formatters/money_formatter.dart';
import 'package:finance_app/ui/core/formatters/thousands_separator_input_formatter.dart';
import 'package:finance_app/ui/core/theme/app_theme.dart';
import 'package:finance_app/ui/features/accounts/view_models/accounts_view_model.dart';
import 'package:finance_app/ui/features/accounts/views/accounts_view.dart';

Future<AccountsViewModel> _loadedViewModel() async {
  final AccountsViewModel viewModel = AccountsViewModel(
    accountRepository: InMemoryAccountRepository(),
  );
  await viewModel.loadAccounts();
  return viewModel;
}

Widget _app(AccountsViewModel viewModel) {
  return MaterialApp(
    theme: buildAppTheme(
      colorScheme: fallbackColorScheme(brightness: Brightness.dark),
    ),
    home: AccountsView(viewModel: viewModel),
  );
}

void main() {
  testWidgets('renders Balances header, floating total, and grouped lists', (
    WidgetTester tester,
  ) async {
    final AccountsViewModel viewModel = await _loadedViewModel();
    addTearDown(viewModel.dispose);

    await tester.pumpWidget(_app(viewModel));

    expect(find.text('Balances'), findsOneWidget);
    expect(find.text('TOTAL BALANCE'), findsOneWidget);
    expect(find.text('13,210'), findsOneWidget);
    expect(find.text('11,350'), findsOneWidget);
    expect(find.text('BANK ACCOUNTS'), findsOneWidget);
    expect(find.text('Commercial Bank'), findsOneWidget);
    expect(find.text('Savings'), findsOneWidget);
    expect(find.text('Sampath Bank'), findsOneWidget);
    expect(find.text('Primary'), findsOneWidget);
    expect(find.byIcon(Icons.add_rounded), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Cash on Hand'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('CASH'), findsOneWidget);
    expect(find.text('Cash on Hand'), findsOneWidget);
    expect(find.text('Daily'), findsOneWidget);
  });

  testWidgets('adds a new account from the bottom sheet', (
    WidgetTester tester,
  ) async {
    final AccountsViewModel viewModel = await _loadedViewModel();
    addTearDown(viewModel.dispose);

    await tester.pumpWidget(_app(viewModel));

    await tester.tap(find.byIcon(Icons.add_rounded));
    await tester.pumpAndSettle();

    expect(find.text('Add Account'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Account name'),
      'Hatton National Bank',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Details (optional)'),
      'General Savings •••• 3319',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Balance'),
      '5000',
    );
    expect(find.text('5,000'), findsOneWidget);

    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(find.text('5,000.00'), findsOneWidget);

    final Finder saveButton = find.widgetWithText(FilledButton, 'Save Account');
    await tester.ensureVisible(saveButton);
    await tester.tap(saveButton);
    await tester.pumpAndSettle();

    expect(find.text('18,210'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Hatton National Bank'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Hatton National Bank'), findsOneWidget);
  });

  testWidgets('deletes an account from the edit sheet after confirmation', (
    WidgetTester tester,
  ) async {
    final AccountsViewModel viewModel = await _loadedViewModel();
    addTearDown(viewModel.dispose);

    await tester.pumpWidget(_app(viewModel));

    await tester.tap(find.text('Commercial Bank'));
    await tester.pumpAndSettle();

    expect(find.text('Edit Account'), findsOneWidget);

    final Finder deleteAction = find.text('Delete Account');
    await tester.ensureVisible(deleteAction);
    await tester.tap(deleteAction);
    await tester.pumpAndSettle();

    expect(find.text('Remove account?'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();

    expect(find.text('Commercial Bank'), findsNothing);
    expect(find.text('4,260'), findsOneWidget);
  });

  testWidgets('edits an existing account and picks a custom color', (
    WidgetTester tester,
  ) async {
    final AccountsViewModel viewModel = await _loadedViewModel();
    addTearDown(viewModel.dispose);

    await tester.pumpWidget(_app(viewModel));

    await tester.tap(find.text('Commercial Bank'));
    await tester.pumpAndSettle();

    expect(find.text('Edit Account'), findsOneWidget);
    expect(find.text('8,950.00'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Account name'),
      'ComBank Savings',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Balance'),
      '10000',
    );

    final Finder customColorButton = find.byTooltip('Custom color');
    await tester.ensureVisible(customColorButton);
    await tester.tap(customColorButton);
    await tester.pumpAndSettle();

    expect(find.text('Pick Custom Color'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Select Color'));
    await tester.pumpAndSettle();

    final Finder saveButton = find.widgetWithText(FilledButton, 'Save');
    await tester.ensureVisible(saveButton);
    await tester.tap(saveButton);
    await tester.pumpAndSettle();

    expect(find.text('ComBank Savings'), findsOneWidget);
    expect(find.text('Commercial Bank'), findsNothing);
    expect(find.text('14,260'), findsOneWidget);
  });

  testWidgets('fits a phone-sized viewport without overflow', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final AccountsViewModel viewModel = await _loadedViewModel();
    addTearDown(viewModel.dispose);

    await tester.pumpWidget(_app(viewModel));

    expect(tester.takeException(), isNull);
    expect(find.text('Balances'), findsOneWidget);
    expect(find.text('Overview'), findsOneWidget);
  });

  test('formats amounts with currency symbol, number, and code', () {
    expect(MoneyFormatter.format(8950, Currency.lkr), 'Rs8,950');
    expect(MoneyFormatter.format(1250.5, Currency.usd), r'$1,250.5');
    expect(MoneyFormatter.format(-42.25, Currency.eur), '€42.25');
    expect(MoneyFormatter.formatNumber(13210), '13,210');
    expect(MoneyFormatter.formatNumber(-42.25), '-42.25');
    expect(MoneyFormatter.formatWithCode(13210, Currency.lkr), 'LKR 13,210');
    expect(MoneyFormatter.formatWithCode(-42.25, Currency.usd), '-USD 42.25');
  });

  test('ThousandsSeparatorInputFormatter formats and parses numbers', () {
    const ThousandsSeparatorInputFormatter formatter =
        ThousandsSeparatorInputFormatter();

    TextEditingValue apply(String oldText, String newText) {
      return formatter.formatEditUpdate(
        TextEditingValue(
          text: oldText,
          selection: TextSelection.collapsed(offset: oldText.length),
        ),
        TextEditingValue(
          text: newText,
          selection: TextSelection.collapsed(offset: newText.length),
        ),
      );
    }

    expect(apply('', '1000').text, '1,000');
    expect(apply('1,000', '1,000000').text, '1,000,000');
    expect(apply('', '1845000.50').text, '1,845,000.50');
    expect(apply('1,000.25', '1,000.259').text, '1,000.25');
    expect(apply('', '-12500.25').text, '-12,500.25');
    expect(apply('1,000', '1,000a').text, '1,000');
    expect(ThousandsSeparatorInputFormatter.formatFixed(5000), '5,000.00');
    expect(
      ThousandsSeparatorInputFormatter.formatFixed(-12500.5),
      '-12,500.50',
    );
    expect(ThousandsSeparatorInputFormatter.parse('1,845,000.50'), 1845000.5);
    expect(ThousandsSeparatorInputFormatter.parse('-12,500.25'), -12500.25);
  });

  group('DriftAccountRepository', () {
    late AppDatabase database;
    late DriftAccountRepository repository;

    setUp(() {
      database = AppDatabase(NativeDatabase.memory());
      repository = DriftAccountRepository(database: database);
    });

    tearDown(() async {
      await database.close();
    });

    test('seeds default accounts and persists add/update/delete', () async {
      final List<Account> initial = await repository.getAccounts();
      expect(initial.length, 4);

      const Account added = Account(
        id: 'acc_hnb',
        name: 'Hatton National Bank',
        subtitle: 'General Savings •••• 3319',
        color: Color(0xFF2563EB),
        balance: 317000,
        currency: Currency.lkr,
        type: AccountType.bank,
        isPrimary: true,
      );

      await repository.addAccount(added);

      final List<Account> afterAdd = await repository.getAccounts();
      expect(afterAdd.length, 5);
      final Account saved = afterAdd.firstWhere(
        (Account a) => a.id == 'acc_hnb',
      );
      expect(saved.name, 'Hatton National Bank');
      expect(saved.balance, 317000);
      expect(saved.isPrimary, isTrue);

      final Account previousPrimary = afterAdd.firstWhere(
        (Account a) => a.id == 'acc_sampath',
      );
      expect(previousPrimary.isPrimary, isFalse);

      await repository.updateAccount(
        saved.copyWith(
          name: 'HNB Priority',
          balance: 420000,
          color: const Color(0xFFFF00AA),
        ),
      );

      final List<Account> afterUpdate = await repository.getAccounts();
      final Account updated = afterUpdate.firstWhere(
        (Account a) => a.id == 'acc_hnb',
      );
      expect(updated.name, 'HNB Priority');
      expect(updated.balance, 420000);
      expect(updated.color.toARGB32(), const Color(0xFFFF00AA).toARGB32());

      await repository.deleteAccount('acc_hnb');
      final List<Account> afterDelete = await repository.getAccounts();
      expect(afterDelete.length, 4);
      expect(afterDelete.any((Account a) => a.id == 'acc_hnb'), isFalse);
    });
  });

  group('Account balance validation', () {
    test(
      'rejects conflicting balanceMinor and legacy balance in constructor',
      () {
        expect(
          () => Account(
            id: 'acc_conflict',
            name: 'Conflict Bank',
            color: const Color(0xFF0077C8),
            balanceMinor: 10000,
            balance: 200.0,
            currency: Currency.lkr,
          ),
          throwsAssertionError,
        );
      },
    );

    test('rejects NaN and infinite legacy balance in constructor', () {
      expect(
        () => Account(
          id: 'acc_nan',
          name: 'NaN Bank',
          color: const Color(0xFF0077C8),
          balance: double.nan,
          currency: Currency.lkr,
        ),
        throwsAssertionError,
      );
      expect(
        () => Account(
          id: 'acc_inf',
          name: 'Inf Bank',
          color: const Color(0xFF0077C8),
          balance: double.infinity,
          currency: Currency.lkr,
        ),
        throwsAssertionError,
      );
      expect(
        () => Account(
          id: 'acc_neg_inf',
          name: 'Neg Inf Bank',
          color: const Color(0xFF0077C8),
          balance: double.negativeInfinity,
          currency: Currency.lkr,
        ),
        throwsAssertionError,
      );
    });

    test(
      'copyWith rejects conflicting values and non-finite legacy balance',
      () {
        const Account base = Account(
          id: 'acc_base',
          name: 'Base Bank',
          color: Color(0xFF0077C8),
          balanceMinor: 50000,
          currency: Currency.lkr,
        );

        expect(
          () => base.copyWith(balanceMinor: 60000, balance: 700.0),
          throwsArgumentError,
        );
        expect(() => base.copyWith(balance: double.nan), throwsArgumentError);
        expect(
          () => base.copyWith(balance: double.infinity),
          throwsArgumentError,
        );
        expect(
          () => base.copyWith(balance: double.negativeInfinity),
          throwsArgumentError,
        );

        expect(base.copyWith(balanceMinor: 75000).balanceMinor, 75000);
        expect(base.copyWith(balance: 250.5).balanceMinor, 25050);
      },
    );
  });
}
