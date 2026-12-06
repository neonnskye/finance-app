import 'package:material_ui/material_ui.dart';

import '../../../../data/repositories/transaction_repository.dart';
import '../../../../domain/models/dashboard_transaction.dart';
import '../../../../domain/models/transaction_record.dart';

class DashboardViewModel extends ChangeNotifier {
  DashboardViewModel({
    required this._transactionRepository,
    this.recentLimit = 20,
  });

  final TransactionRepository _transactionRepository;
  final int recentLimit;

  bool _isBalanceVisible = true;
  TransactionCategory _selectedCategory = TransactionCategory.groceries;
  bool _filterByCategory = false;
  List<TransactionRecord> _allTransactions = const [];
  bool _isLoading = true;
  String? _errorMessage;
  bool _isDisposed = false;
  int _loadEpoch = 0;

  bool get isBalanceVisible => _isBalanceVisible;
  TransactionCategory get selectedCategory => _selectedCategory;
  bool get isFilteringByCategory => _filterByCategory;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  bool get hasError => _errorMessage != null;
  bool get hasTransactions => _allTransactions.isNotEmpty;

  double get monthlySpent => 650000;
  double get monthlyBudgetLimit => 1773500;
  double get spendProgress =>
      (monthlySpent / monthlyBudgetLimit).clamp(0.0, 1.0);

  String get topGoalName => 'Save for Vacation:';
  String get topGoalCurrentLabel => 'LKR 310K';
  String get topGoalTargetLabel => '/ 1.2M';
  double get topGoalProgress => 310 / 1200;

  List<TransactionRecord> get transactions {
    if (!_filterByCategory) {
      return _allTransactions;
    }
    return _allTransactions
        .where((TransactionRecord tx) => tx.category == _selectedCategory)
        .toList(growable: false);
  }

  Future<void> loadTransactions() async {
    final int requestEpoch = ++_loadEpoch;
    _isLoading = true;
    _errorMessage = null;
    _notifyIfActive();

    try {
      final List<TransactionRecord> loaded = await _transactionRepository
          .getTransactions(limit: recentLimit);
      if (_isDisposed || requestEpoch != _loadEpoch) {
        return;
      }
      _allTransactions = List.unmodifiable(loaded);
      _isLoading = false;
      _notifyIfActive();
    } catch (_) {
      if (_isDisposed || requestEpoch != _loadEpoch) {
        return;
      }
      _errorMessage = 'Failed to load recent transactions.';
      _isLoading = false;
      _notifyIfActive();
    }
  }

  void toggleBalanceVisibility() {
    _isBalanceVisible = !_isBalanceVisible;
    _notifyIfActive();
  }

  void selectCategory(TransactionCategory category) {
    if (_selectedCategory == category && _filterByCategory) {
      _filterByCategory = false;
    } else {
      _selectedCategory = category;
      _filterByCategory = true;
    }
    _notifyIfActive();
  }

  void _notifyIfActive() {
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }
}
