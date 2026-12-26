part of '../sms_transaction_parser.dart';

// Shared low-level extraction patterns and pure parsing utilities for
// amounts, balances, timestamps, account references, descriptions, and
// non-transaction message filtering.

// Supports ungrouped digits, international 3-digit grouping, and Sri Lankan
// 2/3-digit grouping while avoiding partial prefix matches on malformed
// numbers (e.g. "1,00.00", "1,00,00.00", "1,2345.00", or "10.1.2").
const String _amountNumberPattern =
    r'(?:[0-9]{1,3}(?:,[0-9]{3})+|[0-9]{1,2}(?:,[0-9]{2})+,[0-9]{3}|[0-9]+)(?:\.[0-9]+)?(?![0-9]|\.[0-9]|,[0-9,.])';

final RegExp _availableBalancePattern = RegExp(
  r'\b(?:Avl\.?\s*Bal|Available\s+Balance|Balance\s+available|Bal(?:ance)?)\b[:\s]*(?:(LKR|USD|Rs\.?|\$)\s*)?('
  '$_amountNumberPattern'
  r')',
  caseSensitive: false,
);
final RegExp _balanceClausePattern = RegExp(
  r'\b(?:Avl\.?\s*Bal|Available\s+Balance|Balance\s+available|Bal(?:ance)?)\b[:\s]*(?:(?:LKR|USD|Rs\.?|\$)\s*)?(?:'
  '$_amountNumberPattern'
  r'|[-–—]+)?',
  caseSensitive: false,
);
final RegExp _balanceTailPattern = RegExp(
  r'\b(?:Avl\.?\s*Bal|Available\s+Balance|Balance\s+available|Bal(?:ance)?)\b[:\s].*$',
  caseSensitive: false,
);
final RegExp _referenceTailPattern = RegExp(
  r'\bRef(?:erence)?\b(?:\s*(?:#|:))?.*$',
  caseSensitive: false,
);
final RegExp _trailingNoticePattern = RegExp(
  r'\b(?:Thank\s+you\s+for|Please\s+contact)\b.*$',
  caseSensitive: false,
);

final RegExp _amountCurrencyPattern = RegExp(
  r'(?:\b(LKR|USD|Rs\.?)|(\$))\s*('
  '$_amountNumberPattern'
  r')',
  caseSensitive: false,
);
final RegExp _suffixAmountCurrencyPattern = RegExp(
  r'(?<![0-9.,])\b('
  '$_amountNumberPattern'
  r')\s*(LKR|USD|Rs\.?)\b',
  caseSensitive: false,
);

final RegExp _creditKeywordPattern = RegExp(
  r'\b(?:credited|credit(?!\s+card)|incoming\s+transfer|received|deposited|deposit|refund(?:ed)?|cashback\s+credited)\b',
  caseSensitive: false,
);
final RegExp _debitKeywordPattern = RegExp(
  r'\b(?:debited|debit|deducted|withdrawal|withdrawn|pos\s+purchase|purchased|purchase|bill\s+payment|payment|paid|spent|charged)\b',
  caseSensitive: false,
);
final RegExp _explicitCreditPhrasePattern = RegExp(
  r'\b(?:payment|amount|transfer|funds?)\s+received\b|\bpayment\s+of\b.*\breceived\b',
  caseSensitive: false,
);
final RegExp _otpOrSecurityCodePattern = RegExp(
  r'\b(?:your\s+otp|otp\s+is|otp\b|one[\s-]?time\s+(?:password|pin|passcode)|verification\s+code|security\s+code|auth(?:entication)?\s+code|login\s+code|cvv)\b',
  caseSensitive: false,
);
final RegExp _nonCompletedOrPromoPattern = RegExp(
  r'\b(?:payment\s+reminder|due\s+(?:on|by)|upcoming\s+(?:bill|payment)|scheduled\s+for|txn\s+failed|payment\s+failed|transaction\s+declined|declined|unsuccessful|insufficient\s+funds|promo\s+code|discount\s+of|cashback\s+offer|get\s+(?:rs\.?|lkr|usd|\$)\s*[0-9,.]+\s+off|e-statement)\b',
  caseSensitive: false,
);
final RegExp _nonCompletedAttemptOrLoginPattern = RegExp(
  r"\b(?:attempted|use\s+code|to\s+approve|don'?t\s+share\s+this|do\s+not\s+share\s+(?:this\s+number|otp|pin|code)|logged\s+in|log\s*in\s+alert|sign[\s-]?in|card\s+blocked|has\s+been\s+blocked|update\s+your\s+.{0,40}\bapp|complete\s+the\s+update|google\s+play\s+store)\b",
  caseSensitive: false,
);

final RegExp _maskedAccountPattern = RegExp(
  r'\b(?:A\/C|Acct|Account|(?:Visa|Master\s*Card|Mastercard|Amex)(?:\s+Card)?|Card)(?:\s+(?:No\.?|Number|#):?)?\s+([*•X]{2,}(?:[\s\-]?[*•X0-9]+)*\d{3,4})\b',
  caseSensitive: false,
);
final RegExp _endingCardPattern = RegExp(
  r'\b((?:Card|Account|A\/C|Acct)\s+ending\s+(?:in\s+)?\d{4})\b',
  caseSensitive: false,
);

