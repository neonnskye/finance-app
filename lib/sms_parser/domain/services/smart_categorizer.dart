import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

import '../../../data/repositories/merchant_category_rule_repository.dart';
import '../../../domain/models/dashboard_transaction.dart';

/// 3-tier smart SMS categorization service:
///
/// 1. **Tier 1 — User Rules:** Checks Drift for a previously learned or
///    overridden merchant → category mapping.
/// 2. **Tier 2 — Local Merchant JSON:** Case-insensitive keyword matching
///    against `assets/merchants_lk.json`.
/// 3. **Tier 3 — OpenRouter LLM Fallback:** Calls OpenRouter
///    (`deepseek/deepseek-v4.1-flash-1017`) if configured, otherwise falls back
///    gracefully to `'Other'`.
class SmartCategorizer {
  /// Creates a [SmartCategorizer].
  SmartCategorizer({
    this.ruleRepository,
    Map<String, List<String>>? merchantMapOverride,
    String? openRouterApiKey,
    AssetBundle? assetBundle,
  }) : _cachedMerchantMap = merchantMapOverride,
       _openRouterApiKey = (openRouterApiKey ?? _envOpenRouterApiKey).trim(),
       _assetBundle = assetBundle ?? rootBundle;

  static const String _envOpenRouterApiKey = String.fromEnvironment(
    'OPENROUTER_API_KEY',
  );
  static const String _openRouterEndpoint =
      'https://openrouter.ai/api/v1/chat/completions';
  static const String _openRouterModel = 'deepseek/deepseek-v4.1-flash-1017';
  static const String _assetPath = 'assets/merchants_lk.json';

  /// Canonical 10 expense category names matching `default_categories.dart`.
  static const List<String> expenseCategoryNames = [
    'Groceries',
    'Dining',
    'Transport',
    'Bills',
    'Shopping',
    'Education',
    'Health',
    'Subscriptions',
    'Finance',
    'Other',
  ];

  final MerchantCategoryRuleRepository? ruleRepository;
  final String _openRouterApiKey;
  final AssetBundle _assetBundle;
  Map<String, List<String>>? _cachedMerchantMap;

  /// Whether an OpenRouter API key was configured via `--dart-define`.
  bool get isOpenRouterConfigured => _openRouterApiKey.isNotEmpty;

  /// Returns whether OpenRouter LLM fallback (Tier 3) is currently enabled.
  Future<bool> isAiCategorizationEnabled() async {
    final MerchantCategoryRuleRepository? repo = ruleRepository;
    if (repo == null) {
      return true;
    }
    return repo.getAiCategorizationEnabled();
  }

  /// Persists whether OpenRouter LLM fallback (Tier 3) is enabled.
  Future<void> setAiCategorizationEnabled(bool enabled) async {
    final MerchantCategoryRuleRepository? repo = ruleRepository;
    if (repo == null) {
      return;
    }
    await repo.setAiCategorizationEnabled(enabled);
  }

  /// Returns the total number of built-in merchant keywords in `assets/merchants_lk.json`.
  Future<int> getLocalKeywordCount() async {
    final Map<String, List<String>> map = await _loadMerchantMap();
    int total = 0;
    for (final List<String> keywords in map.values) {
      total += keywords.length;
    }
    return total;
  }

  /// Categorizes a transaction from [merchantOrDescription] and optional
  /// [rawSms] using the 3-tier priority chain, returning one of
  /// [expenseCategoryNames].
  Future<String> categorize({
    required String merchantOrDescription,
    String? rawSms,
  }) async {
    final String trimmedMerchant = merchantOrDescription.trim();
    final String trimmedRaw = rawSms?.trim() ?? '';

    // Tier 1: User Rules in Drift
    final MerchantCategoryRuleRepository? repo = ruleRepository;
    if (repo != null && trimmedMerchant.isNotEmpty) {
      final String? learned = await repo.findCategoryForMerchant(
        trimmedMerchant,
      );
      final String? normalized = normalizeCategoryName(learned);
      if (normalized != null) {
        return normalized;
      }
    }

    // Tier 2: Local Sri Lankan Merchant JSON
    final Map<String, List<String>> merchantMap = await _loadMerchantMap();
    final String? merchantMatch = _matchFromMap(trimmedMerchant, merchantMap);
    if (merchantMatch != null) {
      return merchantMatch;
    }
    if (trimmedRaw.isNotEmpty) {
      final String? rawMatch = _matchFromMap(trimmedRaw, merchantMap);
      if (rawMatch != null) {
        return rawMatch;
      }
    }

    // Tier 3: OpenRouter LLM Fallback
    if (_openRouterApiKey.isNotEmpty && await isAiCategorizationEnabled()) {
      final String? llmCategory = await _categorizeWithOpenRouter(
        merchantOrDescription: trimmedMerchant,
        rawSms: trimmedRaw,
      );
      if (llmCategory != null) {
        return llmCategory;
      }
    }

    return 'Other';
  }

  /// Persists a user-assigned or corrected category for [merchantOrDescription]
  /// so future transactions from the same merchant hit Tier 1 immediately.
  Future<void> learnUserRule({
    required String merchantOrDescription,
    required String categoryName,
  }) async {
    final MerchantCategoryRuleRepository? repo = ruleRepository;
    final String? normalized = normalizeCategoryName(categoryName);
    if (repo == null ||
        normalized == null ||
        merchantOrDescription.trim().isEmpty) {
      return;
    }
    await repo.saveRule(
      merchantOrDescription: merchantOrDescription,
      categoryName: normalized,
    );
  }

