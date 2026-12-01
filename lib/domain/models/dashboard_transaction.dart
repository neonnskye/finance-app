import 'package:material_ui/material_ui.dart';

import 'currency.dart';

enum TransactionCategory {
  groceries(
    label: 'Groceries',
    icon: Icons.shopping_cart_rounded,
    accentColor: Color(0xFF95EE22),
    badgeBackground: Color(0xFFFEF3C7),
    iconColor: Color(0xFFD97706),
  ),
  shopping(
    label: 'Shopping',
    icon: Icons.shopping_bag_rounded,
    accentColor: Color(0xFF22C55E),
    badgeBackground: Color(0xFFDCFCE7),
    iconColor: Color(0xFF16A34A),
  ),
  education(
    label: 'Education',
    icon: Icons.school_rounded,
    accentColor: Color(0xFFFBBF24),
    badgeBackground: Color(0xFFFEF3C7),
    iconColor: Color(0xFF1E3A5F),
  ),
  dining(
    label: 'Dining',
    icon: Icons.restaurant_rounded,
    accentColor: Color(0xFFE11D48),
    badgeBackground: Color(0xFFBE123C),
    iconColor: Color(0xFFFFFFFF),
  ),
  bills(
    label: 'Bills',
    icon: Icons.payments_rounded,
    accentColor: Color(0xFF2563EB),
    badgeBackground: Color(0xFFDBEAFE),
    iconColor: Color(0xFF1D4ED8),
  ),
  transport(
    label: 'Transport',
    icon: Icons.directions_transit_rounded,
    accentColor: Color(0xFF64748B),
    badgeBackground: Color(0xFFE2E8F0),
    iconColor: Color(0xFF334155),
  );

  const TransactionCategory({
    required this.label,
    required this.icon,
    required this.accentColor,
    required this.badgeBackground,
    required this.iconColor,
  });

  final String label;
  final IconData icon;
  final Color accentColor;
  final Color badgeBackground;
  final Color iconColor;
}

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
  final bool highlightCashback;
}
