import 'analytics_json_keys.dart';

/// Mirrors mock JSON; rename to match the real Drift tables later.
class AccountModel {
  /// Creates an immutable [AccountModel].
  const AccountModel({
    required this.id,
    required this.name,
    required this.type,
  });

  /// Parses an [AccountModel] from a JSON map.
  factory AccountModel.fromJson(Map<String, Object?> json) {
    return AccountModel(
      id: json[AnalyticsJsonKeys.id]! as String,
      name: json[AnalyticsJsonKeys.name]! as String,
      type: json[AnalyticsJsonKeys.type]! as String,
    );
  }

  final String id;
  final String name;
  final String type;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is AccountModel &&
            other.id == id &&
            other.name == name &&
            other.type == type);
  }

  @override
  int get hashCode => Object.hash(id, name, type);
}
