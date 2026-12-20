import '../../../domain/models/currency.dart';
import '../models/incoming_sms_notification.dart';
import '../models/llm_sms_interpretation.dart';
import '../models/parsed_sms_transaction.dart';
import '../models/sms_bank_format.dart';
import 'sms_parsing_confidence_evaluator.dart';
import 'sms_preprocessor.dart';
import 'sms_transaction_parser.dart';
import 'sms_transaction_validator.dart';
import 'trusted_bank_sender_registry.dart';

/// Outcome returned by [LlmSmsResponseValidator].
class LlmValidatedResult {
  const LlmValidatedResult._({
    this.transaction,
    this.validationResult,
    this.rejectionReason,
    this.warnings = const <String>[],
  });

  /// LLM output passed deterministic corroboration and transaction validation.
  const LlmValidatedResult.accepted({
    required ParsedSmsTransaction transaction,
    required SmsValidationResult validationResult,
    List<String> warnings = const <String>[],
  }) : this._(
         transaction: transaction,
         validationResult: validationResult,
         warnings: warnings,
       );

  /// LLM output failed deterministic verification or safety checks.
  const LlmValidatedResult.rejected(String reason)
    : this._(rejectionReason: reason);

  final ParsedSmsTransaction? transaction;
  final SmsValidationResult? validationResult;
  final String? rejectionReason;
  final List<String> warnings;

  bool get isValid => transaction != null;
}

/// Deterministically validates structured LLM transaction interpretations against
/// trusted sender identity, the normalized original SMS, Gregorian calendar rules,
/// exact integer minor units, and [SmsTransactionValidator].
///
/// Never trusts LLM-supplied confidence scores alone, never lets the LLM change
/// bank identity, and never manufactures missing transaction dates/amounts.
class LlmSmsResponseValidator {
  /// Creates an [LlmSmsResponseValidator].
  const LlmSmsResponseValidator({
    this.preprocessor = const SmsPreprocessor(),
    this.transactionValidator = const SmsTransactionValidator(),
    this.confidenceEvaluator = const SmsParsingConfidenceEvaluator(),
    this.nonTransactionChecker = const SmsTransactionParser(),
  });

  final SmsPreprocessor preprocessor;
  final SmsTransactionValidator transactionValidator;
  final SmsParsingConfidenceEvaluator confidenceEvaluator;
  final SmsTransactionParser nonTransactionChecker;

  static const Set<String> _supportedCurrencies = <String>{
    'LKR',
    'USD',
    'EUR',
    'GBP',
  };

  static final RegExp _isoDatePattern = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');
  static final RegExp _timePattern = RegExp(r'^(\d{2}):(\d{2})(?::(\d{2}))?$');
  static final RegExp _numericAmountPattern = RegExp(
    r'(?:[0-9]{1,3}(?:,[0-9]{2,3})+|[0-9]+)(?:\.[0-9]{1,2})?',
  );
  static final RegExp _debitKeywordPattern = RegExp(
    r'\b(?:debited|debit|deducted|withdrawn|withdrawal|purchase|purchased|paid|spent|charged)\b',
    caseSensitive: false,
  );
  static final RegExp _creditKeywordPattern = RegExp(
    r'\b(?:credited|credit(?!\s+card)|deposited|deposit|received|refund(?:ed)?)\b',
    caseSensitive: false,
  );
  static final RegExp _dateLikeTokenPattern = RegExp(
    r'\b(?:\d{4}-\d{2}-\d{2}|\d{1,2}[./-]\d{1,2}[./-]\d{2,4}|\d{1,2}\s+(?:jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*\s+\d{2,4})\b',
    caseSensitive: false,
  );
  static final RegExp _localAccountPattern = RegExp(
    r'\b(?:A\/C|Acct|Account|Card(?:\s+ending)?)(?:\s+(?:No\.?|Number|#))?[:\s]+([*•X#0-9A-Za-z-]{3,24})',
    caseSensitive: false,
  );
  static final RegExp _maskedTokenPattern = RegExp(
    r'(?:(?<=\s)|^)[*•X#]{2,}[*•X0-9-]*\d{2,4}\b|\b\d{2,6}[*•X-]{2,}[*•X0-9-]*\d{2,4}\b',
  );
  static final RegExp _codeOrSqlPattern = RegExp(
    r'(?:<script|javascript:|;\s*DROP\s+TABLE|\bSELECT\s+\*\s+FROM\b|\bfunction\s*\(|=>\s*\{|\bRegExp\s*\()',
    caseSensitive: false,
  );

