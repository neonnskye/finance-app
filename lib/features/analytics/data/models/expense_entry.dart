import 'analytics_json_keys.dart';

/// Expense transaction projection (integer minor units, UTC timestamp).
class ExpenseEntry {
  /// Creates an immutable [ExpenseEntry].
  ///
  /// [amount] is an integer in cents (`3742` = `37.42`).
  /// [spentAt] must be UTC.
  const ExpenseEntry({
    required this.id,
    required this.accountId,
    required this.categoryId,
    required this.merchant,
    required this.amount,
    required this.spentAt,
    this.goalId,
    this.note,
  });

  /// Parses an [ExpenseEntry] from a JSON map.
  factory ExpenseEntry.fromJson(Map<String, Object?> json) {
    return ExpenseEntry(
      id: json[AnalyticsJsonKeys.id]! as String,
      accountId: json[AnalyticsJsonKeys.accountId]! as String,
      categoryId: json[AnalyticsJsonKeys.categoryId]! as String,
      goalId: json[AnalyticsJsonKeys.goalId] as String?,
      merchant: json[AnalyticsJsonKeys.merchant]! as String,
      amount: (json[AnalyticsJsonKeys.amount]! as num).toInt(),
      spentAt: parseAnalyticsUtcDateTime(
        json[AnalyticsJsonKeys.spentAt]! as String,
      ),
      note: json[AnalyticsJsonKeys.note] as String?,
    );
  }

  final String id;
  final String accountId;
  final String categoryId;
  final String? goalId;
  final String merchant;

  /// Monetary amount in integer cents.
  final int amount;

  /// UTC timestamp when the expense or goal contribution occurred.
  final DateTime spentAt;

  final String? note;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is ExpenseEntry &&
            other.id == id &&
            other.accountId == accountId &&
            other.categoryId == categoryId &&
            other.goalId == goalId &&
            other.merchant == merchant &&
            other.amount == amount &&
            other.spentAt == spentAt &&
            other.note == note);
  }

  @override
  int get hashCode => Object.hash(
    id,
    accountId,
    categoryId,
    goalId,
    merchant,
    amount,
    spentAt,
    note,
  );
}