final RegExp _isoDatePattern = RegExp(
  r'\b(\d{4})-(\d{2})-(\d{2})(?:\s+(\d{2}):(\d{2})(?::(\d{2}))?)?\b',
);
final RegExp _slashDatePattern = RegExp(
  r'\b(\d{2})/(\d{2})/(\d{4})(?:\s+(\d{2}):(\d{2})(?::(\d{2}))?)?\b',
);
final RegExp _namedMonthDatePattern = RegExp(
  r'\b(\d{1,2})-([A-Za-z]{3})-(\d{4})(?:\s+(\d{2}):(\d{2})(?::(\d{2}))?)?\b',
);

final RegExp _dashDescriptionPattern = RegExp(r'\s+-\s+(.+?)\s*[.!?]?\s*$');
final RegExp _atMerchantPattern = RegExp(
  r'\bat\s+(.+?)(?=\s+on\s+\d{1,4}[-/]|[.!?]|$)',
  caseSensitive: false,
);
final RegExp _toPayeePattern = RegExp(
  r'\bto\s+(.+?)(?=\s+(?:completed|approved|processed|on\s+\d{1,4}[-/])|[.!?]|$)',
  caseSensitive: false,
);
final RegExp _fromSenderPattern = RegExp(
  r'\b(?:received\s+)?from\s+(?!(?:A\/C|Acct|Account|Card)\b)(.+?)(?=\s+on\s+\d{1,4}[-/]|[.!?]|$)',
  caseSensitive: false,
);
final RegExp _leadingActionDescriptionPattern = RegExp(
  r'^(?:(?:Bank\s+of\s+Ceylon(?:\s*\(BOC\))?|BOC)\s*[:\-]\s*)?(.+?)\s+(?:Debit|Credit)\s+(?:LKR|USD|Rs\.?|\$)\b',
  caseSensitive: false,
);
final RegExp _forPurposePattern = RegExp(
  r'\bfor\s+(.+?)(?=\s+(?:via|using|on\s+\d{1,4}[-/])|[.!?]|$)',
  caseSensitive: false,
);

const Map<String, int> _monthMap = {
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

bool _isNonTransactionMessage(String rawSms) {
  return _otpOrSecurityCodePattern.hasMatch(rawSms) ||
      _nonCompletedOrPromoPattern.hasMatch(rawSms) ||
      _nonCompletedAttemptOrLoginPattern.hasMatch(rawSms);
}

({double major, int minor})? _parseNonNegativeBalance(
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

({int hour, int minute})? _parseHourMinute24(String rawTime) {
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

DateTime? _combineNotificationDateWithTime(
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

DateTime? _resolveYearBoundaryDateTime({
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

DateTime? _parseDayMonthYearTime12h({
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

String _formatCombMerchantAndLocation(String raw) {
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

({double major, int minor})? _extractAvailableBalance(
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

String _stripNonTransactionClausesSafely(String rawSms) {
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

({double amount, int amountMinor, String currency})? _extractAmountAndCurrency(
  String workingText, {
  bool allowSuffix = false,
}) {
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

({double amount, int amountMinor, String currency})? _parseMoneyTokens({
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

Currency? _normalizeCurrency(String rawCurrency) {
  final Currency? parsed = Currency.tryFromToken(rawCurrency);
  if (parsed == Currency.lkr || parsed == Currency.usd) {
    return parsed;
  }
  return null;
}

SmsTransactionType _extractTransactionType(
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

String? _extractAccountReference(String workingText) {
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

DateTime? _extractOccurredAt(String workingText) {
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

DateTime? _buildValidDateTime({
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

String? _extractDescription(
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

String _resolveOpenSenderSourceName(String sender) {
  final String trimmed = sender.trim();
  return trimmed.isNotEmpty ? trimmed : 'SMS Notification';
}

String _cleanDescription(String raw) {
  return raw.trim().replaceAll(RegExp(r'[.,;:]+$'), '').trim();
}

const int _fnv1a32OffsetBasis = 0x811c9dc5;
const int _fnv1a32Prime = 0x01000193;
const int _uint32Mask = 0xffffffff;
const String _defaultParsedTxIdPrefix = 'sms_tx_';

/// Generates a deterministic 32-bit FNV-1a transaction identifier from
/// [sender] and [rawSms] when no custom [SmsTransactionIdGenerator] is supplied.
String _defaultIdGenerator(String sender, String rawSms) {
  int hash = _fnv1a32OffsetBasis;
  final String input = '${sender.trim()}|${rawSms.trim()}';
  for (final int codeUnit in input.codeUnits) {
    hash ^= codeUnit;
    hash = (hash * _fnv1a32Prime) & _uint32Mask;
  }
  return '$_defaultParsedTxIdPrefix${hash.toRadixString(16).padLeft(8, '0')}';
}
