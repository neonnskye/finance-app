import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/currency.dart';
import '../../../../domain/models/sms_sync_settings.dart';
import '../../sms_sync/view_models/sms_sync_coordinator.dart';

class ProfileViewModel extends ChangeNotifier {
  ProfileViewModel({this._smsSyncCoordinator}) {
    _smsSyncCoordinator?.addListener(_onSmsSyncChanged);
  }

  final SmsSyncCoordinator? _smsSyncCoordinator;
  bool _budgetAlertsEnabled = true;

  String get userName => 'Kavinda Perera';
  String get userEmail => 'kavinda.perera@email.lk';

  bool get hasSmsSyncCoordinator => _smsSyncCoordinator != null;

  bool get isSmsSyncEnabled => _smsSyncCoordinator?.settings.isEnabled ?? false;

  SmsSyncMode get smsSyncMode =>
      _smsSyncCoordinator?.settings.syncMode ?? SmsSyncMode.review;

  int get pendingSmsCount => _smsSyncCoordinator?.pendingCount ?? 0;

  String get smsSyncStatusBadge {
    final SmsSyncCoordinator? coordinator = _smsSyncCoordinator;
    if (coordinator == null) {
      return 'Setup';
    }
    if (!coordinator.settings.isEnabled) {
      return 'Off';
    }
    return coordinator.settings.syncMode == SmsSyncMode.autoSync
        ? 'Auto'
        : 'Review';
  }

  String get smsSyncSubtitle {
    final SmsSyncCoordinator? coordinator = _smsSyncCoordinator;
    if (coordinator == null) {
      return 'Auto-log transactions from bank SMS';
    }
    if (!coordinator.settings.isEnabled) {
      return 'Off · Tap to enable bank SMS sync';
    }
    final String modeLabel =
        coordinator.settings.syncMode == SmsSyncMode.autoSync
        ? 'Auto-Sync active'
        : 'Review mode active';
    final int pending = coordinator.pendingCount;
    return pending > 0 ? '$modeLabel · $pending pending' : modeLabel;
  }

  String get budgetMode {
    final SmsSyncCoordinator? coordinator = _smsSyncCoordinator;
    if (coordinator == null) {
      return 'Auto-Track';
    }
    if (!coordinator.settings.isEnabled) {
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

  void _onSmsSyncChanged() {
    notifyListeners();
  }

  @override
  void dispose() {
    _smsSyncCoordinator?.removeListener(_onSmsSyncChanged);
    super.dispose();
  }
}
