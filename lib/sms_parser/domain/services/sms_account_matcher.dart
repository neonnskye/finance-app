import '../../../domain/models/account.dart';
import '../../../domain/models/currency.dart';
import '../../../domain/models/pending_sms_transaction.dart';
import '../../../domain/models/sms_account_mapping.dart';
import '../models/sms_bank_format.dart';

/// Outcome status of matching a parsed bank SMS to a Dhare [Account].
enum SmsAccountMatchStatus { matched, currencyMismatch, unmatched }

/// Deterministic result of matching a bank SMS transaction against configured
/// [SmsAccountMapping]s and existing [Account]s.
class SmsAccountMatchResult {
  /// Creates an [SmsAccountMatchResult].
  const SmsAccountMatchResult({
    required this.status,
    required this.confidence,
    this.matchedAccount,
    this.mapping,
    this.allowAutoSync = false,
    this.warningMessage,
  });

  /// Creates an unmatched result.
  const SmsAccountMatchResult.unmatched()
    : this(
        status: SmsAccountMatchStatus.unmatched,
        confidence: AccountMatchConfidence.none,
        allowAutoSync: false,
      );

  /// Resolution status.
  final SmsAccountMatchStatus status;

  /// Match confidence tier persisted on `PendingSmsTransactions`.
  final AccountMatchConfidence confidence;

  /// Matched Dhare account when [status] is [SmsAccountMatchStatus.matched].
  final Account? matchedAccount;

  /// Explicit mapping rule that matched, when applicable.
  final SmsAccountMapping? mapping;

  /// Whether Auto-Sync is permitted for this match (requires both
  /// `confidence.isAutoSyncEligible` and explicit mapping opt-in).
  final bool allowAutoSync;

  /// Non-blocking review warning (for example on currency mismatch).
  final String? warningMessage;

  /// Matched account identifier, or `null`.
  String? get matchedAccountId => matchedAccount?.id;

  /// Whether a valid currency-compatible account was matched.
  bool get isMatched =>
      status == SmsAccountMatchStatus.matched && matchedAccount != null;

  /// Whether the match is explicit and reliable enough for one-tap
  /// notification `Accept` (never permits `heuristic` or `none`).
  bool get canQuickAccept =>
      isMatched &&
      (confidence == AccountMatchConfidence.exactMapping ||
          confidence == AccountMatchConfidence.bankDefaultTrusted ||
          confidence == AccountMatchConfidence.bankDefaultUntrusted);

  /// Whether this match satisfies automatic ledger recording policy.
  bool get isAutoSyncPermitted =>
      isMatched && confidence.isAutoSyncEligible && allowAutoSync;
}

/// Deterministically matches parsed bank SMS metadata to persisted Dhare
/// accounts while enforcing currency compatibility.
class SmsAccountMatcher {
  /// Creates an [SmsAccountMatcher].
  const SmsAccountMatcher();

  static final RegExp _trailingDigitsPattern = RegExp(r'(\d{3,4})$');

  static const Map<SmsBankFormat, ({List<String> phrases, List<String> tokens})>
  _bankAccountKeywords = {
    SmsBankFormat.bankOfCeylon: (phrases: ['bank of ceylon'], tokens: ['boc']),
    SmsBankFormat.commercialBankOfCeylon: (
      phrases: ['commercial bank'],
      tokens: ['comb', 'combank'],
    ),
    SmsBankFormat.hattonNationalBank: (
      phrases: ['hatton national'],
      tokens: ['hnb'],
    ),
    SmsBankFormat.peoplesBank: (
      phrases: ["people's bank", 'peoples bank'],
      tokens: ['pb'],
    ),
    SmsBankFormat.sampathBank: (phrases: ['sampath'], tokens: ['samp']),
    SmsBankFormat.panAsiaBank: (phrases: ['pan asia'], tokens: ['pabc']),
    SmsBankFormat.seylanBank: (phrases: ['seylan'], tokens: []),
  };

  /// Parses a persisted [bankFormatName] (such as `'bankOfCeylon'`) into its
  /// [SmsBankFormat], returning `null` if blank or unknown.
  static SmsBankFormat? tryParseBankFormat(String? bankFormatName) {
    final String trimmed = bankFormatName?.trim() ?? '';
    if (trimmed.isEmpty) {
      return null;
    }
    for (final SmsBankFormat format in SmsBankFormat.values) {
      if (format.name == trimmed && format.isKnown) {
        return format;
      }
    }
    return null;
  }

