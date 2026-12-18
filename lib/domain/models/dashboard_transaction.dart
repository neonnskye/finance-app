import 'package:material_ui/material_ui.dart';

import 'category.dart';
import 'currency.dart';

export 'category.dart';

class DashboardTransaction {
  const DashboardTransaction({
    required this.id,
    required this.merchant,
    required this.timestampLabel,
    required this.amountCents,
    required this.cashbackCents,
    required this.currency,
    required this.category,
    required this.badgeColor,
    required this.badgeLabel,
    this.accountId = '',
    this.type = TransactionType.expense,
    this.highlightCashback = false,
  });

  final String id;
  final String merchant;
  final String timestampLabel;
  final int amountCents;
  final int cashbackCents;
  final Currency currency;
  final TransactionCategory category;
  final Color badgeColor;
  final String badgeLabel;
  final String accountId;
  final TransactionType type;
  final bool highlightCashback;

  double get amount => amountCents / 100.0;

  double get cashbackAmount => cashbackCents / 100.0;
}
