import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../data/repositories/merchant_category_rule_repository.dart';
import '../../../../domain/models/currency.dart';
import '../../../../domain/models/sms_sync_settings.dart';
import '../../../../sms_parser/domain/services/smart_categorizer.dart';
import '../../sms_sync/view_models/sms_sync_coordinator.dart';

class ProfileViewModel extends ChangeNotifier {
  ProfileViewModel({
    this._smsSyncCoordinator,
    this.merchantCategoryRuleRepository,
    this.smartCategorizer,
  }) {
    _smsSyncCoordinator?.addListener(_onSmsSyncChanged);
    unawaited(refreshLearnedRuleCount());
  }

  final SmsSyncCoordinator? _smsSyncCoordinator;
  final MerchantCategoryRuleRepository? merchantCategoryRuleRepository;
  final SmartCategorizer? smartCategorizer;
  bool _budgetAlertsEnabled = true;
  int _learnedRuleCount = 0;

  int get learnedRuleCount => _learnedRuleCount;

  String get smartCategorizationSubtitle =>
      '$_learnedRuleCount '
      '${_learnedRuleCount == 1 ? 'learned rule' : 'learned rules'} · '
      'Local & AI';

  Future<void> refreshLearnedRuleCount() async {
    final MerchantCategoryRuleRepository? repo = merchantCategoryRuleRepository;
    if (repo == null) {
      return;
    }
    final int count = await repo.getRuleCount();
    if (_learnedRuleCount != count) {
      _learnedRuleCount = count;
      notifyListeners();
    }
  }

  String get userName => 'Kavinda Perera';
  String get userEmail => 'kavinda.perera@email.lk';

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

  void _onSmsSyncChanged() {
    notifyListeners();
  }

  @override
  void dispose() {
    _smsSyncCoordinator?.removeListener(_onSmsSyncChanged);
    super.dispose();
  }
}