  /// Returns `true` when [account] is a non-cash bank account belonging to
  /// [bankFormat].
  static bool accountMatchesBank(Account account, SmsBankFormat bankFormat) {
    if (account.isPhysicalCashWallet || !bankFormat.isKnown) {
      return false;
    }
    return _accountMatchesBank(account, bankFormat);
  }

  /// Filters [accounts] strictly to non-cash accounts belonging to the
  /// detected [bankFormatName] and matching [transactionCurrency].
  ///
  /// Fails closed (returns an empty list) when the bank format or currency is
  /// unknown, and never returns Cash on Hand or unrelated bank accounts.
  static List<Account> filterEligibleAccountsForPending({
    required String bankFormatName,
    required String transactionCurrency,
    required List<Account> accounts,
  }) {
    final SmsBankFormat? bankFormat = tryParseBankFormat(bankFormatName);
    final Currency? currency = Currency.tryFromToken(transactionCurrency);
    if (bankFormat == null || currency == null) {
      return const <Account>[];
    }
    return accounts
        .where(
          (Account account) =>
              !account.isPhysicalCashWallet &&
              account.currency == currency &&
              _accountMatchesBank(account, bankFormat),
        )
        .toList(growable: false);
  }

  /// Validates that [account] is eligible to receive [pending]: non-cash,
  /// matching currency, and belonging to the detected bank format.
  static bool isAccountEligibleForPending({
    required PendingSmsTransaction pending,
    required Account account,
  }) {
    final SmsBankFormat? bankFormat = tryParseBankFormat(pending.bankFormat);
    final Currency? currency = Currency.tryFromToken(pending.currency);
    if (bankFormat == null || currency == null) {
      return false;
    }
    return !account.isPhysicalCashWallet &&
        account.currency == currency &&
        _accountMatchesBank(account, bankFormat);
  }

  /// Matches [bankFormat], [accountReference], and [transactionCurrency]
  /// against active [mappings] and [accounts].
  SmsAccountMatchResult match({
    required SmsBankFormat bankFormat,
    required String? accountReference,
    required String transactionCurrency,
    required List<SmsAccountMapping> mappings,
    required List<Account> accounts,
  }) {
    final Currency? parsedCurrency = Currency.tryFromToken(transactionCurrency);
    if (!bankFormat.isKnown || parsedCurrency == null || accounts.isEmpty) {
      return const SmsAccountMatchResult.unmatched();
    }

    final Map<String, Account> accountsById = <String, Account>{
      for (final Account account in accounts) account.id: account,
    };

    final List<SmsAccountMapping> activeBankMappings =
        mappings
            .where(
              (SmsAccountMapping m) =>
                  m.isActive && m.bankFormat == bankFormat.name,
            )
            .toList(growable: false)
          ..sort((SmsAccountMapping a, SmsAccountMapping b) {
            final int byCreated = a.createdAt.compareTo(b.createdAt);
            return byCreated != 0 ? byCreated : a.id.compareTo(b.id);
          });

    final String normalizedRef = SmsAccountMapping.normalizeAccountReference(
      accountReference,
    );

    if (normalizedRef.isNotEmpty) {
      SmsAccountMatchResult? specificCurrencyMismatch;
      for (final SmsAccountMapping mapping in activeBankMappings) {
        if (mapping.isBankWideDefault) {
          continue;
        }
        final String mappingRef = SmsAccountMapping.normalizeAccountReference(
          mapping.accountReferenceNormalized,
        );
        if (mappingRef != normalizedRef) {
          continue;
        }
        final SmsAccountMatchResult? resolved = _resolveRule(
          mapping: mapping,
          bankFormat: bankFormat,
          parsedCurrency: parsedCurrency,
          accountsById: accountsById,
          accounts: accounts,
          matchedConfidence: AccountMatchConfidence.exactMapping,
        );
        if (resolved == null) {
          continue;
        }
        if (resolved.status == SmsAccountMatchStatus.currencyMismatch) {
          specificCurrencyMismatch ??= resolved;
          continue;
        }
        return resolved;
      }
      if (specificCurrencyMismatch != null) {
        return specificCurrencyMismatch;
      }
    }

    SmsAccountMatchResult? defaultCurrencyMismatch;
    for (final SmsAccountMapping mapping in activeBankMappings) {
      if (!mapping.isBankWideDefault) {
        continue;
      }
      final SmsAccountMatchResult? resolved = _resolveRule(
        mapping: mapping,
        bankFormat: bankFormat,
        parsedCurrency: parsedCurrency,
        accountsById: accountsById,
        accounts: accounts,
        matchedConfidence: mapping.allowAutoSync
            ? AccountMatchConfidence.bankDefaultTrusted
            : AccountMatchConfidence.bankDefaultUntrusted,
      );
      if (resolved == null) {
        continue;
      }
      if (resolved.status == SmsAccountMatchStatus.currencyMismatch) {
        defaultCurrencyMismatch ??= resolved;
        continue;
      }
      return resolved;
    }
    if (defaultCurrencyMismatch != null) {
      return defaultCurrencyMismatch;
    }

    final Account? heuristicTarget = _findUniqueHeuristicAccount(
      bankFormat: bankFormat,
      normalizedRef: normalizedRef,
      parsedCurrency: parsedCurrency,
      accounts: accounts,
    );
    if (heuristicTarget != null) {
      return SmsAccountMatchResult(
        status: SmsAccountMatchStatus.matched,
        confidence: AccountMatchConfidence.heuristic,
        matchedAccount: heuristicTarget,
        allowAutoSync: false,
      );
    }

    return const SmsAccountMatchResult.unmatched();
  }

