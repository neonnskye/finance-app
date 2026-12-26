part of '../sms_transaction_parser.dart';

// Bank-specific SMS regex patterns for supported Sri Lankan banks.

final RegExp _bocTransactionPattern = RegExp(
  r'^(Online\s+Transfer\s+(Credit|Debit)|ATM\s+Withdrawal)\s+(Rs\.?|LKR)\s*(\S+?)(?=\.?(?:\s|$))\.?(?:\s+(To|From)\s+(?:A\/C|Acct|Account)(?:\s+No\.?)?\s+([*•X0-9-]+?)(?=\.?(?:\s|$))\.?)?(?:\s*\.?\s*Balance\s+available\s+(?:(Rs\.?|LKR)\s*)?(\S+?)(?=\.?(?:\s|$|-))\.?)?(?:\s*(?:-\s*)?Thank\s+you\s+for\s+banking\s+with\s+BOC\.?)?\s*$',
  caseSensitive: false,
);
final RegExp _bocHeaderCheckPattern = RegExp(
  r'^(?:Online\s+Transfer\s+(?:Credit|Debit)|ATM\s+Withdrawal)\b',
  caseSensitive: false,
);

final RegExp _combAnnualOrNamedDebitPattern = RegExp(
  r'^SMS\s+Alert\s+(.+?)\s+Debit\s+for\s+(Rs\.?|LKR|USD)\s*([^\s]+)\s+to\s+(\d{6,20})\s+at\s+(\d{1,2}:\d{2})\s+at\s+(.+?)\s*[.!?]?\s*$',
  caseSensitive: false,
);
final RegExp _combCardPurchasePattern = RegExp(
  r'^Dear\s+Cardholder,\s+Purchase\s+at\s+(.+?)\s+for\s+(LKR|USD|Rs\.?)\s*([^\s]+)\s+on\s+(\d{1,2})/(\d{1,2})/(\d{2,4})\s+(\d{1,2}):(\d{2})\s*(AM|PM)\s+has\s+been\s+authori[sz]ed\s+on\s+your\s+debit\s+card\s+ending\s+(#?[*•X0-9]{2,})\s*[.!?]?\s*$',
  caseSensitive: false,
);
final RegExp _combIncomingCreditPattern = RegExp(
  r'^Credit\s+for\s+(Rs\.?|LKR|USD)\s*([^\s]+)\s+to\s+(\d{6,20})\s+at\s+(\d{1,2}:\d{2})\s+at\s+(.+?)\s*[.!?]?\s*$',
  caseSensitive: false,
);
final RegExp _combCardNetworkSplitPattern = RegExp(
  r'^(.*?)\s+(?:Visa(?:\s+Master(?:card)?)?|Master\s*Card|Mastercard)(?:\s+(.*))?$',
  caseSensitive: false,
);

final RegExp _hnbStructuredAlertPattern = RegExp(
  r'^(?:HNB\s+SMS\s+ALERT\s*:\s*(INTERNET|PURCHASE)|TRANSACTION\s+REVERSAL)\s*,\s*(Debit\s+account|Credit\s+account|Account)\s*:\s*([^,\s]+)\s*,\s*Location\s*:\s*(.+?)\s*,\s*Amount(?:\(Approx\.\))?\s*:\s*([^\s,]+)\s+(LKR|USD|Rs\.?)\s*,\s*Av\.?Bal\s*:\s*([^\s,]+)\s+(LKR|USD|Rs\.?)\s*,\s*Date\s*:\s*(\d{2})\.(\d{2})\.(\d{2})\s*,\s*Time\s*:\s*(\d{2}):(\d{2})(?:\s*,\s*Hot\s*Line\s*:\s*[0-9\s+-]+)?\s*[.!?]?\s*$',
  caseSensitive: false,
);

