import 'package:flutter/foundation.dart';

import '../../../domain/models/account.dart';
import '../../../domain/models/pending_sms_transaction.dart';
import '../../../domain/models/sms_sync_settings.dart';
import '../models/parsed_sms_transaction.dart';
import '../models/sms_bank_format.dart';
import 'sms_account_matcher.dart';
import 'sms_parsing_confidence_evaluator.dart';
import 'sms_transaction_validator.dart';
import 'trusted_bank_sender_registry.dart';

/// Machine-readable reasons why a parsed SMS transaction cannot Auto-Sync.
enum SmsAutoSyncRejectionReason {
  syncDisabled,
  parseFailed,
  unrecognizedBank,
  bankDisabledBySettings,
  invalidAmount,
  reviewModeActive,
  validationFailed,
  possibleDuplicate,
  unmatchedAccount,
  accountMatchNotPermitted,
  cashWalletBlocked,
  confidenceBelowThreshold,
  unknownTransactionDirection,
  learnedTemplateNotAutoSyncEligible,
  cloudLlmRequiresReview,
  unsupportedParsingSource,
  unverifiedSender,
}

/// Immutable evaluation result returned by [SmsAutoSyncEligibilityEvaluator].
class SmsAutoSyncEligibilityResult {
  /// Creates an [SmsAutoSyncEligibilityResult].
  SmsAutoSyncEligibilityResult({
    required this.isEligible,
    List<SmsAutoSyncRejectionReason> rejectionReasons = const [],
  }) : rejectionReasons = List<SmsAutoSyncRejectionReason>.unmodifiable(
         rejectionReasons,
       );

  /// Whether the candidate transaction satisfies all Auto-Sync safety gates.
  final bool isEligible;

  /// All deterministic reasons blocking Auto-Sync, empty when [isEligible].
  final List<SmsAutoSyncRejectionReason> rejectionReasons;
}

/// Evaluates whether a parsed SMS transaction qualifies for automatic ledger
/// recording (`Auto-Sync`) without bypassing validation, duplicate checks,
/// account matching, or Cash-on-Hand restrictions.
class SmsAutoSyncEligibilityEvaluator {
  /// Default minimum validated live matches required before a learned
  /// template may qualify for Auto-Sync.
  static const int defaultMinLearnedTemplateSuccessCountForAutoSync = 3;

  /// Creates an [SmsAutoSyncEligibilityEvaluator].
  const SmsAutoSyncEligibilityEvaluator({
    this.minLearnedTemplateSuccessCountForAutoSync =
        defaultMinLearnedTemplateSuccessCountForAutoSync,
  });

  /// Minimum successful live match count required for learned templates.
  final int minLearnedTemplateSuccessCountForAutoSync;

