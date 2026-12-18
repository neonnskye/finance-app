import 'package:material_ui/material_ui.dart';

import 'currency.dart';

enum AccountType { bank, cash }

class Account {
  const Account({
    required this.id,
    required this.name,
    required this.color,
    required this.balanceCents,
    required this.currency,
    this.type = AccountType.bank,
    this.subtitle,
    this.transactionCount = 0,
    this.isPrimary = false,
  });

  final String id;
  final String name;
  final Color color;
  final int balanceCents;
  final Currency currency;
  final AccountType type;
  final String? subtitle;
  final int transactionCount;
  final bool isPrimary;

  double get balance => balanceCents / 100.0;

  Account copyWith({
    String? id,
    String? name,
    Color? color,
    int? balanceCents,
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
      balanceCents: balanceCents ?? this.balanceCents,
      currency: currency ?? this.currency,
      type: type ?? this.type,
      subtitle: subtitle ?? this.subtitle,
      transactionCount: transactionCount ?? this.transactionCount,
      isPrimary: isPrimary ?? this.isPrimary,
    );
  }
}
