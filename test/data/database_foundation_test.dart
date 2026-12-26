import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:finance_app/data/database/app_database.dart';
import 'package:finance_app/data/database/default_categories.dart';
import 'package:finance_app/data/repositories/account_repository.dart';
import 'package:finance_app/data/repositories/category_repository.dart';
import 'package:finance_app/data/repositories/learned_sms_template_repository.dart';
import 'package:finance_app/data/repositories/pending_sms_repository.dart';
import 'package:finance_app/data/repositories/sms_account_mapping_repository.dart';
import 'package:finance_app/data/repositories/sms_sync_settings_repository.dart';
import 'package:finance_app/data/repositories/transaction_repository.dart';
import 'package:finance_app/domain/models/account.dart';
import 'package:finance_app/domain/models/category.dart';
import 'package:finance_app/domain/models/currency.dart';
import 'package:finance_app/domain/models/dashboard_transaction.dart';
import 'package:finance_app/domain/models/learned_sms_template.dart';
import 'package:finance_app/domain/models/pending_sms_transaction.dart';
import 'package:finance_app/domain/models/sms_account_mapping.dart';
import 'package:finance_app/domain/models/sms_parsing_provenance.dart';
import 'package:finance_app/domain/models/sms_sync_settings.dart';
import 'package:finance_app/domain/models/transaction_record.dart';
import 'package:finance_app/ui/core/formatters/money_formatter.dart';

const Set<String> _expectedV6Tables = <String>{
  'account_entries',
  'sms_sync_settings',
  'sms_account_mappings',
  'pending_sms_transactions',
  'transaction_entries',
  'category_entries',
  'learned_sms_templates',
  'monthly_budget_plans',
  'monthly_category_allocations',
  'monthly_fixed_bills',
};

const Set<String> _expectedV6Indexes = <String>{
  'idx_txn_account_occurred',
  'idx_learned_templates_owner_bank_status',
  'idx_learned_templates_bank_status',
  'idx_learned_templates_group_version',
  'idx_budget_allocations_month',
  'idx_budget_fixed_bills_month',
};

Future<void> _expectV6SchemaMetadata(AppDatabase db) async {
  final QueryRow versionRow = await db
      .customSelect('PRAGMA user_version')
      .getSingle();
  expect(versionRow.read<int>('user_version'), 8);

  final List<QueryRow> tableRows = await db
      .customSelect("SELECT name FROM sqlite_master WHERE type = 'table'")
      .get();
  final Set<String> tables = tableRows
      .map((QueryRow row) => row.read<String>('name'))
      .toSet();
  expect(tables, containsAll(_expectedV6Tables));
  expect(tables, isNot(contains('deferred_sms_interpretations')));

  final List<QueryRow> indexRows = await db
      .customSelect("SELECT name FROM sqlite_master WHERE type = 'index'")
      .get();
  final Set<String> indexes = indexRows
      .map((QueryRow row) => row.read<String>('name'))
      .toSet();
  expect(indexes, containsAll(_expectedV6Indexes));
  expect(indexes, isNot(contains('idx_deferred_sms_status_retry')));
  expect(indexes, isNot(contains('idx_deferred_sms_expiry')));

  final List<QueryRow> mappingCols = await db
      .customSelect('PRAGMA table_info(sms_account_mappings)')
      .get();
  final Set<String> mappingColNames = mappingCols
      .map((QueryRow row) => row.read<String>('name'))
      .toSet();
  expect(
    mappingColNames,
    containsAll(<String>['account_id', 'target_account_type']),
  );
}

