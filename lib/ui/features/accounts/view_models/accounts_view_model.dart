import 'package:material_ui/material_ui.dart';

import '../../../../data/repositories/account_repository.dart';
import '../../../../domain/models/account.dart';
import '../../../../domain/models/currency.dart';

enum AccountFilter { all, bank, cash }

class AccountsViewModel extends ChangeNotifier {
  AccountsViewModel({required this._accountRepository});

  final AccountRepository _accountRepository;

  List<Account> _accounts = const [];
  AccountFilter _selectedFilter = AccountFilter.all;
  bool _isLoading = true;
  bool _isDisposed = false;

  AccountFilter get selectedFilter => _selectedFilter;
  bool get isLoading => _isLoading;
  List<Account> get accounts => List.unmodifiable(_accounts);

  Future<void> loadAccounts() async {
    _isLoading = true;
    _notifyIfActive();
    _accounts = await _accountRepository.getAccounts();
    _isLoading = false;
    _notifyIfActive();
  }

  Future<void> addAccount({
    required String name,
    required double balance,
    required Currency currency,
    required AccountType type,
    required Color color,
    String? subtitle,
    bool isPrimary = false,
  }) async {
    final String trimmedSubtitle = subtitle?.trim() ?? '';
    final Account account = Account(
      id: 'acc_${DateTime.now().microsecondsSinceEpoch}',
      name: name.trim(),
      subtitle: trimmedSubtitle.isEmpty ? null : trimmedSubtitle,
      color: color,
      balance: balance,
      currency: currency,
      type: type,
      isPrimary: isPrimary,
    );
    await _accountRepository.addAccount(account);
    _accounts = await _accountRepository.getAccounts();
    _notifyIfActive();
  }

  Future<void> updateAccount({
    required Account existing,
    required String name,
    required double balance,
    required Currency currency,
    required AccountType type,
    required Color color,
    String? subtitle,
    bool isPrimary = false,
  }) async {
    final String trimmedSubtitle = subtitle?.trim() ?? '';
    final Account updated = Account(
      id: existing.id,
      name: name.trim(),
      subtitle: trimmedSubtitle.isEmpty ? null : trimmedSubtitle,
      color: color,
      balance: balance,
      currency: currency,
      type: type,
      transactionCount: existing.transactionCount,
      isPrimary: isPrimary,
    );
    await _accountRepository.updateAccount(updated);
    _accounts = await _accountRepository.getAccounts();
    _notifyIfActive();
  }

  Future<void> deleteAccount(String id) async {
    await _accountRepository.deleteAccount(id);
    _accounts = await _accountRepository.getAccounts();
    _notifyIfActive();
  }

  void setFilter(AccountFilter filter) {
    if (_selectedFilter == filter) {
      return;
    }
    _selectedFilter = filter;
    _notifyIfActive();
  }

  List<Account> get bankAccounts => _accounts
      .where((Account account) => account.type == AccountType.bank)
      .toList(growable: false);

  List<Account> get cashAccounts => _accounts
      .where((Account account) => account.type == AccountType.cash)
      .toList(growable: false);

  bool get showBankSection =>
      (_selectedFilter == AccountFilter.all ||
          _selectedFilter == AccountFilter.bank) &&
      bankAccounts.isNotEmpty;

  bool get showCashSection =>
      (_selectedFilter == AccountFilter.all ||
          _selectedFilter == AccountFilter.cash) &&
      cashAccounts.isNotEmpty;

  Currency get primaryCurrency {
    for (final Account account in _accounts) {
      if (account.isPrimary) {
        return account.currency;
      }
    }
    return _accounts.isNotEmpty ? _accounts.first.currency : Currency.lkr;
  }

  double get bankTotal => _sumByType(AccountType.bank);

  double get cashTotal => _sumByType(AccountType.cash);

  double get totalLiquidBalance => bankTotal + cashTotal;

  double get bankPercentage =>
      totalLiquidBalance > 0 ? (bankTotal / totalLiquidBalance) * 100 : 0;

  double get cashPercentage =>
      totalLiquidBalance > 0 ? (cashTotal / totalLiquidBalance) * 100 : 0;

  double _sumByType(AccountType type) {
    final Currency currency = primaryCurrency;
    double sum = 0;
    for (final Account account in _accounts) {
      if (account.type == type && account.currency == currency) {
        sum += account.balance;
      }
    }
    return sum;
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
