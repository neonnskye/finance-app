/// Direction of a transaction record consumed by Analytics.
enum AnalyticsTransactionType { income, expense, transfer }

/// Read-only transaction DTO mirroring Paru's agreed `transactions` schema.
///
/// All monetary amounts use integer minor units (for example, cents) and all
/// timestamps are stored as UTC epoch milliseconds.
class AnalyticsTransaction {
  /// Creates an immutable [AnalyticsTransaction].
  const AnalyticsTransaction({
    required this.id,
    required this.accountId,
    required this.type,
    required this.amountMinor,
    required this.currencyCode,
    required this.merchant,
    required this.occurredAtUtcMs,
    this.categoryId,
    this.goalId,
    this.deletedAtUtcMs,
  });

  /// Record UUID.
  final String id;

  /// Linked account UUID.
  final String accountId;

  /// Linked category UUID, or `null` when uncategorized.
  final String? categoryId;

  /// Transaction direction (`income`, `expense`, or `transfer`).
  final AnalyticsTransactionType type;

  /// Positive monetary amount in integer minor units (`100` = `1.00`).
  final int amountMinor;

  /// ISO 4217 currency code (for example, `'LKR'` or `'USD'`).
  final String currencyCode;

  /// Merchant or stream label.
  final String merchant;

  /// UTC epoch milliseconds when the transaction occurred.
  final int occurredAtUtcMs;

  /// Optional linked savings goal UUID.
  final String? goalId;

  /// Soft-delete timestamp in UTC epoch milliseconds, or `null` if active.
  final int? deletedAtUtcMs;

  /// Whether this record is active (not soft-deleted).
  bool get isActive => deletedAtUtcMs == null;
}

/// Read-only category or income stream descriptor consumed by Analytics.
class AnalyticsCategory {
  /// Creates an immutable [AnalyticsCategory].
  const AnalyticsCategory({
    required this.id,
    required this.name,
    required this.type,
    required this.colorValue,
  });

  /// Category UUID.
  final String id;

  /// Display name of the expense category or income stream.
  final String name;

  /// Whether this category classifies income or expenses.
  final AnalyticsTransactionType type;

  /// ARGB32 color value used for dots, highlights, and distribution rows.
  final int colorValue;
}
