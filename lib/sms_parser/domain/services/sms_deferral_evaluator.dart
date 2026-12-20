import 'package:flutter/foundation.dart';

import '../../../domain/models/deferred_sms_interpretation.dart';
import '../models/incoming_sms_notification.dart';
import '../models/sms_bank_format.dart';
import 'sms_fingerprint.dart';
import 'sms_preprocessor.dart';
import 'sms_transaction_parser.dart';
import 'trusted_bank_sender_registry.dart';

/// Decision returned by [SmsDeferralEvaluator].
class SmsDeferralDecision {
  /// Creates an [SmsDeferralDecision].
  const SmsDeferralDecision._({required this.shouldDefer, this.record});

  /// Message was filtered as non-transaction, empty, or non-financial and
  /// should not enter `deferred_sms_interpretations`.
  const SmsDeferralDecision.skip() : this._(shouldDefer: false);

  /// Message passed non-transaction and transaction-candidate checks and should
  /// be persisted as [record] before native queue acknowledgement.
  const SmsDeferralDecision.defer(DeferredSmsInterpretation record)
    : this._(shouldDefer: true, record: record);

  /// Whether the SMS qualifies for durable offline deferral.
  final bool shouldDefer;

  /// Deferred interpretation record to persist when [shouldDefer] is `true`.
  final DeferredSmsInterpretation? record;
}

/// Evaluates whether an SMS that failed deterministic and active-template
/// parsing qualifies for durable deferral in `deferred_sms_interpretations`.
class SmsDeferralEvaluator {
  /// Creates an [SmsDeferralEvaluator].
  const SmsDeferralEvaluator({
    this.defaultRetention = const Duration(days: 30),
  });

  /// Default retention window before unresolved deferred records expire.
  final Duration defaultRetention;

  static final RegExp _extraPromoPattern = RegExp(
    r'\b(?:\d{1,3}\s*%\s*off|promo(?:tion(?:al)?)?|discount\s+code|coupon|unsubscribe|opt[\s-]?out|flash\s+sale|special\s+offer)\b',
    caseSensitive: false,
  );

  static final RegExp _currencyAmountPattern = RegExp(
    r'(?:(?:\b(?:LKR|USD|EUR|GBP|Rs\.?)\s*|\$\s*)[0-9]{1,3}(?:,[0-9]{2,3})*(?:\.[0-9]{1,2})?|\b[0-9]{1,3}(?:,[0-9]{2,3})*(?:\.[0-9]{1,2})?\s*(?:LKR|USD|Rs\.?)\b)',
    caseSensitive: false,
  );

  static final RegExp _transactionSignalPattern = RegExp(
    r'\b(?:debited|debit|credited|credit(?!\s+card\s+offer)|purchased|purchase|withdrawn|withdrawal|spent|paid|transferred|transfer|deposited|deposit|payment|received|charged|balance|avl\.?\s*bal|a/c|acct|account|atm|cdm|ceft|lankapay)\b',
    caseSensitive: false,
  );

  static final RegExp _strongTransactionVerbPattern = RegExp(
    r'\b(?:debited|credited|purchased|withdrawn|withdrawal|spent|paid|transferred|deposited|charged|avl\.?\s*bal|a/c\s+no\.?)\b',
    caseSensitive: false,
  );

