import 'package:material_ui/material_ui.dart';

import '../../../../data/repositories/transaction_repository.dart';
import '../../../../domain/models/dashboard_transaction.dart';
import '../../../../domain/models/expense_input.dart';

class DashboardViewModel extends ChangeNotifier {
  DashboardViewModel({required this._transactionRepository});

  final TransactionRepository _transactionRepository;

  bool _isBalanceVisible = true;
  TransactionCategory _selectedCategory = TransactionCategory.groceries;
  bool _filterByCategory = false;
  List<DashboardTransaction> _allTransactions = const [];

  bool get isBalanceVisible => _isBalanceVisible;
  TransactionCategory get selectedCategory => _selectedCategory;
  bool get isFilteringByCategory => _filterByCategory;

  double get monthlySpent => _allTransactions
      .where((DashboardTransaction tx) => tx.type == TransactionType.expense)
      .fold<double>(
    0,
        (double sum, DashboardTransaction tx) => sum + tx.amount,
  );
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

  Future<void> loadTransactions() async {
    _allTransactions = await _transactionRepository.getTransactions();
    notifyListeners();
  }

  Future<void> addExpense(NewExpenseData data) async {
    await _transactionRepository.addExpense(data);
    await loadTransactions();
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