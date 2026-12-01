import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:finance_app/data/repositories/account_repository.dart';
import 'package:finance_app/ui/core/theme/app_theme.dart';
import 'package:finance_app/ui/features/accounts/view_models/accounts_view_model.dart';
import 'package:finance_app/ui/features/profile/view_models/profile_view_model.dart';
import 'package:finance_app/ui/features/profile/views/profile_view.dart';

Future<({ProfileViewModel profile, AccountsViewModel accounts})>
_createViewModels() async {
  final AccountsViewModel accounts = AccountsViewModel(
    accountRepository: InMemoryAccountRepository(),
  );
  await accounts.loadAccounts();
  final ProfileViewModel profile = ProfileViewModel();
  return (profile: profile, accounts: accounts);
}

Widget _app(ProfileViewModel profile, AccountsViewModel accounts) {
  return MaterialApp(
    theme: buildAppTheme(
      colorScheme: fallbackColorScheme(brightness: Brightness.dark),
    ),
    home: ProfileView(profileViewModel: profile, accountsViewModel: accounts),
  );
}

void main() {
  testWidgets('renders profile identity, stats, settings, and log out', (
    WidgetTester tester,
  ) async {
    final (:ProfileViewModel profile, :AccountsViewModel accounts) =
        await _createViewModels();
    addTearDown(() {
      profile.dispose();
      accounts.dispose();
    });

    await tester.pumpWidget(_app(profile, accounts));

    expect(find.text('Kavinda Perera'), findsOneWidget);
    expect(find.text('kavinda.perera@email.lk'), findsOneWidget);
    expect(find.text('Linked Banks'), findsOneWidget);
    expect(find.text('3 Accounts'), findsOneWidget);
    expect(find.text('Auto-Track'), findsOneWidget);
    expect(find.text('Bank Accounts'), findsOneWidget);
    expect(find.text('Bank SMS Auto-Sync'), findsOneWidget);
    expect(find.text('Setup'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Log Out'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Primary Currency'), findsOneWidget);
    expect(find.text('Budget Limit Alerts'), findsOneWidget);
    expect(find.text('App Settings'), findsOneWidget);
    expect(find.text('Download Statements'), findsOneWidget);
    expect(find.text('Transaction History'), findsOneWidget);
    expect(find.text('Log Out'), findsOneWidget);
  });

  testWidgets('toggles budget limit alerts switch', (
    WidgetTester tester,
  ) async {
    final (:ProfileViewModel profile, :AccountsViewModel accounts) =
        await _createViewModels();
    addTearDown(() {
      profile.dispose();
      accounts.dispose();
    });

    await tester.pumpWidget(_app(profile, accounts));

    await tester.scrollUntilVisible(
      find.byType(Switch),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(profile.budgetAlertsEnabled, isTrue);

    await tester.tap(find.byType(Switch));
    await tester.pump();

    expect(profile.budgetAlertsEnabled, isFalse);
  });

  testWidgets('opens Bank & Cash Balances when tapping Bank Accounts', (
    WidgetTester tester,
  ) async {
    final (:ProfileViewModel profile, :AccountsViewModel accounts) =
        await _createViewModels();
    addTearDown(() {
      profile.dispose();
      accounts.dispose();
    });

    await tester.pumpWidget(_app(profile, accounts));

    await tester.tap(find.text('Bank Accounts'));
    await tester.pumpAndSettle();

    expect(find.text('Bank & Cash Balances'), findsOneWidget);
  });

  testWidgets('fits a phone-sized viewport without overflow', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final (:ProfileViewModel profile, :AccountsViewModel accounts) =
        await _createViewModels();
    addTearDown(() {
      profile.dispose();
      accounts.dispose();
    });

    await tester.pumpWidget(_app(profile, accounts));

    expect(tester.takeException(), isNull);
    expect(find.text('Kavinda Perera'), findsOneWidget);
  });
}
