import '../../../domain/models/account.dart';
import '../../../domain/models/currency.dart';
import '../../../domain/models/pending_sms_transaction.dart';
import '../../../domain/models/sms_account_mapping.dart';
import '../../../ui/core/formatters/money_formatter.dart';
import '../models/incoming_sms_notification.dart';
import '../models/native_sms_queue_models.dart';
import '../models/parsed_sms_transaction.dart';
import '../models/sms_bank_format.dart';
import 'sms_account_matcher.dart';
import 'sms_duplicate_detector.dart';
import 'sms_preprocessor.dart';
import 'sms_transaction_parser.dart';

/// Read-only, explicitly unverified candidate details extracted from a held
/// `unsupported_bank_format` SMS so the user can inspect the message before
/// confirming the format.
///
/// Never creates a transaction or bypasses sender verification / validation.
class UnsupportedSmsCandidatePreview {
  /// Creates an [UnsupportedSmsCandidatePreview].
  const UnsupportedSmsCandidatePreview({
    required this.bankFormat,
    required this.bankName,
    this.amountMinor,
    this.currency,
    required this.transactionType,
    this.maskedAccountReference,
    this.availableBalanceMinor,
    this.transactionReference,
    required this.originalSms,
    required this.parseReason,
    required this.missingFields,
    required this.accountMatchFound,
    this.matchedAccountLabel,
    required this.accountMatchExplanation,
  });

  final SmsBankFormat bankFormat;
  final String bankName;
  final int? amountMinor;
  final String? currency;
  final SmsTransactionType transactionType;
  final String? maskedAccountReference;
  final int? availableBalanceMinor;
  final String? transactionReference;
  final String originalSms;
  final String parseReason;
  final List<String> missingFields;
  final bool accountMatchFound;
  final String? matchedAccountLabel;
  final String accountMatchExplanation;

  /// Formats [amountMinor] with [currency] when identifiable, or `null`.
  String? get formattedAmount {
    final int? minor = amountMinor;
    final String? code = currency;
    if (minor == null || minor <= 0 || code == null) {
      return null;
    }
    final Currency? resolved = Currency.tryFromToken(code);
    if (resolved == null) {
      return '$code ${(minor / 100.0).toStringAsFixed(2)}';
    }
    return MoneyFormatter.formatWithCodeMinor(
      minor,
      resolved,
      alwaysShowDecimals: true,
    );
  }

  /// Formats [availableBalanceMinor] with [currency] when identifiable.
  String? get formattedAvailableBalance {
    final int? minor = availableBalanceMinor;
    if (minor == null || minor < 0) {
      return null;
    }
    final Currency resolved = Currency.tryFromToken(currency) ?? Currency.lkr;
    return MoneyFormatter.formatWithCodeMinor(
      minor,
      resolved,
      alwaysShowDecimals: true,
    );
  }
}

/// Safely extracts unverified preview details and account-matching diagnostics
/// for recognized-bank `unsupported_bank_format` held notifications.
class UnsupportedSmsCandidateInspector {
  const UnsupportedSmsCandidateInspector({
    this.parser = const SmsTransactionParser(isReleaseBuild: true),
    this.preprocessor = const SmsPreprocessor(),
    this.accountMatcher = const SmsAccountMatcher(),
  });

  final SmsTransactionParser parser;
  final SmsPreprocessor preprocessor;
  final SmsAccountMatcher accountMatcher;

  static const String _monetaryNumberBody =
      r'(?<![0-9,.])(?:[0-9]{1,3}(?:,[0-9]{3})+|[0-9]{1,2}(?:,[0-9]{2})+,[0-9]{3}|[0-9]+)(?:\.[0-9]{1,2})?(?![0-9,]|\.[0-9])';

