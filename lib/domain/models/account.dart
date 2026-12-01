import 'package:material_ui/material_ui.dart';

import 'currency.dart';

class Account {
  const Account({
    required this.id,
    required this.name,
    required this.color,
    required this.balance,
    required this.currency,
    this.transactionCount = 0,
    this.isPrimary = false,
  });

  final String id;
  final String name;
  final Color color;
  final double balance;
  final Currency currency;
  final int transactionCount;
  final bool isPrimary;
}