  /// Evaluates [notification] after deterministic/local-template parsing failed
  /// or remained unrecognized.
  ///
  /// Enforces:
  /// - Rejects empty bodies, OTPs, logins, promos, reminders, failed notices,
  ///   and non-financial chatter so the deferral store stays bounded.
  /// - Assigns `bankFormat` ONLY when [senderMatch.isMatched] is true and
  ///   [detection.hasConflict] is false. Unknown, unconfigured, and conflicting
  ///   senders always remain unclassified (`bankFormat == null`).
  SmsDeferralDecision evaluate({
    required IncomingSmsNotification notification,
    required PreprocessedSms preprocessed,
    required TrustedBankSenderMatchResult senderMatch,
    required BankFormatDetectionResult detection,
    required bool isNonTransactionMessage,
    SmsParseFailureReason? parseFailureReason,
    bool allowLegacyUnverifiedSenders = false,
    bool isReleaseBuild = kReleaseMode,
    int? rawSmsRetentionDays,
    required DateTime now,
  }) {
    final String body = preprocessed.normalizedBody;
    if (body.isEmpty) {
      return const SmsDeferralDecision.skip();
    }

    if (parseFailureReason == SmsParseFailureReason.nonTransactionMessage ||
        isNonTransactionMessage) {
      return const SmsDeferralDecision.skip();
    }

    if (_extraPromoPattern.hasMatch(body) &&
        !_strongTransactionVerbPattern.hasMatch(body)) {
      return const SmsDeferralDecision.skip();
    }

    if (!looksLikeTransactionCandidate(body)) {
      return const SmsDeferralDecision.skip();
    }

    final bool effectiveAllowLegacy =
        !isReleaseBuild && allowLegacyUnverifiedSenders;
    final bool legacyBlocked =
        senderMatch.isLegacyUnverified && !effectiveAllowLegacy;
    final bool trustedSenderAccepted =
        senderMatch.isMatched && !detection.hasConflict && !legacyBlocked;
    final String? assignedBankFormat = trustedSenderAccepted
        ? senderMatch.format.name
        : null;

    final String trustStatus = detection.hasConflict
        ? 'conflicting'
        : switch (senderMatch.status) {
            TrustedSenderMatchStatus.matched =>
              senderMatch.isCarrierVerified ? 'verified' : 'legacy_unverified',
            TrustedSenderMatchStatus.ambiguous => 'ambiguous',
            TrustedSenderMatchStatus.empty => 'empty',
            TrustedSenderMatchStatus.unknown =>
              preprocessed.normalizedSender.isEmpty ? 'empty' : 'unknown',
          };

    final String deferralReason = detection.hasConflict
        ? 'sender_body_conflict'
        : legacyBlocked
        ? 'legacy_unverified_sender_blocked'
        : trustedSenderAccepted
        ? 'unrecognized_trusted_bank_template'
        : 'unconfigured_or_unknown_sender';

    final String idempotencyFingerprint =
        SmsFingerprint.deferredIdempotencyFingerprint(
          normalizedSender: preprocessed.normalizedSender,
          normalizedSingleLineBody: preprocessed.normalizedSingleLine,
        );
    final String id = 'def_${idempotencyFingerprint.substring(0, 16)}';

    final Duration effectiveRetention;
    if (rawSmsRetentionDays == null || rawSmsRetentionDays < 0) {
      effectiveRetention = defaultRetention;
    } else if (rawSmsRetentionDays == 0) {
      effectiveRetention = const Duration(hours: 24);
    } else {
      effectiveRetention = Duration(days: rawSmsRetentionDays);
    }

    final DeferredSmsInterpretation record = DeferredSmsInterpretation(
      id: id,
      idempotencyFingerprint: idempotencyFingerprint,
      originalSender: notification.sender,
      normalizedSender: preprocessed.normalizedSender,
      originalBody: notification.body.trim(),
      normalizedBody: preprocessed.normalizedBody,
      notificationReceivedAt: notification.effectiveTimestamp,
      bankFormat: assignedBankFormat,
      senderTrustStatus: trustStatus,
      processingStatus: DeferredSmsProcessingStatus.deferred,
      deferralReason: deferralReason,
      retryCount: 0,
      createdAt: now,
      updatedAt: now,
      expiresAt: now.add(effectiveRetention),
    );

    return SmsDeferralDecision.defer(record);
  }

  /// Returns `true` when [normalizedBody] carries strong transaction candidate
  /// signals (currency + amount alongside transaction/account terminology) so
  /// unrelated personal texts are excluded from deferral.
  static bool looksLikeTransactionCandidate(String normalizedBody) {
    final bool hasMoney = _currencyAmountPattern.hasMatch(normalizedBody);
    final bool hasTxnCue = _transactionSignalPattern.hasMatch(normalizedBody);
    return hasMoney && hasTxnCue;
  }
}
