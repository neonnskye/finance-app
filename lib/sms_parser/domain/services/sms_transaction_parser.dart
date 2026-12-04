import '../../data/mock_sms_samples.dart';
import '../models/parsed_sms_transaction.dart';
import '../models/sms_bank_format.dart';
import 'bank_format_detector.dart';

/// Reason why an SMS message could not be parsed into a transaction.
enum SmsParseFailureReason {
  emptyInput,
  unsupportedBankFormat,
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
  /// Creates an [SmsTransactionParser].
  const SmsTransactionParser({
    this.formatDetector = const BankFormatDetector(),
    this.idGenerator,
  });

  /// Detector used to identify supported bank SMS formats.
  final BankFormatDetector formatDetector;

  /// Optional custom ID generator for parsed transactions.
  final SmsTransactionIdGenerator? idGenerator;

  static final RegExp _balanceTailPattern = RegExp(
    r'\b(?:Avl\.?\s*Bal|Available\s+Balance|Bal(?:ance)?)\b[:\s].*$',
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
    r'(?:\b(LKR|USD|Rs\.?)|(\$))\s*([0-9]+(?:,[0-9]{3})*(?:\.[0-9]{1,2})?)',
    caseSensitive: false,
  );

  static final RegExp _creditKeywordPattern = RegExp(
    r'\b(?:credited|credit(?!\s+card)|incoming\s+transfer|received|deposited|deposit|refund)\b',
    caseSensitive: false,
  );
  static final RegExp _debitKeywordPattern = RegExp(
    r'\b(?:debited|debit|withdrawal|withdrawn|pos\s+purchase|purchase|bill\s+payment|payment|paid|spent|charged)\b',
    caseSensitive: false,
  );

  static final RegExp _maskedAccountPattern = RegExp(
    r'\b(?:A\/C|Acct|Account|Card)\s+([*•X]{2,}(?:[\s\-]?[*•X0-9]+)*\d{3,4})\b',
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
    r'\b(?:received\s+)?from\s+(.+?)(?=\s+on\s+\d{1,4}[-/]|[.!?]|$)',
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

  /// Parses an SMS [message] with an optional [sender] ID.
  SmsParseResult parse({String? sender, required String message}) {
    final String rawSms = message.trim();
    if (rawSms.isEmpty) {
      return const SmsParseResult.failure(
        detection: BankFormatDetectionResult.unknown(),
        failureReason: SmsParseFailureReason.emptyInput,
        errorMessage: 'SMS message is empty.',
      );
    }

    final BankFormatDetectionResult detection = formatDetector.detect(
      sender: sender,
      message: rawSms,
    );
    if (!detection.isRecognized) {
      return SmsParseResult.failure(
        detection: detection,
        failureReason: SmsParseFailureReason.unsupportedBankFormat,
        errorMessage:
            'Unrecognized bank SMS format. Only supported bank alerts can be '
            'parsed.',
      );
    }

    final String workingText = _stripNonTransactionClauses(rawSms);
    final ({double amount, String currency})? money = _extractAmountAndCurrency(
      workingText,
    );
    if (money == null) {
      return SmsParseResult.failure(
        detection: detection,
        failureReason: SmsParseFailureReason.missingAmount,
        errorMessage: 'Could not extract a valid transaction amount.',
      );
    }

    final SmsTransactionType transactionType = _extractTransactionType(
      workingText,
    );
    final String? accountReference = _extractAccountReference(workingText);
    final DateTime? occurredAt = _extractOccurredAt(workingText);
    final String? description = _extractDescription(workingText);
    if (description == null || description.isEmpty) {
      return SmsParseResult.failure(
        detection: detection,
        failureReason: SmsParseFailureReason.missingDescription,
        errorMessage:
            'Could not extract a reliable merchant or transaction description.',
      );
    }

    final double confidence = _computeConfidence(
      detectionConfidence: detection.confidence,
      transactionType: transactionType,
      accountReference: accountReference,
      occurredAt: occurredAt,
    );

    final String id = (idGenerator ?? _defaultIdGenerator)(
      sender ?? '',
      rawSms,
    );

    final ParsedSmsTransaction transaction = ParsedSmsTransaction(
      id: id,
      transactionType: transactionType,
      amount: money.amount,
      currency: money.currency,
      bankName: detection.bankName,
      accountReference: accountReference,
      description: description,
      occurredAt: occurredAt,
      rawSms: rawSms,
      confidence: confidence,
    );

    return SmsParseResult.success(
      detection: detection,
      transaction: transaction,
    );
  }

  static String _stripNonTransactionClauses(String rawSms) {
    return rawSms
        .replaceFirst(_balanceTailPattern, '')
        .replaceFirst(_referenceTailPattern, '')
        .replaceFirst(_trailingNoticePattern, '')
        .trim();
  }

  static ({double amount, String currency})? _extractAmountAndCurrency(
    String workingText,
  ) {
    final RegExpMatch? match = _amountCurrencyPattern.firstMatch(workingText);
    if (match == null) {
      return null;
    }

    final String? rawCurrency = match.group(1) ?? match.group(2);
    final String? rawAmount = match.group(3);
    if (rawCurrency == null || rawAmount == null) {
      return null;
    }

    final String? currency = _normalizeCurrency(rawCurrency);
    if (currency == null) {
      return null;
    }

    final double? amount = double.tryParse(rawAmount.replaceAll(',', ''));
    if (amount == null || amount <= 0) {
      return null;
    }

    return (amount: amount, currency: currency);
  }

  static String? _normalizeCurrency(String rawCurrency) {
    final String token = rawCurrency.trim().toUpperCase();
    if (token == 'LKR' || token == 'RS' || token == 'RS.') {
      return 'LKR';
    }
    if (token == 'USD' || token == r'$') {
      return 'USD';
    }
    return null;
  }

  static SmsTransactionType _extractTransactionType(String workingText) {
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

  static String? _extractDescription(String workingText) {
    final List<RegExp> patterns = [
      _dashDescriptionPattern,
      _atMerchantPattern,
      _toPayeePattern,
      _fromSenderPattern,
    ];

    for (final RegExp pattern in patterns) {
      final RegExpMatch? match = pattern.firstMatch(workingText);
      final String? raw = match?.group(1);
      if (raw != null) {
        final String cleaned = _cleanDescription(raw);
        if (cleaned.isNotEmpty &&
            cleaned.toLowerCase() != 'merchant unavailable') {
          return cleaned;
        }
      }
    }

    return null;
  }

  static String _cleanDescription(String raw) {
    return raw.trim().replaceAll(RegExp(r'[.,;:]+$'), '').trim();
  }

  static double _computeConfidence({
    required double detectionConfidence,
    required SmsTransactionType transactionType,
    required String? accountReference,
    required DateTime? occurredAt,
  }) {
    // 0.50 bank detection + 0.30 core (amount + description) + 0.10 type
    // + 0.05 occurredAt + 0.05 accountReference.
    double score = (detectionConfidence * 0.50) + 0.30;
    if (transactionType != SmsTransactionType.unknown) {
      score += 0.10;
    }
    if (occurredAt != null) {
      score += 0.05;
    }
    if (accountReference != null) {
      score += 0.05;
    }
    return score.clamp(0.0, 1.0);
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
