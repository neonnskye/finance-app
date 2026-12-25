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
import 'package:finance_app/domain/models/pending_sms_transaction.dart';
import 'package:finance_app/domain/models/sms_account_mapping.dart';
import 'package:finance_app/domain/models/sms_sync_settings.dart';
import 'package:finance_app/domain/models/transaction_record.dart';
import 'package:finance_app/sms_parser/domain/models/incoming_sms_notification.dart';
import 'package:finance_app/sms_parser/domain/models/sms_bank_format.dart';
import 'package:finance_app/sms_parser/domain/services/bank_format_detector.dart';
import 'package:finance_app/sms_parser/domain/services/sms_duplicate_detector.dart';
import 'package:finance_app/sms_parser/domain/services/sms_notification_source.dart';
import 'package:finance_app/sms_parser/domain/services/sms_sync_processor.dart';
import 'package:finance_app/sms_parser/domain/services/sms_transaction_parser.dart';
import 'package:finance_app/sms_parser/domain/services/trusted_bank_sender_registry.dart';
import 'package:finance_app/ui/features/sms_sync/view_models/sms_sync_coordinator.dart';

void main() {
  final DateTime baseTime = DateTime(2026, 12, 22, 10, 0, 0);

  final TrustedBankSenderRegistry allSevenVerifiedRegistry =
      TrustedBankSenderRegistry.fromEntries(
        entries: const [
          TrustedSenderAliasEntry(
            bankFormat: SmsBankFormat.bankOfCeylon,
            alias: 'BOC',
            verificationStatus: SenderAliasVerificationStatus.verified,
            verificationEvidence: 'dup-test',
            verificationNote: 'Test verified alias for BOC.',
            allowedPackageNames: {'com.google.android.apps.messaging'},
          ),
          TrustedSenderAliasEntry(
            bankFormat: SmsBankFormat.commercialBankOfCeylon,
            alias: 'COMBANK',
            verificationStatus: SenderAliasVerificationStatus.verified,
            verificationEvidence: 'dup-test',
            verificationNote: 'Test verified alias for COMB.',
            allowedPackageNames: {'com.google.android.apps.messaging'},
          ),
          TrustedSenderAliasEntry(
            bankFormat: SmsBankFormat.hattonNationalBank,
            alias: 'HNB',
            verificationStatus: SenderAliasVerificationStatus.verified,
            verificationEvidence: 'dup-test',
            verificationNote: 'Test verified alias for HNB.',
            allowedPackageNames: {'com.google.android.apps.messaging'},
          ),
          TrustedSenderAliasEntry(
            bankFormat: SmsBankFormat.peoplesBank,
            alias: 'PeoplesBank',
            verificationStatus: SenderAliasVerificationStatus.verified,
            verificationEvidence: 'dup-test',
            verificationNote: 'Test verified alias for PB.',
            allowedPackageNames: {'com.google.android.apps.messaging'},
          ),
          TrustedSenderAliasEntry(
            bankFormat: SmsBankFormat.sampathBank,
            alias: 'SAMPATHTXN',
            verificationStatus: SenderAliasVerificationStatus.verified,
            verificationEvidence: 'dup-test',
            verificationNote: 'Test verified alias for Sampath.',
            allowedPackageNames: {'com.google.android.apps.messaging'},
          ),
          TrustedSenderAliasEntry(
            bankFormat: SmsBankFormat.panAsiaBank,
            alias: 'PABC ALERTS',
            verificationStatus: SenderAliasVerificationStatus.verified,
            verificationEvidence: 'dup-test',
            verificationNote: 'Test verified alias for PABC.',
            allowedPackageNames: {'com.google.android.apps.messaging'},
          ),
          TrustedSenderAliasEntry(
            bankFormat: SmsBankFormat.seylanBank,
            alias: 'SEYLANBANK',
            verificationStatus: SenderAliasVerificationStatus.verified,
            verificationEvidence: 'dup-test',
            verificationNote: 'Test verified alias for Seylan.',
            allowedPackageNames: {'com.google.android.apps.messaging'},
          ),
        ],
      );

  SmsTransactionParser createVerifiedParser() => SmsTransactionParser(
    isReleaseBuild: true,
    formatDetector: BankFormatDetector(
      senderRegistry: allSevenVerifiedRegistry,
    ),
  );

  Future<
    ({
      AppDatabase db,
      DriftAccountRepository accounts,
      DriftPendingSmsRepository pending,
      DriftTransactionRepository txRepo,
      DriftSmsSyncSettingsRepository settings,
      DriftSmsAccountMappingRepository mappings,
      FakeSmsNotificationSource source,
      SmsSyncProcessor processor,
    })
  >
  createDriftHarness({
    required List<Account> initialAccounts,
    required List<SmsAccountMapping> initialMappings,
    SmsSyncMode mode = SmsSyncMode.autoSync,
  }) async {
    final AppDatabase db = AppDatabase(NativeDatabase.memory(), false);
    final DriftAccountRepository accounts = DriftAccountRepository(
      database: db,
    );
    final DriftPendingSmsRepository pending = DriftPendingSmsRepository(
      database: db,
    );
    final DriftTransactionRepository txRepo = DriftTransactionRepository(
      database: db,
    );
    final DriftSmsSyncSettingsRepository settings =
        DriftSmsSyncSettingsRepository(database: db);
    final DriftSmsAccountMappingRepository mappings =
        DriftSmsAccountMappingRepository(database: db);

    for (final Account acc in initialAccounts) {
      await accounts.addAccount(acc);
    }
    for (final SmsAccountMapping mapping in initialMappings) {
      await mappings.upsertMapping(mapping);
    }
    await settings.saveSettings(
      SmsSyncSettings(
        isEnabled: true,
        syncMode: mode,
        bocEnabled: true,
        showPostRecordAlerts: false,
        updatedAt: baseTime,
      ),
    );

    final FakeSmsNotificationSource source = FakeSmsNotificationSource(
      deduplicateProcessedFingerprints: true,
      clock: () => baseTime,
    );
    final SmsSyncProcessor processor = SmsSyncProcessor(
      notificationSource: source,
      settingsRepository: settings,
      mappingRepository: mappings,
      pendingSmsRepository: pending,
      transactionRepository: txRepo,
      accountRepository: accounts,
      parser: createVerifiedParser(),
      clock: () => baseTime,
    );

    return (
      db: db,
      accounts: accounts,
      pending: pending,
      txRepo: txRepo,
      settings: settings,
      mappings: mappings,
      source: source,
      processor: processor,
    );
  }

  const Account bocAcc1 = Account(
    id: 'acc_boc_1',
    name: 'Bank of Ceylon',
    subtitle: 'Savings •••• 0906',
    color: Color(0xFFD97706),
    balanceMinor: 1000000,
    currency: Currency.lkr,
  );
  const Account bocAcc2 = Account(
    id: 'acc_boc_2',
    name: 'Bank of Ceylon',
    subtitle: 'Current •••• 1234',
    color: Color(0xFFD97706),
    balanceMinor: 500000,
    currency: Currency.lkr,
  );
  const Account combAcc = Account(
    id: 'acc_comb',
    name: 'Commercial Bank',
    subtitle: 'Savings •••• 3344',
    color: Color(0xFF2563EB),
    balanceMinor: 1000000,
    currency: Currency.lkr,
  );
  const Account hnbAcc = Account(
    id: 'acc_hnb',
    name: 'Hatton National Bank',
    subtitle: 'Savings •••• 9498',
    color: Color(0xFF0EA5E9),
    balanceMinor: 1000000,
    currency: Currency.lkr,
  );
  const Account pbAcc = Account(
    id: 'acc_pb',
    name: "People's Bank",
    subtitle: 'Savings •••• 0018',
    color: Color(0xFFE11D48),
    balanceMinor: 1000000,
    currency: Currency.lkr,
  );
  const Account sampathAcc = Account(
    id: 'acc_sampath',
    name: 'Sampath Bank',
    subtitle: 'Savings •••• 8122',
    color: Color(0xFFD97706),
    balanceMinor: 1000000,
    currency: Currency.lkr,
  );
  const Account pabcAcc = Account(
    id: 'acc_pabc',
    name: 'Pan Asia Bank',
    subtitle: 'Savings •••• 1000',
    color: Color(0xFF10B981),
    balanceMinor: 1000000,
    currency: Currency.lkr,
  );
  const Account seylanAcc = Account(
    id: 'acc_seylan',
    name: 'Seylan Bank',
    subtitle: 'Savings •••• 0120',
    color: Color(0xFF7C3AED),
    balanceMinor: 1000000,
    currency: Currency.lkr,
  );

  group('Task 1 — Comprehensive Transaction-Aware SMS Duplicate Detection', () {
    test('1 & 15. Same credit notification received twice updates balance exactly once', () async {
      final h = await createDriftHarness(
        initialAccounts: const [bocAcc1],
        initialMappings: [
          SmsAccountMapping(
            id: 'map_boc',
            bankFormat: SmsBankFormat.bankOfCeylon.name,
            accountId: bocAcc1.id,
            allowAutoSync: true,
            createdAt: baseTime,
          ),
        ],
      );
      addTearDown(() async {
        h.source.dispose();
        await h.db.close();
      });

      const String creditBody =
          'Online Transfer Credit Rs 5000.00 To A/C No XXXXXXXXXX906. '
          'Balance available Rs 15000.00 - Thank you for banking with BOC';

      // Delivery 1 -> auto-recorded.
      h.source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_cr_1',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body: creditBody,
          receivedAt: baseTime,
          exactFingerprint: 'fp_cr_1',
        ),
      );
      // Delivery 2 (different fingerprint, 20 minutes later, SAME resulting balance) -> flagged duplicate.
      h.source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_cr_2',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body: creditBody,
          receivedAt: baseTime.add(const Duration(minutes: 20)),
          exactFingerprint: 'fp_cr_2',
        ),
      );

      final SmsSyncCycleResult res = await h.processor.processPendingQueue(
        engineKind: SmsEngineKind.main,
        ownerToken: 'test_credit_dup',
      );
      expect(res.autoRecorded, 1);
      expect(res.duplicatesFlagged, 1);
      expect(await h.txRepo.getTransactions(), hasLength(1));
      expect(
        (await h.accounts.getAccountById(bocAcc1.id))!.balanceMinor,
        1000000 + 500000,
      );
    });

    test('2 & 15. Same debit notification received twice updates balance exactly once', () async {
      final h = await createDriftHarness(
        initialAccounts: const [bocAcc1],
        initialMappings: [
          SmsAccountMapping(
            id: 'map_boc',
            bankFormat: SmsBankFormat.bankOfCeylon.name,
            accountId: bocAcc1.id,
            allowAutoSync: true,
            createdAt: baseTime,
          ),
        ],
      );
      addTearDown(() async {
        h.source.dispose();
        await h.db.close();
      });

      const String debitBody =
          'Online Transfer Debit Rs 2700.00 From A/C No XXXXXXXXXX906. '
          'Balance available Rs 7300.00 - Thank you for banking with BOC';

      h.source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_dr_1',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body: debitBody,
          receivedAt: baseTime,
          exactFingerprint: 'fp_dr_1',
        ),
      );
      // Duplicate 15 minutes later with unchanged balance -> caught without relying on 5-min window!
      h.source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_dr_2',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body: debitBody,
          receivedAt: baseTime.add(const Duration(minutes: 15)),
          exactFingerprint: 'fp_dr_2',
        ),
      );

      final SmsSyncCycleResult res = await h.processor.processPendingQueue(
        engineKind: SmsEngineKind.main,
        ownerToken: 'test_debit_dup',
      );
      expect(res.autoRecorded, 1);
      expect(res.duplicatesFlagged, 1);
      expect(await h.txRepo.getTransactions(), hasLength(1));
      expect(
        (await h.accounts.getAccountById(bocAcc1.id))!.balanceMinor,
        1000000 - 270000,
      );
    });

    test('3. Two genuine credits within five minutes are BOTH accepted (BOC balance progression & Sampath timestamp)', () async {
      final h = await createDriftHarness(
        initialAccounts: const [bocAcc1, sampathAcc],
        initialMappings: [
          SmsAccountMapping(
            id: 'map_boc',
            bankFormat: SmsBankFormat.bankOfCeylon.name,
            accountId: bocAcc1.id,
            allowAutoSync: true,
            createdAt: baseTime,
          ),
          SmsAccountMapping(
            id: 'map_sampath',
            bankFormat: SmsBankFormat.sampathBank.name,
            accountId: sampathAcc.id,
            allowAutoSync: true,
            createdAt: baseTime,
          ),
        ],
      );
      addTearDown(() async {
        h.source.dispose();
        await h.db.close();
      });

      // BOC: two Rs 3000.00 credits 30 seconds apart with consistent balance increase 13000 -> 16000.
      h.source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_boc_c1',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body:
              'Online Transfer Credit Rs 3000.00 To A/C No XXXXXXXXXX906. '
              'Balance available Rs 13000.00 - Thank you for banking with BOC',
          receivedAt: baseTime,
          exactFingerprint: 'fp_boc_c1',
        ),
      );
      h.source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_boc_c2',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body:
              'Online Transfer Credit Rs 3000.00 To A/C No XXXXXXXXXX906. '
              'Balance available Rs 16000.00 - Thank you for banking with BOC',
          receivedAt: baseTime.add(const Duration(seconds: 30)),
          exactFingerprint: 'fp_boc_c2',
        ),
      );

      // Sampath (no balance in SMS): two LKR 3000.00 credits 45 seconds apart with distinct SMS timestamps.
      h.source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_samp_c1',
          packageName: 'com.google.android.apps.messaging',
          sender: 'SAMPATHTXN',
          body:
              'LKR 3,000.00 credited to AC 8122 for paari kandy '
              '22/12/2026 10:00:10 To Inq Call 0112303050 Get protected '
              '-Do not Share OTP',
          receivedAt: baseTime.add(const Duration(seconds: 10)),
          exactFingerprint: 'fp_samp_c1',
        ),
      );
      h.source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_samp_c2',
          packageName: 'com.google.android.apps.messaging',
          sender: 'SAMPATHTXN',
          body:
              'LKR 3,000.00 credited to AC 8122 for paari kandy '
              '22/12/2026 10:00:55 To Inq Call 0112303050 Get protected '
              '-Do not Share OTP',
          receivedAt: baseTime.add(const Duration(seconds: 55)),
          exactFingerprint: 'fp_samp_c2',
        ),
      );

      final SmsSyncCycleResult res = await h.processor.processPendingQueue(
        engineKind: SmsEngineKind.main,
        ownerToken: 'test_two_credits',
      );
      expect(res.autoRecorded, 4);
      expect(res.duplicatesFlagged, 0);
      expect(
        (await h.accounts.getAccountById(bocAcc1.id))!.balanceMinor,
        1000000 + 600000,
      );
      expect(
        (await h.accounts.getAccountById(sampathAcc.id))!.balanceMinor,
        1000000 + 600000,
      );
    });

    test('4. Two genuine debits within five minutes are BOTH accepted (HNB balance progression & Seylan timestamp)', () async {
      final h = await createDriftHarness(
        initialAccounts: const [hnbAcc, seylanAcc],
        initialMappings: [
          SmsAccountMapping(
            id: 'map_hnb',
            bankFormat: SmsBankFormat.hattonNationalBank.name,
            accountId: hnbAcc.id,
            allowAutoSync: true,
            createdAt: baseTime,
          ),
          SmsAccountMapping(
            id: 'map_seylan',
            bankFormat: SmsBankFormat.seylanBank.name,
            accountId: seylanAcc.id,
            allowAutoSync: true,
            createdAt: baseTime,
          ),
        ],
      );
      addTearDown(() async {
        h.source.dispose();
        await h.db.close();
      });

      // HNB: two Rs 1000.00 debits in the SAME minute, balance drops 9000 -> 8000.
      h.source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_hnb_d1',
          packageName: 'com.google.android.apps.messaging',
          sender: 'HNB',
          body:
              'HNB SMS ALERT: PURCHASE, Debit account:1980***9498,'
              'Location:SUPER MART, LK,Amount(Approx.):1000.00 LKR,'
              'Av.Bal:9000.00 LKR,Date:22.12.26,Time:10:01, Hot Line:0112462462',
          receivedAt: baseTime.add(const Duration(minutes: 1)),
          exactFingerprint: 'fp_hnb_d1',
        ),
      );
      h.source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_hnb_d2',
          packageName: 'com.google.android.apps.messaging',
          sender: 'HNB',
          body:
              'HNB SMS ALERT: PURCHASE, Debit account:1980***9498,'
              'Location:SUPER MART, LK,Amount(Approx.):1000.00 LKR,'
              'Av.Bal:8000.00 LKR,Date:22.12.26,Time:10:01, Hot Line:0112462462',
          receivedAt: baseTime.add(const Duration(minutes: 1, seconds: 25)),
          exactFingerprint: 'fp_hnb_d2',
        ),
      );

      // Seylan (no balance): two LKR 2500.00 debits 90 seconds apart.
      h.source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_sey_d1',
          packageName: 'com.google.android.apps.messaging',
          sender: 'SEYLANBANK',
          body:
              'Your Account 036012815850120 was debited by LKR 2,500.00 '
              'DEBIT - IB CEFTS on 22/12/2026 10:01:00 AM. Thank you. '
              'SEYLAN SMS ALERT',
          receivedAt: baseTime.add(const Duration(minutes: 1)),
          exactFingerprint: 'fp_sey_d1',
        ),
      );
      h.source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_sey_d2',
          packageName: 'com.google.android.apps.messaging',
          sender: 'SEYLANBANK',
          body:
              'Your Account 036012815850120 was debited by LKR 2,500.00 '
              'DEBIT - IB CEFTS on 22/12/2026 10:02:30 AM. Thank you. '
              'SEYLAN SMS ALERT',
          receivedAt: baseTime.add(const Duration(minutes: 2, seconds: 30)),
          exactFingerprint: 'fp_sey_d2',
        ),
      );

      final SmsSyncCycleResult res = await h.processor.processPendingQueue(
        engineKind: SmsEngineKind.main,
        ownerToken: 'test_two_debits',
      );
      expect(res.autoRecorded, 4);
      expect(res.duplicatesFlagged, 0);
      expect(
        (await h.accounts.getAccountById(hnbAcc.id))!.balanceMinor,
        1000000 - 200000,
      );
      expect(
        (await h.accounts.getAccountById(seylanAcc.id))!.balanceMinor,
        1000000 - 500000,
      );
    });

    test('5. Same amount with different resulting balances (including fee shift) are both accepted', () async {
      final h = await createDriftHarness(
        initialAccounts: const [bocAcc1],
        initialMappings: [
          SmsAccountMapping(
            id: 'map_boc',
            bankFormat: SmsBankFormat.bankOfCeylon.name,
            accountId: bocAcc1.id,
            allowAutoSync: true,
            createdAt: baseTime,
          ),
        ],
      );
      addTearDown(() async {
        h.source.dispose();
        await h.db.close();
      });

      h.source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_bal_1',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body:
              'Online Transfer Debit Rs 1000.00 From A/C No XXXXXXXXXX906. '
              'Balance available Rs 9000.00 - Thank you for banking with BOC',
          receivedAt: baseTime,
          exactFingerprint: 'fp_bal_1',
        ),
      );
      // Second debit of Rs 1000.00 plus Rs 30 bank fee -> balance is Rs 7970.00 (different balance).
      h.source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_bal_2',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body:
              'Online Transfer Debit Rs 1000.00 From A/C No XXXXXXXXXX906. '
              'Balance available Rs 7970.00 - Thank you for banking with BOC',
          receivedAt: baseTime.add(const Duration(seconds: 40)),
          exactFingerprint: 'fp_bal_2',
        ),
      );

      final SmsSyncCycleResult res = await h.processor.processPendingQueue(
        engineKind: SmsEngineKind.main,
        ownerToken: 'test_diff_bal',
      );
      expect(res.autoRecorded, 2);
      expect(res.duplicatesFlagged, 0);
    });

    test('6. Same bank with different accounts are BOTH accepted even with identical amount and balance', () async {
      final h = await createDriftHarness(
        initialAccounts: const [bocAcc1, bocAcc2],
        initialMappings: [
          SmsAccountMapping(
            id: 'map_boc_1',
            bankFormat: SmsBankFormat.bankOfCeylon.name,
            accountReferenceNormalized: 'XXXXXXXXXX906',
            accountId: bocAcc1.id,
            allowAutoSync: true,
            createdAt: baseTime,
          ),
          SmsAccountMapping(
            id: 'map_boc_2',
            bankFormat: SmsBankFormat.bankOfCeylon.name,
            accountReferenceNormalized: 'XXXXXXXXXX234',
            accountId: bocAcc2.id,
            allowAutoSync: true,
            createdAt: baseTime,
          ),
        ],
      );
      addTearDown(() async {
        h.source.dispose();
        await h.db.close();
      });

      h.source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_acc_1',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body:
              'Online Transfer Debit Rs 2000.00 From A/C No XXXXXXXXXX906. '
              'Balance available Rs 5000.00 - Thank you for banking with BOC',
          receivedAt: baseTime,
          exactFingerprint: 'fp_acc_1',
        ),
      );
      h.source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_acc_2',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body:
              'Online Transfer Debit Rs 2000.00 From A/C No XXXXXXXXXX234. '
              'Balance available Rs 5000.00 - Thank you for banking with BOC',
          receivedAt: baseTime.add(const Duration(seconds: 5)),
          exactFingerprint: 'fp_acc_2',
        ),
      );

      final SmsSyncCycleResult res = await h.processor.processPendingQueue(
        engineKind: SmsEngineKind.main,
        ownerToken: 'test_diff_accounts',
      );
      expect(res.autoRecorded, 2);
      expect(res.duplicatesFlagged, 0);
      expect(
        (await h.accounts.getAccountById(bocAcc1.id))!.balanceMinor,
        1000000 - 200000,
      );
      expect(
        (await h.accounts.getAccountById(bocAcc2.id))!.balanceMinor,
        500000 - 200000,
      );
    });

    test('7 & 8. Same transaction reference ID is caught as duplicate; different reference IDs with identical amounts are BOTH accepted (PB LankaPay & PABC CEFT)', () async {
      final h = await createDriftHarness(
        initialAccounts: const [pbAcc, pabcAcc],
        initialMappings: [
          SmsAccountMapping(
            id: 'map_pb',
            bankFormat: SmsBankFormat.peoplesBank.name,
            accountId: pbAcc.id,
            allowAutoSync: true,
            createdAt: baseTime,
          ),
          SmsAccountMapping(
            id: 'map_pabc',
            bankFormat: SmsBankFormat.panAsiaBank.name,
            accountId: pabcAcc.id,
            allowAutoSync: true,
            createdAt: baseTime,
          ),
        ],
      );
      addTearDown(() async {
        h.source.dispose();
        await h.db.close();
      });

      // People's Bank LankaPay: Ref LP100001 received twice (even 2 hours apart!) -> 2nd caught as duplicate.
      h.source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_pb_ref1',
          packageName: 'com.google.android.apps.messaging',
          sender: 'PeoplesBank',
          body:
              'LANKAPAY-ONLINE Transfer of LKR 4,500.00 to A/C 123456789 '
              'on 2026-12-22 10:05 Ref LP100001 is successful. Call Centre 1961.',
          receivedAt: baseTime,
          exactFingerprint: 'fp_pb_ref1',
        ),
      );
      h.source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_pb_ref1_dup',
          packageName: 'com.google.android.apps.messaging',
          sender: 'PeoplesBank',
          body:
              'LANKAPAY-ONLINE Transfer of LKR 4,500.00 to A/C 123456789 '
              'on 2026-12-22 10:05 Ref LP100001 is successful. Call Centre 1961.',
          receivedAt: baseTime.add(const Duration(hours: 2)),
          exactFingerprint: 'fp_pb_ref1_dup',
        ),
      );
      // Same minute & identical amount, DIFFERENT reference Ref LP100002 -> accepted!
      h.source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_pb_ref2',
          packageName: 'com.google.android.apps.messaging',
          sender: 'PeoplesBank',
          body:
              'LANKAPAY-ONLINE Transfer of LKR 4,500.00 to A/C 123456789 '
              'on 2026-12-22 10:05 Ref LP100002 is successful. Call Centre 1961.',
          receivedAt: baseTime.add(const Duration(seconds: 20)),
          exactFingerprint: 'fp_pb_ref2',
        ),
      );

      // PABC CEFT: two genuine transfers to the SAME beneficiary account
      // (0004681906) with progressed balances are BOTH accepted, while an
      // unchanged-balance duplicate is caught.
      h.source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_pabc_ref1',
          packageName: 'com.google.android.apps.messaging',
          sender: 'PABC ALERTS',
          body:
              'Yr A/C **1000 Debited Rs. 3,935.00:'
              '[CEFTOUT/6010/0004681906/shoe rack/CFT] on 22-12 10:05:00 '
              'As of available bal :Rs. 21,394.56 -0114667222',
          receivedAt: baseTime,
          exactFingerprint: 'fp_pabc_ref1',
        ),
      );
      h.source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_pabc_ref1_dup',
          packageName: 'com.google.android.apps.messaging',
          sender: 'PABC ALERTS',
          body:
              'Yr A/C **1000 Debited Rs. 3,935.00:'
              '[CEFTOUT/6010/0004681906/shoe rack/CFT] on 22-12 10:05:00 '
              'As of available bal :Rs. 21,394.56 -0114667222',
          receivedAt: baseTime.add(const Duration(minutes: 45)),
          exactFingerprint: 'fp_pabc_ref1_dup',
        ),
      );
      h.source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_pabc_ref2',
          packageName: 'com.google.android.apps.messaging',
          sender: 'PABC ALERTS',
          body:
              'Yr A/C **1000 Debited Rs. 3,935.00:'
              '[CEFTOUT/6010/0004681906/shoe rack/CFT] on 22-12 10:06:15 '
              'As of available bal :Rs. 17,459.56 -0114667222',
          receivedAt: baseTime.add(const Duration(seconds: 15)),
          exactFingerprint: 'fp_pabc_ref2',
        ),
      );

      final SmsSyncCycleResult res = await h.processor.processPendingQueue(
        engineKind: SmsEngineKind.main,
        ownerToken: 'test_refs',
      );
      expect(res.autoRecorded, 4);
      expect(res.duplicatesFlagged, 2);
      expect(
        (await h.accounts.getAccountById(pbAcc.id))!.balanceMinor,
        1000000 - 900000,
      );
      expect(
        (await h.accounts.getAccountById(pabcAcc.id))!.balanceMinor,
        1000000 - 787000,
      );
    });

    test('9 & 10. Missing transaction reference ID and missing resulting balance adapt dynamically and route uncertain overlaps to Pending SMS Review', () async {
      final h = await createDriftHarness(
        initialAccounts: const [bocAcc1, combAcc],
        initialMappings: [
          SmsAccountMapping(
            id: 'map_boc',
            bankFormat: SmsBankFormat.bankOfCeylon.name,
            accountId: bocAcc1.id,
            allowAutoSync: true,
            createdAt: baseTime,
          ),
          SmsAccountMapping(
            id: 'map_comb',
            bankFormat: SmsBankFormat.commercialBankOfCeylon.name,
            accountId: combAcc.id,
            allowAutoSync: true,
            createdAt: baseTime,
          ),
        ],
      );
      addTearDown(() async {
        h.source.dispose();
        await h.db.close();
      });

      // Commercial Bank (no ref ID, no balance): same minute + same merchant -> duplicate;
      // different minute -> genuine second transaction.
      h.source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_comb_1',
          packageName: 'com.google.android.apps.messaging',
          sender: 'COMBANK',
          body: 'Credit for LKR 2,000.00 to 11223344 at 10:10 at COLOMBO.',
          receivedAt: baseTime.add(const Duration(minutes: 10)),
          exactFingerprint: 'fp_comb_1',
        ),
      );
      h.source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_comb_dup',
          packageName: 'com.google.android.apps.messaging',
          sender: 'COMBANK',
          body: 'Credit for LKR 2,000.00 to 11223344 at 10:10 at COLOMBO.',
          receivedAt: baseTime.add(const Duration(minutes: 30)),
          exactFingerprint: 'fp_comb_dup',
        ),
      );
      h.source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_comb_2',
          packageName: 'com.google.android.apps.messaging',
          sender: 'COMBANK',
          body: 'Credit for LKR 2,000.00 to 11223344 at 10:12 at COLOMBO.',
          receivedAt: baseTime.add(const Duration(minutes: 12)),
          exactFingerprint: 'fp_comb_2',
        ),
      );

      // BOC with missing balance (no ref, no SMS time, no balance):
      // 1st records, overlapping 2nd goes to Pending SMS Review (never silently discarded!).
      h.source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_boc_nobal_1',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body:
              'Online Transfer Debit Rs 1500.00 From A/C No XXXXXXXXXX906. '
              '- Thank you for banking with BOC',
          receivedAt: baseTime,
          exactFingerprint: 'fp_boc_nobal_1',
        ),
      );
      h.source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_boc_nobal_2',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body:
              'Online Transfer Debit Rs 1500.00 From A/C No XXXXXXXXXX906. '
              '- Thank you for banking with BOC',
          receivedAt: baseTime.add(const Duration(seconds: 45)),
          exactFingerprint: 'fp_boc_nobal_2',
        ),
      );

      final SmsSyncCycleResult res = await h.processor.processPendingQueue(
        engineKind: SmsEngineKind.main,
        ownerToken: 'test_missing_fields',
      );
      expect(res.autoRecorded, 3);
      expect(res.duplicatesFlagged, 2);
      final List<PendingSmsTransaction> pendingRows = await h.pending
          .getPendingTransactions(status: PendingSmsStatus.pending);
      expect(pendingRows, hasLength(2));
      expect(
        pendingRows.every((PendingSmsTransaction p) => p.isPossibleDuplicate),
        isTrue,
      );
    });

    test('11. Out-of-order notifications accept both genuine transactions and still catch out-of-order duplicates', () async {
      final h = await createDriftHarness(
        initialAccounts: const [bocAcc1],
        initialMappings: [
          SmsAccountMapping(
            id: 'map_boc',
            bankFormat: SmsBankFormat.bankOfCeylon.name,
            accountId: bocAcc1.id,
            allowAutoSync: true,
            createdAt: baseTime,
          ),
        ],
      );
      addTearDown(() async {
        h.source.dispose();
        await h.db.close();
      });

      // Txn #2 arrives FIRST (balance Rs 6000.00), then Txn #1 arrives SECOND (balance Rs 8000.00).
      // Reverse delta (+2000 == amount) proves both are genuine!
      h.source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_ooo_2',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body:
              'Online Transfer Debit Rs 2000.00 From A/C No XXXXXXXXXX906. '
              'Balance available Rs 6000.00 - Thank you for banking with BOC',
          receivedAt: baseTime.add(const Duration(seconds: 20)),
          exactFingerprint: 'fp_ooo_2',
        ),
      );
      h.source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_ooo_1',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body:
              'Online Transfer Debit Rs 2000.00 From A/C No XXXXXXXXXX906. '
              'Balance available Rs 8000.00 - Thank you for banking with BOC',
          receivedAt: baseTime.add(const Duration(seconds: 30)),
          exactFingerprint: 'fp_ooo_1',
        ),
      );
      // Late duplicate of Txn #2 (balance Rs 6000.00) -> caught!
      h.source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_ooo_2_dup',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body:
              'Online Transfer Debit Rs 2000.00 From A/C No XXXXXXXXXX906. '
              'Balance available Rs 6000.00 - Thank you for banking with BOC',
          receivedAt: baseTime.add(const Duration(minutes: 4)),
          exactFingerprint: 'fp_ooo_2_dup',
        ),
      );

      final SmsSyncCycleResult res = await h.processor.processPendingQueue(
        engineKind: SmsEngineKind.main,
        ownerToken: 'test_out_of_order',
      );
      expect(res.autoRecorded, 2);
      expect(res.duplicatesFlagged, 1);
      expect(
        (await h.accounts.getAccountById(bocAcc1.id))!.balanceMinor,
        1000000 - 400000,
      );
    });

    test('12. Concurrent processing does not create duplicate transactions or double balance updates', () async {
      final h = await createDriftHarness(
        initialAccounts: const [bocAcc1],
        initialMappings: [
          SmsAccountMapping(
            id: 'map_boc',
            bankFormat: SmsBankFormat.bankOfCeylon.name,
            accountId: bocAcc1.id,
            allowAutoSync: true,
            createdAt: baseTime,
          ),
        ],
      );
      final SmsSyncCoordinator coordinator = SmsSyncCoordinator(
        notificationSource: h.source,
        settingsRepository: h.settings,
        mappingRepository: h.mappings,
        pendingSmsRepository: h.pending,
        transactionRepository: h.txRepo,
        accountRepository: h.accounts,
        processor: h.processor,
        clock: () => baseTime,
      );
      addTearDown(() async {
        coordinator.dispose();
        h.source.dispose();
        await h.db.close();
      });

      await coordinator.initialize();

      const String body =
          'Online Transfer Debit Rs 2700.00 From A/C No XXXXXXXXXX906. '
          'Balance available Rs 7300.00 - Thank you for banking with BOC';

      h.source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_conc_1',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body: body,
          receivedAt: baseTime,
          exactFingerprint: 'fp_conc_1',
        ),
      );
      h.source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_conc_2',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body: body,
          receivedAt: baseTime.add(const Duration(seconds: 2)),
          exactFingerprint: 'fp_conc_2',
        ),
      );

      await Future.wait([
        coordinator.syncPendingQueue(),
        coordinator.syncPendingQueue(),
        coordinator.syncPendingQueue(),
      ]);

      expect(await h.txRepo.getTransactions(), hasLength(1));
      expect(
        (await h.accounts.getAccountById(bocAcc1.id))!.balanceMinor,
        1000000 - 270000,
      );
    });

    test('13. Repeated notification after app restart does not duplicate or alter confirmed transaction', () async {
      final h = await createDriftHarness(
        initialAccounts: const [pbAcc],
        initialMappings: [
          SmsAccountMapping(
            id: 'map_pb',
            bankFormat: SmsBankFormat.peoplesBank.name,
            accountId: pbAcc.id,
            allowAutoSync: true,
            createdAt: baseTime,
          ),
        ],
      );
      addTearDown(() async {
        h.source.dispose();
        await h.db.close();
      });

      const String pbBody =
          'Dear Sir/Madam, Your A/C 053-2001****18 has been Credited by '
          'Rs. 1000.00 (CDM @09:20 22/12/2026 at Nawalapitiya).'
          '[Av_Bal: Rs. 91593.63 as of SMS]';

      h.source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_restart_1',
          packageName: 'com.google.android.apps.messaging',
          sender: 'PeoplesBank',
          body: pbBody,
          receivedAt: baseTime,
          exactFingerprint: 'fp_restart_1',
        ),
      );
      final SmsSyncCycleResult beforeRestart = await h.processor
          .processPendingQueue(
            engineKind: SmsEngineKind.main,
            ownerToken: 'before_restart',
          );
      expect(beforeRestart.autoRecorded, 1);
      final TransactionRecord confirmedBefore =
          (await h.txRepo.getTransactions()).single;

      // Simulate app restart with brand-new notification source and processor
      // reading the same persisted Drift v6 database.
      final FakeSmsNotificationSource restartedSource =
          FakeSmsNotificationSource(
            deduplicateProcessedFingerprints: true,
            clock: () => baseTime.add(const Duration(hours: 6)),
          );
      addTearDown(restartedSource.dispose);
      final SmsSyncProcessor restartedProcessor = SmsSyncProcessor(
        notificationSource: restartedSource,
        settingsRepository: h.settings,
        mappingRepository: h.mappings,
        pendingSmsRepository: h.pending,
        transactionRepository: h.txRepo,
        accountRepository: h.accounts,
        parser: createVerifiedParser(),
        clock: () => baseTime.add(const Duration(hours: 6)),
      );

      // Both exact fingerprint redelivery AND fresh fingerprint redelivery after restart:
      restartedSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_restart_1',
          packageName: 'com.google.android.apps.messaging',
          sender: 'PeoplesBank',
          body: pbBody,
          receivedAt: baseTime,
          exactFingerprint: 'fp_restart_1',
        ),
      );
      restartedSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_restart_2',
          packageName: 'com.google.android.apps.messaging',
          sender: 'PeoplesBank',
          body: pbBody,
          receivedAt: baseTime.add(const Duration(hours: 6)),
          exactFingerprint: 'fp_restart_2_after_reboot',
        ),
      );

      final SmsSyncCycleResult afterRestart = await restartedProcessor
          .processPendingQueue(
            engineKind: SmsEngineKind.main,
            ownerToken: 'after_restart',
          );
      expect(afterRestart.autoRecorded, 0);
      expect(afterRestart.incomingSkipped, 1);
      expect(afterRestart.duplicatesFlagged, 1);

      final List<TransactionRecord> txsAfter = await h.txRepo.getTransactions();
      expect(txsAfter, hasLength(1));
      expect(txsAfter.single.id, confirmedBefore.id);
      expect(txsAfter.single.amountMinor, confirmedBefore.amountMinor);
      expect(
        (await h.accounts.getAccountById(pbAcc.id))!.balanceMinor,
        1000000 + 100000,
      );
    });

    test('14. All seven supported banks handle bank-specific fields accurately without false positives or missed duplicates', () async {
      final h = await createDriftHarness(
        initialAccounts: const [
          bocAcc1,
          combAcc,
          hnbAcc,
          pbAcc,
          sampathAcc,
          pabcAcc,
          seylanAcc,
        ],
        initialMappings: [
          SmsAccountMapping(
            id: 'm1',
            bankFormat: SmsBankFormat.bankOfCeylon.name,
            accountId: bocAcc1.id,
            allowAutoSync: true,
            createdAt: baseTime,
          ),
          SmsAccountMapping(
            id: 'm2',
            bankFormat: SmsBankFormat.commercialBankOfCeylon.name,
            accountId: combAcc.id,
            allowAutoSync: true,
            createdAt: baseTime,
          ),
          SmsAccountMapping(
            id: 'm3',
            bankFormat: SmsBankFormat.hattonNationalBank.name,
            accountId: hnbAcc.id,
            allowAutoSync: true,
            createdAt: baseTime,
          ),
          SmsAccountMapping(
            id: 'm4',
            bankFormat: SmsBankFormat.peoplesBank.name,
            accountId: pbAcc.id,
            allowAutoSync: true,
            createdAt: baseTime,
          ),
          SmsAccountMapping(
            id: 'm5',
            bankFormat: SmsBankFormat.sampathBank.name,
            accountId: sampathAcc.id,
            allowAutoSync: true,
            createdAt: baseTime,
          ),
          SmsAccountMapping(
            id: 'm6',
            bankFormat: SmsBankFormat.panAsiaBank.name,
            accountId: pabcAcc.id,
            allowAutoSync: true,
            createdAt: baseTime,
          ),
          SmsAccountMapping(
            id: 'm7',
            bankFormat: SmsBankFormat.seylanBank.name,
            accountId: seylanAcc.id,
            allowAutoSync: true,
            createdAt: baseTime,
          ),
        ],
      );
      addTearDown(() async {
        h.source.dispose();
        await h.db.close();
      });

      final List<({String id, String sender, String body})>
      sevenBankSamples = const [
        (
          id: 'boc',
          sender: 'BOC',
          body:
              'Online Transfer Debit Rs 1000.00 From A/C No XXXXXXXXXX906. '
              'Balance available Rs 9000.00 - Thank you for banking with BOC',
        ),
        (
          id: 'comb',
          sender: 'COMBANK',
          body:
              'Dear Cardholder, Purchase at Cafe LK Visa COLOMBO 01 LK '
              'for LKR 1,200.00 on 22/12/26 10:15 AM has been authorised on '
              'your debit card ending #**.',
        ),
        (
          id: 'hnb',
          sender: 'HNB',
          body:
              'HNB SMS ALERT: PURCHASE, Debit account:1980***9498,'
              'Location:SUPER MART, LK,Amount(Approx.):2000.00 LKR,'
              'Av.Bal:8000.00 LKR,Date:22.12.26,Time:10:15, Hot Line:0112462462',
        ),
        (
          id: 'pb',
          sender: 'PeoplesBank',
          body:
              'Dear Sir/Madam, Your A/C 053-2001****18 has been Credited by '
              'Rs. 1500.00 (CDM @10:15 22/12/2026 at Kandy).'
              '[Av_Bal: Rs. 11500.00 as of SMS]',
        ),
        (
          id: 'samp',
          sender: 'SAMPATHTXN',
          body:
              'LKR 1,430.00 debited from AC 8122 via ATM at ICBS CASH SET '
              '22/12/2026 10:15:30 To Inq Call 0112303050 Get protected '
              '-Do not Share OTP',
        ),
        (
          id: 'pabc',
          sender: 'PABC ALERTS',
          body:
              'Yr A/C **1000 Debited Rs. 3,935.00:'
              '[CEFTOUT/6010/0004681906/shoe rack/CFT] on 22-12 10:15:40 '
              'As of available bal :Rs. 21,394.56 -0114667222',
        ),
        (
          id: 'seylan',
          sender: 'SEYLANBANK',
          body:
              'Your Account 036012815850120 was debited by LKR 9,500.00 '
              'DEBIT - IB CEFTS on 22/12/2026 10:15:45 AM. Thank you. '
              'SEYLAN SMS ALERT',
        ),
      ];

      for (final s in sevenBankSamples) {
        // 1st delivery -> auto-recorded.
        h.source.enqueueIncomingForSync(
          IncomingSmsNotification(
            notificationKey: 'nk_7_${s.id}_1',
            packageName: 'com.google.android.apps.messaging',
            sender: s.sender,
            body: s.body,
            receivedAt: baseTime,
            exactFingerprint: 'fp_7_${s.id}_1',
          ),
        );
        // 2nd delivery (different fingerprint, 30 minutes later) -> flagged as duplicate!
        h.source.enqueueIncomingForSync(
          IncomingSmsNotification(
            notificationKey: 'nk_7_${s.id}_2',
            packageName: 'com.google.android.apps.messaging',
            sender: s.sender,
            body: s.body,
            receivedAt: baseTime.add(const Duration(minutes: 30)),
            exactFingerprint: 'fp_7_${s.id}_2',
          ),
        );
      }

      final SmsSyncCycleResult res = await h.processor.processPendingQueue(
        engineKind: SmsEngineKind.main,
        ownerToken: 'test_all_7_banks',
      );
      expect(res.autoRecorded, 7);
      expect(res.duplicatesFlagged, 7);
      expect(await h.txRepo.getTransactions(), hasLength(7));
    });

    test('uncertain rules: matching amount alone, description alone, or unchanged balance alone is never treated as duplicate', () {
      const SmsDuplicateDetector detector = SmsDuplicateDetector();

      final SmsDuplicateCandidate existing = SmsDuplicateCandidate(
        id: 'tx_1',
        exactFingerprint: 'fp_1',
        bankName: SmsBankFormat.hattonNationalBank.bankName,
        bankFormat: SmsBankFormat.hattonNationalBank,
        matchedAccountId: hnbAcc.id,
        accountReference: '1980***9498',
        transactionType: 'debit',
        amountMinor: 200000,
        currency: 'LKR',
        availableBalanceMinor: 800000,
        description: 'SUPER MART, LK',
        occurredAt: baseTime,
        hasExplicitSmsTimestamp: true,
      );

      // Matching description alone (different amount) -> NOT duplicate.
      expect(
        detector
            .evaluate(
              incoming: SmsDuplicateCandidate(
                id: 'tx_2',
                exactFingerprint: 'fp_2',
                bankName: SmsBankFormat.hattonNationalBank.bankName,
                bankFormat: SmsBankFormat.hattonNationalBank,
                matchedAccountId: hnbAcc.id,
                accountReference: '1980***9498',
                transactionType: 'debit',
                amountMinor: 250000,
                currency: 'LKR',
                availableBalanceMinor: 800000,
                description: 'SUPER MART, LK',
                occurredAt: baseTime,
                hasExplicitSmsTimestamp: true,
              ),
              existingPending: const [],
              existingLedger: [existing],
            )
            .disposition,
        SmsDuplicateDisposition.notDuplicate,
      );

      // Matching amount alone (different timestamp & different description, no balance) -> NOT duplicate.
      final SmsDuplicateCandidate existingNoBal = SmsDuplicateCandidate(
        id: 'tx_3',
        exactFingerprint: 'fp_3',
        bankName: SmsBankFormat.commercialBankOfCeylon.bankName,
        bankFormat: SmsBankFormat.commercialBankOfCeylon,
        matchedAccountId: combAcc.id,
        accountReference: '#**',
        transactionType: 'debit',
        amountMinor: 200000,
        currency: 'LKR',
        description: 'COFFEE SHOP',
        occurredAt: baseTime,
        hasExplicitSmsTimestamp: true,
      );
      expect(
        detector
            .evaluate(
              incoming: SmsDuplicateCandidate(
                id: 'tx_4',
                exactFingerprint: 'fp_4',
                bankName: SmsBankFormat.commercialBankOfCeylon.bankName,
                bankFormat: SmsBankFormat.commercialBankOfCeylon,
                matchedAccountId: combAcc.id,
                accountReference: '#**',
                transactionType: 'debit',
                amountMinor: 200000,
                currency: 'LKR',
                description: 'BOOKSTORE',
                occurredAt: baseTime,
                hasExplicitSmsTimestamp: true,
              ),
              existingPending: const [],
              existingLedger: [existingNoBal],
            )
            .disposition,
        SmsDuplicateDisposition.notDuplicate,
      );
    });

    test('code review regressions: reference ID reuse, date-like Ref tokens, PABC beneficiary numbers, and masked #** placeholders are handled safely', () {
      const SmsDuplicateDetector detector = SmsDuplicateDetector();

      // 1. Date-like tokens and PABC beneficiary numbers are NOT extracted as transaction refs.
      expect(
        SmsDuplicateDetector.extractTransactionReference(
          rawSms: 'Transfer Ref 2026-12-22 completed',
        ),
        isNull,
      );
      expect(
        SmsDuplicateDetector.extractTransactionReference(
          rawSms:
              'Yr A/C **1000 Debited Rs. 3,935.00:'
              '[CEFTOUT/6010/0004681906/shoe rack/CFT] on 22-12 10:05:00',
          bankFormat: SmsBankFormat.panAsiaBank,
        ),
        isNull,
      );
      expect(
        SmsDuplicateDetector.extractTransactionReference(
          rawSms:
              'LANKAPAY-ONLINE Transfer of LKR 4,500.00 to A/C 123456789 '
              'on 2026-12-22 10:05 Ref LP100001 is successful.',
          bankFormat: SmsBankFormat.peoplesBank,
        ),
        'LP100001',
      );

      // 2. Bank reference ID reused 30 days later on a different amount -> NOT duplicate.
      final SmsDuplicateCandidate oldRefTx = SmsDuplicateCandidate(
        id: 'tx_ref_old',
        exactFingerprint: 'fp_ref_old',
        bankName: SmsBankFormat.peoplesBank.bankName,
        bankFormat: SmsBankFormat.peoplesBank,
        matchedAccountId: pbAcc.id,
        transactionType: 'debit',
        amountMinor: 450000,
        currency: 'LKR',
        transactionReference: 'LP100001',
        description: 'LankaPay Ref LP100001',
        occurredAt: baseTime.subtract(const Duration(days: 30)),
        hasExplicitSmsTimestamp: true,
      );
      expect(
        detector
            .evaluate(
              incoming: SmsDuplicateCandidate(
                id: 'tx_ref_new_diff_amt',
                exactFingerprint: 'fp_ref_new_diff_amt',
                bankName: SmsBankFormat.peoplesBank.bankName,
                bankFormat: SmsBankFormat.peoplesBank,
                matchedAccountId: pbAcc.id,
                transactionType: 'debit',
                amountMinor: 720000,
                currency: 'LKR',
                transactionReference: 'LP100001',
                description: 'LankaPay Ref LP100001',
                occurredAt: baseTime,
                hasExplicitSmsTimestamp: true,
              ),
              existingPending: const [],
              existingLedger: [oldRefTx],
            )
            .disposition,
        SmsDuplicateDisposition.notDuplicate,
      );

      // 3. Bank reference ID reused 30 days later on the SAME amount -> uncertainReviewRequired.
      expect(
        detector
            .evaluate(
              incoming: SmsDuplicateCandidate(
                id: 'tx_ref_new_same_amt',
                exactFingerprint: 'fp_ref_new_same_amt',
                bankName: SmsBankFormat.peoplesBank.bankName,
                bankFormat: SmsBankFormat.peoplesBank,
                matchedAccountId: pbAcc.id,
                transactionType: 'debit',
                amountMinor: 450000,
                currency: 'LKR',
                transactionReference: 'LP100001',
                description: 'LankaPay Ref LP100001',
                occurredAt: baseTime,
                hasExplicitSmsTimestamp: true,
              ),
              existingPending: const [],
              existingLedger: [oldRefTx],
            )
            .disposition,
        SmsDuplicateDisposition.uncertainReviewRequired,
      );

      // 4. Unmapped Commercial Bank card alerts with '#**' (zero digits) treat account
      //    identity as uncertain rather than falsely claiming confirmed account match.
      final SmsDuplicateCandidate unmappedComb1 = SmsDuplicateCandidate(
        id: 'tx_comb_mask_1',
        exactFingerprint: 'fp_comb_mask_1',
        bankName: SmsBankFormat.commercialBankOfCeylon.bankName,
        bankFormat: SmsBankFormat.commercialBankOfCeylon,
        matchedAccountId: null,
        accountReference: '#**',
        transactionType: 'debit',
        amountMinor: 120000,
        currency: 'LKR',
        description: 'Cafe LK',
        occurredAt: baseTime,
        hasExplicitSmsTimestamp: true,
      );
      expect(
        detector
            .evaluate(
              incoming: SmsDuplicateCandidate(
                id: 'tx_comb_mask_2',
                exactFingerprint: 'fp_comb_mask_2',
                bankName: SmsBankFormat.commercialBankOfCeylon.bankName,
                bankFormat: SmsBankFormat.commercialBankOfCeylon,
                matchedAccountId: null,
                accountReference: '#**',
                transactionType: 'debit',
                amountMinor: 120000,
                currency: 'LKR',
                description: 'Cafe LK',
                occurredAt: baseTime,
                hasExplicitSmsTimestamp: true,
              ),
              existingPending: [unmappedComb1],
              existingLedger: const [],
            )
            .disposition,
        SmsDuplicateDisposition.uncertainReviewRequired,
      );
    });
  });
}
