import 'package:material_ui/material_ui.dart';

import 'currency.dart';

enum TransactionType { expense, income }

enum TransactionCategory {
  groceries(
    label: 'Groceries',
    subtitle: 'Expense',
    type: TransactionType.expense,
    icon: Icons.shopping_cart_rounded,
    accentColor: Color(0xFF95EE22),
    badgeBackground: Color(0xFFFEF3C7),
    iconColor: Color(0xFFD97706),
  ),
  shopping(
    label: 'Shopping',
    subtitle: 'Expense',
    type: TransactionType.expense,
    icon: Icons.shopping_bag_rounded,
    accentColor: Color(0xFF22C55E),
    badgeBackground: Color(0xFFDCFCE7),
    iconColor: Color(0xFF16A34A),
  ),
  education(
    label: 'Education',
    subtitle: 'Expense',
    type: TransactionType.expense,
    icon: Icons.school_rounded,
    accentColor: Color(0xFFFBBF24),
    badgeBackground: Color(0xFFFEF3C7),
    iconColor: Color(0xFF1E3A5F),
  ),
  dining(
    label: 'Dining',
    subtitle: 'Expense',
    type: TransactionType.expense,
    icon: Icons.restaurant_rounded,
    accentColor: Color(0xFFE11D48),
    badgeBackground: Color(0xFFBE123C),
    iconColor: Color(0xFFFFFFFF),
  ),
  bills(
    label: 'Bills',
    subtitle: 'Expense',
    type: TransactionType.expense,
    icon: Icons.payments_rounded,
    accentColor: Color(0xFF2563EB),
    badgeBackground: Color(0xFFDBEAFE),
    iconColor: Color(0xFF1D4ED8),
  ),
  transport(
    label: 'Transport',
    subtitle: 'Expense',
    type: TransactionType.expense,
    icon: Icons.directions_transit_rounded,
    accentColor: Color(0xFF64748B),
    badgeBackground: Color(0xFFE2E8F0),
    iconColor: Color(0xFF334155),
  ),
  salary(
    label: 'Salary',
    subtitle: 'Monthly Pay',
    type: TransactionType.income,
    icon: Icons.payments_rounded,
    accentColor: Color(0xFF38BDF8),
    badgeBackground: Color(0xFFDCFCE7),
    iconColor: Color(0xFF16A34A),
  ),
  freelance(
    label: 'Freelance',
    subtitle: 'Consulting',
    type: TransactionType.income,
    icon: Icons.desktop_windows_rounded,
    accentColor: Color(0xFF38BDF8),
    badgeBackground: Color(0xFFE0F2FE),
    iconColor: Color(0xFF0284C7),
  ),
  dividends(
    label: 'Dividends',
    subtitle: 'Stocks / Units',
    type: TransactionType.income,
    icon: Icons.monetization_on_rounded,
    accentColor: Color(0xFF38BDF8),
    badgeBackground: Color(0xFFFEF3C7),
    iconColor: Color(0xFFD97706),
  ),
  rental(
    label: 'Rental',
    subtitle: 'Tenant Rent',
    type: TransactionType.income,
    icon: Icons.apartment_rounded,
    accentColor: Color(0xFF38BDF8),
    badgeBackground: Color(0xFFE2E8F0),
    iconColor: Color(0xFF334155),
  ),
  rewards(
    label: 'Rewards',
    subtitle: 'Cashback',
    type: TransactionType.income,
    icon: Icons.bolt_rounded,
    accentColor: Color(0xFF38BDF8),
    badgeBackground: Color(0xFFDBEAFE),
    iconColor: Color(0xFF1D4ED8),
  ),
  transfers(
    label: 'Transfers',
    subtitle: 'Gifts & Misc',
    type: TransactionType.income,
    icon: Icons.swap_horiz_rounded,
    accentColor: Color(0xFF38BDF8),
    badgeBackground: Color(0xFFDCFCE7),
    iconColor: Color(0xFF15803D),
  );

  const TransactionCategory({
    required this.label,
    required this.subtitle,
    required this.type,
    required this.icon,
    required this.accentColor,
    required this.badgeBackground,
    required this.iconColor,
  });

  final String label;
  final String subtitle;
  final TransactionType type;
  final IconData icon;
  final Color accentColor;
  final Color badgeBackground;
  final Color iconColor;

  static List<TransactionCategory> get expenseCategories => values
      .where((TransactionCategory c) => c.type == TransactionType.expense)
      .toList(growable: false);

  static List<TransactionCategory> get incomeCategories => values
      .where((TransactionCategory c) => c.type == TransactionType.income)
      .toList(growable: false);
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