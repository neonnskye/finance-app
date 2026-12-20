import 'analytics_json_keys.dart';

/// Mirrors mock JSON; rename to match the real Drift tables later.
class GoalModel {
  /// Creates an immutable [GoalModel].
  ///
  /// [targetAmount] is an integer in cents. [deadline] and [createdAt] are UTC.
  const GoalModel({
    required this.id,
    required this.name,
    required this.targetAmount,
    required this.deadline,
    required this.createdAt,
  });

  /// Parses a [GoalModel] from a JSON map.
  factory GoalModel.fromJson(Map<String, Object?> json) {
    return GoalModel(
      id: json[AnalyticsJsonKeys.id]! as String,
      name: json[AnalyticsJsonKeys.name]! as String,
      targetAmount: (json[AnalyticsJsonKeys.targetAmount]! as num).toInt(),
      deadline: parseAnalyticsUtcDateTime(
        json[AnalyticsJsonKeys.deadline]! as String,
      ),
      createdAt: parseAnalyticsUtcDateTime(
        json[AnalyticsJsonKeys.createdAt]! as String,
      ),
    );
  }

  final String id;
  final String name;

  /// Target amount in integer cents.
  final int targetAmount;

  /// UTC deadline timestamp.
  final DateTime deadline;

  /// UTC creation timestamp.
  final DateTime createdAt;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is GoalModel &&
            other.id == id &&
            other.name == name &&
            other.targetAmount == targetAmount &&
            other.deadline == deadline &&
            other.createdAt == createdAt);
  }

  @override
  int get hashCode => Object.hash(id, name, targetAmount, deadline, createdAt);
}
