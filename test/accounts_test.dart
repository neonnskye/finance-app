import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:finance_app/data/repositories/account_repository.dart';
import 'package:finance_app/domain/models/currency.dart';
import 'package:finance_app/ui/core/formatters/money_formatter.dart';
import 'package:finance_app/ui/features/accounts/view_models/accounts_view_model.dart';
import 'package:finance_app/ui/features/accounts/views/accounts_view.dart';

void main() {
  testWidgets('renders the dummy accounts', (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: AccountsView(
          viewModel: AccountsViewModel(accountRepository: AccountRepository()),
        ),
      ),
    );

    expect(find.text('Accounts'), findsOneWidget);
    expect(find.text('Sampath Bank'), findsOneWidget);
    expect(find.text('Cash on Hand'), findsOneWidget);
    expect(find.text('Commercial Bank'), findsOneWidget);
    expect(find.text('Primary'), findsOneWidget);
    expect(find.text('Rs2,400'), findsOneWidget);
  });

  testWidgets('shows the add account tile', (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: AccountsView(
          viewModel: AccountsViewModel(accountRepository: AccountRepository()),
        ),
      ),
    );

    expect(find.byIcon(Icons.add), findsOneWidget);
  });

  testWidgets('fits a phone-sized viewport without overflow', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        home: AccountsView(
          viewModel: AccountsViewModel(accountRepository: AccountRepository()),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(find.text('Accounts'), findsOneWidget);
  });

  test('formats amounts with the currency symbol', () {
    expect(MoneyFormatter.format(8950, Currency.lkr), 'Rs8,950');
    expect(MoneyFormatter.format(1250.5, Currency.usd), r'$1,250.5');
    expect(MoneyFormatter.format(-42.25, Currency.eur), '€42.25');
  });
}
