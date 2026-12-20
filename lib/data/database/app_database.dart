import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import '../../domain/models/currency.dart';

part 'app_database.g.dart';

/// Persisted Dhare bank accounts and cash wallets.
class AccountEntries extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get subtitle => text().nullable()();
  IntColumn get color => integer()();
  RealColumn get balance => real()();
  IntColumn get balanceMinor =>
      integer().named('balance_minor').withDefault(const Constant(0))();
  TextColumn get currency => text()();
  TextColumn get type => text()();
  IntColumn get transactionCount => integer().withDefault(const Constant(0))();
  BoolColumn get isPrimary => boolean().withDefault(const Constant(false))();
  IntColumn get createdAt => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Singleton SMS synchronization configuration table.
@DataClassName('SmsSyncSettingEntry')
class SmsSyncSettingEntries extends Table {
  @override
  String get tableName => 'sms_sync_settings';

  TextColumn get id => text()();
  BoolColumn get isEnabled =>
      boolean().named('is_enabled').withDefault(const Constant(false))();
  TextColumn get syncMode =>
      text().named('sync_mode').withDefault(const Constant('review'))();
  RealColumn get minAutoSyncConfidence => real()
      .named('min_auto_sync_confidence')
      .withDefault(const Constant(0.85))();
  BoolColumn get bocEnabled =>
      boolean().named('boc_enabled').withDefault(const Constant(true))();
  BoolColumn get showPostRecordAlerts => boolean()
      .named('show_post_record_alerts')
      .withDefault(const Constant(true))();
  IntColumn get rawSmsRetentionDays => integer()
      .named('raw_sms_retention_days')
      .withDefault(const Constant(30))();
  IntColumn get lastProcessedAt =>
      integer().named('last_processed_at').nullable()();
  IntColumn get updatedAt => integer().named('updated_at')();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Maps bank SMS formats and optional account references to Dhare accounts.
@DataClassName('SmsAccountMappingEntry')
class SmsAccountMappings extends Table {
  TextColumn get id => text()();
  TextColumn get bankFormat => text().named('bank_format')();
  TextColumn get accountReferenceNormalized => text()
      .named('account_reference_normalized')
      .withDefault(const Constant(''))();
  TextColumn get accountId => text()
      .named('account_id')
      .references(AccountEntries, #id, onDelete: KeyAction.cascade)();
  BoolColumn get allowAutoSync =>
      boolean().named('allow_auto_sync').withDefault(const Constant(false))();
  BoolColumn get isActive =>
      boolean().named('is_active').withDefault(const Constant(true))();
  IntColumn get createdAt => integer().named('created_at')();

  @override
  Set<Column<Object>> get primaryKey => {id};

  @override
  List<Set<Column<Object>>> get uniqueKeys => [
    {bankFormat, accountReferenceNormalized},
  ];
}

/// Parsed SMS transaction candidates awaiting or resolved from user review.
@DataClassName('PendingSmsTransactionEntry')
class PendingSmsTransactions extends Table {
  TextColumn get id => text()();
  TextColumn get exactFingerprint =>
      text().named('exact_fingerprint').unique()();
  TextColumn get notificationKey => text().named('notification_key')();
  TextColumn get sender => text()();
  TextColumn get bankFormat => text().named('bank_format')();
  TextColumn get bankName => text().named('bank_name')();
  TextColumn get transactionType => text().named('transaction_type')();
  IntColumn get amountMinor => integer().named('amount_minor')();
  TextColumn get currency => text()();
  TextColumn get accountReference =>
      text().named('account_reference').nullable()();
  IntColumn get availableBalanceMinor =>
      integer().named('available_balance_minor').nullable()();
  TextColumn get description => text()();
  IntColumn get occurredAt => integer().named('occurred_at')();
  TextColumn get rawSms => text().named('raw_sms').nullable()();
  RealColumn get confidence => real()();
  TextColumn get validationErrorsJson =>
      text().named('validation_errors_json')();
  TextColumn get validationWarningsJson =>
      text().named('validation_warnings_json')();
  TextColumn get matchedAccountId => text()
      .named('matched_account_id')
      .nullable()
      .references(AccountEntries, #id, onDelete: KeyAction.setNull)();
  TextColumn get matchConfidence => text().named('match_confidence')();
  BoolColumn get isPossibleDuplicate => boolean()
      .named('is_possible_duplicate')
      .withDefault(const Constant(false))();
  TextColumn get possibleDuplicateOfId =>
      text().named('possible_duplicate_of_id').nullable()();
  TextColumn get status => text().withDefault(const Constant('pending'))();
  TextColumn get parsingSource => text().named('parsing_source').nullable()();
  TextColumn get templateId => text().named('template_id').nullable()();
  IntColumn get templateVersion =>
      integer().named('template_version').nullable()();
  IntColumn get notificationReceivedAt =>
      integer().named('notification_received_at').nullable()();
  IntColumn get createdAt => integer().named('created_at')();
  IntColumn get resolvedAt => integer().named('resolved_at').nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Permanent ledger of confirmed manual and SMS-synced transactions.
@DataClassName('TransactionEntry')
@TableIndex(
  name: 'idx_txn_account_occurred',
  columns: {#accountId, #occurredAt},
)
class TransactionEntries extends Table {
  TextColumn get id => text()();
  TextColumn get accountId => text()
      .named('account_id')
      .references(AccountEntries, #id, onDelete: KeyAction.restrict)();
  TextColumn get transactionType => text().named('transaction_type')();
  IntColumn get amountMinor => integer().named('amount_minor')();
  TextColumn get currency => text()();
  TextColumn get bankName => text().named('bank_name')();
  TextColumn get accountReference =>
      text().named('account_reference').nullable()();
  IntColumn get availableBalanceMinor =>
      integer().named('available_balance_minor').nullable()();
  TextColumn get description => text()();
  TextColumn get category => text().withDefault(const Constant('bills'))();
  IntColumn get occurredAt => integer().named('occurred_at')();
  TextColumn get source => text()();
  TextColumn get pendingSmsId => text()
      .named('pending_sms_id')
      .nullable()
      .unique()
      .references(PendingSmsTransactions, #id, onDelete: KeyAction.setNull)();
  TextColumn get smsDedupKey =>
      text().named('sms_dedup_key').nullable().unique()();
  TextColumn get parsingSource => text().named('parsing_source').nullable()();
  TextColumn get templateId => text().named('template_id').nullable()();
  IntColumn get templateVersion =>
      integer().named('template_version').nullable()();
  IntColumn get notificationReceivedAt =>
      integer().named('notification_received_at').nullable()();
  IntColumn get createdAt => integer().named('created_at')();
  IntColumn get updatedAt => integer().named('updated_at')();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Registry of redacted locally learned structural SMS templates.
@DataClassName('LearnedSmsTemplateEntry')
@TableIndex(
  name: 'idx_learned_templates_bank_status',
  columns: {#bankFormat, #lifecycleStatus},
)
@TableIndex(
  name: 'idx_learned_templates_group_version',
  columns: {#templateGroupId, #templateVersion},
)
class LearnedSmsTemplates extends Table {
  TextColumn get id => text()();
  TextColumn get templateFingerprint =>
      text().named('template_fingerprint').unique()();
  TextColumn get bankFormat => text().named('bank_format')();
  TextColumn get extractionSpecJson => text().named('extraction_spec_json')();
  TextColumn get structuralPreview => text().named('structural_preview')();
  IntColumn get templateVersion =>
      integer().named('template_version').withDefault(const Constant(1))();
  TextColumn get templateGroupId => text().named('template_group_id')();
  TextColumn get supersededTemplateId =>
      text().named('superseded_template_id').nullable()();
  TextColumn get lifecycleStatus => text()
      .named('lifecycle_status')
      .withDefault(const Constant('candidate'))();
  TextColumn get source =>
      text().withDefault(const Constant('learned_template'))();
  IntColumn get successCount =>
      integer().named('success_count').withDefault(const Constant(0))();
  IntColumn get failureCount =>
      integer().named('failure_count').withDefault(const Constant(0))();
  IntColumn get consecutiveFailureCount => integer()
      .named('consecutive_failure_count')
      .withDefault(const Constant(0))();
  IntColumn get createdAt => integer().named('created_at')();
  IntColumn get updatedAt => integer().named('updated_at')();
  IntColumn get approvedAt => integer().named('approved_at').nullable()();
  IntColumn get suspendedAt => integer().named('suspended_at').nullable()();
  IntColumn get retiredAt => integer().named('retired_at').nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};

  @override
  List<Set<Column<Object>>> get uniqueKeys => [
    {templateGroupId, templateVersion},
  ];
}

/// Durable quarantine and deferred interpretation queue for unfamiliar SMS
/// notifications that cannot yet be resolved by deterministic parsers or
/// approved local templates.
@DataClassName('DeferredSmsInterpretationEntry')
@TableIndex(
  name: 'idx_deferred_sms_status_retry',
  columns: {#processingStatus, #nextRetryAt},
)
@TableIndex(
  name: 'idx_deferred_sms_expiry',
  columns: {#expiresAt, #processingStatus},
)
class DeferredSmsInterpretations extends Table {
  TextColumn get id => text()();
  TextColumn get idempotencyFingerprint =>
      text().named('idempotency_fingerprint').unique()();
  TextColumn get originalSender => text().named('original_sender')();
  TextColumn get normalizedSender => text().named('normalized_sender')();
  TextColumn get originalBody => text().named('original_body').nullable()();
  TextColumn get normalizedBody => text().named('normalized_body')();
  IntColumn get notificationReceivedAt =>
      integer().named('notification_received_at')();
  TextColumn get bankFormat => text().named('bank_format').nullable()();
  TextColumn get senderTrustStatus => text().named('sender_trust_status')();
  TextColumn get processingStatus => text()
      .named('processing_status')
      .withDefault(const Constant('deferred'))();
  TextColumn get deferralReason => text().named('deferral_reason')();
  IntColumn get retryCount =>
      integer().named('retry_count').withDefault(const Constant(0))();
  IntColumn get lastAttemptedAt =>
      integer().named('last_attempted_at').nullable()();
  IntColumn get nextRetryAt => integer().named('next_retry_at').nullable()();
  TextColumn get processingToken =>
      text().named('processing_token').nullable()();
  IntColumn get processingStartedAt =>
      integer().named('processing_started_at').nullable()();
  TextColumn get lastError => text().named('last_error').nullable()();
  IntColumn get createdAt => integer().named('created_at')();
  IntColumn get updatedAt => integer().named('updated_at')();
  IntColumn get resolvedAt => integer().named('resolved_at').nullable()();
  IntColumn get expiresAt => integer().named('expires_at')();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DriftDatabase(
  tables: [
    AccountEntries,
    SmsSyncSettingEntries,
    SmsAccountMappings,
    PendingSmsTransactions,
    TransactionEntries,
    LearnedSmsTemplates,
    DeferredSmsInterpretations,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor, this.seedDefaults = true])
    : super(executor ?? _openConnection());

  final bool seedDefaults;

  @override
  int get schemaVersion => 3;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    beforeOpen: (OpeningDetails details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
    onCreate: (Migrator m) async {
      await m.createAll();
      if (seedDefaults) {
        await _seedInitialAccounts();
      }
    },
    onUpgrade: (Migrator m, int from, int to) async {
      if (from < 2) {
        await m.addColumn(accountEntries, accountEntries.balanceMinor);
        await _backfillAccountBalanceMinor();
        await m.createTable(smsSyncSettingEntries);
        await m.createTable(smsAccountMappings);
        await m.createTable(pendingSmsTransactions);
        await m.createTable(transactionEntries);
        await m.createIndex(idxTxnAccountOccurred);
      }
      if (from >= 2 && from < 3) {
        await m.addColumn(
          pendingSmsTransactions,
          pendingSmsTransactions.parsingSource,
        );
        await m.addColumn(
          pendingSmsTransactions,
          pendingSmsTransactions.templateId,
        );
        await m.addColumn(
          pendingSmsTransactions,
          pendingSmsTransactions.templateVersion,
        );
        await m.addColumn(
          pendingSmsTransactions,
          pendingSmsTransactions.notificationReceivedAt,
        );
        await m.addColumn(transactionEntries, transactionEntries.parsingSource);
        await m.addColumn(transactionEntries, transactionEntries.templateId);
        await m.addColumn(
          transactionEntries,
          transactionEntries.templateVersion,
        );
        await m.addColumn(
          transactionEntries,
          transactionEntries.notificationReceivedAt,
        );
      }
      if (from < 3) {
        await m.createTable(learnedSmsTemplates);
        await m.createIndex(idxLearnedTemplatesBankStatus);
        await m.createIndex(idxLearnedTemplatesGroupVersion);
        await m.createTable(deferredSmsInterpretations);
        await m.createIndex(idxDeferredSmsStatusRetry);
        await m.createIndex(idxDeferredSmsExpiry);
      }
    },
  );

  Future<void> _backfillAccountBalanceMinor() async {
    final List<QueryRow> rows = await customSelect(
      'SELECT id, balance, currency FROM account_entries',
    ).get();

    for (final QueryRow row in rows) {
      final String id = row.read<String>('id');
      final double legacyBalance = row.read<double>('balance');
      final String rawCurrency = row.read<String>('currency');
      final Currency currency =
          Currency.tryFromCode(rawCurrency) ?? Currency.lkr;
      final int migratedMinor = currency.minorUnitsFromLegacyDouble(
        legacyBalance,
      );
      final double normalizedMirror = currency.toMajorDouble(migratedMinor);

      await customUpdate(
        'UPDATE account_entries SET balance_minor = ?, balance = ? '
        'WHERE id = ?',
        variables: [
          Variable.withInt(migratedMinor),
          Variable.withReal(normalizedMirror),
          Variable.withString(id),
        ],
        updates: {accountEntries},
      );
    }
  }

  Future<void> _seedInitialAccounts() async {
    final int now = DateTime.now().millisecondsSinceEpoch;
    await batch((Batch batch) {
      batch.insertAll(accountEntries, [
        AccountEntriesCompanion.insert(
          id: 'acc_commercial',
          name: 'Commercial Bank',
          subtitle: const Value('Savings •••• 4821'),
          color: 0xFF0077C8,
          balance: Currency.lkr.toMajorDouble(895000),
          balanceMinor: const Value(895000),
          currency: 'lkr',
          type: 'bank',
          transactionCount: const Value(1),
          createdAt: now,
        ),
        AccountEntriesCompanion.insert(
          id: 'acc_sampath',
          name: 'Sampath Bank',
          subtitle: const Value('Vishwa Everyday •••• 9014'),
          color: 0xFFF59E0B,
          balance: Currency.lkr.toMajorDouble(240000),
          balanceMinor: const Value(240000),
          currency: 'lkr',
          type: 'bank',
          transactionCount: const Value(1),
          isPrimary: const Value(true),
          createdAt: now + 1,
        ),
        AccountEntriesCompanion.insert(
          id: 'acc_paypal',
          name: 'PayPal',
          subtitle: const Value('Digital Wallet'),
          color: 0xFF2563EB,
          balance: Currency.usd.toMajorDouble(125050),
          balanceMinor: const Value(125050),
          currency: 'usd',
          type: 'bank',
          transactionCount: const Value(3),
          createdAt: now + 2,
        ),
        AccountEntriesCompanion.insert(
          id: 'acc_cash',
          name: 'Cash on Hand',
          subtitle: const Value('Physical Wallet (Daily)'),
          color: 0xFFB45309,
          balance: Currency.lkr.toMajorDouble(186000),
          balanceMinor: const Value(186000),
          currency: 'lkr',
          type: 'cash',
          transactionCount: const Value(1),
          createdAt: now + 3,
        ),
      ]);
    });
  }

  static QueryExecutor _openConnection() {
    return driftDatabase(
      name: 'finance_app',
      web: DriftWebOptions(
        sqlite3Wasm: Uri.parse('sqlite3.wasm'),
        driftWorker: Uri.parse('drift_worker.js'),
      ),
    );
  }
}