void main() {
  group('Currency minor-unit conversion and MoneyFormatter', () {
    test('parses decimal strings into exact integer minor units', () {
      expect(Currency.lkr.parseMinorUnits('2700.00'), 270000);
      expect(Currency.lkr.parseMinorUnits('5779.13'), 577913);
      expect(Currency.usd.parseMinorUnits('1,250.5'), 125050);
      expect(Currency.eur.parseMinorUnits('-42.25'), -4225);
      expect(Currency.gbp.parseMinorUnits('0'), 0);

      expect(Currency.lkr.tryParseMinorUnits('10.123'), isNull);
      expect(Currency.lkr.tryParseMinorUnits('abc'), isNull);
      expect(Currency.lkr.tryParseMinorUnits(''), isNull);
    });

    test('formats integer minor units accurately', () {
      expect(MoneyFormatter.formatMinor(895000, Currency.lkr), 'Rs8,950');
      expect(
        MoneyFormatter.formatMinor(
          270000,
          Currency.lkr,
          alwaysShowDecimals: true,
        ),
        'Rs2,700.00',
      );
      expect(
        MoneyFormatter.formatWithCodeMinor(-4225, Currency.usd),
        '-USD 42.25',
      );
      expect(
        MoneyFormatter.formatWithCodeMinor(
          577913,
          Currency.lkr,
          alwaysShowDecimals: true,
        ),
        'LKR 5,779.13',
      );
    });
  });

  group('AppDatabase schema v4 fresh creation', () {
    test('creates all eight tables, five indexes, schema version 4, and seeds default categories when enabled', () async {
      final AppDatabase db = AppDatabase(NativeDatabase.memory(), true);
      addTearDown(db.close);

      await _expectV6SchemaMetadata(db);

      final DriftAccountRepository accountRepo = DriftAccountRepository(
        database: db,
      );
      expect(await accountRepo.getAccounts(), hasLength(4));

      final DriftCategoryRepository categoryRepo = DriftCategoryRepository(
        database: db,
      );
      final List<CategoryItem> seededCategories = await categoryRepo
          .getCategories();
      expect(seededCategories, hasLength(defaultSeedCategories.length));
      expect(
        seededCategories.map((CategoryItem c) => c.id).toSet(),
        equals(defaultSeedCategories.map((CategoryItem c) => c.id).toSet()),
      );
    });
  });

  group('AppDatabase schema v1 to v4 migration', () {
    NativeDatabase buildV1Executor() {
      return NativeDatabase.memory(
        setup: (db) {
          db.execute('''
            CREATE TABLE account_entries (
              id TEXT NOT NULL PRIMARY KEY,
              name TEXT NOT NULL,
              subtitle TEXT,
              color INTEGER NOT NULL,
              balance REAL NOT NULL,
              currency TEXT NOT NULL,
              type TEXT NOT NULL,
              transaction_count INTEGER NOT NULL DEFAULT 0,
              is_primary INTEGER NOT NULL DEFAULT 0,
              created_at INTEGER NOT NULL
            );
          ''');
          db.execute('''
            INSERT INTO account_entries
              (id, name, subtitle, color, balance, currency, type, transaction_count, is_primary, created_at)
            VALUES
              ('acc_boc', 'Bank of Ceylon', 'Savings •••• 906', 4278220744, 8479.13, 'lkr', 'bank', 2, 1, 1000),
              ('acc_usd', 'PayPal', 'Digital Wallet', 4280640491, 1250.5, 'usd', 'bank', 3, 0, 1001);
          ''');
          db.execute('PRAGMA user_version = 1;');
        },
      );
    }

    test('preserves existing v1 accounts, backfills balance_minor, and migrates schema to v4', () async {
      final AppDatabase database = AppDatabase(buildV1Executor(), false);
      addTearDown(database.close);

      final DriftAccountRepository accountRepo = DriftAccountRepository(
        database: database,
      );
      final List<Account> accounts = await accountRepo.getAccounts();

      await _expectV6SchemaMetadata(database);

      expect(accounts, hasLength(2));
      expect(accounts[0].id, 'acc_boc');
      expect(accounts[0].name, 'Bank of Ceylon');
      expect(accounts[0].balanceMinor, 847913);
      expect(accounts[0].currency, Currency.lkr);
      expect(accounts[0].isPrimary, isTrue);
      expect(accounts[0].transactionCount, 2);

      expect(accounts[1].id, 'acc_usd');
      expect(accounts[1].balanceMinor, 125050);
      expect(accounts[1].currency, Currency.usd);

      // Legacy mirror column matches exact rounded major double.
      final List<QueryRow> rawRows = await database
          .customSelect(
            'SELECT id, balance, balance_minor FROM account_entries ORDER BY created_at',
          )
          .get();
      expect(rawRows[0].read<int>('balance_minor'), 847913);
      expect(rawRows[0].read<double>('balance'), closeTo(8479.13, 0.0001));
      expect(rawRows[1].read<int>('balance_minor'), 125050);
      expect(rawRows[1].read<double>('balance'), closeTo(1250.5, 0.0001));

      final DriftCategoryRepository categoryRepo = DriftCategoryRepository(
        database: database,
      );
      expect(await categoryRepo.getCategories(), isEmpty);
    });

    test('seeds default categories when migrating v1 to v4 with seedDefaults = true', () async {
      final AppDatabase database = AppDatabase(buildV1Executor(), true);
      addTearDown(database.close);

      await _expectV6SchemaMetadata(database);

      final DriftAccountRepository accountRepo = DriftAccountRepository(
        database: database,
      );
      expect(await accountRepo.getAccounts(), hasLength(2));

      final DriftCategoryRepository categoryRepo = DriftCategoryRepository(
        database: database,
      );
      final List<CategoryItem> categories = await categoryRepo.getCategories();
      expect(categories, hasLength(defaultSeedCategories.length));
      expect(
        categories.map((CategoryItem c) => c.id).toSet(),
        equals(defaultSeedCategories.map((CategoryItem c) => c.id).toSet()),
      );
    });
  });

  group('Phase 3A Drift repositories, constraints, and atomicity', () {
    late AppDatabase database;
    late DriftAccountRepository accountRepository;
    late DriftSmsSyncSettingsRepository settingsRepository;
    late DriftSmsAccountMappingRepository mappingRepository;
    late DriftPendingSmsRepository pendingRepository;
    late DriftTransactionRepository transactionRepository;

    final DateTime baseTime = DateTime(2026, 12, 5, 10, 30);

    setUp(() {
      database = AppDatabase(NativeDatabase.memory());
      accountRepository = DriftAccountRepository(database: database);
      settingsRepository = DriftSmsSyncSettingsRepository(database: database);
      mappingRepository = DriftSmsAccountMappingRepository(database: database);
      pendingRepository = DriftPendingSmsRepository(database: database);
      transactionRepository = DriftTransactionRepository(database: database);
    });

    tearDown(() async {
      await database.close();
    });

    test(
      'persists singleton SmsSyncSettings and updates lastProcessedAt',
      () async {
        final SmsSyncSettings initial = await settingsRepository.getSettings();
        expect(initial.isEnabled, isFalse);
        expect(initial.syncMode, SmsSyncMode.review);
        expect(initial.bocEnabled, isTrue);
        expect(initial.rawSmsRetentionDays, 7);

        await settingsRepository.saveSettings(
          initial.copyWith(
            isEnabled: true,
            syncMode: SmsSyncMode.autoSync,
            updatedAt: baseTime,
          ),
        );
        await settingsRepository.updateLastProcessedAt(
          baseTime.add(const Duration(minutes: 5)),
        );

        final SmsSyncSettings loaded = await settingsRepository.getSettings();
        expect(loaded.isEnabled, isTrue);
        expect(loaded.syncMode, SmsSyncMode.autoSync);
        expect(
          loaded.lastProcessedAt,
          baseTime.add(const Duration(minutes: 5)),
        );
      },
    );

    test(
      'enforces SmsAccountMappings unique pair and cascades on account delete',
      () async {
        await accountRepository.addAccount(
          const Account(
            id: 'acc_boc_temp',
            name: 'Bank of Ceylon',
            color: Color(0xFFF59E0B),
            balanceMinor: 577913,
            currency: Currency.lkr,
          ),
        );

        await mappingRepository.upsertMapping(
          SmsAccountMapping(
            id: 'map_1',
            bankFormat: 'bankOfCeylon',
            accountReferenceNormalized: 'XXXXXXXXXX906',
            accountId: 'acc_boc_temp',
            allowAutoSync: true,
            createdAt: baseTime,
          ),
        );

        // Upsert on same (bankFormat, accountReferenceNormalized) updates in place.
        await mappingRepository.upsertMapping(
          SmsAccountMapping(
            id: 'map_2',
            bankFormat: 'bankOfCeylon',
            accountReferenceNormalized: 'xxxxxxxxxx906',
            accountId: 'acc_commercial',
            allowAutoSync: false,
            createdAt: baseTime,
          ),
        );

        final List<SmsAccountMapping> mappings = await mappingRepository
            .getActiveMappingsForBank('bankOfCeylon');
        expect(mappings, hasLength(1));
        expect(mappings.single.accountId, 'acc_commercial');
        expect(mappings.single.allowAutoSync, isFalse);

        // Deleting acc_commercial removes its mapping via ON DELETE CASCADE.
        await accountRepository.deleteAccount('acc_commercial');
        expect(
          await mappingRepository.getActiveMappingsForBank('bankOfCeylon'),
          isEmpty,
        );

        // Unlinked monitored bank rules (null accountId + targetAccountType)
        // persist cleanly without referencing any account_entries row.
        await mappingRepository.upsertMapping(
          SmsAccountMapping(
            id: 'map_unlinked',
            bankFormat: 'sampathBank',
            targetAccountType: 'savings',
            allowAutoSync: false,
            createdAt: baseTime,
          ),
        );
        final List<SmsAccountMapping> unlinked = await mappingRepository
            .getActiveMappingsForBank('sampathBank');
        expect(unlinked, hasLength(1));
        expect(unlinked.single.accountId, isNull);
        expect(unlinked.single.targetAccountType, 'savings');
      },
    );

    test('enforces PendingSmsTransactions uniqueness, SET NULL, and raw SMS scrub', () async {
      final PendingSmsTransaction pending = PendingSmsTransaction(
        id: 'pend_1',
        exactFingerprint: 'fp_boc_1',
        notificationKey: 'key_1',
        sender: 'BOC',
        bankFormat: 'bankOfCeylon',
        bankName: 'Bank of Ceylon (BOC)',
        transactionType: 'debit',
        amountMinor: 270000,
        currency: 'LKR',
        accountReference: 'XXXXXXXXXX906',
        availableBalanceMinor: 577913,
        description: 'Online Transfer',
        occurredAt: baseTime,
        rawSms: 'Online Transfer Debit Rs 2700.00 From A/C No XXXXXXXXXX906.',
        confidence: 0.95,
        matchedAccountId: 'acc_commercial',
        matchConfidence: AccountMatchConfidence.exactMapping,
        createdAt: baseTime,
      );

      expect(await pendingRepository.insertIfAbsent(pending), isTrue);
      expect(await pendingRepository.insertIfAbsent(pending), isFalse);

      // Deleting matched account sets matched_account_id to null.
      await accountRepository.deleteAccount('acc_commercial');
      final PendingSmsTransaction? reloaded = await pendingRepository.getById(
        'pend_1',
      );
      expect(reloaded?.matchedAccountId, isNull);

      // Dismissing sets resolvedAt; scrubbing clears rawSms only after cutoff.
      expect(
        await pendingRepository.markDismissed('pend_1', resolvedAt: baseTime),
        isTrue,
      );
      expect(await pendingRepository.markDismissed('pend_1'), isFalse);

      expect(
        await pendingRepository.scrubExpiredRawSms(
          baseTime.add(const Duration(days: 30)),
        ),
        1,
      );
      expect((await pendingRepository.getById('pend_1'))?.rawSms, isNull);
    });

    test('commits pending SMS atomically, blocks duplicate accept, and restricts account delete', () async {
      await accountRepository.addAccount(
        const Account(
          id: 'acc_boc',
          name: 'Bank of Ceylon',
          color: Color(0xFFF59E0B),
          balanceMinor: 847913,
          currency: Currency.lkr,
          transactionCount: 0,
        ),
      );

      final PendingSmsTransaction pending = PendingSmsTransaction(
        id: 'pend_boc_1',
        exactFingerprint: 'fp_boc_accept',
        notificationKey: 'k_accept',
        sender: 'BOC',
        bankFormat: 'bankOfCeylon',
        bankName: 'Bank of Ceylon (BOC)',
        transactionType: 'debit',
        amountMinor: 270000,
        currency: 'LKR',
        accountReference: 'XXXXXXXXXX906',
        availableBalanceMinor: 577913,
        description: 'Online Transfer',
        occurredAt: baseTime,
        rawSms: 'Online Transfer Debit Rs 2700.00...',
        confidence: 0.95,
        matchedAccountId: 'acc_boc',
        matchConfidence: AccountMatchConfidence.exactMapping,
        createdAt: baseTime,
      );
      await pendingRepository.insertIfAbsent(pending);

      final TransactionRecord txRecord = TransactionRecord(
        id: 'txn_1',
        accountId: 'acc_boc',
        transactionType: TransactionDirection.debit,
        amountMinor: 270000,
        currency: 'LKR',
        bankName: 'Bank of Ceylon (BOC)',
        accountReference: 'XXXXXXXXXX906',
        availableBalanceMinor: 577913,
        description: 'Online Transfer',
        category: TransactionCategory.bills,
        occurredAt: baseTime,
        source: TransactionSource.smsAccept,
        pendingSmsId: 'pend_boc_1',
        smsDedupKey: 'fp_boc_accept',
        createdAt: baseTime,
        updatedAt: baseTime,
      );

      expect(
        await transactionRepository.commitPendingSmsTransaction(
          pendingSmsId: 'pend_boc_1',
          targetStatus: PendingSmsStatus.accepted,
          record: txRecord,
        ),
        isTrue,
      );

      // Account balance decremented by 270000 -> 577913.
      final Account? afterDebit = await accountRepository.getAccountById(
        'acc_boc',
      );
      expect(afterDebit?.balanceMinor, 577913);
      expect(afterDebit?.transactionCount, 1);

      // Second concurrent/duplicate accept returns false without modifying balance.
      expect(
        await transactionRepository.commitPendingSmsTransaction(
          pendingSmsId: 'pend_boc_1',
          targetStatus: PendingSmsStatus.accepted,
          record: txRecord.copyWith(id: 'txn_1_dup'),
        ),
        isFalse,
      );
      expect(
        (await accountRepository.getAccountById('acc_boc'))?.balanceMinor,
        577913,
      );

      // ON DELETE RESTRICT prevents deleting account with existing transactions.
      await expectLater(
        accountRepository.deleteAccount('acc_boc'),
        throwsA(isA<SqliteException>()),
      );
    });

    test(
      'rolls back pending status when transaction currency mismatches account',
      () async {
        final PendingSmsTransaction mismatchPending = PendingSmsTransaction(
          id: 'pend_mismatch',
          exactFingerprint: 'fp_mismatch',
          notificationKey: 'k_mismatch',
          sender: 'BOC',
          bankFormat: 'bankOfCeylon',
          bankName: 'Bank of Ceylon (BOC)',
          transactionType: 'debit',
          amountMinor: 1000,
          currency: 'USD',
          description: 'USD Charge',
          occurredAt: baseTime,
          confidence: 0.9,
          matchedAccountId: 'acc_commercial',
          matchConfidence: AccountMatchConfidence.exactMapping,
          createdAt: baseTime,
        );
        await pendingRepository.insertIfAbsent(mismatchPending);

        await expectLater(
          transactionRepository.commitPendingSmsTransaction(
            pendingSmsId: 'pend_mismatch',
            targetStatus: PendingSmsStatus.autoRecorded,
            record: TransactionRecord(
              id: 'txn_bad_currency',
              accountId: 'acc_commercial',
              transactionType: TransactionDirection.debit,
              amountMinor: 1000,
              currency: 'USD',
              bankName: 'Bank of Ceylon (BOC)',
              description: 'USD Charge',
              occurredAt: baseTime,
              source: TransactionSource.smsAuto,
              pendingSmsId: 'pend_mismatch',
              smsDedupKey: 'fp_mismatch',
              createdAt: baseTime,
              updatedAt: baseTime,
            ),
          ),
          throwsArgumentError,
        );

        // Rolled back cleanly: pending remains 'pending' and account balance intact.
        expect(
          (await pendingRepository.getById('pend_mismatch'))?.status,
          PendingSmsStatus.pending,
        );
        expect(
          (await accountRepository.getAccountById('acc_commercial'))
              ?.balanceMinor,
          895000,
        );
      },
    );

    test(
      'supports manual coexistence, edit, delete, and explicit reconciliation',
      () async {
        final TransactionRecord manual1 = TransactionRecord(
          id: 'manual_1',
          accountId: 'acc_commercial',
          transactionType: TransactionDirection.debit,
          amountMinor: 50000,
          currency: 'LKR',
          bankName: 'Commercial Bank',
          description: 'Manual Grocery',
          category: TransactionCategory.groceries,
          occurredAt: baseTime,
          source: TransactionSource.manual,
          createdAt: baseTime,
          updatedAt: baseTime,
        );
        final TransactionRecord manual2 = TransactionRecord(
          id: 'manual_2',
          accountId: 'acc_commercial',
          transactionType: TransactionDirection.credit,
          amountMinor: 100000,
          currency: 'LKR',
          bankName: 'Commercial Bank',
          description: 'Manual Refund',
          category: TransactionCategory.bills,
          occurredAt: baseTime,
          source: TransactionSource.manual,
          createdAt: baseTime,
          updatedAt: baseTime,
        );

        // Both manual records have null sms_dedup_key without colliding on UNIQUE.
        await transactionRepository.recordTransaction(manual1);
        await transactionRepository.recordTransaction(manual2);
        expect(
          (await accountRepository.getAccountById('acc_commercial'))
              ?.balanceMinor,
          945000,
        );

        // Edit manual_1 from 50000 debit to 25000 debit -> +25000 net.
        await transactionRepository.updateTransaction(
          manual1.copyWith(amountMinor: 25000),
        );
        expect(
          (await accountRepository.getAccountById('acc_commercial'))
              ?.balanceMinor,
          970000,
        );

        // Delete manual_2 (100000 credit) -> -100000 net -> 870000.
        await transactionRepository.deleteTransaction('manual_2');
        expect(
          (await accountRepository.getAccountById('acc_commercial'))
              ?.balanceMinor,
          870000,
        );

        // Explicit user-confirmed reconciliation to 900000 adds +30000 credit record.
        final TransactionRecord? adjustment = await transactionRepository
            .recordBalanceReconciliation(
              accountId: 'acc_commercial',
              targetBalanceMinor: 900000,
              description: 'Balance Reconciliation (Bank Statement)',
              occurredAt: baseTime.add(const Duration(hours: 1)),
              transactionId: 'reconcile_1',
            );
        expect(adjustment, isNotNull);
        expect(adjustment!.transactionType, TransactionDirection.credit);
        expect(adjustment.amountMinor, 30000);
        expect(
          (await accountRepository.getAccountById('acc_commercial'))
              ?.balanceMinor,
          900000,
        );
      },
    );

    test('getTransactions returns records newest-first with limit, accountId filter, and field mapping', () async {
      final TransactionRecord oldest = TransactionRecord(
        id: 'tx_oldest',
        accountId: 'acc_commercial',
        transactionType: TransactionDirection.debit,
        amountMinor: 125050,
        currency: 'LKR',
        bankName: 'Commercial Bank',
        accountReference: '****4821',
        availableBalanceMinor: 769950,
        description: 'Keells Super',
        category: TransactionCategory.groceries,
        occurredAt: baseTime,
        source: TransactionSource.smsReview,
        createdAt: baseTime.add(const Duration(seconds: 5)),
        updatedAt: baseTime.add(const Duration(seconds: 5)),
      );
      final TransactionRecord middleSameHour = TransactionRecord(
        id: 'tx_middle',
        accountId: 'acc_sampath',
        transactionType: TransactionDirection.debit,
        amountMinor: 315000,
        currency: 'LKR',
        bankName: 'Sampath Bank',
        accountReference: '****9014',
        availableBalanceMinor: 208500,
        description: 'Pizza Hut Sri Lanka',
        category: TransactionCategory.dining,
        occurredAt: baseTime.add(const Duration(hours: 2)),
        source: TransactionSource.manual,
        createdAt: baseTime.add(const Duration(hours: 2, seconds: 10)),
        updatedAt: baseTime.add(const Duration(hours: 2, seconds: 10)),
      );
      final TransactionRecord newerSampath = TransactionRecord(
        id: 'tx_newer_sampath',
        accountId: 'acc_sampath',
        transactionType: TransactionDirection.credit,
        amountMinor: 450000,
        currency: 'LKR',
        bankName: 'Sampath Bank',
        description: 'Client Retainer Credit',
        category: TransactionCategory.bills,
        occurredAt: baseTime.add(const Duration(hours: 4)),
        source: TransactionSource.smsAuto,
        createdAt: baseTime.add(const Duration(hours: 4, seconds: 2)),
        updatedAt: baseTime.add(const Duration(hours: 4, seconds: 2)),
      );
      final TransactionRecord newest = TransactionRecord(
        id: 'tx_newest',
        accountId: 'acc_commercial',
        transactionType: TransactionDirection.debit,
        amountMinor: 89000,
        currency: 'LKR',
        bankName: 'Commercial Bank',
        accountReference: '****4821',
        description: 'Odel Department Store',
        category: TransactionCategory.shopping,
        occurredAt: baseTime.add(const Duration(hours: 6)),
        source: TransactionSource.manual,
        createdAt: baseTime.add(const Duration(hours: 6)),
        updatedAt: baseTime.add(const Duration(hours: 6)),
      );

      // Insert out of chronological order to ensure SQL sorting is exercised.
      await transactionRepository.recordTransaction(middleSameHour);
      await transactionRepository.recordTransaction(newest);
      await transactionRepository.recordTransaction(oldest);
      await transactionRepository.recordTransaction(newerSampath);

      final List<TransactionRecord> all = await transactionRepository
          .getTransactions();
      expect(all.map((TransactionRecord r) => r.id).toList(), [
        'tx_newest',
        'tx_newer_sampath',
        'tx_middle',
        'tx_oldest',
      ]);

      final TransactionRecord mappedOldest = all.last;
      expect(mappedOldest.accountId, 'acc_commercial');
      expect(mappedOldest.transactionType, TransactionDirection.debit);
      expect(mappedOldest.amountMinor, 125050);
      expect(mappedOldest.currency, 'LKR');
      expect(mappedOldest.bankName, 'Commercial Bank');
      expect(mappedOldest.accountReference, '****4821');
      expect(mappedOldest.availableBalanceMinor, 769950);
      expect(mappedOldest.description, 'Keells Super');
      expect(mappedOldest.category, TransactionCategory.groceries);
      expect(mappedOldest.occurredAt, baseTime);
      expect(mappedOldest.source, TransactionSource.smsReview);
      expect(mappedOldest.createdAt, baseTime.add(const Duration(seconds: 5)));
      expect(mappedOldest.updatedAt, baseTime.add(const Duration(seconds: 5)));

      final List<TransactionRecord> limited = await transactionRepository
          .getTransactions(limit: 2);
      expect(limited.map((TransactionRecord r) => r.id).toList(), [
        'tx_newest',
        'tx_newer_sampath',
      ]);

      final List<TransactionRecord> sampathOnly = await transactionRepository
          .getTransactions(accountId: 'acc_sampath');
      expect(sampathOnly.map((TransactionRecord r) => r.id).toList(), [
        'tx_newer_sampath',
        'tx_middle',
      ]);
      expect(sampathOnly.first.transactionType, TransactionDirection.credit);

      final List<TransactionRecord> commercialLimited =
          await transactionRepository.getTransactions(
            accountId: 'acc_commercial',
            limit: 1,
          );
      expect(commercialLimited.map((TransactionRecord r) => r.id).toList(), [
        'tx_newest',
      ]);
    });
  });

  group('Schema v2 to v4 migration, provenance, templates, categories, and deferral', () {
    NativeDatabase buildV2Executor() {
      return NativeDatabase.memory(
        setup: (database) {
          database.execute('PRAGMA user_version = 2;');
          database.execute('''
              CREATE TABLE account_entries (
                id TEXT NOT NULL PRIMARY KEY,
                name TEXT NOT NULL,
                subtitle TEXT,
                color INTEGER NOT NULL,
                balance REAL NOT NULL,
                balance_minor INTEGER NOT NULL DEFAULT 0,
                currency TEXT NOT NULL,
                type TEXT NOT NULL,
                transaction_count INTEGER NOT NULL DEFAULT 0,
                is_primary INTEGER NOT NULL DEFAULT 0,
                created_at INTEGER NOT NULL
              );
            ''');
          database.execute('''
              CREATE TABLE sms_sync_settings (
                id TEXT NOT NULL PRIMARY KEY,
                is_enabled INTEGER NOT NULL DEFAULT 0,
                sync_mode TEXT NOT NULL DEFAULT 'review',
                min_auto_sync_confidence REAL NOT NULL DEFAULT 0.85,
                boc_enabled INTEGER NOT NULL DEFAULT 1,
                show_post_record_alerts INTEGER NOT NULL DEFAULT 1,
                raw_sms_retention_days INTEGER NOT NULL DEFAULT 30,
                last_processed_at INTEGER,
                updated_at INTEGER NOT NULL
              );
            ''');
          database.execute('''
              CREATE TABLE sms_account_mappings (
                id TEXT NOT NULL PRIMARY KEY,
                bank_format TEXT NOT NULL,
                account_reference_normalized TEXT NOT NULL DEFAULT '',
                account_id TEXT NOT NULL REFERENCES account_entries(id) ON DELETE CASCADE,
                allow_auto_sync INTEGER NOT NULL DEFAULT 0,
                is_active INTEGER NOT NULL DEFAULT 1,
                created_at INTEGER NOT NULL,
                UNIQUE(bank_format, account_reference_normalized)
              );
            ''');
          database.execute('''
              CREATE TABLE pending_sms_transactions (
                id TEXT NOT NULL PRIMARY KEY,
                exact_fingerprint TEXT NOT NULL UNIQUE,
                notification_key TEXT NOT NULL,
                sender TEXT NOT NULL,
                bank_format TEXT NOT NULL,
                bank_name TEXT NOT NULL,
                transaction_type TEXT NOT NULL,
                amount_minor INTEGER NOT NULL,
                currency TEXT NOT NULL,
                account_reference TEXT,
                available_balance_minor INTEGER,
                description TEXT NOT NULL,
                occurred_at INTEGER NOT NULL,
                raw_sms TEXT,
                confidence REAL NOT NULL,
                validation_errors_json TEXT NOT NULL,
                validation_warnings_json TEXT NOT NULL,
                matched_account_id TEXT REFERENCES account_entries(id) ON DELETE SET NULL,
                match_confidence TEXT NOT NULL,
                is_possible_duplicate INTEGER NOT NULL DEFAULT 0,
                possible_duplicate_of_id TEXT,
                status TEXT NOT NULL DEFAULT 'pending',
                created_at INTEGER NOT NULL,
                resolved_at INTEGER
              );
            ''');
          database.execute('''
              CREATE TABLE transaction_entries (
                id TEXT NOT NULL PRIMARY KEY,
                account_id TEXT NOT NULL REFERENCES account_entries(id) ON DELETE RESTRICT,
                transaction_type TEXT NOT NULL,
                amount_minor INTEGER NOT NULL,
                currency TEXT NOT NULL,
                bank_name TEXT NOT NULL,
                account_reference TEXT,
                available_balance_minor INTEGER,
                description TEXT NOT NULL,
                category TEXT NOT NULL DEFAULT 'bills',
                occurred_at INTEGER NOT NULL,
                source TEXT NOT NULL,
                pending_sms_id TEXT UNIQUE REFERENCES pending_sms_transactions(id) ON DELETE SET NULL,
                sms_dedup_key TEXT UNIQUE,
                created_at INTEGER NOT NULL,
                updated_at INTEGER NOT NULL
              );
            ''');
          database.execute('''
              CREATE INDEX idx_txn_account_occurred
              ON transaction_entries (account_id, occurred_at);
            ''');
          database.execute('''
              INSERT INTO account_entries
              VALUES ('acc_v2', 'Bank of Ceylon', 'Savings •••• 0906', 1, 250.0, 25000, 'lkr', 'bank', 1, 1, 1000);
            ''');
          database.execute('''
              INSERT INTO sms_sync_settings
              VALUES ('${SmsSyncSettings.defaultId}', 1, 'auto_sync', 0.85, 1, 1, 30, 1500, 1500);
            ''');
          database.execute('''
              INSERT INTO sms_account_mappings
              VALUES ('map_v2', 'bankOfCeylon', 'XXXXXXXXXX906', 'acc_v2', 1, 1, 1000);
            ''');
          database.execute('''
              INSERT INTO pending_sms_transactions
              VALUES ('psms_v2', 'fp_v2', 'nk_v2', 'BOC', 'bankOfCeylon', 'Bank of Ceylon (BOC)',
                      'debit', 5000, 'LKR', 'XXXXXXXXXX906', NULL, 'Historical Pending', 1000, 'raw', 0.95,
                      '[]', '[]', 'acc_v2', 'exact_mapping', 0, NULL, 'pending', 1000, NULL);
            ''');
          database.execute('''
              INSERT INTO transaction_entries
              VALUES ('tx_v2_existing', 'acc_v2', 'debit', 7500, 'LKR', 'Bank of Ceylon (BOC)',
                      'XXXXXXXXXX906', 25000, 'Historical Ledger Tx', 'bills', 900, 'manual', NULL, NULL, 900, 900);
            ''');
        },
      );
    }

    test('migrates schema v2 to v4 preserving existing records and creates all v4 tables, indexes, and provenance columns', () async {
      final AppDatabase db = AppDatabase(buildV2Executor(), false);
      addTearDown(db.close);

      await _expectV6SchemaMetadata(db);

      // 1. Existing accounts preserved.
      final DriftAccountRepository accountRepo = DriftAccountRepository(
        database: db,
      );
      final List<Account> migratedAccounts = await accountRepo.getAccounts();
      expect(migratedAccounts, hasLength(1));
      expect(migratedAccounts.single.id, 'acc_v2');
      expect(migratedAccounts.single.balanceMinor, 25000);
      expect(migratedAccounts.single.name, 'Bank of Ceylon');

      // 2. Existing settings & mappings preserved.
      final DriftSmsSyncSettingsRepository settingsRepo =
          DriftSmsSyncSettingsRepository(database: db);
      final SmsSyncSettings migratedSettings = await settingsRepo.getSettings();
      expect(migratedSettings.isEnabled, isTrue);
      expect(migratedSettings.syncMode, SmsSyncMode.autoSync);

      final DriftSmsAccountMappingRepository mappingRepo =
          DriftSmsAccountMappingRepository(database: db);
      final List<SmsAccountMapping> migratedMappings = await mappingRepo
          .getMappings();
      expect(migratedMappings, hasLength(1));
      expect(migratedMappings.single.id, 'map_v2');

      // 3. Existing pending SMS preserved with nullable v3 provenance.
      final DriftPendingSmsRepository pendingRepo = DriftPendingSmsRepository(
        database: db,
      );
      final PendingSmsTransaction? migratedPending = await pendingRepo.getById(
        'psms_v2',
      );
      expect(migratedPending, isNotNull);
      expect(migratedPending!.amountMinor, 5000);
      expect(migratedPending.description, 'Historical Pending');
      expect(migratedPending.parsingSource, isNull);
      expect(migratedPending.templateId, isNull);
      expect(migratedPending.templateVersion, isNull);
      expect(migratedPending.notificationReceivedAt, isNull);

      // 4. Existing transactions preserved with nullable v3 provenance.
      final DriftTransactionRepository txRepo = DriftTransactionRepository(
        database: db,
      );
      final TransactionRecord? migratedTx = await txRepo.getById(
        'tx_v2_existing',
      );
      expect(migratedTx, isNotNull);
      expect(migratedTx!.amountMinor, 7500);
      expect(migratedTx.description, 'Historical Ledger Tx');
      expect(migratedTx.parsingSource, isNull);
      expect(migratedTx.templateId, isNull);
      expect(migratedTx.templateVersion, isNull);
      expect(migratedTx.notificationReceivedAt, isNull);

      // 5. LearnedSmsTemplates insertion, unique constraints, and status transitions.
      final DateTime now = DateTime(2026, 12, 10, 12, 0);
      final DriftLearnedSmsTemplateRepository templateRepo =
          DriftLearnedSmsTemplateRepository(database: db);
      final LearnedSmsTemplate candidate = LearnedSmsTemplate(
        id: 'tpl_v3_1',
        templateFingerprint: 'fp_tpl_v3_1',
        bankFormat: 'bankOfCeylon',
        extractionSpecJson: '{"version":1}',
        structuralPreview: 'BOC Debit LKR <AMOUNT>',
        templateVersion: 1,
        templateGroupId: 'grp_v3',
        lifecycleStatus: LearnedTemplateLifecycleStatus.candidate,
        createdAt: now,
        updatedAt: now,
      );
      expect(await templateRepo.insertIfAbsent(candidate), isTrue);
      // Duplicate fingerprint or (groupId, version) is rejected cleanly.
      expect(await templateRepo.insertIfAbsent(candidate), isFalse);
      expect(
        await templateRepo.insertIfAbsent(
          candidate.copyWith(id: 'tpl_v3_dup_fp', templateVersion: 2),
        ),
        isFalse,
      );
      expect(
        await templateRepo.getActiveTemplatesForBank('bankOfCeylon'),
        isEmpty,
      );

      await templateRepo.transitionLifecycle(
        id: candidate.id,
        nextStatus: LearnedTemplateLifecycleStatus.pendingApproval,
        timestamp: now.add(const Duration(minutes: 1)),
      );
      expect(
        await templateRepo.getActiveTemplatesForBank('bankOfCeylon'),
        isEmpty,
      );

      await templateRepo.transitionLifecycle(
        id: candidate.id,
        nextStatus: LearnedTemplateLifecycleStatus.active,
        timestamp: now.add(const Duration(minutes: 2)),
      );
      expect(
        await templateRepo.getActiveTemplatesForBank('bankOfCeylon'),
        hasLength(1),
      );
      await templateRepo.recordMatchOutcome(
        id: candidate.id,
        succeeded: true,
        timestamp: now.add(const Duration(minutes: 3)),
      );
      expect((await templateRepo.getById(candidate.id))!.successCount, 1);

      await templateRepo.transitionLifecycle(
        id: candidate.id,
        nextStatus: LearnedTemplateLifecycleStatus.suspended,
        timestamp: now.add(const Duration(minutes: 4)),
      );
      expect(
        await templateRepo.getActiveTemplatesForBank('bankOfCeylon'),
        isEmpty,
      );
      await templateRepo.transitionLifecycle(
        id: candidate.id,
        nextStatus: LearnedTemplateLifecycleStatus.retired,
        timestamp: now.add(const Duration(minutes: 5)),
      );
      expect(
        (await templateRepo.getById(candidate.id))!.lifecycleStatus,
        LearnedTemplateLifecycleStatus.retired,
      );

      // 6. New provenance columns round-trip in both PendingSmsTransactions and TransactionEntries.
      final DateTime notifTime = now.add(const Duration(seconds: 20));
      await pendingRepo.insertIfAbsent(
        PendingSmsTransaction(
          id: 'psms_v3_prov',
          exactFingerprint: 'fp_psms_v3_prov',
          notificationKey: 'nk_v3',
          sender: 'BOC',
          bankFormat: 'bankOfCeylon',
          bankName: 'Bank of Ceylon (BOC)',
          transactionType: 'debit',
          amountMinor: 1500,
          currency: 'LKR',
          description: 'Pending Provenance',
          occurredAt: now,
          confidence: 0.92,
          parsingSource: SmsParsingSource.learnedTemplate,
          templateId: candidate.id,
          templateVersion: 1,
          notificationReceivedAt: notifTime,
          createdAt: notifTime,
        ),
      );
      final PendingSmsTransaction? savedPending = await pendingRepo.getById(
        'psms_v3_prov',
      );
      expect(savedPending, isNotNull);
      expect(savedPending!.parsingSource, SmsParsingSource.learnedTemplate);
      expect(savedPending.templateId, candidate.id);
      expect(savedPending.templateVersion, 1);
      expect(savedPending.notificationReceivedAt, notifTime);

      await txRepo.recordTransaction(
        TransactionRecord(
          id: 'tx_v3_prov',
          accountId: 'acc_v2',
          transactionType: TransactionDirection.debit,
          amountMinor: 1500,
          currency: 'LKR',
          bankName: 'Bank of Ceylon (BOC)',
          description: 'Provenance Test',
          occurredAt: now,
          source: TransactionSource.smsAuto,
          parsingSource: SmsParsingSource.learnedTemplate,
          templateId: candidate.id,
          templateVersion: 1,
          notificationReceivedAt: notifTime,
          createdAt: notifTime,
          updatedAt: notifTime,
        ),
      );
      final TransactionRecord? savedTx = await txRepo.getById('tx_v3_prov');
      expect(savedTx, isNotNull);
      expect(savedTx!.parsingSource, SmsParsingSource.learnedTemplate);
      expect(savedTx.templateId, candidate.id);
      expect(savedTx.templateVersion, 1);
      expect(savedTx.notificationReceivedAt, notifTime);

      // 8. Phase B3 updateSpecJson persists updated validation/suspension specs on SQLite.
      expect(
        await templateRepo.updateSpecJson(
          id: candidate.id,
          extractionSpecJson: '{"bodyPattern":"updated","validated":true}',
          timestamp: now.add(const Duration(seconds: 30)),
        ),
        isTrue,
      );
      final LearnedSmsTemplate? updatedSpecRow = await templateRepo.getById(
        candidate.id,
      );
      expect(
        updatedSpecRow?.extractionSpecJson,
        '{"bodyPattern":"updated","validated":true}',
      );
    });

    test('migrates schema v2 to v4 and seeds default categories when seedDefaults = true', () async {
      final AppDatabase db = AppDatabase(buildV2Executor(), true);
      addTearDown(db.close);

      await _expectV6SchemaMetadata(db);

      final DriftAccountRepository accountRepo = DriftAccountRepository(
        database: db,
      );
      final List<Account> accounts = await accountRepo.getAccounts();
      expect(accounts, hasLength(1));
      expect(accounts.single.id, 'acc_v2');

      final DriftCategoryRepository categoryRepo = DriftCategoryRepository(
        database: db,
      );
      final List<CategoryItem> categories = await categoryRepo.getCategories();
      expect(categories, hasLength(defaultSeedCategories.length));
      expect(
        categories.map((CategoryItem c) => c.id).toSet(),
        equals(defaultSeedCategories.map((CategoryItem c) => c.id).toSet()),
      );
    });
  });

  group('Schema v3 variants to v4 migration', () {
    test('migrates NewUI v3 to v4 preserving data, custom categories, and deleted defaults while adding provenance columns and SMS tables', () async {
      final NativeDatabase newUiV3Executor = NativeDatabase.memory(
        setup: (database) {
          database.execute('PRAGMA user_version = 3;');
          database.execute('''
              CREATE TABLE account_entries (
                id TEXT NOT NULL PRIMARY KEY,
                name TEXT NOT NULL,
                subtitle TEXT,
                color INTEGER NOT NULL,
                balance REAL NOT NULL,
                balance_minor INTEGER NOT NULL DEFAULT 0,
                currency TEXT NOT NULL,
                type TEXT NOT NULL,
                transaction_count INTEGER NOT NULL DEFAULT 0,
                is_primary INTEGER NOT NULL DEFAULT 0,
                created_at INTEGER NOT NULL
              );
            ''');
          database.execute('''
              CREATE TABLE sms_sync_settings (
                id TEXT NOT NULL PRIMARY KEY,
                is_enabled INTEGER NOT NULL DEFAULT 0,
                sync_mode TEXT NOT NULL DEFAULT 'review',
                min_auto_sync_confidence REAL NOT NULL DEFAULT 0.85,
                boc_enabled INTEGER NOT NULL DEFAULT 1,
                show_post_record_alerts INTEGER NOT NULL DEFAULT 1,
                raw_sms_retention_days INTEGER NOT NULL DEFAULT 30,
                last_processed_at INTEGER,
                updated_at INTEGER NOT NULL
              );
            ''');
          database.execute('''
              CREATE TABLE sms_account_mappings (
                id TEXT NOT NULL PRIMARY KEY,
                bank_format TEXT NOT NULL,
                account_reference_normalized TEXT NOT NULL DEFAULT '',
                account_id TEXT NOT NULL REFERENCES account_entries(id) ON DELETE CASCADE,
                allow_auto_sync INTEGER NOT NULL DEFAULT 0,
                is_active INTEGER NOT NULL DEFAULT 1,
                created_at INTEGER NOT NULL,
                UNIQUE(bank_format, account_reference_normalized)
              );
            ''');
          // Pre-B2 pending_sms_transactions (no provenance columns).
          database.execute('''
              CREATE TABLE pending_sms_transactions (
                id TEXT NOT NULL PRIMARY KEY,
                exact_fingerprint TEXT NOT NULL UNIQUE,
                notification_key TEXT NOT NULL,
                sender TEXT NOT NULL,
                bank_format TEXT NOT NULL,
                bank_name TEXT NOT NULL,
                transaction_type TEXT NOT NULL,
                amount_minor INTEGER NOT NULL,
                currency TEXT NOT NULL,
                account_reference TEXT,
                available_balance_minor INTEGER,
                description TEXT NOT NULL,
                occurred_at INTEGER NOT NULL,
                raw_sms TEXT,
                confidence REAL NOT NULL,
                validation_errors_json TEXT NOT NULL,
                validation_warnings_json TEXT NOT NULL,
                matched_account_id TEXT REFERENCES account_entries(id) ON DELETE SET NULL,
                match_confidence TEXT NOT NULL,
                is_possible_duplicate INTEGER NOT NULL DEFAULT 0,
                possible_duplicate_of_id TEXT,
                status TEXT NOT NULL DEFAULT 'pending',
                created_at INTEGER NOT NULL,
                resolved_at INTEGER
              );
            ''');
          // Pre-B2 transaction_entries (no provenance columns).
          database.execute('''
              CREATE TABLE transaction_entries (
                id TEXT NOT NULL PRIMARY KEY,
                account_id TEXT NOT NULL REFERENCES account_entries(id) ON DELETE RESTRICT,
                transaction_type TEXT NOT NULL,
                amount_minor INTEGER NOT NULL,
                currency TEXT NOT NULL,
                bank_name TEXT NOT NULL,
                account_reference TEXT,
                available_balance_minor INTEGER,
                description TEXT NOT NULL,
                category TEXT NOT NULL DEFAULT 'bills',
                occurred_at INTEGER NOT NULL,
                source TEXT NOT NULL,
                pending_sms_id TEXT UNIQUE REFERENCES pending_sms_transactions(id) ON DELETE SET NULL,
                sms_dedup_key TEXT UNIQUE,
                created_at INTEGER NOT NULL,
                updated_at INTEGER NOT NULL
              );
            ''');
          database.execute('''
              CREATE INDEX idx_txn_account_occurred
              ON transaction_entries (account_id, occurred_at);
            ''');
          database.execute('''
              CREATE TABLE category_entries (
                id TEXT NOT NULL PRIMARY KEY,
                name TEXT NOT NULL,
                subtitle TEXT NOT NULL DEFAULT '',
                icon_name TEXT NOT NULL,
                color_hex TEXT NOT NULL,
                badge_background_hex TEXT,
                icon_color_hex TEXT,
                type TEXT NOT NULL,
                sort_order INTEGER NOT NULL DEFAULT 0
              );
            ''');

          database.execute('''
              INSERT INTO account_entries
              VALUES ('acc_newui', 'Hatton National Bank', 'Savings •••• 9498', 255, 1200.0, 120000, 'lkr', 'bank', 1, 1, 2000);
            ''');
          database.execute('''
              INSERT INTO sms_sync_settings
              VALUES ('${SmsSyncSettings.defaultId}', 1, 'review', 0.90, 1, 1, 30, 2500, 2500);
            ''');
          database.execute('''
              INSERT INTO sms_account_mappings
              VALUES ('map_newui', 'hattonNationalBank', '1980***9498', 'acc_newui', 0, 1, 2000);
            ''');
          database.execute('''
              INSERT INTO pending_sms_transactions
              VALUES ('psms_newui', 'fp_newui', 'nk_newui', 'HNB', 'hattonNationalBank', 'Hatton National Bank (HNB)',
                      'debit', 4500, 'LKR', '1980***9498', 120000, 'NewUI Pending', 2000, 'raw newui', 0.94,
                      '[]', '[]', 'acc_newui', 'exact_mapping', 0, NULL, 'pending', 2000, NULL);
            ''');
          database.execute('''
              INSERT INTO transaction_entries
              VALUES ('tx_newui', 'acc_newui', 'debit', 9000, 'LKR', 'Hatton National Bank (HNB)',
                      '1980***9498', 120000, 'NewUI Ledger Tx', 'bills', 1900, 'manual', NULL, NULL, 1900, 1900);
            ''');
          // Include custom category and omit 'groceries' to simulate deleted default category.
          database.execute('''
              INSERT INTO category_entries
              VALUES
                ('bills', 'Bills', 'Expense', 'payments', '#2563EB', '#DBEAFE', '#1D4ED8', 'expense', 4),
                ('custom_pets', 'Pets', 'Vet & Food', 'category', '#14B8A6', '#CCFBF1', '#0F766E', 'expense', 99);
            ''');
        },
      );

      final AppDatabase db = AppDatabase(newUiV3Executor, true);
      addTearDown(db.close);

      await _expectV6SchemaMetadata(db);

      final DriftAccountRepository accountRepo = DriftAccountRepository(
        database: db,
      );
      final List<Account> accounts = await accountRepo.getAccounts();
      expect(accounts, hasLength(1));
      expect(accounts.single.id, 'acc_newui');
      expect(accounts.single.balanceMinor, 120000);

      final DriftSmsSyncSettingsRepository settingsRepo =
          DriftSmsSyncSettingsRepository(database: db);
      final SmsSyncSettings settings = await settingsRepo.getSettings();
      expect(settings.isEnabled, isTrue);
      expect(settings.minAutoSyncConfidence, 0.90);
      expect(settings.rawSmsRetentionDays, 7);

      final DriftSmsAccountMappingRepository mappingRepo =
          DriftSmsAccountMappingRepository(database: db);
      final List<SmsAccountMapping> mappings = await mappingRepo.getMappings();
      expect(mappings, hasLength(1));
      expect(mappings.single.id, 'map_newui');

      final DriftPendingSmsRepository pendingRepo = DriftPendingSmsRepository(
        database: db,
      );
      final PendingSmsTransaction? pending = await pendingRepo.getById(
        'psms_newui',
      );
      expect(pending, isNotNull);
      expect(pending!.amountMinor, 4500);
      expect(pending.parsingSource, isNull);
      expect(pending.templateId, isNull);
      expect(pending.templateVersion, isNull);
      expect(pending.notificationReceivedAt, isNull);

      final DriftTransactionRepository txRepo = DriftTransactionRepository(
        database: db,
      );
      final TransactionRecord? tx = await txRepo.getById('tx_newui');
      expect(tx, isNotNull);
      expect(tx!.amountMinor, 9000);
      expect(tx.parsingSource, isNull);
      expect(tx.templateId, isNull);
      expect(tx.templateVersion, isNull);
      expect(tx.notificationReceivedAt, isNull);

      // Custom category preserved; deleted default ('groceries') NOT re-seeded.
      final DriftCategoryRepository categoryRepo = DriftCategoryRepository(
        database: db,
      );
      final List<CategoryItem> categories = await categoryRepo.getCategories();
      final List<String> categoryIds = categories
          .map((CategoryItem c) => c.id)
          .toList();
      expect(categoryIds, containsAll(<String>['bills', 'custom_pets']));
      expect(categoryIds, isNot(contains('groceries')));
      expect(
        categories.firstWhere((CategoryItem c) => c.id == 'custom_pets').name,
        'Pets',
      );

      // Newly created SMS tables are usable.
      final DateTime now = DateTime(2026, 12, 21, 10, 0);
      final DriftLearnedSmsTemplateRepository templateRepo =
          DriftLearnedSmsTemplateRepository(database: db);
      expect(
        await templateRepo.insertIfAbsent(
          LearnedSmsTemplate(
            id: 'tpl_post_newui',
            templateFingerprint: 'fp_tpl_post_newui',
            bankFormat: 'hattonNationalBank',
            extractionSpecJson: '{"version":1}',
            structuralPreview: 'HNB Debit <CUR> <AMT>',
            templateVersion: 1,
            templateGroupId: 'grp_post_newui',
            createdAt: now,
            updatedAt: now,
          ),
        ),
        isTrue,
      );
    });

    test('migrates sms-parser v3 to v4 preserving SMS tables and populated provenance while creating and seeding category_entries without duplicate-index errors', () async {
      const int notifMs1 = 1765000000000;
      const int notifMs2 = 1765000001000;

      final NativeDatabase smsParserV3Executor = NativeDatabase.memory(
        setup: (database) {
          database.execute('PRAGMA user_version = 3;');
          database.execute('''
              CREATE TABLE account_entries (
                id TEXT NOT NULL PRIMARY KEY,
                name TEXT NOT NULL,
                subtitle TEXT,
                color INTEGER NOT NULL,
                balance REAL NOT NULL,
                balance_minor INTEGER NOT NULL DEFAULT 0,
                currency TEXT NOT NULL,
                type TEXT NOT NULL,
                transaction_count INTEGER NOT NULL DEFAULT 0,
                is_primary INTEGER NOT NULL DEFAULT 0,
                created_at INTEGER NOT NULL
              );
            ''');
          database.execute('''
              CREATE TABLE sms_sync_settings (
                id TEXT NOT NULL PRIMARY KEY,
                is_enabled INTEGER NOT NULL DEFAULT 0,
                sync_mode TEXT NOT NULL DEFAULT 'review',
                min_auto_sync_confidence REAL NOT NULL DEFAULT 0.85,
                boc_enabled INTEGER NOT NULL DEFAULT 1,
                show_post_record_alerts INTEGER NOT NULL DEFAULT 1,
                raw_sms_retention_days INTEGER NOT NULL DEFAULT 30,
                last_processed_at INTEGER,
                updated_at INTEGER NOT NULL
              );
            ''');
          database.execute('''
              CREATE TABLE sms_account_mappings (
                id TEXT NOT NULL PRIMARY KEY,
                bank_format TEXT NOT NULL,
                account_reference_normalized TEXT NOT NULL DEFAULT '',
                account_id TEXT NOT NULL REFERENCES account_entries(id) ON DELETE CASCADE,
                allow_auto_sync INTEGER NOT NULL DEFAULT 0,
                is_active INTEGER NOT NULL DEFAULT 1,
                created_at INTEGER NOT NULL,
                UNIQUE(bank_format, account_reference_normalized)
              );
            ''');
          database.execute('''
              CREATE TABLE pending_sms_transactions (
                id TEXT NOT NULL PRIMARY KEY,
                exact_fingerprint TEXT NOT NULL UNIQUE,
                notification_key TEXT NOT NULL,
                sender TEXT NOT NULL,
                bank_format TEXT NOT NULL,
                bank_name TEXT NOT NULL,
                transaction_type TEXT NOT NULL,
                amount_minor INTEGER NOT NULL,
                currency TEXT NOT NULL,
                account_reference TEXT,
                available_balance_minor INTEGER,
                description TEXT NOT NULL,
                occurred_at INTEGER NOT NULL,
                raw_sms TEXT,
                confidence REAL NOT NULL,
                validation_errors_json TEXT NOT NULL,
                validation_warnings_json TEXT NOT NULL,
                matched_account_id TEXT REFERENCES account_entries(id) ON DELETE SET NULL,
                match_confidence TEXT NOT NULL,
                is_possible_duplicate INTEGER NOT NULL DEFAULT 0,
                possible_duplicate_of_id TEXT,
                status TEXT NOT NULL DEFAULT 'pending',
                parsing_source TEXT,
                template_id TEXT,
                template_version INTEGER,
                notification_received_at INTEGER,
                created_at INTEGER NOT NULL,
                resolved_at INTEGER
              );
            ''');
          database.execute('''
              CREATE TABLE transaction_entries (
                id TEXT NOT NULL PRIMARY KEY,
                account_id TEXT NOT NULL REFERENCES account_entries(id) ON DELETE RESTRICT,
                transaction_type TEXT NOT NULL,
                amount_minor INTEGER NOT NULL,
                currency TEXT NOT NULL,
                bank_name TEXT NOT NULL,
                account_reference TEXT,
                available_balance_minor INTEGER,
                description TEXT NOT NULL,
                category TEXT NOT NULL DEFAULT 'bills',
                occurred_at INTEGER NOT NULL,
                source TEXT NOT NULL,
                pending_sms_id TEXT UNIQUE REFERENCES pending_sms_transactions(id) ON DELETE SET NULL,
                sms_dedup_key TEXT UNIQUE,
                parsing_source TEXT,
                template_id TEXT,
                template_version INTEGER,
                notification_received_at INTEGER,
                created_at INTEGER NOT NULL,
                updated_at INTEGER NOT NULL
              );
            ''');
          database.execute('''
              CREATE INDEX idx_txn_account_occurred
              ON transaction_entries (account_id, occurred_at);
            ''');
          database.execute('''
              CREATE TABLE learned_sms_templates (
                id TEXT NOT NULL PRIMARY KEY,
                template_fingerprint TEXT NOT NULL UNIQUE,
                bank_format TEXT NOT NULL,
                extraction_spec_json TEXT NOT NULL,
                structural_preview TEXT NOT NULL,
                template_version INTEGER NOT NULL DEFAULT 1,
                template_group_id TEXT NOT NULL,
                superseded_template_id TEXT,
                lifecycle_status TEXT NOT NULL DEFAULT 'candidate',
                source TEXT NOT NULL DEFAULT 'learned_template',
                success_count INTEGER NOT NULL DEFAULT 0,
                failure_count INTEGER NOT NULL DEFAULT 0,
                consecutive_failure_count INTEGER NOT NULL DEFAULT 0,
                created_at INTEGER NOT NULL,
                updated_at INTEGER NOT NULL,
                approved_at INTEGER,
                suspended_at INTEGER,
                retired_at INTEGER,
                UNIQUE(template_group_id, template_version)
              );
            ''');
          database.execute('''
              CREATE INDEX idx_learned_templates_bank_status
              ON learned_sms_templates (bank_format, lifecycle_status);
            ''');
          database.execute('''
              CREATE INDEX idx_learned_templates_group_version
              ON learned_sms_templates (template_group_id, template_version);
            ''');
          database.execute('''
              CREATE TABLE deferred_sms_interpretations (
                id TEXT NOT NULL PRIMARY KEY,
                idempotency_fingerprint TEXT NOT NULL UNIQUE,
                original_sender TEXT NOT NULL,
                normalized_sender TEXT NOT NULL,
                original_body TEXT,
                normalized_body TEXT NOT NULL,
                notification_received_at INTEGER NOT NULL,
                bank_format TEXT,
                sender_trust_status TEXT NOT NULL,
                processing_status TEXT NOT NULL DEFAULT 'deferred',
                deferral_reason TEXT NOT NULL,
                retry_count INTEGER NOT NULL DEFAULT 0,
                last_attempted_at INTEGER,
                next_retry_at INTEGER,
                processing_token TEXT,
                processing_started_at INTEGER,
                last_error TEXT,
                created_at INTEGER NOT NULL,
                updated_at INTEGER NOT NULL,
                resolved_at INTEGER,
                expires_at INTEGER NOT NULL
              );
            ''');
          database.execute('''
              CREATE INDEX idx_deferred_sms_status_retry
              ON deferred_sms_interpretations (processing_status, next_retry_at);
            ''');
          database.execute('''
              CREATE INDEX idx_deferred_sms_expiry
              ON deferred_sms_interpretations (expires_at, processing_status);
            ''');

          database.execute('''
              INSERT INTO account_entries
              VALUES ('acc_sms_v3', 'Bank of Ceylon', 'Savings •••• 0906', 1, 500.0, 50000, 'lkr', 'bank', 1, 1, 3000);
            ''');
          database.execute('''
              INSERT INTO sms_sync_settings
              VALUES ('${SmsSyncSettings.defaultId}', 1, 'auto_sync', 0.85, 1, 1, 30, 3500, 3500);
            ''');
          database.execute('''
              INSERT INTO sms_account_mappings
              VALUES ('map_sms_v3', 'bankOfCeylon', 'XXXXXXXXXX906', 'acc_sms_v3', 1, 1, 3000);
            ''');
          database.execute('''
              INSERT INTO learned_sms_templates
              VALUES ('tpl_sms_v3', 'fp_tpl_sms_v3', 'bankOfCeylon', '{"version":2}', 'BOC QR <AMT>',
                      2, 'grp_sms_v3', NULL, 'active', 'learned_template', 5, 0, 0, 3000, 3100, 3100, NULL, NULL);
            ''');
          database.execute('''
              INSERT INTO deferred_sms_interpretations
              VALUES ('def_sms_v3', 'fp_def_sms_v3', 'BOC', 'BOC', 'BOC Notice LKR 400.00', 'BOC Notice LKR 400.00',
                      $notifMs1, 'bankOfCeylon', 'verified', 'deferred', 'llm_network_offline', 1, 3100, 3600,
                      NULL, NULL, 'offline', 3000, 3100, NULL, 9999999999999);
            ''');
          database.execute('''
              INSERT INTO pending_sms_transactions
              VALUES ('psms_sms_v3', 'fp_psms_sms_v3', 'nk_sms_v3', 'BOC', 'bankOfCeylon', 'Bank of Ceylon (BOC)',
                      'debit', 3200, 'LKR', 'XXXXXXXXXX906', 46800, 'Learned Pending', 3200, 'raw', 0.93,
                      '[]', '[]', 'acc_sms_v3', 'exact_mapping', 0, NULL, 'pending',
                      '${SmsParsingSource.learnedTemplate.dbValue}', 'tpl_sms_v3', 2, $notifMs1, 3200, NULL);
            ''');
          database.execute('''
              INSERT INTO transaction_entries
              VALUES ('tx_sms_v3', 'acc_sms_v3', 'debit', 1800, 'LKR', 'Bank of Ceylon (BOC)',
                      'XXXXXXXXXX906', 48200, 'Cloud LLM Tx', 'dining', 3300, 'sms_review', NULL, NULL,
                      '${SmsParsingSource.cloudLlm.dbValue}', 'llm:deepseek-v4.1-flash', 1, $notifMs2, 3300, 3300);
            ''');
        },
      );

      final AppDatabase db = AppDatabase(smsParserV3Executor, true);
      addTearDown(db.close);

      await _expectV6SchemaMetadata(db);

      final DriftAccountRepository accountRepo = DriftAccountRepository(
        database: db,
      );
      final List<Account> accounts = await accountRepo.getAccounts();
      expect(accounts, hasLength(1));
      expect(accounts.single.id, 'acc_sms_v3');
      expect(accounts.single.balanceMinor, 50000);

      final DriftSmsSyncSettingsRepository settingsRepo =
          DriftSmsSyncSettingsRepository(database: db);
      final SmsSyncSettings settings = await settingsRepo.getSettings();
      expect(settings.isEnabled, isTrue);
      expect(settings.syncMode, SmsSyncMode.autoSync);

      final DriftSmsAccountMappingRepository mappingRepo =
          DriftSmsAccountMappingRepository(database: db);
      final List<SmsAccountMapping> mappings = await mappingRepo.getMappings();
      expect(mappings, hasLength(1));
      expect(mappings.single.id, 'map_sms_v3');

      final DriftLearnedSmsTemplateRepository templateRepo =
          DriftLearnedSmsTemplateRepository(database: db);
      final LearnedSmsTemplate? preservedTemplate = await templateRepo.getById(
        'tpl_sms_v3',
      );
      expect(preservedTemplate, isNotNull);
      expect(preservedTemplate!.templateVersion, 2);
      expect(preservedTemplate.successCount, 5);
      expect(
        preservedTemplate.lifecycleStatus,
        LearnedTemplateLifecycleStatus.active,
      );

      final DriftPendingSmsRepository pendingRepo = DriftPendingSmsRepository(
        database: db,
      );
      final PendingSmsTransaction? preservedPending = await pendingRepo.getById(
        'psms_sms_v3',
      );
      expect(preservedPending, isNotNull);
      expect(preservedPending!.parsingSource, SmsParsingSource.learnedTemplate);
      expect(preservedPending.templateId, 'tpl_sms_v3');
      expect(preservedPending.templateVersion, 2);
      expect(
        preservedPending.notificationReceivedAt,
        DateTime.fromMillisecondsSinceEpoch(notifMs1),
      );

      final DriftTransactionRepository txRepo = DriftTransactionRepository(
        database: db,
      );
      final TransactionRecord? preservedTx = await txRepo.getById('tx_sms_v3');
      expect(preservedTx, isNotNull);
      expect(preservedTx!.parsingSource, SmsParsingSource.cloudLlm);
      expect(preservedTx.templateId, 'llm:deepseek-v4.1-flash');
      expect(preservedTx.templateVersion, 1);
      expect(
        preservedTx.notificationReceivedAt,
        DateTime.fromMillisecondsSinceEpoch(notifMs2),
      );

      final DriftCategoryRepository categoryRepo = DriftCategoryRepository(
        database: db,
      );
      final List<CategoryItem> seededCategories = await categoryRepo
          .getCategories();
      expect(seededCategories, hasLength(defaultSeedCategories.length));
      expect(
        seededCategories.map((CategoryItem c) => c.id).toSet(),
        equals(defaultSeedCategories.map((CategoryItem c) => c.id).toSet()),
      );
    });

    test('migrates v4 database to v5 preserving linked mappings and allowing unlinked bank mappings', () async {
      final NativeDatabase v4Db = NativeDatabase.memory(
        setup: (database) {
          database.execute('PRAGMA user_version = 4;');
          database.execute('''
              CREATE TABLE account_entries (
                id TEXT NOT NULL PRIMARY KEY,
                name TEXT NOT NULL,
                subtitle TEXT,
                color INTEGER NOT NULL,
                balance REAL NOT NULL,
                balance_minor INTEGER NOT NULL DEFAULT 0,
                currency TEXT NOT NULL,
                type TEXT NOT NULL,
                transaction_count INTEGER NOT NULL DEFAULT 0,
                is_primary INTEGER NOT NULL DEFAULT 0,
                created_at INTEGER NOT NULL
              );
            ''');
          database.execute('''
              CREATE TABLE sms_sync_settings (
                id TEXT NOT NULL PRIMARY KEY,
                is_enabled INTEGER NOT NULL DEFAULT 0,
                sync_mode TEXT NOT NULL DEFAULT 'review',
                min_auto_sync_confidence REAL NOT NULL DEFAULT 0.85,
                boc_enabled INTEGER NOT NULL DEFAULT 1,
                show_post_record_alerts INTEGER NOT NULL DEFAULT 1,
                raw_sms_retention_days INTEGER NOT NULL DEFAULT 7,
                last_processed_at INTEGER,
                updated_at INTEGER NOT NULL
              );
            ''');
          database.execute('''
              CREATE TABLE sms_account_mappings (
                id TEXT NOT NULL PRIMARY KEY,
                bank_format TEXT NOT NULL,
                account_reference_normalized TEXT NOT NULL DEFAULT '',
                account_id TEXT NOT NULL REFERENCES account_entries(id) ON DELETE CASCADE,
                allow_auto_sync INTEGER NOT NULL DEFAULT 0,
                is_active INTEGER NOT NULL DEFAULT 1,
                created_at INTEGER NOT NULL,
                UNIQUE(bank_format, account_reference_normalized)
              );
            ''');
          database.execute('''
              CREATE TABLE pending_sms_transactions (
                id TEXT NOT NULL PRIMARY KEY,
                exact_fingerprint TEXT NOT NULL UNIQUE,
                notification_key TEXT NOT NULL,
                sender TEXT NOT NULL,
                bank_format TEXT NOT NULL,
                bank_name TEXT NOT NULL,
                transaction_type TEXT NOT NULL,
                amount_minor INTEGER NOT NULL,
                currency TEXT NOT NULL,
                account_reference TEXT,
                available_balance_minor INTEGER,
                description TEXT NOT NULL,
                occurred_at INTEGER NOT NULL,
                raw_sms TEXT,
                confidence REAL NOT NULL,
                validation_errors_json TEXT NOT NULL,
                validation_warnings_json TEXT NOT NULL,
                matched_account_id TEXT REFERENCES account_entries(id) ON DELETE SET NULL,
                match_confidence TEXT NOT NULL,
                is_possible_duplicate INTEGER NOT NULL DEFAULT 0,
                possible_duplicate_of_id TEXT,
                status TEXT NOT NULL DEFAULT 'pending',
                parsing_source TEXT,
                template_id TEXT,
                template_version INTEGER,
                notification_received_at INTEGER,
                created_at INTEGER NOT NULL,
                resolved_at INTEGER
              );
            ''');
          database.execute('''
              CREATE TABLE transaction_entries (
                id TEXT NOT NULL PRIMARY KEY,
                account_id TEXT NOT NULL REFERENCES account_entries(id) ON DELETE RESTRICT,
                transaction_type TEXT NOT NULL,
                amount_minor INTEGER NOT NULL,
                currency TEXT NOT NULL,
                bank_name TEXT NOT NULL,
                account_reference TEXT,
                available_balance_minor INTEGER,
                description TEXT NOT NULL,
                category TEXT NOT NULL DEFAULT 'bills',
                occurred_at INTEGER NOT NULL,
                source TEXT NOT NULL,
                pending_sms_id TEXT UNIQUE REFERENCES pending_sms_transactions(id) ON DELETE SET NULL,
                sms_dedup_key TEXT UNIQUE,
                parsing_source TEXT,
                template_id TEXT,
                template_version INTEGER,
                notification_received_at INTEGER,
                created_at INTEGER NOT NULL,
                updated_at INTEGER NOT NULL
              );
            ''');
          database.execute(
            'CREATE INDEX idx_txn_account_occurred ON transaction_entries(account_id, occurred_at);',
          );
          database.execute('''
              CREATE TABLE category_entries (
                id TEXT NOT NULL PRIMARY KEY,
                name TEXT NOT NULL,
                subtitle TEXT NOT NULL DEFAULT '',
                icon_name TEXT NOT NULL,
                color_hex TEXT NOT NULL,
                badge_background_hex TEXT,
                icon_color_hex TEXT,
                type TEXT NOT NULL,
                sort_order INTEGER NOT NULL DEFAULT 0
              );
            ''');
          database.execute('''
              CREATE TABLE learned_sms_templates (
                id TEXT NOT NULL PRIMARY KEY,
                template_fingerprint TEXT NOT NULL UNIQUE,
                bank_format TEXT NOT NULL,
                extraction_spec_json TEXT NOT NULL,
                structural_preview TEXT NOT NULL,
                template_version INTEGER NOT NULL DEFAULT 1,
                template_group_id TEXT NOT NULL,
                superseded_template_id TEXT,
                lifecycle_status TEXT NOT NULL DEFAULT 'candidate',
                source TEXT NOT NULL DEFAULT 'learned_template',
                success_count INTEGER NOT NULL DEFAULT 0,
                failure_count INTEGER NOT NULL DEFAULT 0,
                consecutive_failure_count INTEGER NOT NULL DEFAULT 0,
                created_at INTEGER NOT NULL,
                updated_at INTEGER NOT NULL,
                approved_at INTEGER,
                suspended_at INTEGER,
                retired_at INTEGER,
                UNIQUE(template_group_id, template_version)
              );
            ''');
          database.execute(
            'CREATE INDEX idx_learned_templates_bank_status ON learned_sms_templates(bank_format, lifecycle_status);',
          );
          database.execute(
            'CREATE INDEX idx_learned_templates_group_version ON learned_sms_templates(template_group_id, template_version);',
          );
          database.execute('''
              CREATE TABLE deferred_sms_interpretations (
                id TEXT NOT NULL PRIMARY KEY,
                idempotency_fingerprint TEXT NOT NULL UNIQUE,
                original_sender TEXT NOT NULL,
                normalized_sender TEXT NOT NULL,
                original_body TEXT,
                normalized_body TEXT NOT NULL,
                notification_received_at INTEGER NOT NULL,
                bank_format TEXT,
                sender_trust_status TEXT NOT NULL,
                processing_status TEXT NOT NULL DEFAULT 'deferred',
                deferral_reason TEXT NOT NULL,
                retry_count INTEGER NOT NULL DEFAULT 0,
                last_attempted_at INTEGER,
                next_retry_at INTEGER,
                processing_token TEXT,
                processing_started_at INTEGER,
                last_error TEXT,
                created_at INTEGER NOT NULL,
                updated_at INTEGER NOT NULL,
                resolved_at INTEGER,
                expires_at INTEGER NOT NULL
              );
            ''');
          database.execute(
            'CREATE INDEX idx_deferred_sms_status_retry ON deferred_sms_interpretations(processing_status, next_retry_at);',
          );
          database.execute(
            'CREATE INDEX idx_deferred_sms_expiry ON deferred_sms_interpretations(expires_at, processing_status);',
          );
          database.execute('''
              INSERT INTO account_entries (id, name, subtitle, color, balance, balance_minor, currency, type, transaction_count, is_primary, created_at)
              VALUES ('acc_v4', 'Commercial Bank', 'Savings •••• 4821', 1, 500.0, 50000, 'lkr', 'bank', 0, 1, 1000);
            ''');
          database.execute('''
              INSERT INTO sms_account_mappings (id, bank_format, account_reference_normalized, account_id, allow_auto_sync, is_active, created_at)
              VALUES ('map_v4', 'commercialBankOfCeylon', '****4821', 'acc_v4', 1, 1, 1000);
            ''');
        },
      );
      final AppDatabase db = AppDatabase(v4Db, false);
      addTearDown(db.close);

      await _expectV6SchemaMetadata(db);

      final DriftSmsAccountMappingRepository mappingRepo =
          DriftSmsAccountMappingRepository(database: db);
      final List<SmsAccountMapping> existing = await mappingRepo.getMappings();
      expect(existing, hasLength(1));
      expect(existing.single.id, 'map_v4');
      expect(existing.single.accountId, 'acc_v4');
      expect(existing.single.targetAccountType, isNull);

      await mappingRepo.upsertMapping(
        SmsAccountMapping(
          id: 'map_v5_unlinked',
          bankFormat: 'hattonNationalBank',
          targetAccountType: 'current',
          allowAutoSync: false,
          createdAt: DateTime(2026, 12, 21, 18, 0),
        ),
      );
      final List<SmsAccountMapping> afterAdd = await mappingRepo.getMappings();
      expect(afterAdd, hasLength(2));
      expect(afterAdd.last.bankFormat, 'hattonNationalBank');
      expect(afterAdd.last.accountId, isNull);
      expect(afterAdd.last.targetAccountType, 'current');
    });

    test('migrates v5 database to v6 dropping deferred_sms_interpretations safely while preserving existing accounts, mappings, and transactions', () async {
      final NativeDatabase v5Db = NativeDatabase.memory(
        setup: (database) {
          database.execute('PRAGMA user_version = 5;');
          database.execute('''
              CREATE TABLE account_entries (
                id TEXT NOT NULL PRIMARY KEY,
                name TEXT NOT NULL,
                subtitle TEXT,
                color INTEGER NOT NULL,
                balance REAL NOT NULL,
                balance_minor INTEGER NOT NULL DEFAULT 0,
                currency TEXT NOT NULL,
                type TEXT NOT NULL,
                transaction_count INTEGER NOT NULL DEFAULT 0,
                is_primary INTEGER NOT NULL DEFAULT 0,
                created_at INTEGER NOT NULL
              );
            ''');
          database.execute('''
              CREATE TABLE sms_sync_settings (
                id TEXT NOT NULL PRIMARY KEY,
                is_enabled INTEGER NOT NULL DEFAULT 0,
                sync_mode TEXT NOT NULL DEFAULT 'review',
                min_auto_sync_confidence REAL NOT NULL DEFAULT 0.85,
                boc_enabled INTEGER NOT NULL DEFAULT 1,
                show_post_record_alerts INTEGER NOT NULL DEFAULT 1,
                raw_sms_retention_days INTEGER NOT NULL DEFAULT 7,
                last_processed_at INTEGER,
                updated_at INTEGER NOT NULL
              );
            ''');
          database.execute('''
              CREATE TABLE sms_account_mappings (
                id TEXT NOT NULL PRIMARY KEY,
                bank_format TEXT NOT NULL,
                account_reference_normalized TEXT NOT NULL DEFAULT '',
                account_id TEXT NULL REFERENCES account_entries(id) ON DELETE CASCADE,
                target_account_type TEXT NULL,
                allow_auto_sync INTEGER NOT NULL DEFAULT 0,
                is_active INTEGER NOT NULL DEFAULT 1,
                created_at INTEGER NOT NULL,
                UNIQUE(bank_format, account_reference_normalized)
              );
            ''');
          database.execute('''
              CREATE TABLE pending_sms_transactions (
                id TEXT NOT NULL PRIMARY KEY,
                exact_fingerprint TEXT NOT NULL UNIQUE,
                notification_key TEXT NOT NULL,
                sender TEXT NOT NULL,
                bank_format TEXT NOT NULL,
                bank_name TEXT NOT NULL,
                transaction_type TEXT NOT NULL,
                amount_minor INTEGER NOT NULL,
                currency TEXT NOT NULL,
                account_reference TEXT,
                available_balance_minor INTEGER,
                description TEXT NOT NULL,
                occurred_at INTEGER NOT NULL,
                raw_sms TEXT,
                confidence REAL NOT NULL,
                validation_errors_json TEXT NOT NULL,
                validation_warnings_json TEXT NOT NULL,
                matched_account_id TEXT REFERENCES account_entries(id) ON DELETE SET NULL,
                match_confidence TEXT NOT NULL,
                is_possible_duplicate INTEGER NOT NULL DEFAULT 0,
                possible_duplicate_of_id TEXT,
                status TEXT NOT NULL DEFAULT 'pending',
                parsing_source TEXT,
                template_id TEXT,
                template_version INTEGER,
                notification_received_at INTEGER,
                created_at INTEGER NOT NULL,
                resolved_at INTEGER
              );
            ''');
          database.execute('''
              CREATE TABLE transaction_entries (
                id TEXT NOT NULL PRIMARY KEY,
                account_id TEXT NOT NULL REFERENCES account_entries(id) ON DELETE RESTRICT,
                transaction_type TEXT NOT NULL,
                amount_minor INTEGER NOT NULL,
                currency TEXT NOT NULL,
                bank_name TEXT NOT NULL,
                account_reference TEXT,
                available_balance_minor INTEGER,
                description TEXT NOT NULL,
                category TEXT NOT NULL DEFAULT 'bills',
                occurred_at INTEGER NOT NULL,
                source TEXT NOT NULL,
                pending_sms_id TEXT UNIQUE REFERENCES pending_sms_transactions(id) ON DELETE SET NULL,
                sms_dedup_key TEXT UNIQUE,
                parsing_source TEXT,
                template_id TEXT,
                template_version INTEGER,
                notification_received_at INTEGER,
                created_at INTEGER NOT NULL,
                updated_at INTEGER NOT NULL
              );
            ''');
          database.execute(
            'CREATE INDEX idx_txn_account_occurred ON transaction_entries(account_id, occurred_at);',
          );
          database.execute('''
              CREATE TABLE category_entries (
                id TEXT NOT NULL PRIMARY KEY,
                name TEXT NOT NULL,
                subtitle TEXT NOT NULL DEFAULT '',
                icon_name TEXT NOT NULL,
                color_hex TEXT NOT NULL,
                badge_background_hex TEXT,
                icon_color_hex TEXT,
                type TEXT NOT NULL,
                sort_order INTEGER NOT NULL DEFAULT 0
              );
            ''');
          database.execute('''
              CREATE TABLE learned_sms_templates (
                id TEXT NOT NULL PRIMARY KEY,
                template_fingerprint TEXT NOT NULL UNIQUE,
                bank_format TEXT NOT NULL,
                extraction_spec_json TEXT NOT NULL,
                structural_preview TEXT NOT NULL,
                template_version INTEGER NOT NULL DEFAULT 1,
                template_group_id TEXT NOT NULL,
                superseded_template_id TEXT,
                lifecycle_status TEXT NOT NULL DEFAULT 'candidate',
                source TEXT NOT NULL DEFAULT 'learned_template',
                success_count INTEGER NOT NULL DEFAULT 0,
                failure_count INTEGER NOT NULL DEFAULT 0,
                consecutive_failure_count INTEGER NOT NULL DEFAULT 0,
                created_at INTEGER NOT NULL,
                updated_at INTEGER NOT NULL,
                approved_at INTEGER,
                suspended_at INTEGER,
                retired_at INTEGER,
                UNIQUE(template_group_id, template_version)
              );
            ''');
          database.execute(
            'CREATE INDEX idx_learned_templates_bank_status ON learned_sms_templates(bank_format, lifecycle_status);',
          );
          database.execute(
            'CREATE INDEX idx_learned_templates_group_version ON learned_sms_templates(template_group_id, template_version);',
          );
          database.execute('''
              CREATE TABLE deferred_sms_interpretations (
                id TEXT NOT NULL PRIMARY KEY,
                idempotency_fingerprint TEXT NOT NULL UNIQUE,
                original_sender TEXT NOT NULL,
                normalized_sender TEXT NOT NULL,
                original_body TEXT,
                normalized_body TEXT NOT NULL,
                notification_received_at INTEGER NOT NULL,
                bank_format TEXT,
                sender_trust_status TEXT NOT NULL,
                processing_status TEXT NOT NULL DEFAULT 'deferred',
                deferral_reason TEXT NOT NULL,
                retry_count INTEGER NOT NULL DEFAULT 0,
                last_attempted_at INTEGER,
                next_retry_at INTEGER,
                processing_token TEXT,
                processing_started_at INTEGER,
                last_error TEXT,
                created_at INTEGER NOT NULL,
                updated_at INTEGER NOT NULL,
                resolved_at INTEGER,
                expires_at INTEGER NOT NULL
              );
            ''');
          database.execute(
            'CREATE INDEX idx_deferred_sms_status_retry ON deferred_sms_interpretations(processing_status, next_retry_at);',
          );
          database.execute(
            'CREATE INDEX idx_deferred_sms_expiry ON deferred_sms_interpretations(expires_at, processing_status);',
          );
          database.execute('''
              INSERT INTO account_entries (id, name, subtitle, color, balance, balance_minor, currency, type, transaction_count, is_primary, created_at)
              VALUES ('acc_v5', 'Sampath Bank', 'Savings •••• 1001', 1, 1000.0, 100000, 'lkr', 'bank', 1, 1, 1000);
            ''');
          database.execute('''
              INSERT INTO sms_account_mappings (id, bank_format, account_reference_normalized, account_id, target_account_type, allow_auto_sync, is_active, created_at)
              VALUES ('map_v5', 'sampathBank', '', NULL, 'savings', 1, 1, 1000);
            ''');
          database.execute('''
              INSERT INTO transaction_entries
              VALUES ('tx_v5', 'acc_v5', 'debit', 2500, 'LKR', 'Sampath Bank', NULL, NULL, 'Groceries', 'groceries', 2000, 'sms_review', NULL, NULL, 'deterministic', NULL, NULL, 2000, 2000, 2000);
            ''');
        },
      );
      final AppDatabase db = AppDatabase(v5Db, false);
      addTearDown(db.close);

      await _expectV6SchemaMetadata(db);

      final DriftAccountRepository accountRepo = DriftAccountRepository(
        database: db,
      );
      expect((await accountRepo.getAccounts()).single.id, 'acc_v5');

      final DriftSmsAccountMappingRepository mappingRepo =
          DriftSmsAccountMappingRepository(database: db);
      final SmsAccountMapping preservedMapping =
          (await mappingRepo.getMappings()).single;
      expect(preservedMapping.id, 'map_v5');
      expect(preservedMapping.targetAccountType, 'savings');

      final DriftTransactionRepository txRepo = DriftTransactionRepository(
        database: db,
      );
      expect((await txRepo.getTransactions()).single.id, 'tx_v5');
    });
  });
}
