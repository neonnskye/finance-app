import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/currency.dart';
import '../../../../domain/models/sms_sync_settings.dart';
import '../../../core/theme/theme_controller.dart';
import '../../auth/view_models/auth_view_model.dart';
import '../../sms_sync/view_models/sms_sync_coordinator.dart';

class ProfileViewModel extends ChangeNotifier {
  ProfileViewModel({
    this._smsSyncCoordinator,
    this._authViewModel,
    this._themeController,
  }) {
    _smsSyncCoordinator?.addListener(_onDependencyChanged);
    _authViewModel?.addListener(_onDependencyChanged);
    _themeController?.addListener(_onDependencyChanged);
  }

  final SmsSyncCoordinator? _smsSyncCoordinator;
  final AuthViewModel? _authViewModel;
  final ThemeController? _themeController;
  bool _budgetAlertsEnabled = true;

  bool get isLightMode => _themeController?.isLightMode ?? false;

  void setLightMode(bool value) {
    _themeController?.setLightMode(value);
  }

  String get userName =>
      _authViewModel?.currentUser?.displayName ?? 'Kavinda Perera';
  String get userEmail =>
      _authViewModel?.currentUser?.email ?? 'kavinda.perera@email.lk';

  bool get hasSmsSyncCoordinator => _smsSyncCoordinator != null;

  bool get isSmsSyncEnabled => _smsSyncCoordinator?.settings.isEnabled ?? false;

  SmsSyncMode get smsSyncMode =>
      _smsSyncCoordinator?.settings.syncMode ?? SmsSyncMode.review;

  int get pendingSmsCount => _smsSyncCoordinator?.pendingCount ?? 0;

  String get smsSyncStatusBadge {
    final SmsSyncCoordinator? coordinator = _smsSyncCoordinator;
    if (coordinator == null || !coordinator.settings.isEnabled) {
      return 'Off';
    }
    return 'Active';
  }

  String get smsSyncSubtitle {
    final SmsSyncCoordinator? coordinator = _smsSyncCoordinator;
    if (coordinator == null) {
      return 'Auto-log transactions from bank SMS';
    }
    if (!coordinator.settings.isEnabled) {
      return 'Tap to enable bank SMS sync';
    }
    final String modeLabel =
        coordinator.settings.syncMode == SmsSyncMode.autoSync
        ? 'Auto-Sync enabled'
        : 'Review mode enabled';
    final int pending = coordinator.pendingCount;
    return pending > 0 ? '$modeLabel · $pending pending' : modeLabel;
  }

  String get budgetMode {
    final SmsSyncCoordinator? coordinator = _smsSyncCoordinator;
    if (coordinator == null || !coordinator.settings.isEnabled) {
      return 'Manual';
    }
    return coordinator.settings.syncMode == SmsSyncMode.autoSync
        ? 'Auto-Sync'
        : 'Review';
  }

  int get cribScore => 785;
  String get cribRating => 'Good';

  bool get budgetAlertsEnabled => _budgetAlertsEnabled;

  Future<bool> setSmsSyncEnabled(bool enabled) async {
    final SmsSyncCoordinator? coordinator = _smsSyncCoordinator;
    if (coordinator == null) {
      return false;
    }
    return coordinator.setSyncEnabled(enabled);
  }

  Future<bool> setSmsSyncMode(SmsSyncMode mode) async {
    final SmsSyncCoordinator? coordinator = _smsSyncCoordinator;
    if (coordinator == null) {
      return false;
    }
    return coordinator.setSyncMode(mode);
  }

  void setBudgetAlertsEnabled(bool value) {
    if (_budgetAlertsEnabled == value) {
      return;
    }
    _budgetAlertsEnabled = value;
    notifyListeners();
  }

  String currencyDisplayLabel(Currency currency) {
    return switch (currency) {
      Currency.lkr => 'Sri Lankan Rupee (LKR / Rs.)',
      Currency.usd => r'US Dollar (USD / $)',
      Currency.eur => 'Euro (EUR / €)',
      Currency.gbp => 'British Pound (GBP / £)',
    };
  }

  void _onDependencyChanged() {
    notifyListeners();
  }

  @override
  void dispose() {
    _smsSyncCoordinator?.removeListener(_onDependencyChanged);
    _authViewModel?.removeListener(_onDependencyChanged);
    _themeController?.removeListener(_onDependencyChanged);
    super.dispose();
  }
}
