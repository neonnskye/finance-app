import 'package:material_ui/material_ui.dart';

/// Controls the active [ThemeMode] across the app.
class ThemeController extends ChangeNotifier {
  ThemeController({ThemeMode initialMode = ThemeMode.dark})
    : _themeMode = initialMode;

  ThemeMode _themeMode;

  ThemeMode get themeMode => _themeMode;
  bool get isLightMode => _themeMode == ThemeMode.light;

  void setLightMode(bool enabled) {
    final ThemeMode next = enabled ? ThemeMode.light : ThemeMode.dark;
    if (_themeMode == next) {
      return;
    }
    _themeMode = next;
    notifyListeners();
  }

  void toggle() => setLightMode(!isLightMode);
}
