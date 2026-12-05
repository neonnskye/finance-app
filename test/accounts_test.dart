import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:finance_app/data/database/app_database.dart';
import 'package:finance_app/data/repositories/account_repository.dart';
import 'package:finance_app/domain/models/account.dart';
import 'package:finance_app/domain/models/currency.dart';
import 'package:finance_app/ui/core/formatters/money_formatter.dart';
import 'package:finance_app/ui/core/theme/app_theme.dart';
import 'package:finance_app/ui/features/accounts/view_models/accounts_view_model.dart';
import 'package:finance_app/ui/features/accounts/views/accounts_view.dart';
import 'package:finance_app/ui/features/accounts/views/widgets/liquid_balance_hero_card.dart';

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
  testWidgets('renders header, hero card, and grouped accounts', (
    WidgetTester tester,
  ) async {
    final AccountsViewModel viewModel = await _loadedViewModel();
    addTearDown(viewModel.dispose);

    await tester.pumpWidget(_app(viewModel));

    expect(find.text('Bank & Cash Balances'), findsOneWidget);
    expect(find.byType(LiquidBalanceHeroCard), findsOneWidget);
    expect(find.text('Total Liquid Balance (Bank + Cash):'), findsOneWidget);
    expect(find.text('LKR 13,210'), findsOneWidget);
    expect(find.text('LINKED BANK ACCOUNTS (3)'), findsOneWidget);
    expect(find.text('Commercial Bank'), findsOneWidget);
    expect(find.text('Sampath Bank'), findsOneWidget);
    expect(find.text('Primary'), findsOneWidget);
    expect(find.byIcon(Icons.add), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Cash on Hand'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('CASH IN HAND (1)'), findsOneWidget);
    expect(find.text('Cash on Hand'), findsOneWidget);
  });

  testWidgets('filters between bank accounts and cash wallets', (
    WidgetTester tester,
  ) async {
    final AccountsViewModel viewModel = await _loadedViewModel();
    addTearDown(viewModel.dispose);

    await tester.pumpWidget(_app(viewModel));

    await tester.tap(find.text('Cash Wallets (1)'));
    await tester.pump();

    expect(find.text('LINKED BANK ACCOUNTS (3)'), findsNothing);
    expect(find.text('CASH IN HAND (1)'), findsOneWidget);
    expect(find.text('Cash on Hand'), findsOneWidget);

    await tester.tap(find.text('Bank Accounts (3)'));
    await tester.pump();

    expect(find.text('LINKED BANK ACCOUNTS (3)'), findsOneWidget);
    expect(find.text('CASH IN HAND (1)'), findsNothing);
    expect(find.text('Sampath Bank'), findsOneWidget);
  });

  testWidgets('adds a new account from the bottom sheet', (
    WidgetTester tester,
  ) async {
    final AccountsViewModel viewModel = await _loadedViewModel();
    addTearDown(viewModel.dispose);

    await tester.pumpWidget(_app(viewModel));

    await tester.tap(find.byIcon(Icons.add));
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

    final Finder saveButton = find.widgetWithText(FilledButton, 'Save Account');
    await tester.ensureVisible(saveButton);
    await tester.tap(saveButton);
    await tester.pumpAndSettle();

    expect(find.text('LINKED BANK ACCOUNTS (4)'), findsOneWidget);
    expect(find.text('LKR 18,210'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Hatton National Bank'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Hatton National Bank'), findsOneWidget);
  });

  testWidgets('deletes an account after confirmation', (
    WidgetTester tester,
  ) async {
    final AccountsViewModel viewModel = await _loadedViewModel();
    addTearDown(viewModel.dispose);

    await tester.pumpWidget(_app(viewModel));

    await tester.tap(find.byTooltip('Delete Commercial Bank'));
    await tester.pumpAndSettle();

    expect(find.text('Remove account?'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();

    expect(find.text('Commercial Bank'), findsNothing);
    expect(find.text('LINKED BANK ACCOUNTS (2)'), findsOneWidget);
    expect(find.text('LKR 4,260'), findsOneWidget);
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
    expect(find.text('Bank & Cash Balances'), findsOneWidget);
    expect(find.text('Overview'), findsOneWidget);
  });

  test('formats amounts with currency symbol and code', () {
    expect(MoneyFormatter.format(8950, Currency.lkr), 'Rs8,950');
    expect(MoneyFormatter.format(1250.5, Currency.usd), r'$1,250.5');
    expect(MoneyFormatter.format(-42.25, Currency.eur), '€42.25');
    expect(MoneyFormatter.formatWithCode(13210, Currency.lkr), 'LKR 13,210');
    expect(MoneyFormatter.formatWithCode(-42.25, Currency.usd), '-USD 42.25');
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

    test('seeds default accounts and persists add/delete operations', () async {
      final List<Account> initial = await repository.getAccounts();
      expect(initial.length, 4);

      const Account added = Account(
        id: 'acc_hnb',
        name: 'Hatton National Bank',
        subtitle: 'General Savings •••• 3319',
        color: Color(0xFF0077C8),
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
