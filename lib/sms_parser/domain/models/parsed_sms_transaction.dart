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
/// Used by the standalone SMS parser demo to hold parsed details before user
/// review and confirmation into temporary storage.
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
    required this.description,
    this.occurredAt,
    required this.rawSms,
    required this.confidence,
  }) : assert(
         confidence >= 0.0 && confidence <= 1.0,
         'confidence must be between 0.0 and 1.0',
       );

  /// Unique identifier for this parsed transaction record.
  final String id;

  /// Direction of the transaction (`debit`, `credit`, or `unknown`).
  final SmsTransactionType transactionType;

  /// Extracted monetary amount of the transaction.
  final double amount;

  /// Currency code extracted from the SMS (for example, `'LKR'` or `'USD'`).
  final String currency;

  /// Identified bank or message source name (for example, `'Commercial Bank'`).
  final String bankName;

  /// Optional masked account or card reference (for example, `'•••• 4821'`).
  final String? accountReference;

  /// Merchant name, payee, or short transaction description.
  final String description;

  /// Date and time the transaction occurred, if found in the SMS.
  final DateTime? occurredAt;

  /// Original unedited SMS text used to produce this parsed result.
  final String rawSms;

  /// Parser confidence score in the range `0.0` (lowest) to `1.0` (highest).
  final double confidence;

  /// Returns a copy of this transaction with the given fields replaced.
  ///
  /// Throws an [ArgumentError] if the resulting [confidence] is outside
  /// `0.0..1.0`. Set [clearAccountReference] or [clearOccurredAt] to `true`
  /// to explicitly reset those nullable fields to `null`.
  ParsedSmsTransaction copyWith({
    String? id,
    SmsTransactionType? transactionType,
    double? amount,
    String? currency,
    String? bankName,
    String? accountReference,
    bool clearAccountReference = false,
    String? description,
    DateTime? occurredAt,
    bool clearOccurredAt = false,
    String? rawSms,
    double? confidence,
  }) {
    final double nextConfidence = confidence ?? this.confidence;
    if (nextConfidence.isNaN || nextConfidence < 0.0 || nextConfidence > 1.0) {
      throw ArgumentError.value(
        nextConfidence,
        'confidence',
        'confidence must be between 0.0 and 1.0',
      );
    }

    return ParsedSmsTransaction(
      id: id ?? this.id,
      transactionType: transactionType ?? this.transactionType,
      amount: amount ?? this.amount,
      currency: currency ?? this.currency,
      bankName: bankName ?? this.bankName,
      accountReference: clearAccountReference
          ? null
          : (accountReference ?? this.accountReference),
      description: description ?? this.description,
      occurredAt: clearOccurredAt ? null : (occurredAt ?? this.occurredAt),
      rawSms: rawSms ?? this.rawSms,
      confidence: nextConfidence,
    );
  }
}
