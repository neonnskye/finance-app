import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:finance_app/data/database/app_database.dart';
import 'package:finance_app/data/repositories/account_repository.dart';
import 'package:finance_app/data/repositories/pending_sms_repository.dart';
import 'package:finance_app/data/repositories/sms_account_mapping_repository.dart';
import 'package:finance_app/data/repositories/sms_sync_settings_repository.dart';
import 'package:finance_app/data/repositories/transaction_repository.dart';
import 'package:finance_app/domain/models/account.dart';
import 'package:finance_app/domain/models/currency.dart';
import 'package:finance_app/domain/models/dashboard_transaction.dart';
import 'package:finance_app/domain/models/pending_sms_transaction.dart';
import 'package:finance_app/domain/models/sms_account_mapping.dart';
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
}
