enum Currency {
  lkr(code: 'LKR', symbol: 'Rs'),
  usd(code: 'USD', symbol: r'$'),
  eur(code: 'EUR', symbol: '€'),
  gbp(code: 'GBP', symbol: '£');

  const Currency({required this.code, required this.symbol});

  final String code;
  final String symbol;
}
