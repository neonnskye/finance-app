import 'package:flutter/foundation.dart';

import '../../../domain/models/currency.dart';
import '../../data/mock_sms_samples.dart';
import '../models/incoming_sms_notification.dart';
import '../models/parsed_sms_transaction.dart';
import '../models/sms_bank_format.dart';
import 'bank_format_detector.dart';
import 'sms_duplicate_detector.dart';
import 'sms_parsing_confidence_evaluator.dart';
import 'sms_preprocessor.dart';

part 'parsers/sms_parsing_helpers.dart';
part 'parsers/sri_lankan_bank_parsers.dart';

/// Reason why an SMS message could not be parsed into a transaction.
enum SmsParseFailureReason {
  emptyInput,
  unsupportedBankFormat,
  nonTransactionMessage,
  unknownTransactionType,
  missingAmount,
  missingDescription,
}

/// Result returned by [SmsTransactionParser.parse].
class SmsParseResult {
  const SmsParseResult._({
    required this.detection,
    this.transaction,
    this.failureReason,
    this.errorMessage,
  });

  /// Creates a successful parse result containing [transaction].
  const SmsParseResult.success({
    required BankFormatDetectionResult detection,
    required ParsedSmsTransaction transaction,
  }) : this._(detection: detection, transaction: transaction);

  /// Creates a failed parse result with [failureReason] and [errorMessage].
  const SmsParseResult.failure({
    required BankFormatDetectionResult detection,
    required SmsParseFailureReason failureReason,
    required String errorMessage,
  }) : this._(
         detection: detection,
         failureReason: failureReason,
         errorMessage: errorMessage,
       );

  /// Bank format detection output for the input SMS.
  final BankFormatDetectionResult detection;

  /// Extracted transaction when [isSuccess] is `true`; otherwise `null`.
  final ParsedSmsTransaction? transaction;

  /// Machine-readable reason when parsing fails; otherwise `null`.
  final SmsParseFailureReason? failureReason;

  /// Human-readable explanation when parsing fails; otherwise `null`.
  final String? errorMessage;

  /// Whether extraction produced a [ParsedSmsTransaction].
  bool get isSuccess => transaction != null;

  /// Whether extraction failed.
  bool get isFailure => !isSuccess;
}

typedef SmsTransactionIdGenerator = String Function(
  String sender,
  String rawSms,
);

/// Extracts structured transaction details from recognized bank SMS messages.
///
/// Uses [BankFormatDetector] first and only parses messages that belong to a
/// supported bank format. Leaves missing optional fields such as dates as
/// `null` rather than inventing values.
class SmsTransactionParser {
  /// Creates a strict production [SmsTransactionParser] with open-sender
  /// fallback disabled.
  const SmsTransactionParser({
    this.formatDetector = const BankFormatDetector(),
    this.idGenerator,
    this.preprocessor = const SmsPreprocessor(),
    this.confidenceEvaluator = const SmsParsingConfidenceEvaluator(),
    this.allowOpenSenderFallback = false,
    this.isReleaseBuild = kReleaseMode,
  });

  /// Creates a development/testing [SmsTransactionParser] enabling content-based
  /// bank detection and optional open-sender demo parsing when `!isReleaseBuild`.
  const SmsTransactionParser.development({
    BankFormatDetector? formatDetector,
    this.idGenerator,
    this.preprocessor = const SmsPreprocessor(),
    this.confidenceEvaluator = const SmsParsingConfidenceEvaluator(),
    this.allowOpenSenderFallback = true,
    this.isReleaseBuild = kReleaseMode,
  }) : formatDetector =
           formatDetector ?? const BankFormatDetector.development();

  /// Detector used to identify supported bank SMS formats.
  final BankFormatDetector formatDetector;

  /// Optional custom ID generator for parsed transactions.
  final SmsTransactionIdGenerator? idGenerator;

  /// Preprocessor used to safely normalize SMS bodies without altering raw text.
  final SmsPreprocessor preprocessor;

