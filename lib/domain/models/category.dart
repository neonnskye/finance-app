import 'package:material_ui/material_ui.dart';

import 'dashboard_transaction.dart';

enum TransactionType { expense, income }

/// Maps a persisted icon identifier to a compile-time constant [IconData]
/// so Flutter's icon font tree-shaker remains effective.
IconData categoryIconFromName(String iconName) {
  return switch (iconName) {
    'shopping_cart' => Icons.shopping_cart_rounded,
    'shopping_bag' => Icons.shopping_bag_rounded,
    'school' => Icons.school_rounded,
    'restaurant' => Icons.restaurant_rounded,
    'payments' => Icons.payments_rounded,
    'directions_transit' => Icons.directions_transit_rounded,
    'medical_services' => Icons.medical_services_rounded,
    'subscriptions' => Icons.subscriptions_rounded,
    'account_balance' => Icons.account_balance_rounded,
    'desktop_windows' => Icons.desktop_windows_rounded,
    'monetization_on' => Icons.monetization_on_rounded,
    'apartment' => Icons.apartment_rounded,
    'bolt' => Icons.bolt_rounded,
    'card_giftcard' => Icons.card_giftcard_rounded,
    'storefront' => Icons.storefront_rounded,
    'savings' => Icons.savings_rounded,
    'replay' => Icons.replay_rounded,
    'swap_horiz' => Icons.swap_horiz_rounded,
    _ => Icons.category_rounded,
  };
}

/// Parses a `#RRGGBB`, `#AARRGGBB`, or `0xAARRGGBB` hex string into a [Color].
Color parseCategoryHexColor(
  String hex, {
  Color fallback = const Color(0xFF64748B),
}) {
  String normalized = hex.trim().toUpperCase();
  if (normalized.startsWith('#')) {
    normalized = normalized.substring(1);
  } else if (normalized.startsWith('0X')) {
    normalized = normalized.substring(2);
  }
  if (normalized.length == 6) {
    normalized = 'FF$normalized';
  }
  final int? value = normalized.length == 8
      ? int.tryParse(normalized, radix: 16)
      : null;
  return value == null ? fallback : Color(value);
}

/// Database-backed transaction category model.
class CategoryItem {
  const CategoryItem({
    required this.id,
    required this.name,
    required this.iconName,
    required this.colorHex,
    required this.type,
    this.subtitle = '',
    this.badgeBackgroundHex,
    this.iconColorHex,
    this.sortOrder = 0,
  });

  final String id;
  final String name;
  final String iconName;
  final String colorHex;
  final TransactionType type;
  final String subtitle;
  final String? badgeBackgroundHex;
  final String? iconColorHex;
  final int sortOrder;

  String get label => name;

  IconData get icon => categoryIconFromName(iconName);

  Color get accentColor => parseCategoryHexColor(colorHex);

  Color get badgeBackground => badgeBackgroundHex != null
      ? parseCategoryHexColor(badgeBackgroundHex!)
      : accentColor.withValues(alpha: 0.18);

  Color get iconColor =>
      iconColorHex != null ? parseCategoryHexColor(iconColorHex!) : accentColor;

  /// Maps this DB-backed category to the closest legacy [TransactionCategory]
  /// enum value for components that still consume the enum.
  TransactionCategory toEnumCategory() {
    return TransactionCategory.values.asNameMap()[id] ??
        TransactionCategory.bills;
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) || (other is CategoryItem && other.id == id);
  }

  @override
  int get hashCode => id.hashCode;
}