  static final RegExp _partialAmountPattern = RegExp(
    r'(?:(LKR|USD|EUR|GBP|Rs\.?|\$)\s*)'
    '($_monetaryNumberBody)'
    r'|'
    '($_monetaryNumberBody)'
    r'\s*(LKR|USD|EUR|GBP|Rs\.?)',
    caseSensitive: false,
  );
  static final RegExp _partialBalancePattern = RegExp(
    r'\b(?:Avl\.?\s*Bal|Av\.?\s*Bal|Avail\.?\s*Bal|Available\s+(?:Bal(?:ance)?|funds)|Balance\s+available|A/C\s*Bal(?:ance)?|New\s+Bal(?:ance)?|Bal(?:ance)?)\s*[:\-]?\s*(?:(LKR|USD|EUR|GBP|Rs\.?|\$)\s*)?'
    '($_monetaryNumberBody)'
    r'(?:\s*(LKR|USD|EUR|GBP|Rs\.?))?',
    caseSensitive: false,
  );
  static final RegExp _partialAccountPattern = RegExp(
    r'(?:A/C|Acc(?:ount)?|Card)(?:\s*(?:No\.?|Number|#))?(?:\s+ending(?:\s+in)?)?\s*[:#\-]?\s*([*•Xx#0-9-]{3,20})',
    caseSensitive: false,
  );
  static final RegExp _debitHint = RegExp(
    r'\b(?:debited|debit|deducted|withdrawn|withdrawal|purchase|purchased|paid|spent|charged)\b',
    caseSensitive: false,
  );
  static final RegExp _creditHint = RegExp(
    r'\b(?:credited|credit|deposited|deposit|received|refund(?:ed)?)\b',
    caseSensitive: false,
  );