  /// Independently validates [apiResponse] against [notification], trusted
  /// [senderMatch], and conflict-free [detection].
  LlmValidatedResult validate({
    required LlmInterpretationApiResponse apiResponse,
    required IncomingSmsNotification notification,
    required TrustedBankSenderMatchResult senderMatch,
    required BankFormatDetectionResult detection,
  }) {
    if (!senderMatch.isMatched ||
        !senderMatch.format.isKnown ||
        detection.hasConflict) {
      return const LlmValidatedResult.rejected(
        'Bank identity is untrusted, unconfigured, or conflicting.',
      );
    }

    final SmsBankFormat trustedBank = senderMatch.format;
    final String normalizedBody = preprocessor.normalizeBody(notification.body);
    if (normalizedBody.isEmpty ||
        nonTransactionChecker.isNonTransactionMessage(normalizedBody)) {
      return const LlmValidatedResult.rejected(
        'Message is empty or classified as non-transaction notification.',
      );
    }

    final LlmExtractionPayload ext = apiResponse.extraction;

    // 1. Direction validation and SMS cue corroboration.
    final SmsTransactionType direction = switch (ext.transactionType
        .trim()
        .toLowerCase()) {
      'debit' => SmsTransactionType.debit,
      'credit' => SmsTransactionType.credit,
      _ => SmsTransactionType.unknown,
    };
    if (direction == SmsTransactionType.unknown) {
      return const LlmValidatedResult.rejected(
        'LLM could not resolve debit or credit direction.',
      );
    }

    final bool hasDebitCue = _debitKeywordPattern.hasMatch(normalizedBody);
    final bool hasCreditCue = _creditKeywordPattern.hasMatch(normalizedBody);
    if (direction == SmsTransactionType.debit && hasCreditCue && !hasDebitCue) {
      return const LlmValidatedResult.rejected(
        'LLM direction "debit" conflicts with credit wording in SMS.',
      );
    }
    if (direction == SmsTransactionType.credit &&
        hasDebitCue &&
        !hasCreditCue) {
      return const LlmValidatedResult.rejected(
        'LLM direction "credit" conflicts with debit wording in SMS.',
      );
    }

    // 2. Currency validation & exact minor-unit conversion.
    final String? currencyToken = ext.currency?.trim().toUpperCase();
    final Currency? resolvedCurrency = Currency.tryFromToken(currencyToken);
    if (resolvedCurrency == null ||
        !_supportedCurrencies.contains(resolvedCurrency.code)) {
      return const LlmValidatedResult.rejected(
        'Unsupported or missing currency in LLM extraction.',
      );
    }
    if (!_corroboratesCurrency(normalizedBody, resolvedCurrency)) {
      return const LlmValidatedResult.rejected(
        'Extracted currency is not supported by SMS text.',
      );
    }

    final double? rawAmount = ext.amount;
    if (rawAmount == null ||
        rawAmount.isNaN ||
        rawAmount.isInfinite ||
        rawAmount <= 0) {
      return const LlmValidatedResult.rejected(
        'Transaction amount must be positive and finite.',
      );
    }
    final int? amountMinor = resolvedCurrency.tryParseMinorUnits(
      rawAmount.toStringAsFixed(2),
    );
    if (amountMinor == null || amountMinor <= 0) {
      return const LlmValidatedResult.rejected(
        'Failed integer minor-unit conversion for amount.',
      );
    }

    final Set<int> smsMinorCandidates = _extractAmountCandidatesMinor(
      normalizedBody,
      resolvedCurrency,
    );
    if (!smsMinorCandidates.contains(amountMinor)) {
      return const LlmValidatedResult.rejected(
        'Extracted transaction amount could not be corroborated in SMS text.',
      );
    }

    // 3. Optional available balance validation & corroboration.
    int? availableBalanceMinor;
    if (ext.availableBalance != null) {
      final double rawBal = ext.availableBalance!;
      if (rawBal.isNaN || rawBal.isInfinite || rawBal < 0) {
        return const LlmValidatedResult.rejected(
          'Available balance must be non-negative and finite.',
        );
      }
      final int? balMinor = resolvedCurrency.tryParseMinorUnits(
        rawBal.toStringAsFixed(2),
      );
      if (balMinor == null || balMinor < 0) {
        return const LlmValidatedResult.rejected(
          'Malformed available balance.',
        );
      }
      if (!smsMinorCandidates.contains(balMinor)) {
        return const LlmValidatedResult.rejected(
          'Extracted available balance could not be corroborated in SMS text.',
        );
      }
      availableBalanceMinor = balMinor;
    }

    // 4. Account reference resolution & corroboration without inventing refs.
    String? accountReference;
    final String? llmRef = ext.accountReference?.trim();
    if (llmRef == null || llmRef.isEmpty || llmRef == '<ACCOUNT_REF>') {
      // Recover real local reference from unredacted normalizedBody when present.
      accountReference = _extractLocalAccountReference(normalizedBody);
    } else {
      if (_codeOrSqlPattern.hasMatch(llmRef) || llmRef.length > 40) {
        return const LlmValidatedResult.rejected(
          'Invalid account reference in LLM output.',
        );
      }
      if (!_corroboratesAccountReference(normalizedBody, llmRef)) {
        return const LlmValidatedResult.rejected(
          'Extracted account reference was not found in SMS text.',
        );
      }
      accountReference = llmRef;
    }

    // 5. Description validation & corroboration against SMS text.
    final String description = ext.description?.trim() ?? '';
    if (description.isEmpty || _codeOrSqlPattern.hasMatch(description)) {
      return const LlmValidatedResult.rejected(
        'Missing or invalid transaction description.',
      );
    }
    if (!_corroboratesDescription(normalizedBody, description)) {
      return const LlmValidatedResult.rejected(
        'Extracted description could not be verified against SMS text.',
      );
    }

    // 6. Transaction date/time validation without ever substituting current date.
    final bool smsContainsDate = _dateLikeTokenPattern.hasMatch(normalizedBody);
    DateTime? occurredAt;
    final List<String> reviewWarnings = <String>[];

    if (ext.transactionDate == null || ext.transactionDate!.isEmpty) {
      if (smsContainsDate) {
        return const LlmValidatedResult.rejected(
          'LLM omitted transaction_date even though SMS contains a date token.',
        );
      }
      if (ext.transactionTime != null && ext.transactionTime!.isNotEmpty) {
        return const LlmValidatedResult.rejected(
          'LLM supplied transaction_time without transaction_date.',
        );
      }
      reviewWarnings.add(
        'Transaction date was not found in the SMS; please verify before confirming.',
      );
    } else {
      final ({int year, int month, int day})? parsedDate = _parseStrictIsoDate(
        ext.transactionDate!,
      );
      if (parsedDate == null) {
        return const LlmValidatedResult.rejected(
          'LLM returned invalid or impossible calendar date.',
        );
      }
      if (!_corroboratesDate(normalizedBody, parsedDate)) {
        return const LlmValidatedResult.rejected(
          'LLM transaction_date does not match any date in the SMS.',
        );
      }

      int hour = 0;
      int minute = 0;
      int second = 0;
      if (ext.transactionTime != null && ext.transactionTime!.isNotEmpty) {
        final ({int hour, int minute, int second})? parsedTime =
            _parseStrictTime(ext.transactionTime!);
        if (parsedTime == null) {
          return const LlmValidatedResult.rejected(
            'LLM returned invalid transaction_time.',
          );
        }
        hour = parsedTime.hour;
        minute = parsedTime.minute;
        second = parsedTime.second;
      }
      occurredAt = DateTime(
        parsedDate.year,
        parsedDate.month,
        parsedDate.day,
        hour,
        minute,
        second,
      );
    }

    if (ext.ambiguityNotes != null && ext.ambiguityNotes!.isNotEmpty) {
      reviewWarnings.add('Ambiguity note: ${ext.ambiguityNotes}');
    }

    // Never allow high LLM confidence to bypass deterministic caution.
    final double boundedConfidence =
        (ext.extractionConfidence.isNaN ? 0.5 : ext.extractionConfidence).clamp(
          0.0,
          0.84,
        );

    final ParsedSmsTransaction candidateTx = ParsedSmsTransaction(
      id: 'llm_${notification.effectiveTimestamp.millisecondsSinceEpoch}',
      transactionType: direction,
      amount: resolvedCurrency.toMajorDouble(amountMinor),
      amountMinor: amountMinor,
      currency: resolvedCurrency.code,
      bankName: trustedBank.bankName,
      bankFormat: trustedBank,
      accountReference: accountReference,
      availableBalance: availableBalanceMinor == null
          ? null
          : resolvedCurrency.toMajorDouble(availableBalanceMinor),
      availableBalanceMinor: availableBalanceMinor,
      description: description,
      occurredAt: occurredAt,
      rawSms: notification.body.trim(),
      confidence: boundedConfidence,
      parsingSource: SmsParsingSource.cloudLlm,
      templateId: SmsParsingSource.encodeCloudLlmModelMarker(
        apiResponse.modelIdentifier,
      ),
      modelIdentifier: apiResponse.modelIdentifier,
      notificationReceivedAt: notification.effectiveTimestamp,
    );

    final SmsValidationResult baseValidation = transactionValidator.validate(
      candidateTx,
      allowUnrecognizedBank: false,
    );
    if (!baseValidation.isValid) {
      return LlmValidatedResult.rejected(
        'Transaction validation failed: ${baseValidation.errors.join(' ')}',
      );
    }

    final List<String> allWarnings = List<String>.unmodifiable(<String>{
      ...baseValidation.warnings,
      ...reviewWarnings,
    });

    return LlmValidatedResult.accepted(
      transaction: candidateTx,
      validationResult: SmsValidationResult(
        errors: baseValidation.errors,
        warnings: allWarnings,
      ),
      warnings: allWarnings,
    );
  }

