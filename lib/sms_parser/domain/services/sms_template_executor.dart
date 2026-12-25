import '../../../domain/models/currency.dart';
import '../../../domain/models/learned_sms_template.dart';
import '../models/incoming_sms_notification.dart';
import '../models/learned_template_spec.dart';
import '../models/parsed_sms_transaction.dart';
import '../models/sms_bank_format.dart';
import 'sms_parsing_confidence_evaluator.dart';
import 'sms_preprocessor.dart';
import 'sms_transaction_parser.dart';

/// Result of attempting to extract transaction fields with a
/// [LearnedSmsTemplate].
class TemplateExecutionResult {
  /// Creates a [TemplateExecutionResult].
  const TemplateExecutionResult._({
    required this.patternMatched,
    this.transaction,
    this.failureReason,
  });

  /// Template structural regex did not match the SMS (different template).
  const TemplateExecutionResult.noMatch() : this._(patternMatched: false);

  /// Template structural regex matched, but extraction/validation failed
  /// (counts toward template failure telemetry).
  const TemplateExecutionResult.matchedButFailed(String reason)
    : this._(patternMatched: true, failureReason: reason);

  /// Template structural regex matched and produced a valid candidate
  /// [ParsedSmsTransaction].
  const TemplateExecutionResult.success(ParsedSmsTransaction tx)
    : this._(patternMatched: true, transaction: tx);

  /// Whether [LearnedTemplateSpec.bodyPattern] structurally matched the SMS.
  final bool patternMatched;

  /// Extracted transaction when successful; otherwise `null`.
  final ParsedSmsTransaction? transaction;

  /// Machine/human error reason when [patternMatched] is `true` and extraction
  /// failed.
  final String? failureReason;

  /// Whether extraction produced a [ParsedSmsTransaction].
  bool get isSuccess => transaction != null;
}

/// Safely executes [LearnedTemplateSpec] extraction rules against a
/// preprocessed SMS notification without ever modifying bank identity or
/// using floating-point monetary arithmetic.
class SmsTemplateExecutor {
  /// Creates an [SmsTemplateExecutor].
  const SmsTemplateExecutor({
    this.preprocessor = const SmsPreprocessor(),
    this.confidenceEvaluator = const SmsParsingConfidenceEvaluator(),
    this.nonTransactionChecker = const SmsTransactionParser(),
  });

  /// Preprocessor used to normalize message bodies consistently.
  final SmsPreprocessor preprocessor;

  /// Confidence evaluator used for extracted template transactions.
  final SmsParsingConfidenceEvaluator confidenceEvaluator;

  /// Deterministic non-transaction checker rejecting OTPs/logins/promos.
  final SmsTransactionParser nonTransactionChecker;

  static const String _legacyGroupedOnlyAmountRegex =
      r'([0-9]{1,3}(?:,[0-9]{2,3})*(?:\.[0-9]{1,2})?)';
  static const String _canonicalMonetaryAmountRegex =
      r'((?<![0-9,.])(?:[0-9]{1,3}(?:,[0-9]{3})+|[0-9]{1,2}(?:,[0-9]{2})+,[0-9]{3}|[0-9]+)(?:\.[0-9]{1,2})?(?![0-9,]|\.[0-9]))';

  static final RegExp _debitTokenPattern = RegExp(
    r'\b(?:debited|debit|deducted|withdrawn|withdrawal|purchase|purchased|paid|spent|charged)\b',
    caseSensitive: false,
  );
  static final RegExp _creditTokenPattern = RegExp(
    r'\b(?:credited|credit|deposited|deposit|received|refund(?:ed)?)\b',
    caseSensitive: false,
  );

