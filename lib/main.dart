import 'package:dynamic_color/dynamic_color.dart';
import 'package:material_ui/material_ui.dart';

import 'data/repositories/account_repository.dart';
import 'ui/core/theme/app_theme.dart';
import 'ui/features/accounts/view_models/accounts_view_model.dart';
import 'ui/features/accounts/views/accounts_view.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  late final AccountsViewModel _accountsViewModel;

  /// Dark mode for now; a light-mode toggle can switch this later.
  static const ThemeMode _themeMode = ThemeMode.dark;

  @override
  void initState() {
    super.initState();
    _accountsViewModel = AccountsViewModel(
      accountRepository: AccountRepository(),
    );
  }

  @override
  void dispose() {
    _accountsViewModel.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return DynamicColorBuilder(
      builder: (ColorScheme? lightDynamic, ColorScheme? darkDynamic) {
        return MaterialApp(
          title: 'Finance App',
          debugShowCheckedModeBanner: false,
          theme: buildAppTheme(
            colorScheme:
                lightDynamic ??
                fallbackColorScheme(brightness: Brightness.light),
          ),
          darkTheme: buildAppTheme(
            colorScheme:
                darkDynamic ?? fallbackColorScheme(brightness: Brightness.dark),
          ),
          themeMode: _themeMode,
          home: AccountsView(viewModel: _accountsViewModel),
        );
      },
    );
  }
}