  /// Normalizes [raw] into one of [expenseCategoryNames], or returns `null`.
  static String? normalizeCategoryName(String? raw) {
    if (raw == null) {
      return null;
    }
    final String cleaned = raw.trim().toLowerCase();
    if (cleaned.isEmpty) {
      return null;
    }
    for (final String category in expenseCategoryNames) {
      if (category.toLowerCase() == cleaned) {
        return category;
      }
    }
    return null;
  }

  /// Maps a canonical category name (e.g. `'Groceries'`) to its Drift
  /// `CategoryEntries.id` (e.g. `'groceries'`).
  static String categoryIdForName(String? name) {
    final String normalized = normalizeCategoryName(name) ?? 'Other';
    return normalized.toLowerCase();
  }

  /// Maps a canonical category name to the closest legacy [TransactionCategory]
  /// enum value for components that still require the enum.
  static TransactionCategory legacyCategoryForName(String? name) {
    final String id = categoryIdForName(name);
    return TransactionCategory.values.asNameMap()[id] ??
        TransactionCategory.bills;
  }

  Future<Map<String, List<String>>> _loadMerchantMap() async {
    final Map<String, List<String>>? existing = _cachedMerchantMap;
    if (existing != null) {
      return existing;
    }
    try {
      final String rawJson = await _assetBundle.loadString(_assetPath);
      final Object? decoded = jsonDecode(rawJson);
      if (decoded is! Map<String, dynamic>) {
        _cachedMerchantMap = const {};
        return const {};
      }
      final Map<String, List<String>> parsed = {};
      for (final MapEntry<String, dynamic> entry in decoded.entries) {
        final String? category = normalizeCategoryName(entry.key);
        if (category == null || entry.value is! List<dynamic>) {
          continue;
        }
        final List<String> keywords = (entry.value as List<dynamic>)
            .whereType<String>()
            .map((String kw) => kw.trim().toLowerCase())
            .where((String kw) => kw.isNotEmpty)
            .toList(growable: false);
        parsed[category] = keywords;
      }
      _cachedMerchantMap = parsed;
      return parsed;
    } catch (_) {
      _cachedMerchantMap = const {};
      return const {};
    }
  }

  String? _matchFromMap(String text, Map<String, List<String>> merchantMap) {
    final String lower = text.trim().toLowerCase();
    if (lower.isEmpty) {
      return null;
    }
    for (final String category in expenseCategoryNames) {
      final List<String>? keywords = merchantMap[category];
      if (keywords == null || keywords.isEmpty) {
        continue;
      }
      for (final String keyword in keywords) {
        if (_containsKeyword(lower, keyword)) {
          return category;
        }
      }
    }
    return null;
  }

  static bool _containsKeyword(String lowerText, String lowerKeyword) {
    final RegExp boundaryPattern = RegExp(
      '(?<![a-z0-9])${RegExp.escape(lowerKeyword)}(?![a-z0-9])',
    );
    return boundaryPattern.hasMatch(lowerText);
  }

  Future<String?> _categorizeWithOpenRouter({
    required String merchantOrDescription,
    required String rawSms,
  }) async {
    final HttpClient client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 5);
    try {
      final HttpClientRequest request = await client
          .postUrl(Uri.parse(_openRouterEndpoint))
          .timeout(const Duration(seconds: 8));
      request.headers.contentType = ContentType.json;
      request.headers.set(
        HttpHeaders.authorizationHeader,
        'Bearer $_openRouterApiKey',
      );
      request.headers.set('X-Title', 'Dhare Finance');

      final String prompt =
          'Classify this Sri Lankan bank SMS transaction into ONLY ONE of '
          'these exact categories: ${expenseCategoryNames.join(', ')}.\n'
          'Reply with ONLY the single category name and nothing else.\n'
          'Merchant/Description: $merchantOrDescription\n'
          'SMS: $rawSms';

      final Map<String, Object> payload = {
        'model': _openRouterModel,
        'temperature': 0,
        'max_tokens': 16,
        'messages': [
          {
            'role': 'system',
            'content':
                'You categorize financial transactions. Respond with only one '
                'exact category name from the allowed list.',
          },
          {'role': 'user', 'content': prompt},
        ],
      };

      request.write(jsonEncode(payload));
      final HttpClientResponse response = await request.close().timeout(
        const Duration(seconds: 8),
      );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return null;
      }
      final String body = await response.transform(utf8.decoder).join();
      final Object? decoded = jsonDecode(body);
      if (decoded is! Map<String, dynamic>) {
        return null;
      }
      final Object? choices = decoded['choices'];
      if (choices is! List<dynamic> || choices.isEmpty) {
        return null;
      }
      final Object? firstChoice = choices.first;
      if (firstChoice is! Map<String, dynamic>) {
        return null;
      }
      final Object? message = firstChoice['message'];
      if (message is! Map<String, dynamic>) {
        return null;
      }
      final Object? content = message['content'];
      if (content is! String) {
        return null;
      }
      return normalizeCategoryName(content);
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }
}
