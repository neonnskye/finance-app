import '../../../domain/models/currency.dart';
import '../../../domain/models/sms_parsing_provenance.dart';
import 'sms_bank_format.dart';

/// Transaction direction parsed from a bank SMS message.
enum SmsTransactionType {
  debit(label: 'Debit'),
  credit(label: 'Credit'),
  unknown(label: 'Unknown');

  const SmsTransactionType({required this.label});

  /// Human-readable label for display in review screens and lists.
  final String label;
}

/// Immutable representation of a transaction extracted from a bank SMS.
///
/// Retains exact integer [amountMinor] and [availableBalanceMinor] alongside
/// [amount] and [availableBalance] for backward compatibility with existing
/// demo UI callers and tests.
class ParsedSmsTransaction {
  /// Creates an immutable [ParsedSmsTransaction].
  ///
  /// Requires [confidence] to be in the inclusive range `0.0` to `1.0`.
  const ParsedSmsTransaction({
    required this.id,
    required this.transactionType,
    required this.amount,
    required this.currency,
    required this.bankName,
    this.accountReference,
    this.transactionReference,
    this.availableBalance,
    this.amountMinor,
    this.availableBalanceMinor,
    this.bankFormat,
    required this.description,
    this.occurredAt,
    required this.rawSms,
    required this.confidence,
    this.parsingSource = SmsParsingSource.deterministic,
    this.templateId,
    this.templateVersion,
    this.modelIdentifier,
    this.notificationReceivedAt,
  }) : assert(
         confidence >= 0.0 && confidence <= 1.0,
         'confidence must be between 0.0 and 1.0',
       );

  /// Unique identifier for this parsed transaction record.
  final String id;

  /// Direction of the transaction (`debit`, `credit`, or `unknown`).
  final SmsTransactionType transactionType;

  /// Extracted monetary amount in major units (derived from [amountMinor] when
  /// parsed from SMS).
  final double amount;

  /// Currency code extracted from the SMS (for example, `'LKR'` or `'USD'`).
  final String currency;

  /// Identified bank or message source name (for example, `'Bank of Ceylon (BOC)'`).
  final String bankName;

  /// Optional masked account or card reference (for example, `'•••• 4821'`).
  final String? accountReference;

  /// Optional bank-provided transaction/reference identifier when present in
  /// the SMS (for example, LankaPay `Ref` or PABC CEFT transfer reference).
  /// Always `null` when the bank SMS does not provide one.
  final String? transactionReference;

  /// Optional post-transaction available balance reported by the bank SMS.
  final double? availableBalance;

  /// Exact parsed amount in integer minor units when available.
  final int? amountMinor;

  /// Exact parsed informational available balance in integer minor units when
  /// available.
  final int? availableBalanceMinor;

  /// Detected bank format, when identified by [BankFormatDetector].
  final SmsBankFormat? bankFormat;

  /// Merchant name, payee, or short transaction description.
  final String description;

  /// Date and time the transaction occurred, if found in the SMS.
  final DateTime? occurredAt;

  /// Original unedited SMS text used to produce this parsed result.
  final String rawSms;

  /// Parser confidence score in the range `0.0` (lowest) to `1.0` (highest).
  final double confidence;

  /// Strategy source that interpreted this transaction.
  final SmsParsingSource parsingSource;

  /// Optional learned template identifier when parsed via `learnedTemplate`.
  final String? templateId;

  /// Optional learned template version when parsed via `learnedTemplate`.
  final int? templateVersion;

  /// Optional LLM model identifier when parsed via `cloudLlm`.
  final String? modelIdentifier;

  /// Timestamp when the SMS notification was received on the device (distinct
  /// from [occurredAt]).
  final DateTime? notificationReceivedAt;

  /// Resolves exact integer minor units for [amountMinor] (or safely falls back
  /// from finite [amount] using [Currency.minorUnitsFromLegacyDouble]).
  ///
  /// Returns `null` if [amount] is non-finite or currency is unsupported.
  int? get resolvedAmountMinor {
    if (amountMinor != null) {
      return amountMinor;
    }
    final Currency? resolvedCurrency = Currency.tryFromToken(currency);
    if (resolvedCurrency == null || !amount.isFinite) {
      return null;
    }
    return resolvedCurrency.minorUnitsFromLegacyDouble(amount);
  }

  /// Resolves exact integer minor units for [availableBalanceMinor] (or safely
  /// falls back from finite [availableBalance]).
  int? get resolvedAvailableBalanceMinor {
    if (availableBalanceMinor != null) {
      return availableBalanceMinor;
    }
    final double? legacy = availableBalance;
    final Currency? resolvedCurrency = Currency.tryFromToken(currency);
    if (legacy == null || resolvedCurrency == null || !legacy.isFinite) {
      return null;
    }
    return resolvedCurrency.minorUnitsFromLegacyDouble(legacy);
  }

