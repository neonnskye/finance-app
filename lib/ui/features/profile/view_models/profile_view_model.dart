import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/currency.dart';

class ProfileViewModel extends ChangeNotifier {
  bool _budgetAlertsEnabled = true;

  String get userName => 'Kavinda Perera';
  String get userEmail => 'kavinda.perera@email.lk';
  String get budgetMode => 'Auto-Track';
  int get cribScore => 785;
  String get cribRating => 'Good';

  bool get budgetAlertsEnabled => _budgetAlertsEnabled;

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
}