  /// Extracts candidate preview details for [item], or returns `null` if [item]
  /// is not a confirmable format mismatch or has no preserved SMS body.
  UnsupportedSmsCandidatePreview? inspect({
    required RejectedIncomingQueueItem item,
    required List<Account> accounts,
    required List<SmsAccountMapping> mappings,
  }) {
    if (!item.canConfirmFormatMismatch) {
      return null;
    }
    final String? rawBody = item.rawBody?.trim();
    if (rawBody == null || rawBody.isEmpty) {
      return null;
    }

    final SmsBankFormat bankFormat = SmsBankFormat.values.firstWhere(
      (SmsBankFormat f) => f.isKnown && f.name == item.detectedBankFormat,
      orElse: () => SmsBankFormat.unknown,
    );
    if (!bankFormat.isKnown) {
      return null;
    }

    final IncomingSmsNotification syntheticNotification =
        IncomingSmsNotification(
          notificationKey: 'preview_${item.queueId}',
          packageName: 'preview',
          sender: item.sender,
          body: rawBody,
          receivedAt: item.createdAt,
          queueId: item.queueId,
        );
    final SmsParseResult fullResult = parser.parseConfirmedFormatMismatch(
      notification: syntheticNotification,
      verifiedBankFormat: bankFormat,
    );

    int? amountMinor;
    String? currency;
    SmsTransactionType transactionType = SmsTransactionType.unknown;
    String? rawAccountRef;
    int? availableBalanceMinor;
    String? transactionReference;
    String parseReason = item.rejectionReason.userLabel;

    if (fullResult.isSuccess && fullResult.transaction != null) {
      final ParsedSmsTransaction tx = fullResult.transaction!;
      amountMinor = tx.resolvedAmountMinor;
      currency = Currency.tryFromToken(tx.currency)?.code ?? tx.currency;
      transactionType = tx.transactionType;
      rawAccountRef = tx.accountReference;
      availableBalanceMinor = tx.resolvedAvailableBalanceMinor;
      transactionReference =
          tx.transactionReference ??
          SmsDuplicateDetector.extractTransactionReference(
            rawSms: rawBody,
            description: tx.description,
            bankFormat: bankFormat,
          );
    } else {
      if (fullResult.errorMessage != null &&
          fullResult.errorMessage!.trim().isNotEmpty) {
        parseReason =
            '${item.rejectionReason.userLabel} (${fullResult.errorMessage!.trim()})';
      }
      final String normalized = preprocessor.normalizeBody(rawBody);
      final RegExpMatch? balMatch = _partialBalancePattern.firstMatch(
        normalized,
      );
      if (balMatch != null && balMatch.group(2) != null) {
        final Currency balCur =
            Currency.tryFromToken(balMatch.group(1) ?? balMatch.group(3)) ??
            Currency.lkr;
        availableBalanceMinor = balCur.tryParseMinorUnits(balMatch.group(2)!);
      }
      final String withoutBalance = balMatch == null
          ? normalized
          : normalized.replaceRange(balMatch.start, balMatch.end, ' ');
      final RegExpMatch? amtMatch = _partialAmountPattern.firstMatch(
        withoutBalance,
      );
      if (amtMatch != null) {
        final String? curToken = amtMatch.group(1) ?? amtMatch.group(4);
        final String? numToken = amtMatch.group(2) ?? amtMatch.group(3);
        final Currency? parsedCur = Currency.tryFromToken(curToken);
        if (parsedCur != null && numToken != null) {
          final int? parsedMinor = parsedCur.tryParseMinorUnits(numToken);
          if (parsedMinor != null && parsedMinor > 0) {
            amountMinor = parsedMinor;
            currency = parsedCur.code;
          }
        }
      }
      final bool hasDebit = _debitHint.hasMatch(withoutBalance);
      final bool hasCredit = _creditHint.hasMatch(withoutBalance);
      if (hasDebit && !hasCredit) {
        transactionType = SmsTransactionType.debit;
      } else if (hasCredit && !hasDebit) {
        transactionType = SmsTransactionType.credit;
      }
      final RegExpMatch? accMatch = _partialAccountPattern.firstMatch(
        normalized,
      );
      rawAccountRef = accMatch?.group(1)?.trim();
      transactionReference = SmsDuplicateDetector.extractTransactionReference(
        rawSms: rawBody,
        description: '',
        bankFormat: bankFormat,
      );
    }

    final String? maskedAccount = _maskAccountReference(rawAccountRef);
    final List<String> missingFields = <String>[
      if (amountMinor == null || amountMinor <= 0)
        'Transaction amount could not be identified.',
      if (transactionType == SmsTransactionType.unknown)
        'Debit or credit direction could not be identified.',
      if (maskedAccount == null)
        'Account number was not present in the message.',
    ];

    // Evaluate account match strictly via existing SmsAccountMatcher rules
    // (preserving Cash-on-Hand block, currency match, and bank eligibility).
    final String effectiveCurrency = currency ?? 'LKR';
    final PendingSmsTransaction syntheticPending = PendingSmsTransaction(
      id: 'preview_${item.queueId}',
      exactFingerprint: 'preview_${item.queueId}',
      notificationKey: 'preview_${item.queueId}',
      sender: item.sender,
      bankFormat: bankFormat.name,
      bankName: bankFormat.bankName,
      transactionType: transactionType == SmsTransactionType.credit
          ? 'credit'
          : 'debit',
      amountMinor: amountMinor ?? 100,
      currency: effectiveCurrency,
      accountReference: rawAccountRef,
      availableBalanceMinor: availableBalanceMinor,
      description: '${bankFormat.bankName} Transaction',
      occurredAt: item.createdAt,
      confidence: 0.70,
      createdAt: item.createdAt,
    );

    final SmsReviewAccountResolution resolution =
        SmsAccountMatcher.resolveReviewAccountDestination(
          pending: syntheticPending,
          accounts: accounts,
          mappings: mappings,
        );

    final bool accountMatchFound = resolution.canConfirm;
    final String? matchedAccountLabel = accountMatchFound
        ? (resolution.account != null
              ? _formatAccountLabel(resolution.account!)
              : resolution.displayLabel)
        : null;
    final String accountMatchExplanation = accountMatchFound
        ? 'Matched to ${matchedAccountLabel ?? bankFormat.bankName}.'
        : (resolution.warningMessage ??
              'No matching ${bankFormat.bankName} ($effectiveCurrency) account '
                  'found${maskedAccount == null ? '' : ' for $maskedAccount'}. '
                  'You can select or create an eligible account during review.');

    return UnsupportedSmsCandidatePreview(
      bankFormat: bankFormat,
      bankName: bankFormat.bankName,
      amountMinor: amountMinor,
      currency: currency,
      transactionType: transactionType,
      maskedAccountReference: maskedAccount,
      availableBalanceMinor: availableBalanceMinor,
      transactionReference: transactionReference,
      originalSms: rawBody,
      parseReason: parseReason,
      missingFields: List<String>.unmodifiable(missingFields),
      accountMatchFound: accountMatchFound,
      matchedAccountLabel: matchedAccountLabel,
      accountMatchExplanation: accountMatchExplanation,
    );
  }

  static String? _maskAccountReference(String? raw) {
    if (raw == null) {
      return null;
    }
    final String trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return null;
    }
    final RegExpMatch? tail = RegExp(r'(\d{3,4})$').firstMatch(trimmed);
    if (tail != null) {
      return '•••• ${tail.group(1)}';
    }
    return trimmed;
  }

  static String _formatAccountLabel(Account account) {
    final String sub = (account.subtitle ?? '').trim();
    return sub.isEmpty ? account.name : '${account.name} · $sub';
  }
}
