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
        final String? linkedAccountId = mapping.accountId?.trim();
        final Account? target =
            linkedAccountId == null || linkedAccountId.isEmpty
            ? null
            : accountsById[linkedAccountId];
        if (target == null) {
          continue;
        }
        return _resolveMappingTarget(
          mapping: mapping,
          target: target,
          parsedCurrency: parsedCurrency,
          matchedConfidence: AccountMatchConfidence.exactMapping,
        );
      }
    }

    for (final SmsAccountMapping mapping in activeBankMappings) {
      if (!mapping.isBankWideDefault) {
        continue;
      }
      final String? linkedAccountId = mapping.accountId?.trim();
      final Account? target = linkedAccountId == null || linkedAccountId.isEmpty
          ? null
          : accountsById[linkedAccountId];
      if (target == null) {
        continue;
      }
      return _resolveMappingTarget(
        mapping: mapping,
        target: target,
        parsedCurrency: parsedCurrency,
        matchedConfidence: mapping.allowAutoSync
            ? AccountMatchConfidence.bankDefaultTrusted
            : AccountMatchConfidence.bankDefaultUntrusted,
      );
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
