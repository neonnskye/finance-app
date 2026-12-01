import 'package:material_ui/material_ui.dart';

import 'currency.dart';

enum AccountType { bank, cash }

class Account {
  const Account({
    required this.id,
    required this.name,
    required this.color,
    required this.balance,
    required this.currency,
    this.type = AccountType.bank,
    this.subtitle,
    this.transactionCount = 0,
    this.isPrimary = false,
  });

  final String id;
  final String name;
  final Color color;
  final double balance;
  final Currency currency;
  final AccountType type;
  final String? subtitle;
  final int transactionCount;
  final bool isPrimary;

  Account copyWith({
    String? id,
    String? name,
    Color? color,
    double? balance,
    Currency? currency,
    AccountType? type,
    String? subtitle,
    int? transactionCount,
    bool? isPrimary,
  }) {
    return Account(
      id: id ?? this.id,
      name: name ?? this.name,
      color: color ?? this.color,
      balance: balance ?? this.balance,
      currency: currency ?? this.currency,
      type: type ?? this.type,
      subtitle: subtitle ?? this.subtitle,
      transactionCount: transactionCount ?? this.transactionCount,
      isPrimary: isPrimary ?? this.isPrimary,
    );
  }
}