final RegExp _peoplesBankCdmAtmPattern = RegExp(
  r'^Dear\s+Sir/Madam,\s+Your\s+A/C\s+([0-9A-Za-z*.-]+)\s+has\s+been\s+(Credited|debited)\s+by\s+(Rs\.?|LKR|USD)\s*([^\s]+)\s+\((CDM|ATM)\s+@(\d{2}):(\d{2})\s+(\d{2})/(\d{2})/(\d{4})\s+at\s+([^)]+)\)\s*\.\s*\[Av_Bal:\s*(?:(Rs\.?|LKR|USD)\s*)?([^\s\]]+)\s+as\s+of\s+SMS\]\s*[.!?]?\s*$',
  caseSensitive: false,
);

final RegExp _peoplesBankLankaPayPattern = RegExp(
  r'^LANKAPAY\s*-\s*ONLINE\s+Transfer\s+of\s+(LKR|USD|Rs\.?)\s*([^\s]+)\s+to\s+(?:A/C|Acct|Account)\s+([^\s]+)\s+on\s+(\d{4})-(\d{2})-(\d{2})\s+(\d{2}):(\d{2})\s+Ref\s+([A-Za-z0-9-]+)\s+is\s+successful\.\s+Call\s*Centre\s+1961\.?\s*$',
  caseSensitive: false,
);

final RegExp _pabcTransactionPattern = RegExp(
  r'^Yr\s+A/C\s+([*•X0-9-]+)\s+(Debited|Credited)\s+(Rs\.?|LKR|USD)\s*([^\s:]+)\s*:\s*\[([^\]]+)\]\s+on\s+(\d{2})-(\d{2})\s+(\d{2}):(\d{2}):(\d{2})(?:\s+As\s+of\s+available\s+bal\s*:\s*(?:(Rs\.?|LKR|USD)\s*)?([^\s-]+))?(?:\s*-?\s*0114667222)?\s*[.!?]?\s*$',
  caseSensitive: false,
);
final RegExp _pabcInnerTimestampPattern = RegExp(
  r'(?:^|/|\s)(\d{2})-(\d{2})-(\d{4})\s+(\d{2}):(\d{2}):(\d{2})(?:/|\s|$)',
);

final RegExp _seylanTransactionPattern = RegExp(
  r'^Your\s+Account\s+([0-9A-Za-z*.-]+)\s+was\s+(debited|credited)\s+by\s+(LKR|USD|Rs\.?)\s*([^\s]+)\s+(.+?)\s+on\s+(\d{2})/(\d{2})/(\d{4})\s+(\d{2}):(\d{2}):(\d{2})\s*(AM|PM)\.\s*Thank\s+you\.\s+SEYLAN\s+SMS\s+ALERT\.?\s*$',
  caseSensitive: false,
);

final RegExp _sampathSecurityFooterPattern = RegExp(
  r'\s*To\s+Inq\s+Call\s+0112303050\s+Get\s+protected\s*-\s*Do\s+not\s+Share\s+OTP\s*$',
  caseSensitive: false,
);
final RegExp _sampathAtmDebitPattern = RegExp(
  r'^(LKR)\s+([^\s]+)\s+debited\s+from\s+AC\s+((?=[*•X0-9-]*\d)[*•X0-9-]+)\s+via\s+ATM\s+at\s+(.+?)\s+(\d{2})/(\d{2})/(\d{4})\s+(\d{2}):(\d{2}):(\d{2})\s*$',
  caseSensitive: false,
);
final RegExp _sampathCreditPattern = RegExp(
  r'^(LKR)\s+([^\s]+)\s+credited\s+to\s+AC\s+((?=[*•X0-9-]*\d)[*•X0-9-]+)\s+for\s+(.+?)\s+(\d{2})/(\d{2})/(\d{4})\s+(\d{2}):(\d{2}):(\d{2})\s*$',
  caseSensitive: false,
);
final RegExp _sampathMissingAmountHeaderPattern = RegExp(
  r'^LKR\s+(?:debited\s+from|credited\s+to)\b',
  caseSensitive: false,
);

/// Bank-specific deterministic parsers and open-sender fallback parsing for
/// [SmsTransactionParser].
extension _SriLankanBankParsers on SmsTransactionParser {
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
}