  /// Returns a copy of this transaction with the given fields replaced.
  ///
  /// Throws an [ArgumentError] if the resulting [confidence] is outside
  /// `0.0..1.0`. If [amount] is replaced without specifying [amountMinor],
  /// stale [amountMinor] is cleared so minor units do not go out of sync.
  ParsedSmsTransaction copyWith({
    String? id,
    SmsTransactionType? transactionType,
    double? amount,
    int? amountMinor,
    bool clearAmountMinor = false,
    String? currency,
    String? bankName,
    String? accountReference,
    bool clearAccountReference = false,
    String? transactionReference,
    bool clearTransactionReference = false,
    double? availableBalance,
    bool clearAvailableBalance = false,
    int? availableBalanceMinor,
    bool clearAvailableBalanceMinor = false,
    SmsBankFormat? bankFormat,
    bool clearBankFormat = false,
    String? description,
    DateTime? occurredAt,
    bool clearOccurredAt = false,
    String? rawSms,
    double? confidence,
    SmsParsingSource? parsingSource,
    String? templateId,
    bool clearTemplateId = false,
    int? templateVersion,
    bool clearTemplateVersion = false,
    String? modelIdentifier,
    bool clearModelIdentifier = false,
    DateTime? notificationReceivedAt,
    bool clearNotificationReceivedAt = false,
  }) {
    final double nextConfidence = confidence ?? this.confidence;
    if (nextConfidence.isNaN || nextConfidence < 0.0 || nextConfidence > 1.0) {
      throw ArgumentError.value(
        nextConfidence,
        'confidence',
        'confidence must be between 0.0 and 1.0',
      );
    }

    final int? nextAmountMinor = clearAmountMinor
        ? null
        : (amountMinor ?? (amount != null ? null : this.amountMinor));

    final int? nextAvailableBalanceMinor =
        (clearAvailableBalance || clearAvailableBalanceMinor)
        ? null
        : (availableBalanceMinor ??
              (availableBalance != null ? null : this.availableBalanceMinor));

    return ParsedSmsTransaction(
      id: id ?? this.id,
      transactionType: transactionType ?? this.transactionType,
      amount: amount ?? this.amount,
      currency: currency ?? this.currency,
      bankName: bankName ?? this.bankName,
      accountReference: clearAccountReference
          ? null
          : (accountReference ?? this.accountReference),
      transactionReference: clearTransactionReference
          ? null
          : (transactionReference ?? this.transactionReference),
      availableBalance: clearAvailableBalance
          ? null
          : (availableBalance ?? this.availableBalance),
      amountMinor: nextAmountMinor,
      availableBalanceMinor: nextAvailableBalanceMinor,
      bankFormat: clearBankFormat ? null : (bankFormat ?? this.bankFormat),
      description: description ?? this.description,
      occurredAt: clearOccurredAt ? null : (occurredAt ?? this.occurredAt),
      rawSms: rawSms ?? this.rawSms,
      confidence: nextConfidence,
      parsingSource: parsingSource ?? this.parsingSource,
      templateId: clearTemplateId ? null : (templateId ?? this.templateId),
      templateVersion: clearTemplateVersion
          ? null
          : (templateVersion ?? this.templateVersion),
      modelIdentifier: clearModelIdentifier
          ? null
          : (modelIdentifier ?? this.modelIdentifier),
      notificationReceivedAt: clearNotificationReceivedAt
          ? null
          : (notificationReceivedAt ?? this.notificationReceivedAt),
    );
  }

  /// Serializes this transaction to an untyped map for platform channel use.
  Map<String, Object?> toMap() {
    return <String, Object?>{
      'id': id,
      'transactionType': transactionType.name,
      'amount': amount,
      'amountMinor': resolvedAmountMinor,
      'currency': currency,
      'bankName': bankName,
      'bankFormat': bankFormat?.name,
      'accountReference': accountReference,
      'transactionReference': transactionReference,
      'availableBalance': availableBalance,
      'availableBalanceMinor': resolvedAvailableBalanceMinor,
      'description': description,
      'occurredAt': occurredAt?.millisecondsSinceEpoch,
      'rawSms': rawSms,
      'confidence': confidence,
      'parsingSource': parsingSource.dbValue,
      'templateId': templateId,
      'templateVersion': templateVersion,
      'modelIdentifier': modelIdentifier,
      'notificationReceivedAt': notificationReceivedAt?.millisecondsSinceEpoch,
    };
  }

