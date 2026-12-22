import 'package:material_ui/material_ui.dart';

import '../../../../domain/models/account.dart';

/// Account-type categories exposed in the SMS Target Account dropdown.
enum SyncTargetAccountType {
  savings(label: 'Savings Account', defaultSubtitle: 'Savings'),
  current(label: 'Current Account', defaultSubtitle: 'Current');

  const SyncTargetAccountType({
    required this.label,
    required this.defaultSubtitle,
  });

  /// User-facing label shown in the Target Account dropdown.
  final String label;

  /// Default subtitle pre-filled when creating a new account of this type.
  final String defaultSubtitle;
}

/// Selectable bank options supported in the SMS Sync bank setup UI.
///
/// Display labels are kept separate from internal [id] keys so existing
/// persisted mappings (such as `bankOfCeylon`) remain compatible without altering
/// SMS parser rules or database schemas.
class SupportedSyncBank {
  /// Creates a [SupportedSyncBank].
  const SupportedSyncBank({
    required this.id,
    required this.displayName,
    this.badgeColor = const Color(0xFF475569),
    this.matchPhrases = const [],
    this.matchTokens = const [],
  });

  /// Stable internal identifier persisted in `SmsAccountMapping.bankFormat`.
  final String id;

  /// Human-readable bank label shown in setup dropdowns and mapping rows.
  final String displayName;

  /// Default accent color used for bank badges and monitored-bank accounts.
  final Color badgeColor;

  /// Lowercase multi-word phrases used to match user [Account] names/subtitles.
  final List<String> matchPhrases;

  /// Lowercase whole-word tokens used to match acronyms cleanly.
  final List<String> matchTokens;

  /// Canonical seven bank choices exposed in Bank Account setup.
  static const List<SupportedSyncBank> selectableBanks = [
    SupportedSyncBank(
      id: 'bankOfCeylon',
      displayName: 'Bank of Ceylon (BOC)',
      badgeColor: Color(0xFFD97706),
      matchPhrases: ['bank of ceylon'],
      matchTokens: ['boc'],
    ),
    SupportedSyncBank(
      id: 'commercialBankOfCeylon',
      displayName: 'Commercial Bank of Ceylon (COMB)',
      badgeColor: Color(0xFF2563EB),
      matchPhrases: ['commercial bank'],
      matchTokens: ['comb'],
    ),
    SupportedSyncBank(
      id: 'hattonNationalBank',
      displayName: 'Hatton National Bank (HNB)',
      badgeColor: Color(0xFF0EA5E9),
      matchPhrases: ['hatton national'],
      matchTokens: ['hnb'],
    ),
    SupportedSyncBank(
      id: 'peoplesBank',
      displayName: "People's Bank (PB)",
      badgeColor: Color(0xFFE11D48),
      matchPhrases: ["people's bank", 'peoples bank'],
      matchTokens: ['pb'],
    ),
    SupportedSyncBank(
      id: 'sampathBank',
      displayName: 'Sampath Bank (SAMP)',
      badgeColor: Color(0xFFD97706),
      matchPhrases: ['sampath'],
      matchTokens: ['samp'],
    ),
    SupportedSyncBank(
      id: 'seylanBank',
      displayName: 'Seylan Bank',
      badgeColor: Color(0xFF7C3AED),
      matchPhrases: ['seylan'],
    ),
    SupportedSyncBank(
      id: 'panAsiaBank',
      displayName: 'Pan Asia Banking Corporation (PABC)',
      badgeColor: Color(0xFF10B981),
      matchPhrases: ['pan asia'],
      matchTokens: ['pabc'],
    ),
  ];

  /// Returns the default accent color for [bankFormatId].
  static Color badgeColorForId(String bankFormatId) {
    return tryById(bankFormatId)?.badgeColor ?? const Color(0xFF475569);
  }

  /// Returns the [SupportedSyncBank] matching [id], or `null` if absent.
  static SupportedSyncBank? tryById(String id) {
    final String trimmed = id.trim();
    for (final SupportedSyncBank bank in selectableBanks) {
      if (bank.id == trimmed) {
        return bank;
      }
    }
    return null;
  }

  /// Resolves a display label for [bankFormatId], falling back to
  /// [legacyResolver] and then the raw identifier.
  static String displayNameForId(
    String bankFormatId, {
    String? Function(String id)? legacyResolver,
  }) {
    final SupportedSyncBank? bank = tryById(bankFormatId);
    if (bank != null) {
      return bank.displayName;
    }
    final String? legacyName = legacyResolver?.call(bankFormatId);
    if (legacyName != null && legacyName.isNotEmpty) {
      return legacyName;
    }
    return bankFormatId;
  }