  /// Evaluator computing parsing confidence across deterministic and demo paths.
  final SmsParsingConfidenceEvaluator confidenceEvaluator;

  /// Whether unknown-sender notifications may use heuristic open-sender
  /// parsing (development/demo only; always disabled in release builds).
  final bool allowOpenSenderFallback;

  /// Whether the parser is running in a release build (`kReleaseMode`).
  final bool isReleaseBuild;

  /// Whether open-sender fallback is effectively permitted in this instance.
  bool get isOpenSenderFallbackActive =>
      allowOpenSenderFallback && !isReleaseBuild;

  /// Effective release-build flag combining parser and detector settings.
  bool get effectiveIsReleaseBuild =>
      isReleaseBuild || formatDetector.isReleaseBuild;

  /// Effective [BankFormatDetector] enforcing release-build fail-closed rules
  /// even if a non-release detector was injected into a release parser.
  BankFormatDetector get effectiveFormatDetector =>
      (isReleaseBuild && !formatDetector.isReleaseBuild)
      ? BankFormatDetector(
          mode: formatDetector.mode,
          senderRegistry: formatDetector.senderRegistry,
          preprocessor: formatDetector.preprocessor,
          allowLegacyUnverifiedSenders:
              formatDetector.allowLegacyUnverifiedSenders,
          isReleaseBuild: true,
        )
      : formatDetector;

  /// Effective legacy-unverified sender policy after enforcing release-build
  /// fail-closed protection.
  bool get effectiveAllowLegacyUnverifiedSenders =>
      !effectiveIsReleaseBuild &&
      formatDetector.effectiveAllowLegacyUnverifiedSenders;

  /// Strips known trailing bank security/OTP inquiry footers (such as
  /// Sampath Bank's standard inquiry disclaimer) without mutating
  /// transaction content.
  static String stripKnownBankSecurityFooters(String body) {
    return body.replaceFirst(_sampathSecurityFooterPattern, '').trim();
  }

  /// Parses a [MockSmsSample] into an [SmsParseResult].
  SmsParseResult parseSample(MockSmsSample sample) {
    return parse(sender: sample.sender, message: sample.message);
  }

  /// Parses an incoming live [IncomingSmsNotification].
  ///
  /// Rejects non-transactional alerts (OTPs, reminders, failed notices,
  /// promotions, unimplemented banks, conflicting sender/body pairs, or
  /// unfamiliar templates for verified banks).
  SmsParseResult parseIncomingNotification(
    IncomingSmsNotification notification,
  ) {
    final String rawSms = notification.body.trim();
    final PreprocessedSms preprocessed = preprocessor.preprocess(
      sender: notification.sender,
      body: rawSms,
    );
    if (rawSms.isEmpty || preprocessed.isEmpty) {
      return const SmsParseResult.failure(
        detection: BankFormatDetectionResult.unknown(),
        failureReason: SmsParseFailureReason.emptyInput,
        errorMessage: 'SMS message is empty.',
      );
    }

    final BankFormatDetectionResult detection = effectiveFormatDetector.detect(
      sender: notification.sender,
      packageName: notification.packageName,
      senderSource: notification.senderSource,
      message: preprocessed.normalizedBody,
    );

    final SmsParseResult result = _parseDetectedMessage(
      rawSms: rawSms,
      workingSms: preprocessed.normalizedBody,
      detection: detection,
      idKey: '${notification.notificationKey}|${notification.sender}',
      sender: notification.sender,
      fallbackTimestamp: notification.effectiveTimestamp,
      isLiveNotification: true,
    );
    if (result.isSuccess && result.transaction != null) {
      return SmsParseResult.success(
        detection: result.detection,
        transaction: result.transaction!.copyWith(
          notificationReceivedAt: notification.effectiveTimestamp,
        ),
      );
    }
    return result;
  }

