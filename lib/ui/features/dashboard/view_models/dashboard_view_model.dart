import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/currency.dart';
import '../../../../domain/models/dashboard_transaction.dart';

class DashboardViewModel extends ChangeNotifier {
  bool _isBalanceVisible = true;
  TransactionCategory _selectedCategory = TransactionCategory.groceries;
  bool _filterByCategory = false;

  static const List<DashboardTransaction> _allTransactions = [
    DashboardTransaction(
      id: 'tx_keells',
      merchant: 'Keells Super',
      timestampLabel: '9:10 AM',
      amount: 6900,
      cashbackAmount: 69,
      currency: Currency.lkr,
      category: TransactionCategory.groceries,
      badgeColor: Color(0xFF43A047),
      badgeLabel: 'Keells',
    ),
    DashboardTransaction(
      id: 'tx_pizzahut',
      merchant: 'Pizza Hut Sri Lanka',
      timestampLabel: '8:20 PM',
      amount: 3150,
      cashbackAmount: 31,
      currency: Currency.lkr,
      category: TransactionCategory.dining,
      badgeColor: Color(0xFFD32F2F),
      badgeLabel: 'Pizza',
    ),
    DashboardTransaction(
      id: 'tx_dialog',
      merchant: 'Dialog Axiata',
      timestampLabel: 'Yesterday, 6:45 PM',
      amount: 3450,
      cashbackAmount: 35,
      currency: Currency.lkr,
      category: TransactionCategory.bills,
      badgeColor: Color(0xFFFFFFFF),
      badgeLabel: 'Dialog',
      highlightCashback: true,
    ),
  ];

  bool get isBalanceVisible => _isBalanceVisible;
  TransactionCategory get selectedCategory => _selectedCategory;
  bool get isFilteringByCategory => _filterByCategory;

  double get monthlySpent => 650000;
  double get monthlyBudgetLimit => 1773500;
  double get spendProgress =>
      (monthlySpent / monthlyBudgetLimit).clamp(0.0, 1.0);

  String get topGoalName => 'Save for Vacation:';
  String get topGoalCurrentLabel => 'LKR 310K';
  String get topGoalTargetLabel => '/ 1.2M';
  double get topGoalProgress => 310 / 1200;

  List<DashboardTransaction> get transactions {
    if (!_filterByCategory) {
      return _allTransactions;
    }
    final List<DashboardTransaction> filtered = _allTransactions
        .where((DashboardTransaction tx) => tx.category == _selectedCategory)
        .toList(growable: false);
    return filtered.isEmpty ? _allTransactions : filtered;
  }

  void toggleBalanceVisibility() {
    _isBalanceVisible = !_isBalanceVisible;
    notifyListeners();
  }

  void selectCategory(TransactionCategory category) {
    if (_selectedCategory == category && _filterByCategory) {
      _filterByCategory = false;
    } else {
      _selectedCategory = category;
      _filterByCategory = true;
    }
    notifyListeners();
  }
}
