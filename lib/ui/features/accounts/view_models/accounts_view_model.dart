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
    int? balanceMinor,
    double? balance,
    required Currency currency,
    required AccountType type,
    required Color color,
    String? subtitle,
    bool isPrimary = false,
  }) async {
    final int resolvedMinor =
        balanceMinor ??
        currency.minorUnitsFromLegacyDouble(
          balance ??
              (throw ArgumentError(
                'Either balanceMinor or balance must be provided',
              )),
        );
    final String trimmedSubtitle = subtitle?.trim() ?? '';
    final Account account = Account(
      id: 'acc_${DateTime.now().microsecondsSinceEpoch}',
      name: name.trim(),
      subtitle: trimmedSubtitle.isEmpty ? null : trimmedSubtitle,
      color: color,
      balanceMinor: resolvedMinor,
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
    int? balanceMinor,
    double? balance,
    required Currency currency,
    required AccountType type,
    required Color color,
    String? subtitle,
    bool isPrimary = false,
  }) async {
    final int resolvedMinor =
        balanceMinor ??
        currency.minorUnitsFromLegacyDouble(
          balance ??
              (throw ArgumentError(
                'Either balanceMinor or balance must be provided',
              )),
        );
    final String trimmedSubtitle = subtitle?.trim() ?? '';
    final Account updated = Account(
      id: existing.id,
      name: name.trim(),
      subtitle: trimmedSubtitle.isEmpty ? null : trimmedSubtitle,
      color: color,
      balanceMinor: resolvedMinor,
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

  /// Sum of primary-currency bank account balances in integer minor units.
  int get bankTotalMinor => _sumByTypeMinor(AccountType.bank);

  /// Sum of primary-currency cash wallet balances in integer minor units.
  int get cashTotalMinor => _sumByTypeMinor(AccountType.cash);

  /// Total primary-currency liquid balance in integer minor units.
  int get totalLiquidBalanceMinor => bankTotalMinor + cashTotalMinor;

  double get bankTotal => primaryCurrency.toMajorDouble(bankTotalMinor);

  double get cashTotal => primaryCurrency.toMajorDouble(cashTotalMinor);

  double get totalLiquidBalance =>
      primaryCurrency.toMajorDouble(totalLiquidBalanceMinor);

  double get bankPercentage => totalLiquidBalanceMinor > 0
      ? (bankTotalMinor / totalLiquidBalanceMinor) * 100
      : 0;

  double get cashPercentage => totalLiquidBalanceMinor > 0
      ? (cashTotalMinor / totalLiquidBalanceMinor) * 100
      : 0;

  static const double _usdToLkrRate = 300.0;

  int _sumByTypeMinor(AccountType type) {
    final Currency targetCurrency = primaryCurrency;
    int sum = 0;
    for (final Account account in _accounts) {
      if (account.type != type) {
        continue;
      }
      if (account.currency == targetCurrency) {
        sum += account.balanceMinor;
      } else if (account.currency == Currency.usd &&
          targetCurrency == Currency.lkr) {
        final double majorUsd = Currency.usd.toMajorDouble(
          account.balanceMinor,
        );
        sum += (majorUsd * _usdToLkrRate * 100).round();
      } else if (account.currency == Currency.lkr &&
          targetCurrency == Currency.usd) {
        final double majorLkr = Currency.lkr.toMajorDouble(
          account.balanceMinor,
        );
        sum += ((majorLkr / _usdToLkrRate) * 100).round();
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
