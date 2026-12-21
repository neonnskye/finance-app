import '../../domain/analytics_constants.dart';
import 'analytics_json_keys.dart';

/// Account projection consumed by Analytics screens and report exports.
class AccountModel {
  /// Creates an immutable [AccountModel].
  const AccountModel({
    required this.id,
    required this.name,
    required this.type,
    this.currencyCode,
    this.isPrimary = false,
  });

  /// Parses an [AccountModel] from a JSON map.
  factory AccountModel.fromJson(Map<String, Object?> json) {
    final Object? rawCurrency = json['currency'];
    final Object? rawPrimary = json['isPrimary'];
    return AccountModel(
      id: json[AnalyticsJsonKeys.id]! as String,
      name: json[AnalyticsJsonKeys.name]! as String,
      type: json[AnalyticsJsonKeys.type]! as String,
      currencyCode: rawCurrency is String && rawCurrency.trim().isNotEmpty
          ? rawCurrency.trim().toUpperCase()
          : null,
      isPrimary: rawPrimary is bool && rawPrimary,
    );
  }

  /// Resolves the user's active currency code from [accounts] using the same
  /// primary-account rule as `AccountsViewModel.primaryCurrency`:
  /// primary account (`isPrimary == true`) -> first account -> [fallback].
  static String resolvePrimaryCurrencyCode(
    List<AccountModel> accounts, {
    String fallback = AnalyticsConstants.defaultFallbackCurrencyCode,
  }) {
    for (final AccountModel account in accounts) {
      if (account.isPrimary) {
        final String? code = account.currencyCode?.trim();
        if (code != null && code.isNotEmpty) {
          return code.toUpperCase();
        }
      }
    }
    for (final AccountModel account in accounts) {
      final String? code = account.currencyCode?.trim();
      if (code != null && code.isNotEmpty) {
        return code.toUpperCase();
      }
    }
    return fallback.trim().toUpperCase();
  }

  final String id;
  final String name;
  final String type;

  /// Optional ISO 4217 currency code (for example, `'LKR'`, `'USD'`, `'EUR'`).
  final String? currencyCode;

  /// Whether this account is marked as the user's primary account.
  final bool isPrimary;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is AccountModel &&
            other.id == id &&
            other.name == name &&
            other.type == type &&
            other.currencyCode == currencyCode &&
            other.isPrimary == isPrimary);
  }

  @override
  int get hashCode => Object.hash(id, name, type, currencyCode, isPrimary);
}