  static Set<int> _extractAmountCandidatesMinor(
    String normalizedBody,
    Currency currency,
  ) {
    final Set<int> out = <int>{};
    for (final Match m in _numericAmountPattern.allMatches(normalizedBody)) {
      final int? minor = currency.tryParseMinorUnits(m.group(0)!);
      if (minor != null) {
        out.add(minor);
      }
    }
    return out;
  }

  static bool _corroboratesCurrency(String normalizedBody, Currency currency) {
    final String upper = normalizedBody.toUpperCase();
    return switch (currency) {
      Currency.lkr => upper.contains('LKR') || upper.contains('RS'),
      Currency.usd => upper.contains('USD') || upper.contains(r'$'),
      Currency.eur => upper.contains('EUR') || normalizedBody.contains('€'),
      Currency.gbp => upper.contains('GBP') || normalizedBody.contains('£'),
    };
  }

  static String? _extractLocalAccountReference(String normalizedBody) {
    final Match? labeled = _localAccountPattern.firstMatch(normalizedBody);
    if (labeled != null) {
      final String candidate = labeled.group(1)!.trim();
      if (candidate.isNotEmpty) {
        return candidate;
      }
    }
    final Match? masked = _maskedTokenPattern.firstMatch(normalizedBody);
    return masked?.group(0)?.trim();
  }