  /// Deterministically parses [notification] for an exact, unverified observed
  /// sender candidate mapped to [candidateFormat] for **Review First** only.
  ///
  /// Independently checks for cross-bank content conflicts and never falls
  /// back to open-sender heuristics or Cloud AI.
  SmsParseResult parseForObservedCandidate({
    required IncomingSmsNotification notification,
    required SmsBankFormat candidateFormat,
  }) {
    final String rawSms = notification.body.trim();
    final PreprocessedSms preprocessed = preprocessor.preprocess(
      sender: notification.sender,
      body: rawSms,
    );
    if (rawSms.isEmpty || preprocessed.isEmpty || !candidateFormat.isKnown) {
      return const SmsParseResult.failure(
        detection: BankFormatDetectionResult.unknown(),
        failureReason: SmsParseFailureReason.emptyInput,
        errorMessage: 'SMS message is empty or bank candidate is unknown.',
      );
    }

    final SmsBankFormat contentCandidate = effectiveFormatDetector
        .detectPossibleBankFormatByContent(preprocessed.normalizedBody);
    if (effectiveFormatDetector.hasConflictingBodyForBank(
      candidateFormat,
      preprocessed.normalizedBody,
    )) {
      return SmsParseResult.failure(
        detection: BankFormatDetectionResult.conflict(
          contentCandidateFormat: contentCandidate,
        ),
        failureReason: SmsParseFailureReason.unsupportedBankFormat,
        errorMessage: 'Observed sender candidate and SMS body identify conflicting banks.',
      );
    }

    final bool matchesOwnContent = contentCandidate == candidateFormat;
    final BankFormatDetectionResult candidateDetection =
        BankFormatDetectionResult(
          format: candidateFormat,
          matchSource: matchesOwnContent
              ? BankFormatMatchSource.senderAndContent
              : BankFormatMatchSource.senderOnly,
          confidence: matchesOwnContent ? 0.9 : 0.75,
          matchedClues: List<String>.unmodifiable(<String>[
            'sender:${preprocessed.normalizedSender}',
            'verification:observedCandidate',
            if (matchesOwnContent) 'content:${candidateFormat.bankName}',
          ]),
          contentCandidateFormat: contentCandidate,
        );

    final SmsParseResult result = _parseDetectedMessage(
      rawSms: rawSms,
      workingSms: preprocessed.normalizedBody,
      detection: candidateDetection,
      idKey: '${notification.notificationKey}|${notification.sender}',
      sender: notification.sender,
      fallbackTimestamp: notification.effectiveTimestamp,
      isLiveNotification: false,
    );
    if (result.isSuccess && result.transaction != null) {
      return SmsParseResult.success(
        detection: result.detection,
        transaction: result.transaction!.copyWith(
          notificationReceivedAt: notification.effectiveTimestamp,
        ),
      );
    }
    return result;
  }

