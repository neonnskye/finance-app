import 'package:material_ui/material_ui.dart';

import '../../ui/core/theme/app_theme.dart';
import '../../ui/core/widgets/app_bottom_nav_bar.dart';
import 'ui/views/analytics_dashboard_screen.dart';

/// Standalone entrypoint for previewing the Analytics screens without
/// modifying `lib/main.dart` or injecting dummy data.
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const AnalyticsPreviewApp());
}

/// Root widget for standalone Analytics UI preview.
class AnalyticsPreviewApp extends StatefulWidget {
  /// Creates an [AnalyticsPreviewApp].
  const AnalyticsPreviewApp({super.key});

  @override
  State<AnalyticsPreviewApp> createState() => _AnalyticsPreviewAppState();
}

class _AnalyticsPreviewAppState extends State<AnalyticsPreviewApp> {
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  final GlobalKey<ScaffoldMessengerState> _messengerKey =
      GlobalKey<ScaffoldMessengerState>();

  void _handleNavTabSelected(AppNavTab tab) {
    if (tab == AppNavTab.analytics) {
      _navigatorKey.currentState?.popUntil(
        (Route<dynamic> route) => route.isFirst,
      );
      return;
    }
    _messengerKey.currentState
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            'Standalone Analytics preview — "${tab.name}" tab belongs to another module.',
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'FinPulse Analytics',
      debugShowCheckedModeBanner: false,
      navigatorKey: _navigatorKey,
      scaffoldMessengerKey: _messengerKey,
      theme: buildAppTheme(
        colorScheme: fallbackColorScheme(brightness: Brightness.light),
      ),
      darkTheme: buildAppTheme(
        colorScheme: fallbackColorScheme(brightness: Brightness.dark),
      ),
      themeMode: ThemeMode.dark,
      home: AnalyticsDashboardScreen(onNavTabSelected: _handleNavTabSelected),
    );
  }
}
