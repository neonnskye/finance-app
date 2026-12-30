import '../database/app_database.dart';

/// Domain representation of a user-learned merchant-to-category rule.
class MerchantCategoryRuleItem {
  /// Creates an immutable [MerchantCategoryRuleItem].
  const MerchantCategoryRuleItem({
    required this.merchantKey,
    required this.categoryName,
    required this.updatedAt,
  });

  /// Normalized merchant keyword/key.
  final String merchantKey;

  /// Canonical expense category name (e.g. `'Groceries'`).
  final String categoryName;

  /// Last update timestamp.
  final DateTime updatedAt;
}

/// Persistence contract for user-learned merchant-to-category rules (Tier 1)
/// and Smart Categorization preferences.
abstract interface class MerchantCategoryRuleRepository {
  /// Returns the saved category name for [merchantOrDescription], or `null`
  /// if no rule exists.
  Future<String?> findCategoryForMerchant(String merchantOrDescription);

  /// Returns all saved merchant rules ordered by most recently updated first.
  Future<List<MerchantCategoryRuleItem>> getAllRules();

  /// Returns the total number of saved merchant rules.
  Future<int> getRuleCount();

  /// Saves or updates a user-assigned [categoryName] for
  /// [merchantOrDescription].
  Future<void> saveRule({
    required String merchantOrDescription,
    required String categoryName,
  });

  /// Deletes the rule matching [merchantKey].
  Future<void> deleteRule(String merchantKey);

  /// Returns whether OpenRouter LLM fallback (Tier 3) is enabled.
  Future<bool> getAiCategorizationEnabled();

  /// Persists whether OpenRouter LLM fallback (Tier 3) is enabled.
  Future<void> setAiCategorizationEnabled(bool enabled);

  /// Normalizes a merchant name or SMS description into a stable lookup key.
  static String normalizeMerchantKey(String raw) {
    final String lower = raw.trim().toLowerCase();
    if (lower.isEmpty) {
      return '';
    }
    return lower
        .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }
}

/// Drift/SQLite implementation of [MerchantCategoryRuleRepository].
class DriftMerchantCategoryRuleRepository
    implements MerchantCategoryRuleRepository {
  /// Creates a [DriftMerchantCategoryRuleRepository].
  DriftMerchantCategoryRuleRepository({required this.database});

  static const String _aiEnabledPrefKey = 'smart_categorization_ai_enabled';

  final AppDatabase database;

  @override
  Future<String?> findCategoryForMerchant(String merchantOrDescription) async {
    final String key = MerchantCategoryRuleRepository.normalizeMerchantKey(
      merchantOrDescription,
    );
    if (key.isEmpty) {
      return null;
    }

    final MerchantCategoryRuleEntry? exact =
        await (database.select(database.merchantCategoryRules)..where(
              (MerchantCategoryRules tbl) => tbl.merchantKey.equals(key),
            ))
            .getSingleOrNull();
    if (exact != null) {
      return exact.categoryName;
    }

    // Also check if any saved rule key is contained in the normalized text
    // (or vice versa) so slight variations like "KEELLS SUPER COLOMBO" match
    // a learned "keells super" rule.
    final List<MerchantCategoryRuleEntry> allRules = await database
        .select(database.merchantCategoryRules)
        .get();
    MerchantCategoryRuleEntry? bestMatch;
    int bestLength = 0;
    for (final MerchantCategoryRuleEntry rule in allRules) {
      final String ruleKey = rule.merchantKey;
      if (ruleKey.length < 3) {
        continue;
      }
      if ((key.contains(ruleKey) || ruleKey.contains(key)) &&
          ruleKey.length > bestLength) {
        bestMatch = rule;
        bestLength = ruleKey.length;
      }
    }
    return bestMatch?.categoryName;
  }

  @override
  Future<List<MerchantCategoryRuleItem>> getAllRules() async {
    final List<MerchantCategoryRuleEntry> rows = await database
        .select(database.merchantCategoryRules)
        .get();
    rows.sort(
      (MerchantCategoryRuleEntry a, MerchantCategoryRuleEntry b) =>
          b.updatedAt.compareTo(a.updatedAt),
    );
    return rows
        .map(
          (MerchantCategoryRuleEntry row) => MerchantCategoryRuleItem(
            merchantKey: row.merchantKey,
            categoryName: row.categoryName,
            updatedAt: DateTime.fromMillisecondsSinceEpoch(row.updatedAt),
          ),
        )
        .toList(growable: false);
  }

  @override
  Future<int> getRuleCount() async {
    final List<MerchantCategoryRuleEntry> rows = await database
        .select(database.merchantCategoryRules)
        .get();
    return rows.length;
  }

  @override
  Future<void> saveRule({
    required String merchantOrDescription,
    required String categoryName,
  }) async {
    final String key = MerchantCategoryRuleRepository.normalizeMerchantKey(
      merchantOrDescription,
    );
    final String trimmedCategory = categoryName.trim();
    if (key.isEmpty || trimmedCategory.isEmpty) {
      return;
    }

    await database
        .into(database.merchantCategoryRules)
        .insertOnConflictUpdate(
          MerchantCategoryRulesCompanion.insert(
            merchantKey: key,
            categoryName: trimmedCategory,
            updatedAt: DateTime.now().millisecondsSinceEpoch,
          ),
        );
  }

  @override
  Future<void> deleteRule(String merchantKey) async {
    final String key = MerchantCategoryRuleRepository.normalizeMerchantKey(
      merchantKey,
    );
    if (key.isEmpty) {
      return;
    }
    await (database.delete(
      database.merchantCategoryRules,
    )..where((MerchantCategoryRules tbl) => tbl.merchantKey.equals(key))).go();
  }

  @override
  Future<bool> getAiCategorizationEnabled() async {
    final AppPreferenceEntry? row =
        await (database.select(database.appPreferences)..where(
              (AppPreferences tbl) => tbl.prefKey.equals(_aiEnabledPrefKey),
            ))
            .getSingleOrNull();
    if (row == null) {
      return true;
    }
    return row.prefValue.trim().toLowerCase() != 'false';
  }

  @override
  Future<void> setAiCategorizationEnabled(bool enabled) async {
    await database
        .into(database.appPreferences)
        .insertOnConflictUpdate(
          AppPreferencesCompanion.insert(
            prefKey: _aiEnabledPrefKey,
            prefValue: enabled ? 'true' : 'false',
          ),
        );
  }
}