  SmsAccountMatchResult? _resolveRule({
    required SmsAccountMapping mapping,
    required SmsBankFormat bankFormat,
    required Currency parsedCurrency,
    required Map<String, Account> accountsById,
    required List<Account> accounts,
    required AccountMatchConfidence matchedConfidence,
  }) {
    final String? linkedAccountId = mapping.accountId?.trim();
    if (linkedAccountId != null && linkedAccountId.isNotEmpty) {
      final Account? target = accountsById[linkedAccountId];
      if (target == null) {
        return null;
      }
      return _resolveMappingTarget(
        mapping: mapping,
        target: target,
        parsedCurrency: parsedCurrency,
        matchedConfidence: matchedConfidence,
      );
    }

    final String? targetType = SmsAccountMapping.normalizeTargetAccountType(
      mapping.targetAccountType,
    );
    if (targetType == null) {
      return null;
    }

    final List<Account> bankAndTypeMatches = accounts
        .where(
          (Account account) =>
              !account.isPhysicalCashWallet &&
              _accountMatchesBank(account, bankFormat) &&
              _classifyTargetAccountType(account) == targetType,
        )
        .toList(growable: false);

    if (bankAndTypeMatches.isEmpty) {
      return null;
    }

    final List<Account> eligibleMatches = bankAndTypeMatches
        .where((Account account) => account.currency == parsedCurrency)
        .toList(growable: false);

    if (eligibleMatches.isEmpty) {
      if (bankAndTypeMatches.length == 1) {
        final Account mismatchTarget = bankAndTypeMatches.single;
        return SmsAccountMatchResult(
          status: SmsAccountMatchStatus.currencyMismatch,
          confidence: AccountMatchConfidence.none,
          mapping: mapping,
          allowAutoSync: false,
          warningMessage:
              'Matched account "${mismatchTarget.name}" uses '
              '${mismatchTarget.currency.code}, which does not match SMS '
              'currency ${parsedCurrency.code}.',
        );
      }
      return SmsAccountMatchResult(
        status: SmsAccountMatchStatus.currencyMismatch,
        confidence: AccountMatchConfidence.none,
        mapping: mapping,
        allowAutoSync: false,
        warningMessage:
            'No ${bankFormat.bankName} $targetType account uses '
            '${parsedCurrency.code}. Please select the target account manually.',
      );
    }

    if (eligibleMatches.length > 1) {
      return SmsAccountMatchResult(
        status: SmsAccountMatchStatus.unmatched,
        confidence: AccountMatchConfidence.none,
        mapping: mapping,
        allowAutoSync: false,
        warningMessage:
            'Multiple ${bankFormat.bankName} $targetType accounts match '
            '${parsedCurrency.code}. Please select the target account manually.',
      );
    }

    return _resolveMappingTarget(
      mapping: mapping,
      target: eligibleMatches.single,
      parsedCurrency: parsedCurrency,
      matchedConfidence: matchedConfidence,
    );
  }

