enum Currency {
  lkr(code: 'LKR', symbol: 'Rs'),
  usd(code: 'USD', symbol: r'$'),
  eur(code: 'EUR', symbol: '€'),
  gbp(code: 'GBP', symbol: '£');

  const Currency({required this.code, required this.symbol});

  final String code;
  final String symbol;
}

/// Thrown when a transaction's currency does not match its target account's currency.
class CurrencyMismatchException implements Exception {
  const CurrencyMismatchException({
    required this.accountCurrency,
    required this.transactionCurrency,
  });

  final Currency accountCurrency;
  final Currency transactionCurrency;

  String get message =>
      'Currency mismatch: transaction uses ${transactionCurrency.code}, '
      'but the selected account uses ${accountCurrency.code}.';

  @override
  String toString() => 'CurrencyMismatchException: $message';
}
