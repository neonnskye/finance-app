import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:finance_app/data/database/app_database.dart';
import 'package:finance_app/data/repositories/account_repository.dart';
import 'package:finance_app/data/repositories/deferred_sms_repository.dart';
import 'package:finance_app/data/repositories/learned_sms_template_repository.dart';
import 'package:finance_app/data/repositories/pending_sms_repository.dart';
import 'package:finance_app/data/repositories/sms_account_mapping_repository.dart';
import 'package:finance_app/data/repositories/sms_sync_settings_repository.dart';
import 'package:finance_app/data/repositories/transaction_repository.dart';
import 'package:finance_app/domain/models/account.dart';
import 'package:finance_app/domain/models/currency.dart';
import 'package:finance_app/domain/models/dashboard_transaction.dart';
import 'package:finance_app/domain/models/deferred_sms_interpretation.dart';
import 'package:finance_app/domain/models/learned_sms_template.dart';
import 'package:finance_app/domain/models/pending_sms_transaction.dart';
import 'package:finance_app/domain/models/sms_account_mapping.dart';
import 'package:finance_app/domain/models/sms_parsing_provenance.dart';
import 'package:finance_app/domain/models/sms_sync_settings.dart';
import 'package:finance_app/domain/models/transaction_record.dart';
import 'package:finance_app/ui/core/formatters/money_formatter.dart';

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

  group('AppDatabase schema v1 to v2 migration', () {
    test(
      'preserves existing v1 accounts and backfills balance_minor',
      () async {
        final NativeDatabase v1Executor = NativeDatabase.memory(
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

        final AppDatabase database = AppDatabase(v1Executor, false);
        addTearDown(database.close);

        final DriftAccountRepository accountRepo = DriftAccountRepository(
          database: database,
        );
        final List<Account> accounts = await accountRepo.getAccounts();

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
      },
    );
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

  group(
    'Phase B2 schema v3 migration, provenance, templates, and deferral',
    () {
      test('migrates schema v2 to v3 preserving existing records and creates new v3 tables and provenance columns', () async {
        final NativeDatabase v2Executor = NativeDatabase.memory(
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

        final AppDatabase db = AppDatabase(v2Executor, false);
        addTearDown(db.close);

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
        final SmsSyncSettings migratedSettings = await settingsRepo
            .getSettings();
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
        final PendingSmsTransaction? migratedPending = await pendingRepo
            .getById('psms_v2');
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

        // 6. DeferredSmsInterpretations insertion, unique fingerprint, lock/retry/resolve/cleanup transitions.
        final DriftDeferredSmsRepository deferredRepo =
            DriftDeferredSmsRepository(database: db);
        final DeferredSmsInterpretation deferred = DeferredSmsInterpretation(
          id: 'def_v3_1',
          idempotencyFingerprint: 'fp_def_v3_1',
          originalSender: 'HNB',
          normalizedSender: 'HNB',
          originalBody: 'HNB Purchase LKR 500.00',
          normalizedBody: 'HNB Purchase LKR 500.00',
          notificationReceivedAt: now,
          senderTrustStatus: 'unknown',
          deferralReason: 'unconfigured_or_unknown_sender',
          createdAt: now,
          updatedAt: now,
          expiresAt: now.add(const Duration(days: 30)),
        );
        expect(await deferredRepo.enqueueIfAbsent(deferred), isTrue);
        // Duplicate fingerprint with new ID is rejected idempotently.
        expect(
          await deferredRepo.enqueueIfAbsent(
            deferred.copyWith(id: 'def_v3_1_dup'),
          ),
          isFalse,
        );

        final List<DeferredSmsInterpretation> claimedA = await deferredRepo
            .claimEligibleBatch(processingToken: 'tok_a', now: now);
        expect(claimedA, hasLength(1));
        expect(
          claimedA.single.processingStatus,
          DeferredSmsProcessingStatus.processing,
        );
        // Simultaneous second worker cannot claim already-locked record.
        expect(
          await deferredRepo.claimEligibleBatch(
            processingToken: 'tok_b',
            now: now,
          ),
          isEmpty,
        );

        final DateTime retryAt = now.add(const Duration(minutes: 5));
        expect(
          await deferredRepo.markDeferredForRetry(
            id: deferred.id,
            processingToken: 'tok_a',
            nextRetryAt: retryAt,
            updatedAt: now.add(const Duration(seconds: 10)),
            error: 'still_unconfigured',
          ),
          isTrue,
        );
        expect(
          (await deferredRepo.getById(deferred.id))!.processingStatus,
          DeferredSmsProcessingStatus.deferred,
        );
        expect(
          await deferredRepo.claimEligibleBatch(
            processingToken: 'tok_c',
            now: now.add(const Duration(minutes: 1)),
          ),
          isEmpty,
        );

        final List<DeferredSmsInterpretation> reclaimed = await deferredRepo
            .claimEligibleBatch(processingToken: 'tok_c', now: retryAt);
        expect(reclaimed, hasLength(1));
        expect(
          await deferredRepo.markResolved(
            id: deferred.id,
            processingToken: 'tok_c',
            resolvedAt: retryAt.add(const Duration(seconds: 5)),
          ),
          isTrue,
        );
        final DeferredSmsInterpretation resolvedDeferred = (await deferredRepo
            .getById(deferred.id))!;
        expect(
          resolvedDeferred.processingStatus,
          DeferredSmsProcessingStatus.resolved,
        );
        expect(resolvedDeferred.originalBody, isNull);

        // 7. New provenance columns round-trip in both PendingSmsTransactions and TransactionEntries.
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
    },
  );
}
