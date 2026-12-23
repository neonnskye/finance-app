import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../data/database/default_categories.dart';
import '../../../../data/repositories/account_repository.dart';
import '../../../../data/repositories/category_repository.dart';
import '../../../../data/repositories/transaction_repository.dart';
import '../../../../domain/models/account.dart';
import '../../../../domain/models/category.dart';
import '../../../../domain/models/currency.dart';
import '../../../../domain/models/dashboard_transaction.dart';
import '../../../../domain/models/expense_input.dart';
import '../../../../domain/models/transaction_record.dart';

class DashboardViewModel extends ChangeNotifier {
  DashboardViewModel({
    required this._transactionRepository,
    this._categoryRepository,
    this._accountRepository,
    this.recentLimit = 20,
  }) : _categories = List<CategoryItem>.unmodifiable(defaultSeedCategories),
       _selectedCategoryItem = defaultSeedCategories.first;

  final TransactionRepository _transactionRepository;
  final CategoryRepository? _categoryRepository;
  final AccountRepository? _accountRepository;
  final int recentLimit;

  StreamSubscription<List<CategoryItem>>? _categoriesSubscription;

  bool _isBalanceVisible = true;
  List<CategoryItem> _categories;
  CategoryItem? _selectedCategoryItem;
  TransactionCategory _selectedCategory = TransactionCategory.groceries;
  bool _filterByCategory = false;
  String? _selectedAccountId;
  List<TransactionRecord> _allTransactions = const [];
  bool _isLoading = true;
  String? _errorMessage;
  bool _isDisposed = false;
  int _loadEpoch = 0;

  bool get isBalanceVisible => _isBalanceVisible;
  List<CategoryItem> get categories => _categories;
  CategoryItem? get selectedCategoryItem => _selectedCategoryItem;
  TransactionCategory get selectedCategory => _selectedCategory;
  bool get isFilteringByCategory => _filterByCategory;
  String? get selectedAccountId => _selectedAccountId;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  bool get hasError => _errorMessage != null;
  bool get hasTransactions => _allTransactions.isNotEmpty;

  int get monthlySpentMinor => _allTransactions
      .where(
        (TransactionRecord tx) =>
            tx.transactionType == TransactionDirection.debit,
      )
      .fold<int>(0, (int sum, TransactionRecord tx) => sum + tx.amountMinor);

  double get monthlySpent => monthlySpentMinor / 100.0;
  double get monthlyBudgetLimit => 1773500;
  double get spendProgress =>
      (monthlySpent / monthlyBudgetLimit).clamp(0.0, 1.0);

  String get topGoalName => 'Save for Vacation:';
  String get topGoalCurrentLabel => 'LKR 310K';
  String get topGoalTargetLabel => '/ 1.2M';
  double get topGoalProgress => 310 / 1200;

  List<TransactionRecord> get transactions {
    Iterable<TransactionRecord> result = _allTransactions;
    if (_filterByCategory) {
      final String targetId =
          _selectedCategoryItem?.id ?? _selectedCategory.name;
      result = result.where(
        (TransactionRecord tx) => tx.effectiveCategoryId == targetId,
      );
    }
    return result.toList(growable: false);
  }

  List<TransactionRecord> transactionsForAccount(String accountId) {
    return _allTransactions
        .where((TransactionRecord tx) => tx.accountId == accountId)
        .toList(growable: false);
  }

  /// Resolves the DB-backed [CategoryItem] for a persisted [categoryId], if
  /// available.
  CategoryItem? categoryForId(String categoryId) {
    for (final CategoryItem item in _categories) {
      if (item.id == categoryId) {
        return item;
      }
    }
    return null;
  }

  Future<void> loadCategories() async {
    final CategoryRepository? repo = _categoryRepository;
    if (repo == null) {
      return;
    }
    await _categoriesSubscription?.cancel();
    final List<CategoryItem> initial = await repo.getCategories();
    if (_isDisposed) {
      return;
    }
    _applyCategories(initial);
    _categoriesSubscription = repo.watchCategories().listen(_applyCategories);
  }

  void _applyCategories(List<CategoryItem> categories) {
    if (_isDisposed) {
      return;
    }
    _categories = List<CategoryItem>.unmodifiable(categories);
    if (_categories.isEmpty) {
      _selectedCategoryItem = null;
      _filterByCategory = false;
    } else if (_selectedCategoryItem == null) {
      _selectedCategoryItem = _categories.first;
      _selectedCategory = _selectedCategoryItem!.toEnumCategory();
    } else {
      final int matchIndex = _categories.indexWhere(
        (CategoryItem c) => c.id == _selectedCategoryItem!.id,
      );
      if (matchIndex >= 0) {
        _selectedCategoryItem = _categories[matchIndex];
      } else {
        _selectedCategoryItem = _categories.first;
        _filterByCategory = false;
      }
      _selectedCategory = _selectedCategoryItem!.toEnumCategory();
    }
    _notifyIfActive();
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

  Future<void> addExpense(NewExpenseData data) async {
    Account? account;
    if (_accountRepository != null) {
      final List<Account> accounts = await _accountRepository.getAccounts();
      account = accounts.cast<Account?>().firstWhere(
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

    final DateTime now = data.createdAt;
    final TransactionRecord record = TransactionRecord(
      id: 'txn_${now.microsecondsSinceEpoch}',
      accountId: data.accountId,
      transactionType: data.type == TransactionType.income
          ? TransactionDirection.credit
          : TransactionDirection.debit,
      amountMinor: data.amountCents,
      currency: data.currency.code,
      bankName: account?.name ?? 'Manual',
      description: data.merchant,
      category: data.category.toEnumCategory(),
      categoryId: data.category.id,
      occurredAt: now,
      source: TransactionSource.manual,
      createdAt: now,
      updatedAt: now,
    );

    await _transactionRepository.recordTransaction(record);
    await loadTransactions();
  }

  void toggleBalanceVisibility() {
    _isBalanceVisible = !_isBalanceVisible;
    _notifyIfActive();
  }

  void selectCategoryItem(CategoryItem category) {
    if (_selectedCategoryItem?.id == category.id && _filterByCategory) {
      _filterByCategory = false;
    } else {
      _selectedCategoryItem = category;
      _selectedCategory = category.toEnumCategory();
      _filterByCategory = true;
    }
    _notifyIfActive();
  }

  void selectCategory(TransactionCategory category) {
    if (_selectedCategory == category && _filterByCategory) {
      _filterByCategory = false;
    } else {
      _selectedCategory = category;
      _selectedCategoryItem = categoryForId(category.name);
      _filterByCategory = true;
    }
    _notifyIfActive();
  }

  void selectAccount(String? accountId) {
    if (accountId == null || _selectedAccountId == accountId) {
      _selectedAccountId = null;
    } else {
      _selectedAccountId = accountId;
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
    unawaited(_categoriesSubscription?.cancel());
    super.dispose();
  }
}
