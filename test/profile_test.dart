import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:finance_app/data/repositories/account_repository.dart';
import 'package:finance_app/data/repositories/pending_sms_repository.dart';
import 'package:finance_app/data/repositories/sms_account_mapping_repository.dart';
import 'package:finance_app/data/repositories/sms_sync_settings_repository.dart';
import 'package:finance_app/data/repositories/transaction_repository.dart';
import 'package:finance_app/domain/models/sms_sync_settings.dart';
import 'package:finance_app/sms_parser/domain/services/sms_notification_source.dart';
import 'package:finance_app/ui/core/theme/app_theme.dart';
import 'package:finance_app/ui/core/theme/theme_controller.dart';
import 'package:finance_app/ui/features/accounts/view_models/accounts_view_model.dart';
import 'package:finance_app/ui/features/profile/view_models/profile_view_model.dart';
import 'package:finance_app/ui/features/profile/views/profile_view.dart';
import 'package:finance_app/ui/features/sms_sync/view_models/sms_sync_coordinator.dart';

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

    expect(find.text('KP'), findsOneWidget);
    expect(find.text('Kavinda Perera'), findsOneWidget);
    expect(find.text('kavinda.perera@email.lk'), findsOneWidget);
    expect(find.text('Linked Banks'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(find.text('Manual'), findsOneWidget);
    expect(find.text('785'), findsOneWidget);
    expect(find.text('Good'), findsOneWidget);
    expect(find.text('Bank Accounts'), findsOneWidget);
    expect(find.text('Bank SMS Auto-Sync'), findsOneWidget);
    expect(find.text('Off'), findsOneWidget);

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
      find.text('Budget Limit Alerts'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(profile.budgetAlertsEnabled, isTrue);

    await tester.tap(find.byType(Switch).first);
    await tester.pump();

    expect(profile.budgetAlertsEnabled, isFalse);
  });

  testWidgets(
    'toggles Light Theme switch to white background with orange accent',
    (WidgetTester tester) async {
      final ThemeController themeController = ThemeController();
      final AccountsViewModel accounts = AccountsViewModel(
        accountRepository: InMemoryAccountRepository(),
      );
      await accounts.loadAccounts();
      final ProfileViewModel profile = ProfileViewModel(
        themeController: themeController,
      );
      addTearDown(() {
        profile.dispose();
        accounts.dispose();
        themeController.dispose();
      });

      await tester.pumpWidget(
        ListenableBuilder(
          listenable: themeController,
          builder: (BuildContext context, Widget? child) {
            return MaterialApp(
              theme: buildAppTheme(
                colorScheme: fallbackColorScheme(brightness: Brightness.light),
              ),
              darkTheme: buildAppTheme(
                colorScheme: fallbackColorScheme(brightness: Brightness.dark),
              ),
              themeMode: themeController.themeMode,
              home: ProfileView(
                profileViewModel: profile,
                accountsViewModel: accounts,
              ),
            );
          },
        ),
      );

      expect(themeController.isLightMode, isFalse);

      await tester.scrollUntilVisible(
        find.text('App Settings'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.byType(Switch).last);
      await tester.pumpAndSettle();
      await tester.tap(find.byType(Switch).last);
      await tester.pumpAndSettle();

      expect(themeController.isLightMode, isTrue);
      final Scaffold scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
      expect(scaffold.backgroundColor, AppColors.lightBackground);
      final ThemeData activeTheme = Theme.of(
        tester.element(find.byType(ProfileView)),
      );
      expect(activeTheme.colorScheme.primary, AppColors.darkGreen);
    },
  );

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

    expect(find.text('Balances'), findsOneWidget);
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

  testWidgets('reflects and toggles persisted Bank SMS Auto-Sync settings', (
    WidgetTester tester,
  ) async {
    final DateTime now = DateTime(2026, 12, 6, 15, 0);
    final InMemoryAccountRepository accountRepo = InMemoryAccountRepository();
    final InMemoryPendingSmsRepository pendingRepo =
        InMemoryPendingSmsRepository();
    final InMemoryTransactionRepository txnRepo = InMemoryTransactionRepository(
      accountRepository: accountRepo,
      pendingSmsRepository: pendingRepo,
    );
    final InMemorySmsSyncSettingsRepository settingsRepo =
        InMemorySmsSyncSettingsRepository(
          initialSettings: SmsSyncSettings(
            isEnabled: false,
            syncMode: SmsSyncMode.review,
            updatedAt: now,
          ),
        );
    final InMemorySmsAccountMappingRepository mappingRepo =
        InMemorySmsAccountMappingRepository();
    final FakeSmsNotificationSource notificationSource =
        FakeSmsNotificationSource(clock: () => now);
    final SmsSyncCoordinator coordinator = SmsSyncCoordinator(
      notificationSource: notificationSource,
      settingsRepository: settingsRepo,
      mappingRepository: mappingRepo,
      pendingSmsRepository: pendingRepo,
      transactionRepository: txnRepo,
      accountRepository: accountRepo,
      clock: () => now,
    );
    await coordinator.initialize();

    final AccountsViewModel accounts = AccountsViewModel(
      accountRepository: accountRepo,
    );
    await accounts.loadAccounts();
    final ProfileViewModel profile = ProfileViewModel(
      smsSyncCoordinator: coordinator,
    );

    addTearDown(() async {
      profile.dispose();
      coordinator.dispose();
      accounts.dispose();
      await notificationSource.dispose();
    });

    await tester.pumpWidget(_app(profile, accounts));

    expect(find.text('Off'), findsOneWidget);
    expect(find.text('Manual'), findsOneWidget);
    expect(find.text('Tap to enable bank SMS sync'), findsOneWidget);

    await tester.tap(find.text('Bank SMS Auto-Sync'));
    await tester.pumpAndSettle();

    expect(profile.isSmsSyncEnabled, isTrue);
    expect(find.text('Active'), findsOneWidget);
    expect(find.text('Review'), findsOneWidget);
    expect(find.text('Review mode enabled'), findsOneWidget);
    expect((await settingsRepo.getSettings()).isEnabled, isTrue);

    await profile.setSmsSyncMode(SmsSyncMode.autoSync);
    await tester.pumpAndSettle();

    expect(find.text('Active'), findsOneWidget);
    expect(find.text('Auto-Sync'), findsOneWidget);
    expect(find.text('Auto-Sync enabled'), findsOneWidget);
  });
}