  /// Safely parses a held format-mismatch SMS from an already-verified
  /// [verifiedBankFormat] after explicit user confirmation in Pending SMS
  /// Review.
  ///
  /// Preserves all security and integrity guards:
  /// - Rejects non-transaction messages (OTPs, promos, failed/declined notices).
  /// - Rejects cross-bank content conflicts (`senderBodyConflict`).
  /// - Never invents missing amounts, unsupported currencies, or unknown
  ///   debit/credit direction.
  /// - Caps confidence below Auto-Sync threshold so the transaction always
  ///   proceeds through Pending SMS Review with full validation, account
  ///   matching, and duplicate detection.
  SmsParseResult parseConfirmedFormatMismatch({
    required IncomingSmsNotification notification,
    required SmsBankFormat verifiedBankFormat,
  }) {
    final String rawSms = notification.body.trim();
    final PreprocessedSms preprocessed = preprocessor.preprocess(
      sender: notification.sender,
      body: rawSms,
    );
    if (rawSms.isEmpty || preprocessed.isEmpty || !verifiedBankFormat.isKnown) {
      return const SmsParseResult.failure(
        detection: BankFormatDetectionResult.unknown(),
        failureReason: SmsParseFailureReason.emptyInput,
        errorMessage: 'SMS message is empty or bank format is unknown.',
      );
    }

    final String workingSms = preprocessed.normalizedBody;
    final SmsBankFormat contentCandidate = effectiveFormatDetector
        .detectPossibleBankFormatByContent(workingSms);
    if (effectiveFormatDetector.hasConflictingBodyForBank(
      verifiedBankFormat,
      workingSms,
    )) {
      return SmsParseResult.failure(
        detection: BankFormatDetectionResult.conflict(
          contentCandidateFormat: contentCandidate,
        ),
        failureReason: SmsParseFailureReason.unsupportedBankFormat,
        errorMessage:
            'Sender ID and SMS body identify conflicting banks and cannot be '
            'confirmed.',
      );
    }

    final BankFormatDetectionResult detection = BankFormatDetectionResult(
      format: verifiedBankFormat,
      matchSource: contentCandidate == verifiedBankFormat
          ? BankFormatMatchSource.senderAndContent
          : BankFormatMatchSource.senderOnly,
      confidence: 0.70,
      matchedClues: List<String>.unmodifiable(<String>[
        'sender:${preprocessed.normalizedSender}',
        'confirmedFormatMismatch:${verifiedBankFormat.name}',
      ]),
      contentCandidateFormat: contentCandidate,
    );

    final String sanitizedForNonTx = workingSms
        .replaceFirst(_sampathSecurityFooterPattern, '')
        .trim();
    if (_isNonTransactionMessage(sanitizedForNonTx)) {
      return SmsParseResult.failure(
        detection: detection,
        failureReason: SmsParseFailureReason.nonTransactionMessage,
        errorMessage:
            'Message is an OTP, notice, failed alert, or promotion and cannot '
            'be confirmed as a transaction.',
      );
    }

    final String workingText = _stripNonTransactionClausesSafely(
      sanitizedForNonTx,
    );
    final ({double amount, int amountMinor, String currency})? money =
        _extractAmountAndCurrency(workingText, allowSuffix: true);
    if (money == null) {
      return SmsParseResult.failure(
        detection: detection,
        failureReason: SmsParseFailureReason.missingAmount,
        errorMessage: 'Could not extract a valid transaction amount.',
      );
    }

    final ({double major, int minor})? availableBalance =
        _extractAvailableBalance(
          sanitizedForNonTx,
          fallbackCurrency: money.currency,
        );

    final SmsTransactionType transactionType = _extractTransactionType(
      workingText,
      allowCreditPhraseOverride: true,
    );
    if (transactionType == SmsTransactionType.unknown) {
      return SmsParseResult.failure(
        detection: detection,
        failureReason: SmsParseFailureReason.unknownTransactionType,
        errorMessage:
            'Notification does not clearly indicate a debit or credit.',
      );
    }

    final String? accountReference = _extractAccountReference(workingText);
    final DateTime occurredAt =
        _extractOccurredAt(workingText) ?? notification.effectiveTimestamp;
    final String? extractedDescription = _extractDescription(
      workingText,
      includeForPattern: true,
    );
    final String description =
        (extractedDescription != null && extractedDescription.isNotEmpty)
        ? extractedDescription
        : '${verifiedBankFormat.bankName} ${transactionType.label}';

    final String idKey =
        '${notification.notificationKey}|${notification.sender}';
    return SmsParseResult.success(
      detection: detection,
      transaction: ParsedSmsTransaction(
        id: (idGenerator ?? _defaultIdGenerator)(idKey, rawSms),
        transactionType: transactionType,
        amount: money.amount,
        amountMinor: money.amountMinor,
        currency: money.currency,
        bankName: verifiedBankFormat.bankName,
        bankFormat: verifiedBankFormat,
        accountReference: accountReference,
        transactionReference: SmsDuplicateDetector.extractTransactionReference(
          rawSms: rawSms,
          description: description,
          bankFormat: verifiedBankFormat,
        ),
        availableBalance: availableBalance?.major,
        availableBalanceMinor: availableBalance?.minor,
        description: description,
        occurredAt: occurredAt,
        notificationReceivedAt: notification.effectiveTimestamp,
        rawSms: rawSms,
        confidence: 0.70,
      ),
    );
  }

