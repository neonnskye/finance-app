import 'dashboard_transaction.dart';
import 'sms_parsing_provenance.dart';

/// Direction of a permanently recorded ledger transaction.
enum TransactionDirection {
  debit(dbValue: 'debit'),
  credit(dbValue: 'credit');

  const TransactionDirection({required this.dbValue});

  /// Canonical SQLite column value.
  final String dbValue;

  /// Resolves a [TransactionDirection] from its stored [dbValue].
  static TransactionDirection fromDbValue(String raw) {
    for (final TransactionDirection value in TransactionDirection.values) {
      if (value.dbValue == raw) {
        return value;
      }
    }
    throw ArgumentError.value(raw, 'raw', 'Unknown transaction direction');
  }

  /// Signed minor-unit delta applied to `AccountEntries.balance_minor`.
  int signedMinorDelta(int amountMinor) =>
      this == TransactionDirection.credit ? amountMinor : -amountMinor;
}

/// Origin of a permanently recorded ledger transaction.
enum TransactionSource {
  manual(dbValue: 'manual'),
  smsReview(dbValue: 'sms_review'),
  smsAccept(dbValue: 'sms_accept'),
  smsAuto(dbValue: 'sms_auto');

  const TransactionSource({required this.dbValue});

  /// Canonical SQLite column value.
  final String dbValue;

  /// Resolves a [TransactionSource] from its stored [dbValue].
  static TransactionSource fromDbValue(String raw) {
    for (final TransactionSource value in TransactionSource.values) {
      if (value.dbValue == raw) {
        return value;
      }
    }
    return TransactionSource.manual;
  }
}

/// Permanent ledger transaction persisted in `transaction_entries`.
class TransactionRecord {
  /// Creates an immutable [TransactionRecord].
  const TransactionRecord({
    required this.id,
    required this.accountId,
    required this.transactionType,
    required this.amountMinor,
    required this.currency,
    required this.bankName,
    this.accountReference,
    this.availableBalanceMinor,
    required this.description,
    this.category = TransactionCategory.bills,
    this.categoryId,
    required this.occurredAt,
    required this.source,
    this.pendingSmsId,
    this.smsDedupKey,
    this.parsingSource,
    this.templateId,
    this.templateVersion,
    this.notificationReceivedAt,
    required this.createdAt,
    required this.updatedAt,
  }) : assert(amountMinor > 0, 'amountMinor must be greater than zero');

  /// Unique transaction ID.
  final String id;

  /// Target account ID in `account_entries`.
  final String accountId;

  /// Debit or credit direction.
  final TransactionDirection transactionType;

  /// Positive monetary amount in integer minor units.
  final int amountMinor;

  /// Uppercase ISO currency code (for example, `'LKR'`).
  final String currency;

  /// Source bank, merchant, or manual label.
  final String bankName;

  /// Optional masked account reference.
  final String? accountReference;

  /// Optional informational available balance snapshot in minor units.
  final int? availableBalanceMinor;

  /// Merchant or transaction description.
  final String description;

  /// Dashboard category.
  final TransactionCategory category;

  /// Optional database-backed category ID (e.g. `'education'`, `'salary'`).
  final String? categoryId;

  /// Effective category ID stored in SQLite and matched against `CategoryEntries`.
  String get effectiveCategoryId => categoryId ?? category.name;

  /// Timestamp when the transaction occurred.
  final DateTime occurredAt;

  /// How this record was created (`manual`, `sms_review`, `sms_accept`,
  /// `sms_auto`).
  final TransactionSource source;

  /// Optional link to originating `pending_sms_transactions.id`.
  final String? pendingSmsId;

  /// Optional SMS exact-fingerprint dedup key (`null` for manual entries).
  final String? smsDedupKey;

  /// Parsing provenance source (`null` for manual or pre-v3 entries).
  final SmsParsingSource? parsingSource;

  /// Optional learned template ID when parsed via `learnedTemplate`.
  final String? templateId;

  /// Cloud LLM model identifier when [parsingSource] is [SmsParsingSource.cloudLlm].
  String? get modelIdentifier => SmsParsingSource.decodeCloudLlmModelMarker(
    parsingSource: parsingSource,
    templateId: templateId,
  );

  /// Optional learned template version when parsed via `learnedTemplate`.
  final int? templateVersion;

  /// Timestamp when the originating SMS notification was received on the
  /// device (kept separate from [occurredAt]).
  final DateTime? notificationReceivedAt;

  /// Record creation timestamp.
  final DateTime createdAt;

  /// Record last-updated timestamp.
  final DateTime updatedAt;

  /// Signed delta to apply to the linked account's `balance_minor`.
  int get signedBalanceDeltaMinor =>
      transactionType.signedMinorDelta(amountMinor);

  /// Whether this transaction originated from Dhare's SMS ingestion pipeline
  /// rather than manual entry.
  bool get isSmsImported =>
      source != TransactionSource.manual ||
      pendingSmsId != null ||
      parsingSource != null;

  /// Returns a copy with updated fields.
  TransactionRecord copyWith({
    String? id,
    String? accountId,
    TransactionDirection? transactionType,
    int? amountMinor,
    String? currency,
    String? bankName,
    String? accountReference,
    bool clearAccountReference = false,
    int? availableBalanceMinor,
    bool clearAvailableBalanceMinor = false,
    String? description,
    TransactionCategory? category,
    String? categoryId,
    DateTime? occurredAt,
    TransactionSource? source,
    String? pendingSmsId,
    bool clearPendingSmsId = false,
    String? smsDedupKey,
    bool clearSmsDedupKey = false,
    SmsParsingSource? parsingSource,
    bool clearParsingSource = false,
    String? templateId,
    bool clearTemplateId = false,
    int? templateVersion,
    bool clearTemplateVersion = false,
    DateTime? notificationReceivedAt,
    bool clearNotificationReceivedAt = false,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return TransactionRecord(
      id: id ?? this.id,
      accountId: accountId ?? this.accountId,
      transactionType: transactionType ?? this.transactionType,
      amountMinor: amountMinor ?? this.amountMinor,
      currency: currency ?? this.currency,
      bankName: bankName ?? this.bankName,
      accountReference: clearAccountReference
          ? null
          : (accountReference ?? this.accountReference),
      availableBalanceMinor: clearAvailableBalanceMinor
          ? null
          : (availableBalanceMinor ?? this.availableBalanceMinor),
      description: description ?? this.description,
      category: category ?? this.category,
      categoryId: categoryId ?? this.categoryId,
      occurredAt: occurredAt ?? this.occurredAt,
      source: source ?? this.source,
      pendingSmsId: clearPendingSmsId
          ? null
          : (pendingSmsId ?? this.pendingSmsId),
      smsDedupKey: clearSmsDedupKey ? null : (smsDedupKey ?? this.smsDedupKey),
      parsingSource: clearParsingSource
          ? null
          : (parsingSource ?? this.parsingSource),
      templateId: clearTemplateId ? null : (templateId ?? this.templateId),
      templateVersion: clearTemplateVersion
          ? null
          : (templateVersion ?? this.templateVersion),
      notificationReceivedAt: clearNotificationReceivedAt
          ? null
          : (notificationReceivedAt ?? this.notificationReceivedAt),
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