  /// Returns whether [account] matches this bank's name/acronym aliases.
  bool matchesAccount(Account account) {
    final String lowerName = account.name.trim().toLowerCase();
    final String lowerSubtitle = account.subtitle?.trim().toLowerCase() ?? '';
    final String combined = '$lowerName $lowerSubtitle';
    for (final String phrase in matchPhrases) {
      if (combined.contains(phrase)) {
        return true;
      }
    }
    if (matchTokens.isNotEmpty) {
      final Set<String> tokens = combined
          .split(RegExp(r'[^a-z0-9]+'))
          .where((String t) => t.isNotEmpty)
          .toSet();
      for (final String token in matchTokens) {
        if (tokens.contains(token)) {
          return true;
        }
      }
    }
    return false;
  }

  /// Filters out physical cash wallets while keeping legitimate bank accounts
  /// (including misclassified `AccountType.cash` bank accounts) and custom
  /// non-cash accounts.
  static List<Account> suitableTargetAccounts(List<Account> accounts) {
    return accounts
        .where((Account account) => !account.isPhysicalCashWallet)
        .toList(growable: false);
  }

  /// Returns accounts in [accounts] that are suitable non-cash targets and
  /// match [bankFormatId].
  static List<Account> matchingAccountsForBank({
    required String bankFormatId,
    required List<Account> accounts,
  }) {
    final SupportedSyncBank? bank = tryById(bankFormatId);
    final List<Account> suitable = suitableTargetAccounts(accounts);
    if (bank == null) {
      return const [];
    }
    return suitable.where(bank.matchesAccount).toList(growable: false);
  }

  /// Orders suitable non-cash accounts so matches for [bankFormatId] appear
  /// first, followed by remaining custom/other bank accounts.
  static List<Account> orderedTargetAccounts({
    required String bankFormatId,
    required List<Account> accounts,
  }) {
    final SupportedSyncBank? bank = tryById(bankFormatId);
    final List<Account> suitable = suitableTargetAccounts(accounts);
    if (bank == null) {
      return suitable;
    }
    final List<Account> matched = [];
    final List<Account> others = [];
    for (final Account account in suitable) {
      if (bank.matchesAccount(account)) {
        matched.add(account);
      } else {
        others.add(account);
      }
    }
    return List<Account>.unmodifiable([...matched, ...others]);
  }

  /// Formats an [Account] label showing name, optional subtitle (e.g., Savings
  /// vs Current), and currency code.
  static String formatAccountLabel(Account account) {
    final String subtitle = account.subtitle?.trim() ?? '';
    if (subtitle.isNotEmpty) {
      return '${account.name} · $subtitle (${account.currency.code})';
    }
    return '${account.name} (${account.currency.code})';
  }

  /// Classifies [account] into [SyncTargetAccountType] from its name and
  /// subtitle, or returns `null` if neither Savings nor Current is indicated.
  static SyncTargetAccountType? classifyAccountType(Account account) {
    final String lowerName = account.name.trim().toLowerCase();
    final String lowerSubtitle = account.subtitle?.trim().toLowerCase() ?? '';
    final Set<String> tokens = '$lowerName $lowerSubtitle'
        .split(RegExp(r'[^a-z0-9]+'))
        .where((String token) => token.isNotEmpty)
        .toSet();

    final bool isSavings =
        tokens.contains('savings') || tokens.contains('saving');
    final bool isCurrent =
        tokens.contains('current') ||
        tokens.contains('checking') ||
        tokens.contains('cheque');

    if (isSavings && !isCurrent) {
      return SyncTargetAccountType.savings;
    }
    if (isCurrent && !isSavings) {
      return SyncTargetAccountType.current;
    }
    return null;
  }

  /// Returns suitable non-cash accounts in [accounts] classified as [targetType].
  static List<Account> accountsForTargetType({
    required SyncTargetAccountType targetType,
    required List<Account> accounts,
  }) {
    return suitableTargetAccounts(accounts)
        .where((Account account) => classifyAccountType(account) == targetType)
        .toList(growable: false);
  }

  /// Returns suitable non-cash accounts in [accounts] matching both
  /// [bankFormatId] and [targetType].
  static List<Account> matchingAccountsForBankAndType({
    required String bankFormatId,
    required SyncTargetAccountType targetType,
    required List<Account> accounts,
  }) {
    return matchingAccountsForBank(
          bankFormatId: bankFormatId,
          accounts: accounts,
        )
        .where((Account account) => classifyAccountType(account) == targetType)
        .toList(growable: false);
  }

  /// Formats an [Account] as a generic account-type label (`Savings Account`,
  /// `Current Account`, or `Bank Account`) without exposing bank names.
  static String formatAccountTypeLabel(Account account) {
    return classifyAccountType(account)?.label ?? 'Bank Account';
  }
}