  /// Reconstructs a [ParsedSmsTransaction] from a platform channel [raw] map,
  /// or returns `null` if required fields are missing or invalid.
  static ParsedSmsTransaction? tryFromMap(Object? raw) {
    if (raw is! Map<Object?, Object?>) {
      return null;
    }

    final String? id = _readNonEmptyString(raw['id']);
    final String? typeName = _readNonEmptyString(raw['transactionType']);
    final String? currency = _readNonEmptyString(raw['currency']);
    final String? bankName = _readNonEmptyString(raw['bankName']);
    final String? description = _readNonEmptyString(raw['description']);
    final String? rawSms = _readNonEmptyString(raw['rawSms']);
    final double? confidence = _readDouble(raw['confidence']);

    final Object? rawAmountMinor = raw['amountMinor'];
    final int? amountMinor = rawAmountMinor is int ? rawAmountMinor : null;
    final Currency? resolvedCurrency = Currency.tryFromToken(currency);
    final double? amount =
        _readDouble(raw['amount']) ??
        (amountMinor != null && resolvedCurrency != null
            ? resolvedCurrency.toMajorDouble(amountMinor)
            : null);

    if (id == null ||
        typeName == null ||
        amount == null ||
        !amount.isFinite ||
        currency == null ||
        bankName == null ||
        description == null ||
        rawSms == null ||
        confidence == null ||
        !confidence.isFinite ||
        confidence < 0.0 ||
        confidence > 1.0) {
      return null;
    }

    final SmsTransactionType transactionType = SmsTransactionType.values
        .firstWhere(
          (SmsTransactionType value) => value.name == typeName,
          orElse: () => SmsTransactionType.unknown,
        );

    final Object? rawAccountRef = raw['accountReference'];
    final String? accountReference = rawAccountRef is String
        ? (rawAccountRef.trim().isEmpty ? null : rawAccountRef.trim())
        : null;
    final String? transactionReference = _readNonEmptyString(
      raw['transactionReference'],
    );

    final Object? rawBalanceMinor = raw['availableBalanceMinor'];
    final int? availableBalanceMinor = rawBalanceMinor is int
        ? rawBalanceMinor
        : null;
    final double? rawBalance =
        _readDouble(raw['availableBalance']) ??
        (availableBalanceMinor != null && resolvedCurrency != null
            ? resolvedCurrency.toMajorDouble(availableBalanceMinor)
            : null);
    final double? availableBalance =
        (rawBalance == null || rawBalance.isNaN || rawBalance.isInfinite)
        ? null
        : rawBalance;

    final Object? rawBankFormat = raw['bankFormat'];
    SmsBankFormat? bankFormat;
    if (rawBankFormat is String) {
      for (final SmsBankFormat value in SmsBankFormat.values) {
        if (value.name == rawBankFormat.trim()) {
          bankFormat = value;
          break;
        }
      }
    }

    final Object? rawOccurredAt = raw['occurredAt'];
    final DateTime? occurredAt = switch (rawOccurredAt) {
      int millis when millis >= 0 => DateTime.fromMillisecondsSinceEpoch(
        millis,
      ),
      String iso => DateTime.tryParse(iso.trim()),
      _ => null,
    };

    final SmsParsingSource parsingSource =
        SmsParsingSource.tryFromDbValue(
          raw['parsingSource'] is String
              ? raw['parsingSource'] as String
              : null,
        ) ??
        SmsParsingSource.deterministic;
    final String? templateId = _readNonEmptyString(raw['templateId']);
    final String? modelIdentifier = _readNonEmptyString(raw['modelIdentifier']);
    final Object? rawTemplateVersion = raw['templateVersion'];
    final int? templateVersion =
        rawTemplateVersion is int && rawTemplateVersion >= 1
        ? rawTemplateVersion
        : null;
    final Object? rawNotificationReceivedAt = raw['notificationReceivedAt'];
    final DateTime? notificationReceivedAt =
        switch (rawNotificationReceivedAt) {
          int millis when millis >= 0 => DateTime.fromMillisecondsSinceEpoch(
            millis,
          ),
          String iso => DateTime.tryParse(iso.trim()),
          _ => null,
        };

    return ParsedSmsTransaction(
      id: id,
      transactionType: transactionType,
      amount: amount,
      amountMinor: amountMinor,
      currency: currency,
      bankName: bankName,
      bankFormat: bankFormat,
      accountReference: accountReference,
      transactionReference: transactionReference,
      availableBalance: availableBalance,
      availableBalanceMinor: availableBalanceMinor,
      description: description,
      occurredAt: occurredAt,
      rawSms: rawSms,
      confidence: confidence,
      parsingSource: parsingSource,
      templateId: templateId,
      templateVersion: templateVersion,
      modelIdentifier: modelIdentifier,
      notificationReceivedAt: notificationReceivedAt,
    );
  }

  static String? _readNonEmptyString(Object? value) {
    if (value is! String) {
      return null;
    }
    final String trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static double? _readDouble(Object? value) {
    if (value is num) {
      return value.toDouble();
    }
    if (value is String) {
      return double.tryParse(value.trim());
    }
    return null;
  }
}