  static bool _corroboratesAccountReference(
    String normalizedBody,
    String accountRef,
  ) {
    final String normalizedLower = normalizedBody.toLowerCase();
    final String refLower = accountRef.toLowerCase();
    if (normalizedLower.contains(refLower)) {
      return true;
    }
    final String digitsOnly = accountRef.replaceAll(RegExp(r'\D'), '');
    if (digitsOnly.length >= 3 && normalizedBody.contains(digitsOnly)) {
      return true;
    }
    return false;
  }

  static bool _corroboratesDescription(
    String normalizedBody,
    String description,
  ) {
    final String lowerBody = normalizedBody.toLowerCase();
    final String lowerDesc = description.toLowerCase();
    if (lowerBody.contains(lowerDesc)) {
      return true;
    }
    final List<String> words = lowerDesc
        .split(RegExp(r'[^a-z0-9]+'))
        .where((String w) => w.length >= 3)
        .toList();
    if (words.isEmpty) {
      return false;
    }
    return words.any((String w) => lowerBody.contains(w));
  }

  static ({int year, int month, int day})? _parseStrictIsoDate(String raw) {
    final Match? m = _isoDatePattern.firstMatch(raw.trim());
    if (m == null) {
      return null;
    }
    final int y = int.parse(m.group(1)!);
    final int mon = int.parse(m.group(2)!);
    final int d = int.parse(m.group(3)!);
    if (y < 2000 || y > 2100 || mon < 1 || mon > 12 || d < 1) {
      return null;
    }
    final DateTime check = DateTime(y, mon, d);
    if (check.year != y || check.month != mon || check.day != d) {
      return null;
    }
    return (year: y, month: mon, day: d);
  }

