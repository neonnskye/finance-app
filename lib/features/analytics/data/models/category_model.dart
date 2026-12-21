import 'analytics_json_keys.dart';

/// Category projection consumed by Analytics calculators, screens, and reports.
class CategoryModel {
  /// Creates an immutable [CategoryModel].
  const CategoryModel({required this.id, required this.name, this.colorHex});

  /// Parses a [CategoryModel] from a JSON map.
  factory CategoryModel.fromJson(Map<String, Object?> json) {
    return CategoryModel(
      id: json[AnalyticsJsonKeys.id]! as String,
      name: json[AnalyticsJsonKeys.name]! as String,
      colorHex: json['color_hex'] as String?,
    );
  }

  final String id;
  final String name;

  /// Optional hex color string (for example, `'#95EE22'`) chosen for this
  /// category in the database.
  final String? colorHex;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is CategoryModel &&
            other.id == id &&
            other.name == name &&
            other.colorHex == colorHex);
  }

  @override
  int get hashCode => Object.hash(id, name, colorHex);
}