  /// Evaluates all Auto-Sync eligibility conditions and returns an immutable
  /// [SmsAutoSyncEligibilityResult].
  ///
  /// Preserves the exact behavior of existing deterministic parsers while
  /// explicitly blocking [SmsParsingSource.openSenderDemo] and physical cash
  /// wallets (`Account.isPhysicalCashWallet`), and enforcing validation +
  /// match history gates for [SmsParsingSource.learnedTemplate].
  SmsAutoSyncEligibilityResult evaluate({
    required SmsSyncSettings settings,
    required bool parseSuccess,
    required SmsBankFormat bankFormat,
    required int? amountMinor,
    required SmsTransactionType transactionType,
    required double confidence,
    required SmsValidationResult validation,
    required bool isPossibleDuplicate,
    required SmsAccountMatchResult accountMatch,
    SmsParsingSource parsingSource = SmsParsingSource.deterministic,
    String? templateId,
    bool learnedTemplateValidated = false,
    int learnedTemplateSuccessCount = 0,
    SenderAliasVerificationStatus? senderVerificationStatus,
    bool allowLegacyUnverifiedSenders = false,
    bool allowDevelopmentContentOnly = false,
    bool isReleaseBuild = kReleaseMode,
  }) {
    final List<SmsAutoSyncRejectionReason> reasons =
        <SmsAutoSyncRejectionReason>[];

    if (!settings.isEnabled) {
      reasons.add(SmsAutoSyncRejectionReason.syncDisabled);
    }
    if (!parseSuccess) {
      reasons.add(SmsAutoSyncRejectionReason.parseFailed);
    }
    if (!bankFormat.isKnown) {
      reasons.add(SmsAutoSyncRejectionReason.unrecognizedBank);
    }
    if (bankFormat == SmsBankFormat.bankOfCeylon && !settings.bocEnabled) {
      reasons.add(SmsAutoSyncRejectionReason.bankDisabledBySettings);
    }
    if (amountMinor == null || amountMinor <= 0) {
      reasons.add(SmsAutoSyncRejectionReason.invalidAmount);
    }
    if (settings.syncMode != SmsSyncMode.autoSync) {
      reasons.add(SmsAutoSyncRejectionReason.reviewModeActive);
    }
    if (!validation.isValid) {
      reasons.add(SmsAutoSyncRejectionReason.validationFailed);
    }
    if (isPossibleDuplicate) {
      reasons.add(SmsAutoSyncRejectionReason.possibleDuplicate);
    }

    final Account? matchedAccount = accountMatch.matchedAccount;
    final bool hasMatchedAccount =
        matchedAccount != null &&
        accountMatch.status == SmsAccountMatchStatus.matched &&
        accountMatch.isMatched;
    if (!hasMatchedAccount) {
      reasons.add(SmsAutoSyncRejectionReason.unmatchedAccount);
    }

    final bool hasAutoSyncEligibleConfidence =
        accountMatch.confidence == AccountMatchConfidence.exactMapping ||
        accountMatch.confidence == AccountMatchConfidence.bankDefaultTrusted;
    final bool mappingAllowsAutoSync =
        accountMatch.allowAutoSync &&
        (accountMatch.mapping == null || accountMatch.mapping!.allowAutoSync);

    if (!hasMatchedAccount ||
        !hasAutoSyncEligibleConfidence ||
        !mappingAllowsAutoSync ||
        !accountMatch.isAutoSyncPermitted) {
      reasons.add(SmsAutoSyncRejectionReason.accountMatchNotPermitted);
    }

    if (matchedAccount != null && matchedAccount.isPhysicalCashWallet) {
      reasons.add(SmsAutoSyncRejectionReason.cashWalletBlocked);
    }
    if (confidence.isNaN || confidence < settings.minAutoSyncConfidence) {
      reasons.add(SmsAutoSyncRejectionReason.confidenceBelowThreshold);
    }
    if (transactionType != SmsTransactionType.debit &&
        transactionType != SmsTransactionType.credit) {
      reasons.add(SmsAutoSyncRejectionReason.unknownTransactionDirection);
    }
    if (parsingSource == SmsParsingSource.learnedTemplate &&
        (!learnedTemplateValidated ||
            learnedTemplateSuccessCount <
                minLearnedTemplateSuccessCountForAutoSync)) {
      reasons.add(
        SmsAutoSyncRejectionReason.learnedTemplateNotAutoSyncEligible,
      );
    }
    if (parsingSource == SmsParsingSource.cloudLlm ||
        SmsParsingSource.hasCloudLlmTemplateMarker(templateId)) {
      reasons.add(SmsAutoSyncRejectionReason.cloudLlmRequiresReview);
    }
    if (parsingSource == SmsParsingSource.openSenderDemo) {
      reasons.add(SmsAutoSyncRejectionReason.unsupportedParsingSource);
    }
    if (senderVerificationStatus != null) {
      final bool effectiveAllowLegacy =
          !isReleaseBuild && allowLegacyUnverifiedSenders;
      final bool effectiveAllowDevContentOnly =
          !isReleaseBuild && allowDevelopmentContentOnly;
      if ((senderVerificationStatus ==
                  SenderAliasVerificationStatus.unconfigured &&
              !effectiveAllowDevContentOnly) ||
          (senderVerificationStatus ==
                  SenderAliasVerificationStatus.legacyUnverified &&
              !effectiveAllowLegacy)) {
        reasons.add(SmsAutoSyncRejectionReason.unverifiedSender);
      }
    }

    return SmsAutoSyncEligibilityResult(
      isEligible: reasons.isEmpty,
      rejectionReasons: reasons,
    );
  }
}
