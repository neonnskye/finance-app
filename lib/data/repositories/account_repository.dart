import 'package:material_ui/material_ui.dart';

import '../../domain/models/account.dart';
import '../../domain/models/currency.dart';

class AccountRepository {
  final List<Account> _accounts = [
    const Account(
      id: 'acc_sampath',
      name: 'Sampath Bank',
      color: Color(0xFFF5A623),
      balance: 2400,
      currency: Currency.lkr,
      transactionCount: 1,
      isPrimary: true,
    ),
    const Account(
      id: 'acc_cash',
      name: 'Cash on Hand',
      color: Color(0xFF7D8B99),
      balance: 1860,
      currency: Currency.lkr,
      transactionCount: 1,
    ),
    const Account(
      id: 'acc_commercial',
      name: 'Commercial Bank',
      color: Color(0xFF2AA9B8),
      balance: 8950,
      currency: Currency.lkr,
      transactionCount: 1,
    ),
    const Account(
      id: 'acc_paypal',
      name: 'PayPal',
      color: Color(0xFF60A5FA),
      balance: 1250.5,
      currency: Currency.usd,
      transactionCount: 3,
    ),
  ];

  List<Account> getAccounts() => List.unmodifiable(_accounts);
}
