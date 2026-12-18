import 'package:material_ui/material_ui.dart';

import 'category.dart';
import 'currency.dart';

export 'category.dart';

class DashboardTransaction {
  const DashboardTransaction({
    required this.id,
    required this.merchant,
    required this.timestampLabel,
    required this.amount,
    required this.cashbackAmount,
    required this.currency,
    required this.category,
    required this.badgeColor,
    required this.badgeLabel,
    this.type = TransactionType.expense,
    this.highlightCashback = false,
  });

  final String id;
  final String merchant;
  final String timestampLabel;
  final double amount;
  final double cashbackAmount;
  final Currency currency;
  final TransactionCategory category;
  final Color badgeColor;
  final String badgeLabel;
  final TransactionType type;
  final bool highlightCashback;
}
