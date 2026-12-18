import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../data/repositories/account_repository.dart';
import '../../../../data/repositories/category_repository.dart';
import '../../../../data/repositories/transaction_repository.dart';
import '../../../../domain/models/account.dart';
import '../../../../domain/models/currency.dart';
import '../../../../domain/models/dashboard_transaction.dart';
import '../../../../domain/models/expense_input.dart';

class DashboardViewModel extends ChangeNotifier {
  DashboardViewModel({
    required this._transactionRepository,
    required this._categoryRepository,
    this._accountRepository,
  });

  final TransactionRepository _transactionRepository;
  final CategoryRepository _categoryRepository;
  final AccountRepository? _accountRepository;

  StreamSubscription<List<TransactionCategory>>? _categoriesSubscription;

  bool _isBalanceVisible = true;
  List<TransactionCategory> _categories = const [];
  TransactionCategory? _selectedCategory;
  bool _filterByCategory = false;
  String? _selectedAccountId;
  List<DashboardTransaction> _allTransactions = const [];

  bool get isBalanceVisible => _isBalanceVisible;
  List<TransactionCategory> get categories => _categories;
  TransactionCategory? get selectedCategory => _selectedCategory;
  bool get isFilteringByCategory => _filterByCategory;
  String? get selectedAccountId => _selectedAccountId;

  int get monthlySpentCents => _allTransactions
      .where((DashboardTransaction tx) => tx.type == TransactionType.expense)
      .fold<int>(0, (int sum, DashboardTransaction tx) => sum + tx.amountCents);
  double get monthlySpent => monthlySpentCents / 100.0;
  double get monthlyBudgetLimit => 1773500;
  double get spendProgress =>
      (monthlySpent / monthlyBudgetLimit).clamp(0.0, 1.0);

  String get topGoalName => 'Save for Vacation:';
  String get topGoalCurrentLabel => 'LKR 310K';
  String get topGoalTargetLabel => '/ 1.2M';
  double get topGoalProgress => 310 / 1200;

  List<DashboardTransaction> get transactions {
    Iterable<DashboardTransaction> result = _allTransactions;
    if (_selectedAccountId != null) {
      result = result.where(
        (DashboardTransaction tx) => tx.accountId == _selectedAccountId,
      );
    }
    if (_filterByCategory && _selectedCategory != null) {
      result = result.where(
        (DashboardTransaction tx) => tx.category.id == _selectedCategory!.id,
      );
    }
    return result.toList(growable: false);
  }

  Future<void> loadCategories() async {
    await _categoriesSubscription?.cancel();
    final List<TransactionCategory> initial = await _categoryRepository
        .getCategories();
    _applyCategories(initial);
    _categoriesSubscription = _categoryRepository.watchCategories().listen(
      _applyCategories,
    );
  }

  void _applyCategories(List<TransactionCategory> categories) {
    _categories = categories;
    if (_categories.isEmpty) {
      _selectedCategory = null;
      _filterByCategory = false;
    } else if (_selectedCategory == null) {
      _selectedCategory = _categories.first;
    } else {
      final int matchIndex = _categories.indexWhere(
        (TransactionCategory c) => c.id == _selectedCategory!.id,
      );
      if (matchIndex >= 0) {
        _selectedCategory = _categories[matchIndex];
      } else {
        _selectedCategory = _categories.first;
        _filterByCategory = false;
      }
    }
    notifyListeners();
  }

  Future<void> loadTransactions() async {
    _allTransactions = await _transactionRepository.getTransactions();
    notifyListeners();
  }

  Future<void> addExpense(NewExpenseData data) async {
    if (_accountRepository != null) {
      final List<Account> accounts = await _accountRepository.getAccounts();
      final Account? account = accounts.cast<Account?>().firstWhere(
        (Account? a) => a?.id == data.accountId,
        orElse: () => null,
      );
      if (account == null) {
        throw StateError('Target account "${data.accountId}" does not exist.');
      }
      if (account.currency != data.currency) {
        throw CurrencyMismatchException(
          accountCurrency: account.currency,
          transactionCurrency: data.currency,
        );
      }
    }
    await _transactionRepository.addExpense(data);
    await loadTransactions();
  }

  void toggleBalanceVisibility() {
    _isBalanceVisible = !_isBalanceVisible;
    notifyListeners();
  }

  void selectCategory(TransactionCategory category) {
    if (_selectedCategory?.id == category.id && _filterByCategory) {
      _filterByCategory = false;
    } else {
      _selectedCategory = category;
      _filterByCategory = true;
    }
    notifyListeners();
  }

  void selectAccount(String? accountId) {
    if (accountId == null || _selectedAccountId == accountId) {
      _selectedAccountId = null;
    } else {
      _selectedAccountId = accountId;
    }
    notifyListeners();
  }

  @override
  void dispose() {
    unawaited(_categoriesSubscription?.cancel());
    super.dispose();
  }
}
