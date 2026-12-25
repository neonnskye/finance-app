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

  // Supports ungrouped digits, international 3-digit grouping, and Sri Lankan
  // 2/3-digit grouping while avoiding partial prefix matches on malformed
  // numbers (e.g. "1,00.00", "1,00,00.00", "1,2345.00", or "10.1.2").
  static const String _amountNumberPattern =
      r'(?:[0-9]{1,3}(?:,[0-9]{3})+|[0-9]{1,2}(?:,[0-9]{2})+,[0-9]{3}|[0-9]+)(?:\.[0-9]+)?(?![0-9]|\.[0-9]|,[0-9,.])';

  static final RegExp _availableBalancePattern = RegExp(
    r'\b(?:Avl\.?\s*Bal|Available\s+Balance|Balance\s+available|Bal(?:ance)?)\b[:\s]*(?:(LKR|USD|Rs\.?|\$)\s*)?('
    '$_amountNumberPattern'
    r')',
    caseSensitive: false,
  );
  static final RegExp _balanceClausePattern = RegExp(
    r'\b(?:Avl\.?\s*Bal|Available\s+Balance|Balance\s+available|Bal(?:ance)?)\b[:\s]*(?:(?:LKR|USD|Rs\.?|\$)\s*)?(?:'
    '$_amountNumberPattern'
    r'|[-–—]+)?',
    caseSensitive: false,
  );
  static final RegExp _balanceTailPattern = RegExp(
    r'\b(?:Avl\.?\s*Bal|Available\s+Balance|Balance\s+available|Bal(?:ance)?)\b[:\s].*$',
    caseSensitive: false,
  );
  static final RegExp _referenceTailPattern = RegExp(
    r'\bRef(?:erence)?\b(?:\s*(?:#|:))?.*$',
    caseSensitive: false,
  );
  static final RegExp _trailingNoticePattern = RegExp(
    r'\b(?:Thank\s+you\s+for|Please\s+contact)\b.*$',
    caseSensitive: false,
  );

  static final RegExp _amountCurrencyPattern = RegExp(
    r'(?:\b(LKR|USD|Rs\.?)|(\$))\s*('
    '$_amountNumberPattern'
    r')',
    caseSensitive: false,
  );
  static final RegExp _suffixAmountCurrencyPattern = RegExp(
    r'(?<![0-9.,])\b('
    '$_amountNumberPattern'
    r')\s*(LKR|USD|Rs\.?)\b',
    caseSensitive: false,
  );

  static final RegExp _creditKeywordPattern = RegExp(
    r'\b(?:credited|credit(?!\s+card)|incoming\s+transfer|received|deposited|deposit|refund(?:ed)?|cashback\s+credited)\b',
    caseSensitive: false,
  );
  static final RegExp _debitKeywordPattern = RegExp(
    r'\b(?:debited|debit|deducted|withdrawal|withdrawn|pos\s+purchase|purchased|purchase|bill\s+payment|payment|paid|spent|charged)\b',
    caseSensitive: false,
  );
  static final RegExp _explicitCreditPhrasePattern = RegExp(
    r'\b(?:payment|amount|transfer|funds?)\s+received\b|\bpayment\s+of\b.*\breceived\b',
    caseSensitive: false,
  );
  static final RegExp _otpOrSecurityCodePattern = RegExp(
    r'\b(?:your\s+otp|otp\s+is|otp\b|one[\s-]?time\s+(?:password|pin|passcode)|verification\s+code|security\s+code|auth(?:entication)?\s+code|login\s+code|cvv)\b',
    caseSensitive: false,
  );
  static final RegExp _nonCompletedOrPromoPattern = RegExp(
    r'\b(?:payment\s+reminder|due\s+(?:on|by)|upcoming\s+(?:bill|payment)|scheduled\s+for|txn\s+failed|payment\s+failed|transaction\s+declined|declined|unsuccessful|insufficient\s+funds|promo\s+code|discount\s+of|cashback\s+offer|get\s+(?:rs\.?|lkr|usd|\$)\s*[0-9,.]+\s+off|e-statement)\b',
    caseSensitive: false,
  );
  static final RegExp _nonCompletedAttemptOrLoginPattern = RegExp(
    r"\b(?:attempted|use\s+code|to\s+approve|don'?t\s+share\s+this|do\s+not\s+share\s+(?:this\s+number|otp|pin|code)|logged\s+in|log\s*in\s+alert|sign[\s-]?in|card\s+blocked|has\s+been\s+blocked|update\s+your\s+.{0,40}\bapp|complete\s+the\s+update|google\s+play\s+store)\b",
    caseSensitive: false,
  );

  static final RegExp _bocTransactionPattern = RegExp(
    r'^(Online\s+Transfer\s+(Credit|Debit)|ATM\s+Withdrawal)\s+(Rs\.?|LKR)\s*(\S+?)(?=\.?(?:\s|$))\.?(?:\s+(To|From)\s+(?:A\/C|Acct|Account)(?:\s+No\.?)?\s+([*•X0-9-]+?)(?=\.?(?:\s|$))\.?)?(?:\s*\.?\s*Balance\s+available\s+(?:(Rs\.?|LKR)\s*)?(\S+?)(?=\.?(?:\s|$|-))\.?)?(?:\s*(?:-\s*)?Thank\s+you\s+for\s+banking\s+with\s+BOC\.?)?\s*$',
    caseSensitive: false,
  );
  static final RegExp _bocHeaderCheckPattern = RegExp(
    r'^(?:Online\s+Transfer\s+(?:Credit|Debit)|ATM\s+Withdrawal)\b',
    caseSensitive: false,
  );

  static final RegExp _combAnnualOrNamedDebitPattern = RegExp(
    r'^SMS\s+Alert\s+(.+?)\s+Debit\s+for\s+(Rs\.?|LKR|USD)\s*([^\s]+)\s+to\s+(\d{6,20})\s+at\s+(\d{1,2}:\d{2})\s+at\s+(.+?)\s*[.!?]?\s*$',
    caseSensitive: false,
  );
  static final RegExp _combCardPurchasePattern = RegExp(
    r'^Dear\s+Cardholder,\s+Purchase\s+at\s+(.+?)\s+for\s+(LKR|USD|Rs\.?)\s*([^\s]+)\s+on\s+(\d{1,2})/(\d{1,2})/(\d{2,4})\s+(\d{1,2}):(\d{2})\s*(AM|PM)\s+has\s+been\s+authori[sz]ed\s+on\s+your\s+debit\s+card\s+ending\s+(#?[*•X0-9]{2,})\s*[.!?]?\s*$',
    caseSensitive: false,
  );
  static final RegExp _combIncomingCreditPattern = RegExp(
    r'^Credit\s+for\s+(Rs\.?|LKR|USD)\s*([^\s]+)\s+to\s+(\d{6,20})\s+at\s+(\d{1,2}:\d{2})\s+at\s+(.+?)\s*[.!?]?\s*$',
    caseSensitive: false,
  );
  static final RegExp _combCardNetworkSplitPattern = RegExp(
    r'^(.*?)\s+(?:Visa(?:\s+Master(?:card)?)?|Master\s*Card|Mastercard)(?:\s+(.*))?$',
    caseSensitive: false,
  );

  static final RegExp _hnbStructuredAlertPattern = RegExp(
    r'^(?:HNB\s+SMS\s+ALERT\s*:\s*(INTERNET|PURCHASE)|TRANSACTION\s+REVERSAL)\s*,\s*(Debit\s+account|Credit\s+account|Account)\s*:\s*([^,\s]+)\s*,\s*Location\s*:\s*(.+?)\s*,\s*Amount(?:\(Approx\.\))?\s*:\s*([^\s,]+)\s+(LKR|USD|Rs\.?)\s*,\s*Av\.?Bal\s*:\s*([^\s,]+)\s+(LKR|USD|Rs\.?)\s*,\s*Date\s*:\s*(\d{2})\.(\d{2})\.(\d{2})\s*,\s*Time\s*:\s*(\d{2}):(\d{2})(?:\s*,\s*Hot\s*Line\s*:\s*[0-9\s+-]+)?\s*[.!?]?\s*$',
    caseSensitive: false,
  );

  static final RegExp _peoplesBankCdmAtmPattern = RegExp(
    r'^Dear\s+Sir/Madam,\s+Your\s+A/C\s+([0-9A-Za-z*.-]+)\s+has\s+been\s+(Credited|debited)\s+by\s+(Rs\.?|LKR|USD)\s*([^\s]+)\s+\((CDM|ATM)\s+@(\d{2}):(\d{2})\s+(\d{2})/(\d{2})/(\d{4})\s+at\s+([^)]+)\)\s*\.\s*\[Av_Bal:\s*(?:(Rs\.?|LKR|USD)\s*)?([^\s\]]+)\s+as\s+of\s+SMS\]\s*[.!?]?\s*$',
    caseSensitive: false,
  );

  static final RegExp _peoplesBankLankaPayPattern = RegExp(
    r'^LANKAPAY\s*-\s*ONLINE\s+Transfer\s+of\s+(LKR|USD|Rs\.?)\s*([^\s]+)\s+to\s+(?:A/C|Acct|Account)\s+([^\s]+)\s+on\s+(\d{4})-(\d{2})-(\d{2})\s+(\d{2}):(\d{2})\s+Ref\s+([A-Za-z0-9-]+)\s+is\s+successful\.\s+Call\s*Centre\s+1961\.?\s*$',
    caseSensitive: false,
  );

  static final RegExp _pabcTransactionPattern = RegExp(
    r'^Yr\s+A/C\s+([*•X0-9-]+)\s+(Debited|Credited)\s+(Rs\.?|LKR|USD)\s*([^\s:]+)\s*:\s*\[([^\]]+)\]\s+on\s+(\d{2})-(\d{2})\s+(\d{2}):(\d{2}):(\d{2})(?:\s+As\s+of\s+available\s+bal\s*:\s*(?:(Rs\.?|LKR|USD)\s*)?([^\s-]+))?(?:\s*-?\s*0114667222)?\s*[.!?]?\s*$',
    caseSensitive: false,
  );
  static final RegExp _pabcInnerTimestampPattern = RegExp(
    r'(?:^|/|\s)(\d{2})-(\d{2})-(\d{4})\s+(\d{2}):(\d{2}):(\d{2})(?:/|\s|$)',
  );

  static final RegExp _seylanTransactionPattern = RegExp(
    r'^Your\s+Account\s+([0-9A-Za-z*.-]+)\s+was\s+(debited|credited)\s+by\s+(LKR|USD|Rs\.?)\s*([^\s]+)\s+(.+?)\s+on\s+(\d{2})/(\d{2})/(\d{4})\s+(\d{2}):(\d{2}):(\d{2})\s*(AM|PM)\.\s*Thank\s+you\.\s+SEYLAN\s+SMS\s+ALERT\.?\s*$',
    caseSensitive: false,
  );

  static final RegExp _sampathSecurityFooterPattern = RegExp(
    r'\s*To\s+Inq\s+Call\s+0112303050\s+Get\s+protected\s*-\s*Do\s+not\s+Share\s+OTP\s*$',
    caseSensitive: false,
  );
  static final RegExp _sampathAtmDebitPattern = RegExp(
    r'^(LKR)\s+([^\s]+)\s+debited\s+from\s+AC\s+((?=[*•X0-9-]*\d)[*•X0-9-]+)\s+via\s+ATM\s+at\s+(.+?)\s+(\d{2})/(\d{2})/(\d{4})\s+(\d{2}):(\d{2}):(\d{2})\s*$',
    caseSensitive: false,
  );
  static final RegExp _sampathCreditPattern = RegExp(
    r'^(LKR)\s+([^\s]+)\s+credited\s+to\s+AC\s+((?=[*•X0-9-]*\d)[*•X0-9-]+)\s+for\s+(.+?)\s+(\d{2})/(\d{2})/(\d{4})\s+(\d{2}):(\d{2}):(\d{2})\s*$',
    caseSensitive: false,
  );
  static final RegExp _sampathMissingAmountHeaderPattern = RegExp(
    r'^LKR\s+(?:debited\s+from|credited\s+to)\b',
    caseSensitive: false,
  );

  static final RegExp _maskedAccountPattern = RegExp(
    r'\b(?:A\/C|Acct|Account|(?:Visa|Master\s*Card|Mastercard|Amex)(?:\s+Card)?|Card)(?:\s+(?:No\.?|Number|#):?)?\s+([*•X]{2,}(?:[\s\-]?[*•X0-9]+)*\d{3,4})\b',
    caseSensitive: false,
  );
  static final RegExp _endingCardPattern = RegExp(
    r'\b((?:Card|Account|A\/C|Acct)\s+ending\s+(?:in\s+)?\d{4})\b',
    caseSensitive: false,
  );

  static final RegExp _isoDatePattern = RegExp(
    r'\b(\d{4})-(\d{2})-(\d{2})(?:\s+(\d{2}):(\d{2})(?::(\d{2}))?)?\b',
  );
  static final RegExp _slashDatePattern = RegExp(
    r'\b(\d{2})/(\d{2})/(\d{4})(?:\s+(\d{2}):(\d{2})(?::(\d{2}))?)?\b',
  );
  static final RegExp _namedMonthDatePattern = RegExp(
    r'\b(\d{1,2})-([A-Za-z]{3})-(\d{4})(?:\s+(\d{2}):(\d{2})(?::(\d{2}))?)?\b',
  );

  static final RegExp _dashDescriptionPattern = RegExp(
    r'\s+-\s+(.+?)\s*[.!?]?\s*$',
  );
  static final RegExp _atMerchantPattern = RegExp(
    r'\bat\s+(.+?)(?=\s+on\s+\d{1,4}[-/]|[.!?]|$)',
    caseSensitive: false,
  );
  static final RegExp _toPayeePattern = RegExp(
    r'\bto\s+(.+?)(?=\s+(?:completed|approved|processed|on\s+\d{1,4}[-/])|[.!?]|$)',
    caseSensitive: false,
  );
  static final RegExp _fromSenderPattern = RegExp(
    r'\b(?:received\s+)?from\s+(?!(?:A\/C|Acct|Account|Card)\b)(.+?)(?=\s+on\s+\d{1,4}[-/]|[.!?]|$)',
    caseSensitive: false,
  );
  static final RegExp _leadingActionDescriptionPattern = RegExp(
    r'^(?:(?:Bank\s+of\s+Ceylon(?:\s*\(BOC\))?|BOC)\s*[:\-]\s*)?(.+?)\s+(?:Debit|Credit)\s+(?:LKR|USD|Rs\.?|\$)\b',
    caseSensitive: false,
  );
  static final RegExp _forPurposePattern = RegExp(
    r'\bfor\s+(.+?)(?=\s+(?:via|using|on\s+\d{1,4}[-/])|[.!?]|$)',
    caseSensitive: false,
  );

  static const Map<String, int> _monthMap = {
    'jan': 1,
    'feb': 2,
    'mar': 3,
    'apr': 4,
    'may': 5,
    'jun': 6,
    'jul': 7,
    'aug': 8,
    'sep': 9,
    'oct': 10,
    'nov': 11,
    'dec': 12,
  };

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

  SmsParseResult _parseBankOfCeylon({
    required String rawSms,
    required String workingSms,
    required BankFormatDetectionResult detection,
    required String idKey,
    required DateTime? fallbackTimestamp,
  }) {
    if (_isNonTransactionMessage(workingSms)) {
      return SmsParseResult.failure(
        detection: detection,
        failureReason: SmsParseFailureReason.nonTransactionMessage,
        errorMessage:
            'Bank of Ceylon message is an OTP, notice, failed alert, or '
            'promotion.',
      );
    }

    final RegExpMatch? match = _bocTransactionPattern.firstMatch(workingSms);
    if (match == null) {
      final bool hasForeignCurrencyAmount = RegExp(
        r'(?:\b(?:USD|EUR|GBP)\s*[0-9]|[€£]\s*[0-9])',
        caseSensitive: false,
      ).hasMatch(workingSms);
      final bool looksLikeMissingAmount =
          _bocHeaderCheckPattern.hasMatch(workingSms) &&
          !hasForeignCurrencyAmount &&
          !_amountCurrencyPattern.hasMatch(workingSms);
      return SmsParseResult.failure(
        detection: detection,
        failureReason: looksLikeMissingAmount
            ? SmsParseFailureReason.missingAmount
            : SmsParseFailureReason.unsupportedBankFormat,
        errorMessage: looksLikeMissingAmount
            ? 'Could not extract a valid Bank of Ceylon transaction amount.'
            : 'Message does not match a supported Bank of Ceylon transaction '
                  'template.',
      );
    }

    final String actionHeader = match.group(1)!;
    final String? directionToken = match.group(2)?.toLowerCase();
    final String currencyToken = match.group(3)!;
    final String rawAmount = match.group(4)!;
    final String? preposition = match.group(5)?.toLowerCase();
    final String? rawAccountRef = match.group(6)?.trim();
    final String? balanceCurrencyToken = match.group(7);
    final String? rawBalance = match.group(8);

    final bool isAtmWithdrawal = actionHeader.toLowerCase().startsWith('atm');
    final SmsTransactionType transactionType =
        (!isAtmWithdrawal && directionToken == 'credit')
        ? SmsTransactionType.credit
        : SmsTransactionType.debit;

    if ((transactionType == SmsTransactionType.credit &&
            preposition == 'from') ||
        (transactionType == SmsTransactionType.debit && preposition == 'to')) {
      return SmsParseResult.failure(
        detection: detection,
        failureReason: SmsParseFailureReason.unsupportedBankFormat,
        errorMessage:
            'Bank of Ceylon transfer direction does not match account clause.',
      );
    }

    final ({double amount, int amountMinor, String currency})? money =
        _parseMoneyTokens(rawCurrency: currencyToken, rawAmount: rawAmount);
    if (money == null) {
      return SmsParseResult.failure(
        detection: detection,
        failureReason: SmsParseFailureReason.missingAmount,
        errorMessage: 'Could not extract a valid Bank of Ceylon amount.',
      );
    }

    final ({double major, int minor})? availableBalance =
        _parseNonNegativeBalance(
          balanceCurrencyToken,
          rawBalance,
          fallbackCurrency: money.currency,
        );

    final String description = isAtmWithdrawal
        ? 'ATM Withdrawal'
        : 'Online Transfer';
    final String? accountReference =
        (rawAccountRef != null && rawAccountRef.isNotEmpty)
        ? rawAccountRef
        : null;

    final double confidence = confidenceEvaluator.evaluateDeterministic(
      detectionConfidence: detection.confidence,
      transactionType: transactionType,
      accountReference: accountReference,
      occurredAt: fallbackTimestamp,
    );

    return SmsParseResult.success(
      detection: detection,
      transaction: ParsedSmsTransaction(
        id: (idGenerator ?? _defaultIdGenerator)(idKey, rawSms),
        transactionType: transactionType,
        amount: money.amount,
        amountMinor: money.amountMinor,
        currency: money.currency,
        bankName: detection.bankName,
        bankFormat: detection.format,
        accountReference: accountReference,
        transactionReference: SmsDuplicateDetector.extractTransactionReference(
          rawSms: rawSms,
          description: description,
          bankFormat: detection.format,
        ),
        availableBalance: availableBalance?.major,
        availableBalanceMinor: availableBalance?.minor,
        description: description,
        occurredAt: fallbackTimestamp,
        rawSms: rawSms,
        confidence: confidence,
      ),
    );
  }

  SmsParseResult _parseCommercialBank({
    required String rawSms,
    required String workingSms,
    required BankFormatDetectionResult detection,
    required String idKey,
    required DateTime? fallbackTimestamp,
  }) {
    if (_isNonTransactionMessage(workingSms)) {
      return SmsParseResult.failure(
        detection: detection,
        failureReason: SmsParseFailureReason.nonTransactionMessage,
        errorMessage:
            'Commercial Bank notification is an OTP approval, transfer '
            'attempt, notice, or promotion.',
      );
    }

    final RegExpMatch? namedDebitMatch = _combAnnualOrNamedDebitPattern
        .firstMatch(workingSms);
    if (namedDebitMatch != null) {
      final String label = _cleanDescription(namedDebitMatch.group(1)!);
      final ({double amount, int amountMinor, String currency})? money =
          _parseMoneyTokens(
            rawCurrency: namedDebitMatch.group(2),
            rawAmount: namedDebitMatch.group(3),
          );
      if (money == null) {
        return SmsParseResult.failure(
          detection: detection,
          failureReason: SmsParseFailureReason.missingAmount,
          errorMessage: 'Could not extract a valid Commercial Bank amount.',
        );
      }

      final String accountReference = namedDebitMatch.group(4)!.trim();
      final ({int hour, int minute})? time = _parseHourMinute24(
        namedDebitMatch.group(5)!,
      );
      if (time == null) {
        return SmsParseResult.failure(
          detection: detection,
          failureReason: SmsParseFailureReason.unsupportedBankFormat,
          errorMessage: 'Invalid timestamp in Commercial Bank debit alert.',
        );
      }
      final String location = _cleanDescription(namedDebitMatch.group(6)!);
      if (label.isEmpty) {
        return SmsParseResult.failure(
          detection: detection,
          failureReason: SmsParseFailureReason.missingDescription,
          errorMessage: 'Missing Commercial Bank debit description.',
        );
      }

      final String description = location.isNotEmpty
          ? '$label · $location'
          : label;
      final DateTime? occurredAt = _combineNotificationDateWithTime(
        fallbackTimestamp,
        time.hour,
        time.minute,
      );

      return SmsParseResult.success(
        detection: detection,
        transaction: ParsedSmsTransaction(
          id: (idGenerator ?? _defaultIdGenerator)(idKey, rawSms),
          transactionType: SmsTransactionType.debit,
          amount: money.amount,
          amountMinor: money.amountMinor,
          currency: money.currency,
          bankName: detection.bankName,
          bankFormat: detection.format,
          accountReference: accountReference,
          availableBalance: null,
          availableBalanceMinor: null,
          description: description,
          occurredAt: occurredAt,
          rawSms: rawSms,
          confidence: confidenceEvaluator.evaluateDeterministic(
            detectionConfidence: detection.confidence,
            transactionType: SmsTransactionType.debit,
            accountReference: accountReference,
            occurredAt: occurredAt,
          ),
        ),
      );
    }

    final RegExpMatch? cardPurchaseMatch = _combCardPurchasePattern.firstMatch(
      workingSms,
    );
    if (cardPurchaseMatch != null) {
      final String description = _formatCombMerchantAndLocation(
        cardPurchaseMatch.group(1)!,
      );
      if (description.isEmpty) {
        return SmsParseResult.failure(
          detection: detection,
          failureReason: SmsParseFailureReason.missingDescription,
          errorMessage: 'Missing merchant name in Commercial Bank card alert.',
        );
      }

      final ({double amount, int amountMinor, String currency})? money =
          _parseMoneyTokens(
            rawCurrency: cardPurchaseMatch.group(2),
            rawAmount: cardPurchaseMatch.group(3),
          );
      if (money == null) {
        return SmsParseResult.failure(
          detection: detection,
          failureReason: SmsParseFailureReason.missingAmount,
          errorMessage:
              'Could not extract a valid Commercial Bank card purchase amount.',
        );
      }

      final DateTime? occurredAt = _parseDayMonthYearTime12h(
        dayRaw: cardPurchaseMatch.group(4)!,
        monthRaw: cardPurchaseMatch.group(5)!,
        yearRaw: cardPurchaseMatch.group(6)!,
        hourRaw: cardPurchaseMatch.group(7)!,
        minuteRaw: cardPurchaseMatch.group(8)!,
        meridiemRaw: cardPurchaseMatch.group(9)!,
      );
      if (occurredAt == null) {
        return SmsParseResult.failure(
          detection: detection,
          failureReason: SmsParseFailureReason.unsupportedBankFormat,
          errorMessage: 'Invalid date or time in Commercial Bank card alert.',
        );
      }

      final String? cardReference = cardPurchaseMatch.group(10)?.trim();
      final String? accountReference =
          (cardReference != null && cardReference.isNotEmpty)
          ? cardReference
          : null;

      return SmsParseResult.success(
        detection: detection,
        transaction: ParsedSmsTransaction(
          id: (idGenerator ?? _defaultIdGenerator)(idKey, rawSms),
          transactionType: SmsTransactionType.debit,
          amount: money.amount,
          amountMinor: money.amountMinor,
          currency: money.currency,
          bankName: detection.bankName,
          bankFormat: detection.format,
          accountReference: accountReference,
          availableBalance: null,
          availableBalanceMinor: null,
          description: description,
          occurredAt: occurredAt,
          rawSms: rawSms,
          confidence: confidenceEvaluator.evaluateDeterministic(
            detectionConfidence: detection.confidence,
            transactionType: SmsTransactionType.debit,
            accountReference: accountReference,
            occurredAt: occurredAt,
          ),
        ),
      );
    }

    final RegExpMatch? incomingCreditMatch = _combIncomingCreditPattern
        .firstMatch(workingSms);
    if (incomingCreditMatch != null) {
      final ({double amount, int amountMinor, String currency})? money =
          _parseMoneyTokens(
            rawCurrency: incomingCreditMatch.group(1),
            rawAmount: incomingCreditMatch.group(2),
          );
      if (money == null) {
        return SmsParseResult.failure(
          detection: detection,
          failureReason: SmsParseFailureReason.missingAmount,
          errorMessage:
              'Could not extract a valid Commercial Bank credit amount.',
        );
      }

      final String accountReference = incomingCreditMatch.group(3)!.trim();
      final ({int hour, int minute})? time = _parseHourMinute24(
        incomingCreditMatch.group(4)!,
      );
      if (time == null) {
        return SmsParseResult.failure(
          detection: detection,
          failureReason: SmsParseFailureReason.unsupportedBankFormat,
          errorMessage: 'Invalid timestamp in Commercial Bank credit alert.',
        );
      }
      final String location = _cleanDescription(incomingCreditMatch.group(5)!);
      final String description = location.isNotEmpty
          ? 'Incoming Credit · $location'
          : 'Incoming Credit';
      final DateTime? occurredAt = _combineNotificationDateWithTime(
        fallbackTimestamp,
        time.hour,
        time.minute,
      );

      return SmsParseResult.success(
        detection: detection,
        transaction: ParsedSmsTransaction(
          id: (idGenerator ?? _defaultIdGenerator)(idKey, rawSms),
          transactionType: SmsTransactionType.credit,
          amount: money.amount,
          amountMinor: money.amountMinor,
          currency: money.currency,
          bankName: detection.bankName,
          bankFormat: detection.format,
          accountReference: accountReference,
          availableBalance: null,
          availableBalanceMinor: null,
          description: description,
          occurredAt: occurredAt,
          rawSms: rawSms,
          confidence: confidenceEvaluator.evaluateDeterministic(
            detectionConfidence: detection.confidence,
            transactionType: SmsTransactionType.credit,
            accountReference: accountReference,
            occurredAt: occurredAt,
          ),
        ),
      );
    }

    return SmsParseResult.failure(
      detection: detection,
      failureReason: SmsParseFailureReason.unsupportedBankFormat,
      errorMessage:
          'Message does not match a supported Commercial Bank transaction '
          'template.',
    );
  }

  SmsParseResult _parseHattonNationalBank({
    required String rawSms,
    required String workingSms,
    required BankFormatDetectionResult detection,
    required String idKey,
  }) {
    if (_isNonTransactionMessage(workingSms)) {
      return SmsParseResult.failure(
        detection: detection,
        failureReason: SmsParseFailureReason.nonTransactionMessage,
        errorMessage:
            'Hatton National Bank notification is an OTP, notice, failed '
            'alert, or promotion.',
      );
    }

    final RegExpMatch? match = _hnbStructuredAlertPattern.firstMatch(
      workingSms,
    );
    if (match == null) {
      return SmsParseResult.failure(
        detection: detection,
        failureReason: SmsParseFailureReason.unsupportedBankFormat,
        errorMessage:
            'Message does not match a supported Hatton National Bank '
            'transaction template.',
      );
    }

    final String? alertKind = match.group(1)?.toUpperCase();
    final String accountLabel = match.group(2)!.toLowerCase();
    final SmsTransactionType transactionType;
    if (alertKind == null) {
      // TRANSACTION REVERSAL header requires explicit Credit account wording.
      if (!accountLabel.startsWith('credit')) {
        return SmsParseResult.failure(
          detection: detection,
          failureReason: SmsParseFailureReason.unsupportedBankFormat,
          errorMessage:
              'Hatton National Bank reversal direction is inconsistent.',
        );
      }
      transactionType = SmsTransactionType.credit;
    } else if (alertKind == 'PURCHASE') {
      if (!accountLabel.startsWith('debit')) {
        return SmsParseResult.failure(
          detection: detection,
          failureReason: SmsParseFailureReason.unsupportedBankFormat,
          errorMessage:
              'Hatton National Bank purchase alert lacks explicit debit '
              'direction.',
        );
      }
      transactionType = SmsTransactionType.debit;
    } else {
      // HNB INTERNET alerts omit debit/credit unless explicitly labelled.
      if (accountLabel.startsWith('debit')) {
        transactionType = SmsTransactionType.debit;
      } else if (accountLabel.startsWith('credit')) {
        transactionType = SmsTransactionType.credit;
      } else {
        transactionType = SmsTransactionType.unknown;
      }
    }

    final String? accountReference = match.group(3)?.trim();
    final String cleanedLocation = _normalizeHnbLocation(match.group(4)!);
    if (cleanedLocation.isEmpty) {
      return SmsParseResult.failure(
        detection: detection,
        failureReason: SmsParseFailureReason.missingDescription,
        errorMessage:
            'Missing merchant or location in Hatton National Bank alert.',
      );
    }

    final ({double amount, int amountMinor, String currency})? money =
        _parseMoneyTokens(
          rawCurrency: match.group(6),
          rawAmount: match.group(5),
        );
    if (money == null) {
      return SmsParseResult.failure(
        detection: detection,
        failureReason: SmsParseFailureReason.missingAmount,
        errorMessage: 'Could not extract a valid Hatton National Bank amount.',
      );
    }

    final ({double major, int minor})? availableBalance =
        _parseNonNegativeBalance(
          match.group(8),
          match.group(7),
          fallbackCurrency: money.currency,
        );

    final int? day = int.tryParse(match.group(9)!);
    final int? month = int.tryParse(match.group(10)!);
    final int? yearShort = int.tryParse(match.group(11)!);
    final int? hour = int.tryParse(match.group(12)!);
    final int? minute = int.tryParse(match.group(13)!);
    final DateTime? occurredAt =
        (day != null &&
            month != null &&
            yearShort != null &&
            hour != null &&
            minute != null)
        ? _buildValidDateTime(
            year: 2000 + yearShort,
            month: month,
            day: day,
            hour: hour,
            minute: minute,
            second: 0,
          )
        : null;
    if (occurredAt == null) {
      return SmsParseResult.failure(
        detection: detection,
        failureReason: SmsParseFailureReason.unsupportedBankFormat,
        errorMessage: 'Invalid date or time in Hatton National Bank alert.',
      );
    }

    final String description = switch (alertKind) {
      null => 'Reversal · $cleanedLocation',
      'INTERNET' => 'Internet · $cleanedLocation',
      _ => cleanedLocation,
    };

    // Ambiguous HNB Internet alerts keep low confidence (< 0.75) so review is
    // required and Auto-Sync / quick Accept never confirm an unverified guess.
    final double confidence = confidenceEvaluator.evaluateDeterministic(
      detectionConfidence: detection.confidence,
      transactionType: transactionType,
      accountReference: accountReference,
      occurredAt: occurredAt,
      forceAmbiguousDirectionConfidence:
          transactionType == SmsTransactionType.unknown,
    );

    return SmsParseResult.success(
      detection: detection,
      transaction: ParsedSmsTransaction(
        id: (idGenerator ?? _defaultIdGenerator)(idKey, rawSms),
        transactionType: transactionType,
        amount: money.amount,
        amountMinor: money.amountMinor,
        currency: money.currency,
        bankName: detection.bankName,
        bankFormat: detection.format,
        accountReference:
            (accountReference != null && accountReference.isNotEmpty)
            ? accountReference
            : null,
        availableBalance: availableBalance?.major,
        availableBalanceMinor: availableBalance?.minor,
        description: description,
        occurredAt: occurredAt,
        rawSms: rawSms,
        confidence: confidence,
      ),
    );
  }

  SmsParseResult _parsePeoplesBank({
    required String rawSms,
    required String workingSms,
    required BankFormatDetectionResult detection,
    required String idKey,
  }) {
    if (_isNonTransactionMessage(workingSms)) {
      return SmsParseResult.failure(
        detection: detection,
        failureReason: SmsParseFailureReason.nonTransactionMessage,
        errorMessage:
            "People's Bank notification is an OTP, notice, failed alert, or "
            'promotion.',
      );
    }

    final RegExpMatch? cdmAtmMatch = _peoplesBankCdmAtmPattern.firstMatch(
      workingSms,
    );
    if (cdmAtmMatch != null) {
      final String accountReference = cdmAtmMatch.group(1)!.trim();
      final String directionWord = cdmAtmMatch.group(2)!.toLowerCase();
      final SmsTransactionType transactionType = directionWord == 'credited'
          ? SmsTransactionType.credit
          : SmsTransactionType.debit;

      final ({double amount, int amountMinor, String currency})? money =
          _parseMoneyTokens(
            rawCurrency: cdmAtmMatch.group(3),
            rawAmount: cdmAtmMatch.group(4),
          );
      if (money == null) {
        return SmsParseResult.failure(
          detection: detection,
          failureReason: SmsParseFailureReason.missingAmount,
          errorMessage: "Could not extract a valid People's Bank amount.",
        );
      }

      final String channel = cdmAtmMatch.group(5)!.toUpperCase();
      final int? hour = int.tryParse(cdmAtmMatch.group(6)!);
      final int? minute = int.tryParse(cdmAtmMatch.group(7)!);
      final int? day = int.tryParse(cdmAtmMatch.group(8)!);
      final int? month = int.tryParse(cdmAtmMatch.group(9)!);
      final int? year = int.tryParse(cdmAtmMatch.group(10)!);
      final DateTime? occurredAt =
          (day != null &&
              month != null &&
              year != null &&
              hour != null &&
              minute != null)
          ? _buildValidDateTime(
              year: year,
              month: month,
              day: day,
              hour: hour,
              minute: minute,
              second: 0,
            )
          : null;
      if (occurredAt == null) {
        return SmsParseResult.failure(
          detection: detection,
          failureReason: SmsParseFailureReason.unsupportedBankFormat,
          errorMessage: "Invalid date or time in People's Bank alert.",
        );
      }

      final String location = _cleanDescription(cdmAtmMatch.group(11)!);
      final String description = location.isNotEmpty
          ? '$channel · $location'
          : channel;
      final ({double major, int minor})? availableBalance =
          _parseNonNegativeBalance(
            cdmAtmMatch.group(12),
            cdmAtmMatch.group(13),
            fallbackCurrency: money.currency,
          );

      return SmsParseResult.success(
        detection: detection,
        transaction: ParsedSmsTransaction(
          id: (idGenerator ?? _defaultIdGenerator)(idKey, rawSms),
          transactionType: transactionType,
          amount: money.amount,
          amountMinor: money.amountMinor,
          currency: money.currency,
          bankName: detection.bankName,
          bankFormat: detection.format,
          accountReference: accountReference,
          availableBalance: availableBalance?.major,
          availableBalanceMinor: availableBalance?.minor,
          description: description,
          occurredAt: occurredAt,
          rawSms: rawSms,
          confidence: confidenceEvaluator.evaluateDeterministic(
            detectionConfidence: detection.confidence,
            transactionType: transactionType,
            accountReference: accountReference,
            occurredAt: occurredAt,
          ),
        ),
      );
    }

    final RegExpMatch? lankaPayMatch = _peoplesBankLankaPayPattern.firstMatch(
      workingSms,
    );
    if (lankaPayMatch != null) {
      final ({double amount, int amountMinor, String currency})? money =
          _parseMoneyTokens(
            rawCurrency: lankaPayMatch.group(1),
            rawAmount: lankaPayMatch.group(2),
          );
      if (money == null) {
        return SmsParseResult.failure(
          detection: detection,
          failureReason: SmsParseFailureReason.missingAmount,
          errorMessage:
              "Could not extract a valid People's Bank LankaPay amount.",
        );
      }

      final String destinationAccount = lankaPayMatch.group(3)!.trim();
      final int? year = int.tryParse(lankaPayMatch.group(4)!);
      final int? month = int.tryParse(lankaPayMatch.group(5)!);
      final int? day = int.tryParse(lankaPayMatch.group(6)!);
      final int? hour = int.tryParse(lankaPayMatch.group(7)!);
      final int? minute = int.tryParse(lankaPayMatch.group(8)!);
      final DateTime? occurredAt =
          (day != null &&
              month != null &&
              year != null &&
              hour != null &&
              minute != null)
          ? _buildValidDateTime(
              year: year,
              month: month,
              day: day,
              hour: hour,
              minute: minute,
              second: 0,
            )
          : null;
      if (occurredAt == null) {
        return SmsParseResult.failure(
          detection: detection,
          failureReason: SmsParseFailureReason.unsupportedBankFormat,
          errorMessage: "Invalid date or time in People's Bank LankaPay alert.",
        );
      }

      final String reference = lankaPayMatch.group(9)!.trim();
      final String description =
          'LankaPay Online Transfer to A/C $destinationAccount · '
          'Ref $reference';

      // The account number after "to A/C" is the recipient destination
      // account, so leave source accountReference null to avoid matching a
      // configured user account against the payee account digits.
      return SmsParseResult.success(
        detection: detection,
        transaction: ParsedSmsTransaction(
          id: (idGenerator ?? _defaultIdGenerator)(idKey, rawSms),
          transactionType: SmsTransactionType.debit,
          amount: money.amount,
          amountMinor: money.amountMinor,
          currency: money.currency,
          bankName: detection.bankName,
          bankFormat: detection.format,
          accountReference: null,
          transactionReference:
              SmsDuplicateDetector.normalizeTransactionReference(reference),
          availableBalance: null,
          availableBalanceMinor: null,
          description: description,
          occurredAt: occurredAt,
          rawSms: rawSms,
          confidence: confidenceEvaluator.evaluateDeterministic(
            detectionConfidence: detection.confidence,
            transactionType: SmsTransactionType.debit,
            accountReference: null,
            occurredAt: occurredAt,
          ),
        ),
      );
    }

    return SmsParseResult.failure(
      detection: detection,
      failureReason: SmsParseFailureReason.unsupportedBankFormat,
      errorMessage:
          "Message does not match a supported People's Bank transaction "
          'template.',
    );
  }

  static String _normalizeHnbLocation(String rawLocation) {
    final String collapsed = rawLocation.trim().replaceAll(RegExp(r'\s+'), ' ');
    return _cleanDescription(collapsed.replaceAll(RegExp(r'\s*,\s*'), ', '));
  }

  SmsParseResult _parsePanAsiaBank({
    required String rawSms,
    required String workingSms,
    required BankFormatDetectionResult detection,
    required String idKey,
    required DateTime? fallbackTimestamp,
  }) {
    if (_isNonTransactionMessage(workingSms)) {
      return SmsParseResult.failure(
        detection: detection,
        failureReason: SmsParseFailureReason.nonTransactionMessage,
        errorMessage:
            'Pan Asia Bank notification is an OTP, notice, failed alert, or '
            'promotion.',
      );
    }

    final RegExpMatch? match = _pabcTransactionPattern.firstMatch(workingSms);
    if (match == null) {
      return SmsParseResult.failure(
        detection: detection,
        failureReason: SmsParseFailureReason.unsupportedBankFormat,
        errorMessage:
            'Message does not match a supported Pan Asia Bank transaction '
            'template.',
      );
    }

    final String accountReference = match.group(1)!.trim();
    final SmsTransactionType transactionType =
        match.group(2)!.toLowerCase() == 'credited'
        ? SmsTransactionType.credit
        : SmsTransactionType.debit;

    final ({double amount, int amountMinor, String currency})? money =
        _parseMoneyTokens(
          rawCurrency: match.group(3),
          rawAmount: match.group(4),
        );
    if (money == null) {
      return SmsParseResult.failure(
        detection: detection,
        failureReason: SmsParseFailureReason.missingAmount,
        errorMessage: 'Could not extract a valid Pan Asia Bank amount.',
      );
    }

    final String description = match.group(5)!.trim();
    if (description.isEmpty) {
      return SmsParseResult.failure(
        detection: detection,
        failureReason: SmsParseFailureReason.missingDescription,
        errorMessage: 'Missing transaction description in Pan Asia Bank alert.',
      );
    }

    final int? outerDay = int.tryParse(match.group(6)!);
    final int? outerMonth = int.tryParse(match.group(7)!);
    final int? outerHour = int.tryParse(match.group(8)!);
    final int? outerMinute = int.tryParse(match.group(9)!);
    final int? outerSecond = int.tryParse(match.group(10)!);
    if (outerDay == null ||
        outerMonth == null ||
        outerHour == null ||
        outerMinute == null ||
        outerSecond == null ||
        _buildValidDateTime(
              year: 2024,
              month: outerMonth,
              day: outerDay,
              hour: outerHour,
              minute: outerMinute,
              second: outerSecond,
            ) ==
            null) {
      return SmsParseResult.failure(
        detection: detection,
        failureReason: SmsParseFailureReason.unsupportedBankFormat,
        errorMessage:
            'Invalid notification date or time in Pan Asia Bank alert.',
      );
    }

    DateTime? occurredAt;
    final RegExpMatch? innerMatch = _pabcInnerTimestampPattern.firstMatch(
      description,
    );
    if (innerMatch != null) {
      final int? innerDay = int.tryParse(innerMatch.group(1)!);
      final int? innerMonth = int.tryParse(innerMatch.group(2)!);
      final int? innerYear = int.tryParse(innerMatch.group(3)!);
      final int? innerHour = int.tryParse(innerMatch.group(4)!);
      final int? innerMinute = int.tryParse(innerMatch.group(5)!);
      final int? innerSecond = int.tryParse(innerMatch.group(6)!);
      occurredAt =
          (innerDay != null &&
              innerMonth != null &&
              innerYear != null &&
              innerHour != null &&
              innerMinute != null &&
              innerSecond != null)
          ? _buildValidDateTime(
              year: innerYear,
              month: innerMonth,
              day: innerDay,
              hour: innerHour,
              minute: innerMinute,
              second: innerSecond,
            )
          : null;
      if (occurredAt == null) {
        return SmsParseResult.failure(
          detection: detection,
          failureReason: SmsParseFailureReason.unsupportedBankFormat,
          errorMessage:
              'Invalid transaction date or time in Pan Asia Bank description.',
        );
      }
    } else if (fallbackTimestamp != null) {
      occurredAt = _resolveYearBoundaryDateTime(
        referenceTimestamp: fallbackTimestamp,
        day: outerDay,
        month: outerMonth,
        hour: outerHour,
        minute: outerMinute,
        second: outerSecond,
      );
      if (occurredAt == null) {
        return SmsParseResult.failure(
          detection: detection,
          failureReason: SmsParseFailureReason.unsupportedBankFormat,
          errorMessage:
              'Notification date is not valid around the reference year in '
              'Pan Asia Bank alert.',
        );
      }
    }

    final ({double major, int minor})? availableBalance =
        _parseNonNegativeBalance(
          match.group(11),
          match.group(12),
          fallbackCurrency: money.currency,
        );

    return SmsParseResult.success(
      detection: detection,
      transaction: ParsedSmsTransaction(
        id: (idGenerator ?? _defaultIdGenerator)(idKey, rawSms),
        transactionType: transactionType,
        amount: money.amount,
        amountMinor: money.amountMinor,
        currency: money.currency,
        bankName: detection.bankName,
        bankFormat: detection.format,
        accountReference: accountReference,
        transactionReference: SmsDuplicateDetector.extractTransactionReference(
          rawSms: rawSms,
          description: description,
          bankFormat: detection.format,
        ),
        availableBalance: availableBalance?.major,
        availableBalanceMinor: availableBalance?.minor,
        description: description,
        occurredAt: occurredAt,
        rawSms: rawSms,
        confidence: confidenceEvaluator.evaluateDeterministic(
          detectionConfidence: detection.confidence,
          transactionType: transactionType,
          accountReference: accountReference,
          occurredAt: occurredAt,
        ),
      ),
    );
  }

  SmsParseResult _parseSeylanBank({
    required String rawSms,
    required String workingSms,
    required BankFormatDetectionResult detection,
    required String idKey,
  }) {
    if (_isNonTransactionMessage(workingSms)) {
      return SmsParseResult.failure(
        detection: detection,
        failureReason: SmsParseFailureReason.nonTransactionMessage,
        errorMessage:
            'Seylan Bank notification is an OTP, login alert, app update, '
            'notice, or promotion.',
      );
    }

    final RegExpMatch? match = _seylanTransactionPattern.firstMatch(workingSms);
    if (match == null) {
      return SmsParseResult.failure(
        detection: detection,
        failureReason: SmsParseFailureReason.unsupportedBankFormat,
        errorMessage:
            'Message does not match a supported Seylan Bank transaction '
            'template.',
      );
    }

    final String accountReference = match.group(1)!.trim();
    final SmsTransactionType transactionType =
        match.group(2)!.toLowerCase() == 'credited'
        ? SmsTransactionType.credit
        : SmsTransactionType.debit;

    final ({double amount, int amountMinor, String currency})? money =
        _parseMoneyTokens(
          rawCurrency: match.group(3),
          rawAmount: match.group(4),
        );
    if (money == null) {
      return SmsParseResult.failure(
        detection: detection,
        failureReason: SmsParseFailureReason.missingAmount,
        errorMessage: 'Could not extract a valid Seylan Bank amount.',
      );
    }

    final String rawChannelDescription = match.group(5)!.trim();
    final bool contradictsDebit =
        transactionType == SmsTransactionType.credit &&
        RegExp(
          r'^DEBIT\b',
          caseSensitive: false,
        ).hasMatch(rawChannelDescription);
    final bool contradictsCredit =
        transactionType == SmsTransactionType.debit &&
        RegExp(
          r'^CREDIT\b',
          caseSensitive: false,
        ).hasMatch(rawChannelDescription);
    if (contradictsDebit || contradictsCredit) {
      return SmsParseResult.failure(
        detection: detection,
        failureReason: SmsParseFailureReason.unsupportedBankFormat,
        errorMessage: 'Seylan Bank transaction direction is inconsistent.',
      );
    }

    final String description = _cleanDescription(
      rawChannelDescription.replaceFirst(
        RegExp(r'^(?:DEBIT|CREDIT)\s*-\s*', caseSensitive: false),
        '',
      ),
    );
    if (description.isEmpty) {
      return SmsParseResult.failure(
        detection: detection,
        failureReason: SmsParseFailureReason.missingDescription,
        errorMessage: 'Missing description in Seylan Bank alert.',
      );
    }

    final DateTime? occurredAt = _parseDayMonthYearTime12h(
      dayRaw: match.group(6)!,
      monthRaw: match.group(7)!,
      yearRaw: match.group(8)!,
      hourRaw: match.group(9)!,
      minuteRaw: match.group(10)!,
      secondRaw: match.group(11)!,
      meridiemRaw: match.group(12)!,
    );
    if (occurredAt == null) {
      return SmsParseResult.failure(
        detection: detection,
        failureReason: SmsParseFailureReason.unsupportedBankFormat,
        errorMessage: 'Invalid date or time in Seylan Bank alert.',
      );
    }

    return SmsParseResult.success(
      detection: detection,
      transaction: ParsedSmsTransaction(
        id: (idGenerator ?? _defaultIdGenerator)(idKey, rawSms),
        transactionType: transactionType,
        amount: money.amount,
        amountMinor: money.amountMinor,
        currency: money.currency,
        bankName: detection.bankName,
        bankFormat: detection.format,
        accountReference: accountReference,
        availableBalance: null,
        availableBalanceMinor: null,
        description: description,
        occurredAt: occurredAt,
        rawSms: rawSms,
        confidence: confidenceEvaluator.evaluateDeterministic(
          detectionConfidence: detection.confidence,
          transactionType: transactionType,
          accountReference: accountReference,
          occurredAt: occurredAt,
        ),
      ),
    );
  }

  SmsParseResult _parseSampathBank({
    required String rawSms,
    required String workingSms,
    required BankFormatDetectionResult detection,
    required String idKey,
  }) {
    final RegExpMatch? footerMatch = _sampathSecurityFooterPattern.firstMatch(
      workingSms,
    );
    // Strip only the exact confirmed trailing Sampath security footer into a
    // temporary string so real OTPs (including any carrying that footer)
    // remain rejected by _isNonTransactionMessage while rawSms stays verbatim.
    final String workingText = footerMatch != null
        ? workingSms.substring(0, footerMatch.start).trim()
        : workingSms;

    if (_isNonTransactionMessage(workingText)) {
      return SmsParseResult.failure(
        detection: detection,
        failureReason: SmsParseFailureReason.nonTransactionMessage,
        errorMessage:
            '${detection.bankName} notification is an OTP, attempt, '
            'reminder, failed notice, or promotion.',
      );
    }

    if (footerMatch == null || workingText.isEmpty) {
      return SmsParseResult.failure(
        detection: detection,
        failureReason: SmsParseFailureReason.unsupportedBankFormat,
        errorMessage:
            'Message does not match a supported Sampath Bank transaction '
            'template.',
      );
    }

    final RegExpMatch? debitMatch = _sampathAtmDebitPattern.firstMatch(
      workingText,
    );
    final RegExpMatch? creditMatch = debitMatch == null
        ? _sampathCreditPattern.firstMatch(workingText)
        : null;
    final RegExpMatch? match = debitMatch ?? creditMatch;

    if (match == null) {
      final bool looksLikeMissingAmount = _sampathMissingAmountHeaderPattern
          .hasMatch(workingText);
      return SmsParseResult.failure(
        detection: detection,
        failureReason: looksLikeMissingAmount
            ? SmsParseFailureReason.missingAmount
            : SmsParseFailureReason.unsupportedBankFormat,
        errorMessage: looksLikeMissingAmount
            ? 'Could not extract a valid Sampath Bank transaction amount.'
            : 'Message does not match a supported Sampath Bank transaction '
                  'template.',
      );
    }

    final ({double amount, int amountMinor, String currency})? money =
        _parseMoneyTokens(
          rawCurrency: match.group(1),
          rawAmount: match.group(2),
        );
    if (money == null) {
      return SmsParseResult.failure(
        detection: detection,
        failureReason: SmsParseFailureReason.missingAmount,
        errorMessage: 'Could not extract a valid Sampath Bank amount.',
      );
    }

    final String accountReference = match.group(3)!.trim();
    final String cleanedDetail = _cleanDescription(match.group(4)!);
    if (cleanedDetail.isEmpty) {
      return SmsParseResult.failure(
        detection: detection,
        failureReason: SmsParseFailureReason.missingDescription,
        errorMessage: 'Missing description in Sampath Bank alert.',
      );
    }

    final bool isDebit = debitMatch != null;
    final SmsTransactionType transactionType = isDebit
        ? SmsTransactionType.debit
        : SmsTransactionType.credit;
    final String description = isDebit ? 'ATM · $cleanedDetail' : cleanedDetail;

    final int? day = int.tryParse(match.group(5)!);
    final int? month = int.tryParse(match.group(6)!);
    final int? year = int.tryParse(match.group(7)!);
    final int? hour = int.tryParse(match.group(8)!);
    final int? minute = int.tryParse(match.group(9)!);
    final int? second = int.tryParse(match.group(10)!);
    final DateTime? occurredAt =
        (day != null &&
            month != null &&
            year != null &&
            hour != null &&
            minute != null &&
            second != null)
        ? _buildValidDateTime(
            year: year,
            month: month,
            day: day,
            hour: hour,
            minute: minute,
            second: second,
          )
        : null;
    if (occurredAt == null) {
      return SmsParseResult.failure(
        detection: detection,
        failureReason: SmsParseFailureReason.unsupportedBankFormat,
        errorMessage: 'Invalid date or time in Sampath Bank alert.',
      );
    }

    return SmsParseResult.success(
      detection: detection,
      transaction: ParsedSmsTransaction(
        id: (idGenerator ?? _defaultIdGenerator)(idKey, rawSms),
        transactionType: transactionType,
        amount: money.amount,
        amountMinor: money.amountMinor,
        currency: money.currency,
        bankName: detection.bankName,
        bankFormat: detection.format,
        accountReference: accountReference,
        availableBalance: null,
        availableBalanceMinor: null,
        description: description,
        occurredAt: occurredAt,
        rawSms: rawSms,
        confidence: confidenceEvaluator.evaluateDeterministic(
          detectionConfidence: detection.confidence,
          transactionType: transactionType,
          accountReference: accountReference,
          occurredAt: occurredAt,
        ),
      ),
    );
  }

  SmsParseResult _parseOpenSenderNotification({
    required String rawSms,
    required String workingSms,
    required BankFormatDetectionResult detection,
    required String idKey,
    required String sender,
    required DateTime fallbackTimestamp,
  }) {
    if (_isNonTransactionMessage(workingSms)) {
      return SmsParseResult.failure(
        detection: detection,
        failureReason: SmsParseFailureReason.nonTransactionMessage,
        errorMessage:
            'Notification is an OTP, reminder, failed notice, or promotion.',
      );
    }

    final String workingText = _stripNonTransactionClausesSafely(workingSms);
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
        _extractAvailableBalance(workingSms, fallbackCurrency: money.currency);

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

    final String sourceName = _resolveOpenSenderSourceName(sender);
    final String? accountReference = _extractAccountReference(workingText);
    final DateTime occurredAt =
        _extractOccurredAt(workingText) ?? fallbackTimestamp;
    final String? extractedDescription = _extractDescription(
      workingText,
      includeForPattern: true,
    );
    final String description =
        (extractedDescription != null && extractedDescription.isNotEmpty)
        ? extractedDescription
        : '$sourceName ${transactionType.label}';

    final double confidence = confidenceEvaluator.evaluateOpenSenderDemo(
      hasExplicitDescription: extractedDescription != null,
      accountReference: accountReference,
      hasSender: sender.trim().isNotEmpty,
    );

    return SmsParseResult.success(
      detection: detection,
      transaction: ParsedSmsTransaction(
        id: (idGenerator ?? _defaultIdGenerator)(idKey, rawSms),
        transactionType: transactionType,
        amount: money.amount,
        amountMinor: money.amountMinor,
        currency: money.currency,
        bankName: sourceName,
        bankFormat: detection.format,
        accountReference: accountReference,
        transactionReference: SmsDuplicateDetector.extractTransactionReference(
          rawSms: rawSms,
          description: description,
          bankFormat: detection.format,
        ),
        availableBalance: availableBalance?.major,
        availableBalanceMinor: availableBalance?.minor,
        description: description,
        occurredAt: occurredAt,
        rawSms: rawSms,
        confidence: confidence,
      ),
    );
  }

  static bool _isNonTransactionMessage(String rawSms) {
    return _otpOrSecurityCodePattern.hasMatch(rawSms) ||
        _nonCompletedOrPromoPattern.hasMatch(rawSms) ||
        _nonCompletedAttemptOrLoginPattern.hasMatch(rawSms);
  }

  static ({double major, int minor})? _parseNonNegativeBalance(
    String? currencyToken,
    String? rawAmount, {
    required String fallbackCurrency,
  }) {
    if (rawAmount == null || rawAmount.trim().startsWith('-')) {
      return null;
    }
    final Currency balanceCurrency =
        Currency.tryFromToken(currencyToken) ??
        Currency.tryFromToken(fallbackCurrency) ??
        Currency.lkr;
    if (currencyToken != null &&
        currencyToken.trim().isNotEmpty &&
        balanceCurrency.code != fallbackCurrency.trim().toUpperCase()) {
      return null;
    }
    final int? amountMinor = balanceCurrency.tryParseMinorUnits(rawAmount);
    if (amountMinor == null || amountMinor < 0) {
      return null;
    }
    return (
      major: balanceCurrency.toMajorDouble(amountMinor),
      minor: amountMinor,
    );
  }

  static ({int hour, int minute})? _parseHourMinute24(String rawTime) {
    final List<String> parts = rawTime.split(':');
    if (parts.length != 2) {
      return null;
    }
    final int? hour = int.tryParse(parts[0]);
    final int? minute = int.tryParse(parts[1]);
    if (hour == null ||
        minute == null ||
        hour < 0 ||
        hour > 23 ||
        minute < 0 ||
        minute > 59) {
      return null;
    }
    return (hour: hour, minute: minute);
  }

  static DateTime? _combineNotificationDateWithTime(
    DateTime? notificationDate,
    int hour,
    int minute,
  ) {
    if (notificationDate == null) {
      return null;
    }
    return DateTime(
      notificationDate.year,
      notificationDate.month,
      notificationDate.day,
      hour,
      minute,
    );
  }

  static DateTime? _resolveYearBoundaryDateTime({
    required DateTime referenceTimestamp,
    required int day,
    required int month,
    required int hour,
    required int minute,
    required int second,
  }) {
    DateTime? best;
    Duration? bestDelta;
    for (final int candidateYear in <int>[
      referenceTimestamp.year,
      referenceTimestamp.year - 1,
      referenceTimestamp.year + 1,
    ]) {
      final DateTime? candidate = _buildValidDateTime(
        year: candidateYear,
        month: month,
        day: day,
        hour: hour,
        minute: minute,
        second: second,
      );
      if (candidate == null) {
        continue;
      }
      final Duration delta = candidate.difference(referenceTimestamp).abs();
      if (best == null || delta < bestDelta!) {
        best = candidate;
        bestDelta = delta;
      }
    }
    return best;
  }

  static DateTime? _parseDayMonthYearTime12h({
    required String dayRaw,
    required String monthRaw,
    required String yearRaw,
    required String hourRaw,
    required String minuteRaw,
    String secondRaw = '0',
    required String meridiemRaw,
  }) {
    final int? day = int.tryParse(dayRaw);
    final int? month = int.tryParse(monthRaw);
    final int? parsedYear = int.tryParse(yearRaw);
    final int? hour12 = int.tryParse(hourRaw);
    final int? minute = int.tryParse(minuteRaw);
    final int? second = int.tryParse(secondRaw);
    if (day == null ||
        month == null ||
        parsedYear == null ||
        hour12 == null ||
        minute == null ||
        second == null ||
        hour12 < 1 ||
        hour12 > 12 ||
        minute < 0 ||
        minute > 59 ||
        second < 0 ||
        second > 59) {
      return null;
    }
    final int year = yearRaw.length == 2 ? 2000 + parsedYear : parsedYear;
    final bool isPm = meridiemRaw.toUpperCase() == 'PM';
    final int hour24 = isPm
        ? (hour12 == 12 ? 12 : hour12 + 12)
        : (hour12 == 12 ? 0 : hour12);
    return _buildValidDateTime(
      year: year,
      month: month,
      day: day,
      hour: hour24,
      minute: minute,
      second: second,
    );
  }

  static String _formatCombMerchantAndLocation(String raw) {
    final RegExpMatch? networkMatch = _combCardNetworkSplitPattern.firstMatch(
      raw.trim(),
    );
    if (networkMatch == null) {
      return _cleanDescription(raw);
    }
    final String merchant = _cleanDescription(networkMatch.group(1) ?? '');
    final String location = _cleanDescription(networkMatch.group(2) ?? '');
    if (merchant.isNotEmpty && location.isNotEmpty) {
      return '$merchant · $location';
    }
    return merchant.isNotEmpty ? merchant : location;
  }

  static ({double major, int minor})? _extractAvailableBalance(
    String rawSms, {
    String? fallbackCurrency,
  }) {
    final RegExpMatch? match = _availableBalancePattern.firstMatch(rawSms);
    final String? rawAmount = match?.group(2);
    if (rawAmount == null) {
      return null;
    }
    final Currency balanceCurrency =
        Currency.tryFromToken(match?.group(1)) ??
        Currency.tryFromToken(fallbackCurrency) ??
        Currency.lkr;
    final int? amountMinor = balanceCurrency.tryParseMinorUnits(rawAmount);
    if (amountMinor == null || amountMinor < 0) {
      return null;
    }
    return (
      major: balanceCurrency.toMajorDouble(amountMinor),
      minor: amountMinor,
    );
  }

  static String _stripNonTransactionClausesSafely(String rawSms) {
    final String withoutBalanceAndRef = rawSms
        .replaceAll(_balanceClausePattern, '')
        .replaceFirst(_balanceTailPattern, '')
        .replaceFirst(_referenceTailPattern, '')
        .trim();
    final String withoutNotice = withoutBalanceAndRef
        .replaceFirst(_trailingNoticePattern, '')
        .trim();
    if (withoutNotice.isNotEmpty &&
        _extractAmountAndCurrency(withoutNotice, allowSuffix: true) != null) {
      return withoutNotice;
    }
    return withoutBalanceAndRef;
  }

  static ({double amount, int amountMinor, String currency})?
  _extractAmountAndCurrency(String workingText, {bool allowSuffix = false}) {
    final RegExpMatch? match = _amountCurrencyPattern.firstMatch(workingText);
    if (match != null) {
      final String? rawCurrency = match.group(1) ?? match.group(2);
      final String? rawAmount = match.group(3);
      final ({double amount, int amountMinor, String currency})? parsed =
          _parseMoneyTokens(rawCurrency: rawCurrency, rawAmount: rawAmount);
      if (parsed != null) {
        return parsed;
      }
    }

    if (allowSuffix) {
      final RegExpMatch? suffixMatch = _suffixAmountCurrencyPattern.firstMatch(
        workingText,
      );
      if (suffixMatch != null) {
        return _parseMoneyTokens(
          rawCurrency: suffixMatch.group(2),
          rawAmount: suffixMatch.group(1),
        );
      }
    }

    return null;
  }

  static ({double amount, int amountMinor, String currency})?
  _parseMoneyTokens({
    required String? rawCurrency,
    required String? rawAmount,
  }) {
    if (rawCurrency == null || rawAmount == null) {
      return null;
    }

    final Currency? resolvedCurrency = _normalizeCurrency(rawCurrency);
    if (resolvedCurrency == null) {
      return null;
    }

    final int? amountMinor = resolvedCurrency.tryParsePositiveMinorUnits(
      rawAmount,
    );
    if (amountMinor == null) {
      return null;
    }

    return (
      amount: resolvedCurrency.toMajorDouble(amountMinor),
      amountMinor: amountMinor,
      currency: resolvedCurrency.code,
    );
  }

  static Currency? _normalizeCurrency(String rawCurrency) {
    final Currency? parsed = Currency.tryFromToken(rawCurrency);
    if (parsed == Currency.lkr || parsed == Currency.usd) {
      return parsed;
    }
    return null;
  }

  static SmsTransactionType _extractTransactionType(
    String workingText, {
    bool allowCreditPhraseOverride = false,
  }) {
    if (allowCreditPhraseOverride &&
        _explicitCreditPhrasePattern.hasMatch(workingText) &&
        !RegExp(
          r'\b(?:debited|withdrawn|spent|charged)\b',
          caseSensitive: false,
        ).hasMatch(workingText)) {
      return SmsTransactionType.credit;
    }

    final bool hasCredit = _creditKeywordPattern.hasMatch(workingText);
    final bool hasDebit = _debitKeywordPattern.hasMatch(workingText);

    if (hasCredit && !hasDebit) {
      return SmsTransactionType.credit;
    }
    if (hasDebit && !hasCredit) {
      return SmsTransactionType.debit;
    }
    return SmsTransactionType.unknown;
  }

  static String? _extractAccountReference(String workingText) {
    final RegExpMatch? masked = _maskedAccountPattern.firstMatch(workingText);
    if (masked != null) {
      return masked.group(1)?.trim();
    }

    final RegExpMatch? ending = _endingCardPattern.firstMatch(workingText);
    if (ending != null) {
      return ending.group(1)?.trim();
    }

    return null;
  }

  static DateTime? _extractOccurredAt(String workingText) {
    final RegExpMatch? iso = _isoDatePattern.firstMatch(workingText);
    if (iso != null) {
      return _buildValidDateTime(
        year: int.parse(iso.group(1)!),
        month: int.parse(iso.group(2)!),
        day: int.parse(iso.group(3)!),
        hour: int.tryParse(iso.group(4) ?? '') ?? 0,
        minute: int.tryParse(iso.group(5) ?? '') ?? 0,
        second: int.tryParse(iso.group(6) ?? '') ?? 0,
      );
    }

    final RegExpMatch? slash = _slashDatePattern.firstMatch(workingText);
    if (slash != null) {
      return _buildValidDateTime(
        year: int.parse(slash.group(3)!),
        month: int.parse(slash.group(2)!),
        day: int.parse(slash.group(1)!),
        hour: int.tryParse(slash.group(4) ?? '') ?? 0,
        minute: int.tryParse(slash.group(5) ?? '') ?? 0,
        second: int.tryParse(slash.group(6) ?? '') ?? 0,
      );
    }

    final RegExpMatch? named = _namedMonthDatePattern.firstMatch(workingText);
    if (named != null) {
      final int? month = _monthMap[named.group(2)!.toLowerCase()];
      if (month == null) {
        return null;
      }
      return _buildValidDateTime(
        year: int.parse(named.group(3)!),
        month: month,
        day: int.parse(named.group(1)!),
        hour: int.tryParse(named.group(4) ?? '') ?? 0,
        minute: int.tryParse(named.group(5) ?? '') ?? 0,
        second: int.tryParse(named.group(6) ?? '') ?? 0,
      );
    }

    return null;
  }

  static DateTime? _buildValidDateTime({
    required int year,
    required int month,
    required int day,
    required int hour,
    required int minute,
    required int second,
  }) {
    if (month < 1 ||
        month > 12 ||
        day < 1 ||
        day > 31 ||
        hour < 0 ||
        hour > 23 ||
        minute < 0 ||
        minute > 59 ||
        second < 0 ||
        second > 59) {
      return null;
    }
    final DateTime candidate = DateTime(year, month, day, hour, minute, second);
    if (candidate.year != year ||
        candidate.month != month ||
        candidate.day != day) {
      return null;
    }
    return candidate;
  }

  static String? _extractDescription(
    String workingText, {
    bool includeForPattern = false,
  }) {
    final List<RegExp> patterns = [
      _dashDescriptionPattern,
      _atMerchantPattern,
      _toPayeePattern,
      _fromSenderPattern,
      _leadingActionDescriptionPattern,
      if (includeForPattern) _forPurposePattern,
    ];

    for (final RegExp pattern in patterns) {
      final RegExpMatch? match = pattern.firstMatch(workingText);
      final String? raw = match?.group(1);
      if (raw != null) {
        final String cleaned = _cleanDescription(raw);
        if (cleaned.isNotEmpty &&
            cleaned.toLowerCase() != 'merchant unavailable' &&
            !RegExp(
              r'^(?:A\/C|Acct|Account|Card)\b',
              caseSensitive: false,
            ).hasMatch(cleaned)) {
          return cleaned;
        }
      }
    }

    return null;
  }

  static String _resolveOpenSenderSourceName(String sender) {
    final String trimmed = sender.trim();
    return trimmed.isNotEmpty ? trimmed : 'SMS Notification';
  }

  static String _cleanDescription(String raw) {
    return raw.trim().replaceAll(RegExp(r'[.,;:]+$'), '').trim();
  }

  static String _defaultIdGenerator(String sender, String rawSms) {
    const int fnvPrime = 0x01000193;
    int hash = 0x811c9dc5;
    final String input = '${sender.trim()}|${rawSms.trim()}';
    for (final int codeUnit in input.codeUnits) {
      hash ^= codeUnit;
      hash = (hash * fnvPrime) & 0xffffffff;
    }
    return 'sms_tx_${hash.toRadixString(16).padLeft(8, '0')}';
  }
}