  static ({int hour, int minute, int second})? _parseStrictTime(String raw) {
    final Match? m = _timePattern.firstMatch(raw.trim());
    if (m == null) {
      return null;
    }
    final int h = int.parse(m.group(1)!);
    final int min = int.parse(m.group(2)!);
    final int sec = m.group(3) == null ? 0 : int.parse(m.group(3)!);
    if (h < 0 || h > 23 || min < 0 || min > 59 || sec < 0 || sec > 59) {
      return null;
    }
    return (hour: h, minute: min, second: sec);
  }

  static bool _corroboratesDate(
    String normalizedBody,
    ({int year, int month, int day}) date,
  ) {
    final String yyyy = date.year.toString().padLeft(4, '0');
    final String yy = (date.year % 100).toString().padLeft(2, '0');
    final String mm = date.month.toString().padLeft(2, '0');
    final String mNoPad = date.month.toString();
    final String dd = date.day.toString().padLeft(2, '0');
    final String dNoPad = date.day.toString();

    final List<String> candidates = <String>[
      '$yyyy-$mm-$dd',
      '$yyyy/$mm/$dd',
      '$dd/$mm/$yyyy',
      '$dd-$mm-$yyyy',
      '$dd.$mm.$yyyy',
      '$dd/$mm/$yy',
      '$dd-$mm-$yy',
      '$dd.$mm.$yy',
      '$dNoPad/$mNoPad/$yyyy',
      '$dNoPad-$mNoPad-$yyyy',
      '$dNoPad/$mNoPad/$yy',
      '$dd-$mm',
      '$dd/$mm',
    ];
    for (final String pattern in candidates) {
      if (normalizedBody.contains(pattern)) {
        return true;
      }
    }

    const List<String> months = <String>[
      'jan',
      'feb',
      'mar',
      'apr',
      'may',
      'jun',
      'jul',
      'aug',
      'sep',
      'oct',
      'nov',
      'dec',
    ];
    final String monthAbbr = months[date.month - 1];
    final RegExp namedDate = RegExp(
      '\\b0?$dNoPad[-\\s]+$monthAbbr[a-z]*[-\\s,]+(?:$yyyy|$yy)\\b',
      caseSensitive: false,
    );
    return namedDate.hasMatch(normalizedBody);
  }
}
