import 'analytics_json_keys.dart';

/// Mirrors mock JSON; rename to match the real Drift tables later.
class CategoryModel {
  /// Creates an immutable [CategoryModel].
  const CategoryModel({required this.id, required this.name});

  /// Parses a [CategoryModel] from a JSON map.
  factory CategoryModel.fromJson(Map<String, Object?> json) {
    return CategoryModel(
      id: json[AnalyticsJsonKeys.id]! as String,
      name: json[AnalyticsJsonKeys.name]! as String,
    );
  }

  final String id;
  final String name;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is CategoryModel && other.id == id && other.name == name);
  }

  @override
  int get hashCode => Object.hash(id, name);
}