  /// Executes [template] (or optional [overrideSpec]) against [notification]
  /// under verified [trustedBankFormat].
  TemplateExecutionResult execute({
    required LearnedSmsTemplate template,
    required IncomingSmsNotification notification,
    required SmsBankFormat trustedBankFormat,
    LearnedTemplateSpec? overrideSpec,
    bool checkIsLiveNotification = true,
  }) {
    if (!trustedBankFormat.isKnown ||
        template.bankFormat != trustedBankFormat.name) {
      return const TemplateExecutionResult.noMatch();
    }

    final LearnedTemplateSpec? spec =
        overrideSpec ??
        LearnedTemplateSpec.tryFromJsonString(template.extractionSpecJson);
    if (spec == null || !spec.hasSafeExtractionRules) {
      return const TemplateExecutionResult.matchedButFailed(
        'Invalid or unsafe template extraction specification.',
      );
    }

    final String normalizedBody = preprocessor.normalizeBody(notification.body);
    if (normalizedBody.isEmpty) {
      return const TemplateExecutionResult.noMatch();
    }

    if (nonTransactionChecker.isNonTransactionMessage(normalizedBody)) {
      return const TemplateExecutionResult.noMatch();
    }

    final String effectiveBodyPattern =
        spec.bodyPattern.contains(_legacyGroupedOnlyAmountRegex)
        ? spec.bodyPattern.replaceAll(
            _legacyGroupedOnlyAmountRegex,
            _canonicalMonetaryAmountRegex,
          )
        : spec.bodyPattern;

    final RegExp regex;
    try {
      regex = RegExp(effectiveBodyPattern, caseSensitive: false, dotAll: true);
    } on FormatException {
      return const TemplateExecutionResult.matchedButFailed(
        'Invalid template regex pattern.',
      );
    }

    final Match? match = regex.firstMatch(normalizedBody);
    if (match == null) {
      return const TemplateExecutionResult.noMatch();
    }

    final String? currencyToken =
        _groupOrNull(match, spec.currencyGroup) ?? spec.defaultCurrency;
    final Currency? resolvedCurrency = Currency.tryFromToken(currencyToken);
    if (resolvedCurrency == null) {
      return const TemplateExecutionResult.matchedButFailed(
        'Unsupported or missing currency in template match.',
      );
    }

    final String? rawAmount = _groupOrNull(match, spec.amountGroup);
    if (rawAmount == null) {
      return const TemplateExecutionResult.matchedButFailed(
        'Missing transaction amount capture.',
      );
    }
    final int? amountMinor = resolvedCurrency.tryParseMinorUnits(rawAmount);
    if (amountMinor == null || amountMinor <= 0) {
      return const TemplateExecutionResult.matchedButFailed(
        'Malformed or non-positive transaction amount.',
      );
    }

    final SmsTransactionType? direction = _resolveDirection(match, spec);
    if (direction == null) {
      return const TemplateExecutionResult.matchedButFailed(
        'Could not resolve debit/credit transaction direction.',
      );
    }

    int? availableBalanceMinor;
    if (spec.balanceGroup != null) {
      final String? rawBalance = _groupOrNull(match, spec.balanceGroup);
      if (rawBalance != null) {
        final String balCurrencyToken =
            _groupOrNull(match, spec.balanceCurrencyGroup) ??
            resolvedCurrency.code;
        final Currency balCurrency =
            Currency.tryFromToken(balCurrencyToken) ?? resolvedCurrency;
        final int? parsedBal = balCurrency.tryParseMinorUnits(rawBalance);
        if (parsedBal == null || parsedBal < 0) {
          return const TemplateExecutionResult.matchedButFailed(
            'Malformed available balance value.',
          );
        }
        availableBalanceMinor = parsedBal;
      }
    }

    DateTime? occurredAt;
    if (spec.dateGroup != null) {
      final String? rawDate = _groupOrNull(match, spec.dateGroup);
      if (rawDate == null) {
        return const TemplateExecutionResult.matchedButFailed(
          'Expected date capture missing in matched SMS.',
        );
      }
      final String? rawTime = _groupOrNull(match, spec.timeGroup);
      occurredAt = _parseStrictDateTime(
        rawDate: rawDate,
        dateFormat: spec.dateFormat,
        rawTime: rawTime,
        timeFormat: spec.timeFormat,
        referenceTimestamp: notification.effectiveTimestamp,
      );
      if (occurredAt == null) {
        return const TemplateExecutionResult.matchedButFailed(
          'Invalid calendar date or time in matched SMS.',
        );
      }
    } else if (spec.timeGroup != null) {
      final String? rawTime = _groupOrNull(match, spec.timeGroup);
      if (rawTime != null) {
        occurredAt = _combineReferenceDateWithTime(
          reference: notification.effectiveTimestamp,
          rawTime: rawTime,
          timeFormat: spec.timeFormat,
        );
        if (occurredAt == null) {
          return const TemplateExecutionResult.matchedButFailed(
            'Invalid transaction time in matched SMS.',
          );
        }
      }
    }

    final String? accountReference = _sanitizeAccountRef(
      _groupOrNull(match, spec.accountGroup),
    );

    final String rawDesc =
        _groupOrNull(match, spec.descriptionGroup) ??
        spec.staticDescription ??
        '';
    final String description = rawDesc.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (description.isEmpty) {
      return const TemplateExecutionResult.matchedButFailed(
        'Empty transaction description extracted by template.',
      );
    }

    final double confidence = confidenceEvaluator.evaluate(
      source: SmsParsingSource.learnedTemplate,
      detectionConfidence: 0.9,
      transactionType: direction,
      accountReference: accountReference,
      occurredAt: occurredAt,
      sourceRawConfidence: 0.92,
      deterministicCrossCheckPassed: true,
    );

    final ParsedSmsTransaction tx = ParsedSmsTransaction(
      id: 'lt_${template.id}_v${template.templateVersion}',
      transactionType: direction,
      amount: resolvedCurrency.toMajorDouble(amountMinor),
      amountMinor: amountMinor,
      currency: resolvedCurrency.code,
      bankName: trustedBankFormat.bankName,
      bankFormat: trustedBankFormat,
      accountReference: accountReference,
      availableBalance: availableBalanceMinor == null
          ? null
          : resolvedCurrency.toMajorDouble(availableBalanceMinor),
      availableBalanceMinor: availableBalanceMinor,
      description: description,
      occurredAt: occurredAt,
      rawSms: notification.body.trim(),
      confidence: confidence,
      parsingSource: SmsParsingSource.learnedTemplate,
      templateId: template.id,
      templateVersion: template.templateVersion,
      notificationReceivedAt: checkIsLiveNotification
          ? notification.effectiveTimestamp
          : null,
    );

    return TemplateExecutionResult.success(tx);
  }