  static bool _accountMatchesBank(Account account, SmsBankFormat bankFormat) {
    final keywords = _bankAccountKeywords[bankFormat];
    if (keywords == null) {
      return false;
    }
    final String lowerName = account.name.trim().toLowerCase();
    final String lowerSubtitle = account.subtitle?.trim().toLowerCase() ?? '';
    final String combined = '$lowerName $lowerSubtitle'
        .replaceAll('\u2019', "'")
        .replaceAll('\u2018', "'");
    for (final String phrase in keywords.phrases) {
      if (combined.contains(phrase)) {
        return true;
      }
    }
    if (keywords.tokens.isNotEmpty) {
      final Set<String> tokens = combined
          .split(RegExp(r'[^a-z0-9]+'))
          .where((String t) => t.isNotEmpty)
          .toSet();
      for (final String token in keywords.tokens) {
        if (tokens.contains(token)) {
          return true;
        }
      }
    }
    return false;
  }

  static String? _classifyTargetAccountType(Account account) {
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
      return 'savings';
    }
    if (isCurrent && !isSavings) {
      return 'current';
    }
    return null;
  }

  SmsAccountMatchResult _resolveMappingTarget({
    required SmsAccountMapping mapping,
    required Account target,
    required Currency parsedCurrency,
    required AccountMatchConfidence matchedConfidence,
  }) {
    if (target.currency != parsedCurrency) {
      return SmsAccountMatchResult(
        status: SmsAccountMatchStatus.currencyMismatch,
        confidence: AccountMatchConfidence.none,
        mapping: mapping,
        allowAutoSync: false,
        warningMessage:
            'Matched account "${target.name}" uses ${target.currency.code}, '
            'which does not match SMS currency ${parsedCurrency.code}.',
      );
    }
    return SmsAccountMatchResult(
      status: SmsAccountMatchStatus.matched,
      confidence: matchedConfidence,
      matchedAccount: target,
      mapping: mapping,
      allowAutoSync:
          mapping.allowAutoSync && matchedConfidence.isAutoSyncEligible,
    );
  }

  Account? _findUniqueHeuristicAccount({
    required SmsBankFormat bankFormat,
    required String normalizedRef,
    required Currency parsedCurrency,
    required List<Account> accounts,
  }) {
    final Match? digitsMatch = _trailingDigitsPattern.firstMatch(normalizedRef);
    final String? trailingDigits = digitsMatch?.group(1);
    if (trailingDigits == null || trailingDigits.isEmpty) {
      return null;
    }

    final String lowerBankName = bankFormat.bankName.toLowerCase();
    final List<Account> candidates = accounts
        .where((Account account) {
          if (account.isPhysicalCashWallet ||
              account.currency != parsedCurrency) {
            return false;
          }
          final String subtitle = account.subtitle?.trim() ?? '';
          if (!subtitle.contains(trailingDigits)) {
            return false;
          }
          final String lowerAccountName = account.name.toLowerCase();
          return lowerBankName.contains(lowerAccountName) ||
              lowerAccountName.contains(lowerBankName) ||
              _sharesPrimaryBankToken(lowerBankName, lowerAccountName);
        })
        .toList(growable: false);

    return candidates.length == 1 ? candidates.single : null;
  }

  static bool _sharesPrimaryBankToken(String bankName, String accountName) {
    const Set<String> ignoredTokens = {'bank', 'of', 'trust', 'boc'};
    final Iterable<String> bankTokens = bankName
        .split(RegExp(r'[^a-z0-9]+'))
        .where((String t) => t.length >= 3 && !ignoredTokens.contains(t));
    for (final String token in bankTokens) {
      if (accountName.contains(token)) {
        return true;
      }
    }
    if (bankName.contains('boc') && accountName.contains('ceylon')) {
      return true;
    }
    return false;
  }
}
