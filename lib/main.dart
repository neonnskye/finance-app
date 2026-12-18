import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'data/database/app_database.dart';
import 'data/repositories/account_repository.dart';
import 'data/repositories/category_repository.dart';
import 'ui/core/theme/app_theme.dart';
import 'ui/features/accounts/view_models/accounts_view_model.dart';
import 'ui/features/dashboard/view_models/dashboard_view_model.dart';
import 'ui/features/dashboard/views/dashboard_view.dart';
import 'ui/features/profile/view_models/profile_view_model.dart';
import 'data/repositories/transaction_repository.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MyApp());
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  late final AppDatabase _database;
  late final AccountsViewModel _accountsViewModel;
  late final DashboardViewModel _dashboardViewModel;
  late final ProfileViewModel _profileViewModel;

  /// Dark mode for now; a light-mode toggle can switch this later.
  static const ThemeMode _themeMode = ThemeMode.dark;

  @override
  void initState() {
    super.initState();
    _database = AppDatabase();
    final DriftAccountRepository accountRepository = DriftAccountRepository(
      database: _database,
    );
    _accountsViewModel = AccountsViewModel(
      accountRepository: accountRepository,
    );
    _dashboardViewModel = DashboardViewModel(
      transactionRepository: DriftTransactionRepository(database: _database),
      categoryRepository: DriftCategoryRepository(database: _database),
      accountRepository: accountRepository,
    );
    _profileViewModel = ProfileViewModel();
    unawaited(_accountsViewModel.loadAccounts());
    unawaited(_dashboardViewModel.loadCategories());
    unawaited(_dashboardViewModel.loadTransactions());
  }

  @override
  void dispose() {
    _profileViewModel.dispose();
    _dashboardViewModel.dispose();
    _accountsViewModel.dispose();
    unawaited(_database.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Finance App',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(
        colorScheme: fallbackColorScheme(brightness: Brightness.light),
      ),
      darkTheme: buildAppTheme(
        colorScheme: fallbackColorScheme(brightness: Brightness.dark),
      ),
      themeMode: _themeMode,
      home: DashboardView(
        dashboardViewModel: _dashboardViewModel,
        accountsViewModel: _accountsViewModel,
        profileViewModel: _profileViewModel,
      ),
    );
  }
}