  static String? _groupOrNull(Match match, int? groupIndex) {
    if (groupIndex == null || groupIndex < 1 || groupIndex > match.groupCount) {
      return null;
    }
    final String? value = match.group(groupIndex)?.trim();
    return (value == null || value.isEmpty) ? null : value;
  }

  static SmsTransactionType? _resolveDirection(
    Match match,
    LearnedTemplateSpec spec,
  ) {
    if (spec.direction == 'debit') {
      return SmsTransactionType.debit;
    }
    if (spec.direction == 'credit') {
      return SmsTransactionType.credit;
    }
    if (spec.direction == 'dynamic') {
      final String? token = _groupOrNull(match, spec.directionGroup);
      if (token == null) {
        return null;
      }
      final bool isDebit = _debitTokenPattern.hasMatch(token);
      final bool isCredit = _creditTokenPattern.hasMatch(token);
      if (isDebit && !isCredit) {
        return SmsTransactionType.debit;
      }
      if (isCredit && !isDebit) {
        return SmsTransactionType.credit;
      }
    }
    return null;
  }

  static String? _sanitizeAccountRef(String? raw) {
    if (raw == null || raw.isEmpty) {
      return null;
    }
    final String collapsed = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
    return collapsed.isEmpty ? null : collapsed;
  }

