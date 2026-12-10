import 'package:intl/intl.dart';

import '../../../domain/models/currency.dart';

class MoneyFormatter {
  const MoneyFormatter._();

  static final NumberFormat _formatter = NumberFormat('#,##0.##', 'en_US');

  static String format(double amount, Currency currency) {
    return '${currency.symbol}${_formatter.format(amount.abs())}';
  }

  static String formatNumber(double amount) {
    final String sign = amount < 0 ? '-' : '';
    return '$sign${_formatter.format(amount.abs())}';
  }

  static String formatWithCode(double amount, Currency currency) {
    final String sign = amount < 0 ? '-' : '';
    return '$sign${currency.code} ${_formatter.format(amount.abs())}';
  }
}