  /// Parses an SMS [message] with an optional [sender] ID.
  SmsParseResult parse({String? sender, required String message}) {
    final String rawSms = message.trim();
    final PreprocessedSms preprocessed = preprocessor.preprocess(
      sender: sender,
      body: rawSms,
    );
    if (rawSms.isEmpty || preprocessed.isEmpty) {
      return const SmsParseResult.failure(
        detection: BankFormatDetectionResult.unknown(),
        failureReason: SmsParseFailureReason.emptyInput,
        errorMessage: 'SMS message is empty.',
      );
    }

    final BankFormatDetectionResult detection = effectiveFormatDetector.detect(
      sender: sender,
      message: preprocessed.normalizedBody,
    );

    return _parseDetectedMessage(
      rawSms: rawSms,
      workingSms: preprocessed.normalizedBody,
      detection: detection,
      idKey: sender ?? '',
      sender: sender,
      fallbackTimestamp: null,
      isLiveNotification: false,
    );
  }

  /// Returns whether [message] is a non-transaction alert (OTP, login, promo,
  /// reminder, or failed notice) after safe preprocessing.
  bool isNonTransactionMessage(String message) {
    final String normalized = preprocessor.normalizeBody(message);
    if (normalized.isEmpty) {
      return false;
    }
    return _isNonTransactionMessage(normalized);
  }

  SmsParseResult _parseDetectedMessage({
    required String rawSms,
    required String workingSms,
    required BankFormatDetectionResult detection,
    required String idKey,
    required String? sender,
    required DateTime? fallbackTimestamp,
    required bool isLiveNotification,
  }) {
    if (detection.hasConflict) {
      return SmsParseResult.failure(
        detection: detection,
        failureReason: SmsParseFailureReason.unsupportedBankFormat,
        errorMessage: 'Sender ID and SMS body identify conflicting banks.',
      );
    }

    switch (detection.format) {
      case SmsBankFormat.bankOfCeylon:
        return _parseBankOfCeylon(
          rawSms: rawSms,
          workingSms: workingSms,
          detection: detection,
          idKey: idKey,
          fallbackTimestamp: fallbackTimestamp,
        );
      case SmsBankFormat.commercialBankOfCeylon:
        return _parseCommercialBank(
          rawSms: rawSms,
          workingSms: workingSms,
          detection: detection,
          idKey: idKey,
          fallbackTimestamp: fallbackTimestamp,
        );
      case SmsBankFormat.hattonNationalBank:
        return _parseHattonNationalBank(
          rawSms: rawSms,
          workingSms: workingSms,
          detection: detection,
          idKey: idKey,
        );
      case SmsBankFormat.peoplesBank:
        return _parsePeoplesBank(
          rawSms: rawSms,
          workingSms: workingSms,
          detection: detection,
          idKey: idKey,
        );
      case SmsBankFormat.panAsiaBank:
        return _parsePanAsiaBank(
          rawSms: rawSms,
          workingSms: workingSms,
          detection: detection,
          idKey: idKey,
          fallbackTimestamp: fallbackTimestamp,
        );
      case SmsBankFormat.seylanBank:
        return _parseSeylanBank(
          rawSms: rawSms,
          workingSms: workingSms,
          detection: detection,
          idKey: idKey,
        );
      case SmsBankFormat.sampathBank:
        return _parseSampathBank(
          rawSms: rawSms,
          workingSms: workingSms,
          detection: detection,
          idKey: idKey,
        );
      case SmsBankFormat.unknown:
        if (!isLiveNotification || !isOpenSenderFallbackActive) {
          return SmsParseResult.failure(
            detection: detection,
            failureReason: SmsParseFailureReason.unsupportedBankFormat,
            errorMessage:
                'Unrecognized bank SMS format. Only supported bank alerts can '
                'be parsed.',
          );
        }
        return _parseOpenSenderNotification(
          rawSms: rawSms,
          workingSms: workingSms,
          detection: detection,
          idKey: idKey,
          sender: sender ?? '',
          fallbackTimestamp: fallbackTimestamp!,
        );
    }
  }
}
