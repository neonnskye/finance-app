import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import '../../domain/models/category.dart';
import '../../domain/models/currency.dart';
import 'default_categories.dart';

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
      .withDefault(const Constant(7))();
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
      .nullable()
      .references(AccountEntries, #id, onDelete: KeyAction.cascade)();
  TextColumn get targetAccountType =>
      text().named('target_account_type').nullable()();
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

/// Database-backed expense and income categories.
class CategoryEntries extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get subtitle => text().withDefault(const Constant(''))();
  TextColumn get iconName => text()();
  TextColumn get colorHex => text()();
  TextColumn get badgeBackgroundHex => text().nullable()();
  TextColumn get iconColorHex => text().nullable()();
  TextColumn get type => text()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Analytics dashboard & report customization preferences.
///
/// Uses a UUID v4 string primary key (`id`) and UTC epoch millisecond
/// timestamps (`created_at_utc`, `updated_at_utc`).
@DataClassName('AnalyticsPreferenceEntry')
class AnalyticsPreferenceEntries extends Table {
  @override
  String get tableName => 'analytics_preferences';

  TextColumn get id => text()();
  TextColumn get mainChartStyle =>
      text().named('main_chart_style').withDefault(const Constant('bar'))();
  TextColumn get defaultPeriod =>
      text().named('default_period').withDefault(const Constant('month'))();
  TextColumn get subOverallChartStyle => text()
      .named('sub_overall_chart_style')
      .withDefault(const Constant('line'))();
  TextColumn get subCategoryChartStyle => text()
      .named('sub_category_chart_style')
      .withDefault(const Constant('bar'))();
  TextColumn get visibleWidgetsJson => text().named('visible_widgets_json')();
  BoolColumn get dailyReminderEnabled => boolean()
      .named('daily_reminder_enabled')
      .withDefault(const Constant(false))();
  IntColumn get dailyReminderHour =>
      integer().named('daily_reminder_hour').withDefault(const Constant(20))();
  IntColumn get dailyReminderMinute =>
      integer().named('daily_reminder_minute').withDefault(const Constant(0))();
  IntColumn get createdAtUtc => integer().named('created_at_utc')();
  IntColumn get updatedAtUtc => integer().named('updated_at_utc')();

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

@DriftDatabase(
  tables: [
    AccountEntries,
    SmsSyncSettingEntries,
    SmsAccountMappings,
    PendingSmsTransactions,
    TransactionEntries,
    CategoryEntries,
    AnalyticsPreferenceEntries,
    LearnedSmsTemplates,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor, this.seedDefaults = true])
    : super(executor ?? _openConnection());

  final bool seedDefaults;

  @override
  int get schemaVersion => 6;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    beforeOpen: (OpeningDetails details) async {
      await customStatement('PRAGMA busy_timeout = 5000');
      await customStatement('PRAGMA journal_mode = WAL');
      await customStatement('PRAGMA foreign_keys = ON');
      if (await tableExists(smsSyncSettingEntries.actualTableName)) {
        await customStatement(
          'UPDATE sms_sync_settings SET raw_sms_retention_days = 7 '
          'WHERE raw_sms_retention_days != 7',
        );
      }
      if (!details.wasCreated) {
        await _ensureMergedSchemaColumnsAndTables();
      }
    },
    onCreate: (Migrator m) async {
      await m.createAll();
      if (seedDefaults) {
        await seedInitialAccounts();
        await seedInitialCategories();
      }
    },
    onUpgrade: (Migrator m, int from, int to) async {
      if (from < 2) {
        await m.addColumn(accountEntries, accountEntries.balanceMinor);
        await backfillAccountBalanceMinor();
        await m.createTable(smsSyncSettingEntries);
        await m.createTable(smsAccountMappings);
        await m.createTable(pendingSmsTransactions);
        await m.createTable(transactionEntries);
        await ensureIndex(m, idxTxnAccountOccurred);
      }
      if (from >= 2 && from < 4) {
        final Set<String> pendingColumns = await columnNames(
          pendingSmsTransactions.actualTableName,
        );
        if (!pendingColumns.contains('parsing_source')) {
          await m.addColumn(
            pendingSmsTransactions,
            pendingSmsTransactions.parsingSource,
          );
        }
        if (!pendingColumns.contains('template_id')) {
          await m.addColumn(
            pendingSmsTransactions,
            pendingSmsTransactions.templateId,
          );
        }
        if (!pendingColumns.contains('template_version')) {
          await m.addColumn(
            pendingSmsTransactions,
            pendingSmsTransactions.templateVersion,
          );
        }
        if (!pendingColumns.contains('notification_received_at')) {
          await m.addColumn(
            pendingSmsTransactions,
            pendingSmsTransactions.notificationReceivedAt,
          );
        }

        final Set<String> txColumns = await columnNames(
          transactionEntries.actualTableName,
        );
        if (!txColumns.contains('parsing_source')) {
          await m.addColumn(
            transactionEntries,
            transactionEntries.parsingSource,
          );
        }
        if (!txColumns.contains('template_id')) {
          await m.addColumn(transactionEntries, transactionEntries.templateId);
        }
        if (!txColumns.contains('template_version')) {
          await m.addColumn(
            transactionEntries,
            transactionEntries.templateVersion,
          );
        }
        if (!txColumns.contains('notification_received_at')) {
          await m.addColumn(
            transactionEntries,
            transactionEntries.notificationReceivedAt,
          );
        }
      }
      if (from < 4) {
        await ensureIndex(m, idxTxnAccountOccurred);
        if (!await tableExists(categoryEntries.actualTableName)) {
          await m.createTable(categoryEntries);
          if (seedDefaults) {
            await seedInitialCategories();
          }
        }
        if (!await tableExists(learnedSmsTemplates.actualTableName)) {
          await m.createTable(learnedSmsTemplates);
        }
        await ensureIndex(m, idxLearnedTemplatesBankStatus);
        await ensureIndex(m, idxLearnedTemplatesGroupVersion);
      }
      if (from >= 2 && from < 5) {
        final Set<String> mappingColumns = await columnNames(
          smsAccountMappings.actualTableName,
        );
        if (!mappingColumns.contains('target_account_type')) {
          await customStatement('''
            CREATE TABLE sms_account_mappings_v5 (
              id TEXT NOT NULL PRIMARY KEY,
              bank_format TEXT NOT NULL,
              account_reference_normalized TEXT NOT NULL DEFAULT '',
              account_id TEXT NULL REFERENCES account_entries (id) ON DELETE CASCADE,
              target_account_type TEXT NULL,
              allow_auto_sync INTEGER NOT NULL DEFAULT 0 CHECK (allow_auto_sync IN (0, 1)),
              is_active INTEGER NOT NULL DEFAULT 1 CHECK (is_active IN (0, 1)),
              created_at INTEGER NOT NULL,
              UNIQUE (bank_format, account_reference_normalized)
            )
          ''');
          await customStatement('''
            INSERT INTO sms_account_mappings_v5 (
              id,
              bank_format,
              account_reference_normalized,
              account_id,
              target_account_type,
              allow_auto_sync,
              is_active,
              created_at
            )
            SELECT
              id,
              bank_format,
              account_reference_normalized,
              account_id,
              NULL,
              allow_auto_sync,
              is_active,
              created_at
            FROM sms_account_mappings
          ''');
          await customStatement('DROP TABLE sms_account_mappings');
          await customStatement(
            'ALTER TABLE sms_account_mappings_v5 RENAME TO sms_account_mappings',
          );
        }
      }
      if (from < 6) {
        await customStatement(
          'DROP INDEX IF EXISTS idx_deferred_sms_status_retry',
        );
        await customStatement('DROP INDEX IF EXISTS idx_deferred_sms_expiry');
        await customStatement(
          'DROP TABLE IF EXISTS deferred_sms_interpretations',
        );
        if (!await tableExists(analyticsPreferenceEntries.actualTableName)) {
          await m.createTable(analyticsPreferenceEntries);
        } else {
          final Set<String> prefColumns = await columnNames(
            analyticsPreferenceEntries.actualTableName,
          );
          if (!prefColumns.contains('daily_reminder_enabled')) {
            await m.addColumn(
              analyticsPreferenceEntries,
              analyticsPreferenceEntries.dailyReminderEnabled,
            );
          }
          if (!prefColumns.contains('daily_reminder_hour')) {
            await m.addColumn(
              analyticsPreferenceEntries,
              analyticsPreferenceEntries.dailyReminderHour,
            );
          }
          if (!prefColumns.contains('daily_reminder_minute')) {
            await m.addColumn(
              analyticsPreferenceEntries,
              analyticsPreferenceEntries.dailyReminderMinute,
            );
          }
        }
      }
    },
  );

  Future<void> _ensureMergedSchemaColumnsAndTables() async {
    final Migrator m = createMigrator();

    if (await tableExists(transactionEntries.actualTableName)) {
      final Set<String> txColumns = await columnNames(
        transactionEntries.actualTableName,
      );
      if (!txColumns.contains('parsing_source')) {
        await m.addColumn(transactionEntries, transactionEntries.parsingSource);
      }
      if (!txColumns.contains('template_id')) {
        await m.addColumn(transactionEntries, transactionEntries.templateId);
      }
      if (!txColumns.contains('template_version')) {
        await m.addColumn(
          transactionEntries,
          transactionEntries.templateVersion,
        );
      }
      if (!txColumns.contains('notification_received_at')) {
        await m.addColumn(
          transactionEntries,
          transactionEntries.notificationReceivedAt,
        );
      }
    }

    if (await tableExists(pendingSmsTransactions.actualTableName)) {
      final Set<String> pendingColumns = await columnNames(
        pendingSmsTransactions.actualTableName,
      );
      if (!pendingColumns.contains('parsing_source')) {
        await m.addColumn(
          pendingSmsTransactions,
          pendingSmsTransactions.parsingSource,
        );
      }
      if (!pendingColumns.contains('template_id')) {
        await m.addColumn(
          pendingSmsTransactions,
          pendingSmsTransactions.templateId,
        );
      }
      if (!pendingColumns.contains('template_version')) {
        await m.addColumn(
          pendingSmsTransactions,
          pendingSmsTransactions.templateVersion,
        );
      }
      if (!pendingColumns.contains('notification_received_at')) {
        await m.addColumn(
          pendingSmsTransactions,
          pendingSmsTransactions.notificationReceivedAt,
        );
      }
    }

    if (await tableExists(smsAccountMappings.actualTableName)) {
      final Set<String> mappingColumns = await columnNames(
        smsAccountMappings.actualTableName,
      );
      if (!mappingColumns.contains('target_account_type')) {
        await m.addColumn(
          smsAccountMappings,
          smsAccountMappings.targetAccountType,
        );
      }
    }

    if (!await tableExists(learnedSmsTemplates.actualTableName)) {
      await m.createTable(learnedSmsTemplates);
    }
    await ensureIndex(m, idxLearnedTemplatesBankStatus);
    await ensureIndex(m, idxLearnedTemplatesGroupVersion);

    if (!await tableExists(analyticsPreferenceEntries.actualTableName)) {
      await m.createTable(analyticsPreferenceEntries);
    } else {
      final Set<String> prefColumns = await columnNames(
        analyticsPreferenceEntries.actualTableName,
      );
      if (!prefColumns.contains('daily_reminder_enabled')) {
        await m.addColumn(
          analyticsPreferenceEntries,
          analyticsPreferenceEntries.dailyReminderEnabled,
        );
      }
      if (!prefColumns.contains('daily_reminder_hour')) {
        await m.addColumn(
          analyticsPreferenceEntries,
          analyticsPreferenceEntries.dailyReminderHour,
        );
      }
      if (!prefColumns.contains('daily_reminder_minute')) {
        await m.addColumn(
          analyticsPreferenceEntries,
          analyticsPreferenceEntries.dailyReminderMinute,
        );
      }
    }
  }

  Future<bool> tableExists(String tableName) async {
    final List<QueryRow> rows = await customSelect(
      "SELECT name FROM sqlite_master WHERE type = 'table' AND name = ?",
      variables: [Variable.withString(tableName)],
    ).get();
    return rows.isNotEmpty;
  }

  Future<bool> indexExists(String indexName) async {
    final List<QueryRow> rows = await customSelect(
      "SELECT name FROM sqlite_master WHERE type = 'index' AND name = ?",
      variables: [Variable.withString(indexName)],
    ).get();
    return rows.isNotEmpty;
  }

  Future<void> ensureIndex(Migrator m, Index index) async {
    if (!await indexExists(index.entityName)) {
      await m.createIndex(index);
    }
  }

  Future<Set<String>> columnNames(String tableName) async {
    final List<QueryRow> rows = await customSelect(
      'PRAGMA table_info($tableName)',
    ).get();
    return rows.map((QueryRow row) => row.read<String>('name')).toSet();
  }

  Future<void> backfillAccountBalanceMinor() async {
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

  Future<void> seedInitialAccounts() async {
    final int now = DateTime.now().millisecondsSinceEpoch;
    await batch((Batch batch) {
      batch.insertAll(accountEntries, [
        AccountEntriesCompanion.insert(
          id: 'acc_commercial',
          name: 'Commercial Bank',
          subtitle: const Value('Savings •••• 4821'),
          color: 0xFF2563EB,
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
          color: 0xFFD97706,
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
          color: 0xFFEA580C,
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

  Future<void> seedInitialCategories() async {
    await batch((Batch batch) {
      batch.insertAll(
        categoryEntries,
        defaultSeedCategories.map(
          (CategoryItem category) => CategoryEntriesCompanion.insert(
            id: category.id,
            name: category.name,
            subtitle: Value(category.subtitle),
            iconName: category.iconName,
            colorHex: category.colorHex,
            badgeBackgroundHex: Value(category.badgeBackgroundHex),
            iconColorHex: Value(category.iconColorHex),
            type: category.type.name,
            sortOrder: Value(category.sortOrder),
          ),
        ),
        mode: InsertMode.insertOrIgnore,
      );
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
