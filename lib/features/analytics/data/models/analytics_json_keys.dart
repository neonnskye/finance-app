/// Canonical JSON field keys shared by Analytics data models and fixtures.
///
/// Central JSON field keys for all Analytics backend models so any future
/// schema rename happens in one place.
abstract final class AnalyticsJsonKeys {
  // Common
  static const String id = 'id';
  static const String name = 'name';
  static const String accountId = 'account_id';
  static const String amount = 'amount';
  static const String note = 'note';

  // IncomeEntry
  static const String method = 'method';
  static const String receivedAt = 'received_at';

  // ExpenseEntry
  static const String categoryId = 'category_id';
  static const String goalId = 'goal_id';
  static const String merchant = 'merchant';
  static const String spentAt = 'spent_at';

  // AccountModel
  static const String type = 'type';

  // GoalModel
  static const String targetAmount = 'target_amount';
  static const String deadline = 'deadline';
  static const String createdAt = 'created_at';
}

/// Parses an ISO-8601 timestamp string and guarantees a UTC [DateTime].
DateTime parseAnalyticsUtcDateTime(String raw) {
  return DateTime.parse(raw).toUtc();
}