  static DateTime? _parseStrictDateTime({
    required String rawDate,
    String? dateFormat,
    String? rawTime,
    String? timeFormat,
    required DateTime referenceTimestamp,
  }) {
    final ({int year, int month, int day})? parsedDate = _parseDateParts(
      rawDate,
      dateFormat,
      referenceTimestamp.year,
    );
    if (parsedDate == null) {
      return null;
    }

    int hour = 0;
    int minute = 0;
    int second = 0;
    if (rawTime != null) {
      final ({int hour, int minute, int second})? parsedTime = _parseTimeParts(
        rawTime,
        timeFormat,
      );
      if (parsedTime == null) {
        return null;
      }
      hour = parsedTime.hour;
      minute = parsedTime.minute;
      second = parsedTime.second;
    }

    final DateTime dt = DateTime(
      parsedDate.year,
      parsedDate.month,
      parsedDate.day,
      hour,
      minute,
      second,
    );
    if (dt.year != parsedDate.year ||
        dt.month != parsedDate.month ||
        dt.day != parsedDate.day ||
        dt.hour != hour ||
        dt.minute != minute ||
        dt.second != second) {
      return null;
    }
    return dt;
  }

  static DateTime? _combineReferenceDateWithTime({
    required DateTime reference,
    required String rawTime,
    String? timeFormat,
  }) {
    final ({int hour, int minute, int second})? parsedTime = _parseTimeParts(
      rawTime,
      timeFormat,
    );
    if (parsedTime == null) {
      return null;
    }
    return DateTime(
      reference.year,
      reference.month,
      reference.day,
      parsedTime.hour,
      parsedTime.minute,
      parsedTime.second,
    );
  }

  static ({int year, int month, int day})? _parseDateParts(
    String rawDate,
    String? dateFormat,
    int referenceYear,
  ) {
    final String trimmed = rawDate.trim();
    if (dateFormat == 'yyyy-MM-dd' ||
        RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(trimmed)) {
      final List<String> parts = trimmed.split('-');
      if (parts.length != 3) {
        return null;
      }
      final int? year = int.tryParse(parts[0]);
      final int? month = int.tryParse(parts[1]);
      final int? day = int.tryParse(parts[2]);
      if (year == null || month == null || day == null) {
        return null;
      }
      return (year: year, month: month, day: day);
    }

    if (dateFormat == 'dd-MM' || RegExp(r'^\d{2}-\d{2}$').hasMatch(trimmed)) {
      final List<String> parts = trimmed.split('-');
      if (parts.length != 2) {
        return null;
      }
      final int? day = int.tryParse(parts[0]);
      final int? month = int.tryParse(parts[1]);
      if (day == null || month == null) {
        return null;
      }
      return (year: referenceYear, month: month, day: day);
    }

    final Match? m = RegExp(r'^(\d{1,2})[./-](\d{1,2})[./-](\d{2,4})$')
        .firstMatch(trimmed);
    if (m == null) {
      return null;
    }
    final int? day = int.tryParse(m.group(1)!);
    final int? month = int.tryParse(m.group(2)!);
    final int? rawYear = int.tryParse(m.group(3)!);
    if (day == null || month == null || rawYear == null) {
      return null;
    }
    final int year = m.group(3)!.length == 2 ? 2000 + rawYear : rawYear;
    return (year: year, month: month, day: day);
  }

  static ({int hour, int minute, int second})? _parseTimeParts(
    String rawTime,
    String? timeFormat,
  ) {
    final Match? m = RegExp(
      r'^(\d{1,2}):(\d{2})(?::(\d{2}))?(?:\s*(AM|PM))?$',
      caseSensitive: false,
    ).firstMatch(rawTime.trim());
    if (m == null) {
      return null;
    }
    int? hour = int.tryParse(m.group(1)!);
    final int? minute = int.tryParse(m.group(2)!);
    final int second = m.group(3) == null
        ? 0
        : (int.tryParse(m.group(3)!) ?? -1);
    final String? amPm = m.group(4)?.toUpperCase();
    if (hour == null ||
        minute == null ||
        minute < 0 ||
        minute > 59 ||
        second < 0 ||
        second > 59) {
      return null;
    }
    if (amPm != null) {
      if (hour < 1 || hour > 12) {
        return null;
      }
      if (amPm == 'AM') {
        hour = hour == 12 ? 0 : hour;
      } else {
        hour = hour == 12 ? 12 : hour + 12;
      }
    } else if (hour < 0 || hour > 23) {
      return null;
    }
    return (hour: hour, minute: minute, second: second);
  }
}
