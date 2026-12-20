import 'package:material_ui/material_ui.dart';

import '../ui/core/theme/app_theme.dart';
import 'ui/views/sms_parser_demo_screen.dart';

/// Temporary standalone entry point for manually testing the SMS Parser demo.
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SmsParserDemoApp());
}

/// Root widget launching [SmsParserDemoScreen] with Dhare's Material 3 theme.
class SmsParserDemoApp extends StatelessWidget {
  /// Creates an [SmsParserDemoApp].
  const SmsParserDemoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SMS Parser Demo',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(
        colorScheme: fallbackColorScheme(brightness: Brightness.light),
      ),
      darkTheme: buildAppTheme(
        colorScheme: fallbackColorScheme(brightness: Brightness.dark),
      ),
      themeMode: ThemeMode.dark,
      home: const SmsParserDemoScreen(),
    );
  }
}
