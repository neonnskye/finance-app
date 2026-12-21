import 'analytics_json_keys.dart';

/// Income transaction projection (integer minor units, UTC timestamp).
class IncomeEntry {
  /// Creates an immutable [IncomeEntry].
  ///
  /// [amount] is an integer in cents (`3742` = `37.42`).
  /// [receivedAt] must be UTC.
  const IncomeEntry({
    required this.id,
    required this.accountId,
    required this.method,
    required this.amount,
    required this.receivedAt,
    this.note,
  });

  /// Parses an [IncomeEntry] from a JSON map.
  factory IncomeEntry.fromJson(Map<String, Object?> json) {
    return IncomeEntry(
      id: json[AnalyticsJsonKeys.id]! as String,
      accountId: json[AnalyticsJsonKeys.accountId]! as String,
      method: json[AnalyticsJsonKeys.method]! as String,
      amount: (json[AnalyticsJsonKeys.amount]! as num).toInt(),
      receivedAt: parseAnalyticsUtcDateTime(
        json[AnalyticsJsonKeys.receivedAt]! as String,
      ),
      note: json[AnalyticsJsonKeys.note] as String?,
    );
  }

  final String id;
  final String accountId;
  final String method;

  /// Monetary amount in integer cents.
  final int amount;

  /// UTC timestamp when the income was received.
  final DateTime receivedAt;

  final String? note;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is IncomeEntry &&
            other.id == id &&
            other.accountId == accountId &&
            other.method == method &&
            other.amount == amount &&
            other.receivedAt == receivedAt &&
            other.note == note);
  }

  @override
  int get hashCode =>
      Object.hash(id, accountId, method, amount, receivedAt, note);
}
