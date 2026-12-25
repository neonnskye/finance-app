import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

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
import 'package:finance_app/sms_parser/domain/models/incoming_sms_notification.dart';
import 'package:finance_app/sms_parser/domain/models/sms_bank_format.dart';
import 'package:finance_app/sms_parser/domain/services/bank_format_detector.dart';
import 'package:finance_app/sms_parser/domain/services/sms_notification_source.dart';
import 'package:finance_app/sms_parser/domain/services/sms_sync_processor.dart';
import 'package:finance_app/sms_parser/domain/services/sms_transaction_parser.dart';
import 'package:finance_app/sms_parser/domain/services/trusted_bank_sender_registry.dart';

import '../sms_parser/test_trusted_sender_registry.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final DateTime baseTime = DateTime(2026, 12, 20, 10, 0);

  group('Phase B4.3C — Configured & fixed 7-day retention integration', () {
    test('SmsSyncProcessor enforces fixed 7-day retention for PendingSms scrubbing and native failed-queue TTL regardless of legacy settings', () async {
      final InMemorySmsSyncSettingsRepository settingsRepo =
          InMemorySmsSyncSettingsRepository();
      final InMemoryPendingSmsRepository pendingRepo =
          InMemoryPendingSmsRepository();
      final InMemoryAccountRepository accountRepo = InMemoryAccountRepository(
        initialAccounts: const <Account>[
          Account(
            id: 'acc_boc',
            name: 'BOC Main',
            color: Color(0xFFF59E0B),
            balanceMinor: 100000,
            currency: Currency.lkr,
          ),
        ],
      );
      final InMemorySmsAccountMappingRepository mappingRepo =
          InMemorySmsAccountMappingRepository(
            initial: <SmsAccountMapping>[
              SmsAccountMapping(
                id: 'map_boc',
                bankFormat: SmsBankFormat.bankOfCeylon.name,
                accountReferenceNormalized: 'XXXXXXXXXX842',
                accountId: 'acc_boc',
                allowAutoSync: false,
                createdAt: baseTime,
              ),
            ],
          );
      final InMemoryTransactionRepository txRepo =
          InMemoryTransactionRepository(
            accountRepository: accountRepo,
            pendingSmsRepository: pendingRepo,
          );
      final FakeSmsNotificationSource source = FakeSmsNotificationSource(
        clock: () => baseTime,
      );
      addTearDown(source.dispose);
      final TrustedBankSenderRegistry registry =
          buildSyntheticSevenBankRegistry();
      final BankFormatDetector strictDetector = BankFormatDetector(
        senderRegistry: registry,
        isReleaseBuild: true,
      );

      final SmsSyncProcessor processor = SmsSyncProcessor(
        notificationSource: source,
        parser: SmsTransactionParser(
          formatDetector: strictDetector,
          isReleaseBuild: true,
        ),
        pendingSmsRepository: pendingRepo,
        mappingRepository: mappingRepo,
        accountRepository: accountRepo,
        transactionRepository: txRepo,
        settingsRepository: settingsRepo,
        clock: () => baseTime,
      );

      // Even if a legacy SmsSyncSettings instance has 30d or 90d, 7 days is enforced.
      await settingsRepo.saveSettings(
        SmsSyncSettings(
          isEnabled: true,
          bocEnabled: true,
          rawSmsRetentionDays: 90,
          updatedAt: baseTime,
        ),
      );
      await pendingRepo.insertIfAbsent(
        PendingSmsTransaction(
          id: 'psms_8d',
          exactFingerprint: 'fp_psms_8d',
          notificationKey: 'nk_8d',
          sender: SyntheticTestSenders.boc,
          bankFormat: SmsBankFormat.bankOfCeylon.name,
          bankName: 'Bank of Ceylon (BOC)',
          transactionType: 'debit',
          amountMinor: 10000,
          currency: 'LKR',
          description: 'Eight day old SMS',
          occurredAt: baseTime.subtract(const Duration(days: 8)),
          rawSms: 'Sensitive 8-day-old raw SMS',
          confidence: 0.95,
          status: PendingSmsStatus.confirmed,
          createdAt: baseTime.subtract(const Duration(days: 8)),
          resolvedAt: baseTime.subtract(const Duration(days: 8)),
        ),
      );

      await processor.processPendingQueue(
        engineKind: SmsEngineKind.main,
        ownerToken: 'tok_sync_fixed',
      );
      expect(source.cleanupExpiredFailedQueueCalls, 1);
      expect(source.lastCleanupFailedTtl, const Duration(days: 7));
      expect((await pendingRepo.getById('psms_8d'))?.rawSms, isNull);
    });

    test('7-day retention purges expired rejected notifications while diagnostics keep SMS bodies and raw phone numbers redacted', () async {
      DateTime now = baseTime;
      final InMemorySmsSyncSettingsRepository settingsRepo =
          InMemorySmsSyncSettingsRepository(
            initialSettings: SmsSyncSettings(
              isEnabled: true,
              bocEnabled: true,
              updatedAt: now,
            ),
          );
      final InMemoryPendingSmsRepository pendingRepo =
          InMemoryPendingSmsRepository();
      final InMemoryAccountRepository accountRepo = InMemoryAccountRepository();
      final InMemorySmsAccountMappingRepository mappingRepo =
          InMemorySmsAccountMappingRepository();
      final InMemoryTransactionRepository txRepo =
          InMemoryTransactionRepository(
            accountRepository: accountRepo,
            pendingSmsRepository: pendingRepo,
          );
      final FakeSmsNotificationSource source = FakeSmsNotificationSource(
        clock: () => now,
        deduplicateProcessedFingerprints: true,
      );
      addTearDown(source.dispose);

      final SmsSyncProcessor processor = SmsSyncProcessor(
        notificationSource: source,
        pendingSmsRepository: pendingRepo,
        mappingRepository: mappingRepo,
        accountRepository: accountRepo,
        transactionRepository: txRepo,
        settingsRepository: settingsRepo,
        clock: () => now,
      );

      source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_priv_rej',
          packageName: 'com.google.android.apps.messaging',
          sender: '+94771234567',
          body: 'Debited LKR 5,500.00 from A/C 9911 SECRET_TEXT',
          receivedAt: now,
          createdAt: now,
          exactFingerprint: 'fp_priv_rej',
        ),
      );
      await processor.processPendingQueue(
        engineKind: SmsEngineKind.main,
        ownerToken: 'tok_priv_1',
      );
      final NativeQueueDiagnostics freshDiag = await source
          .getQueueDiagnostics();
      // Non-bank sender (unknown phone number) is ignored and never retained.
      expect(freshDiag.rejectedIncomingCount, 0);

      // A recognised bank sender with an unsupported format is retained, with
      // diagnostics redacted, then purged on the 7-day schedule.
      source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_priv_rej_bank',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body: 'Debited LKR 5,500.00 from A/C 9911 SECRET_TEXT',
          receivedAt: now,
          createdAt: now,
          exactFingerprint: 'fp_priv_rej_bank',
        ),
      );
      await processor.processPendingQueue(
        engineKind: SmsEngineKind.main,
        ownerToken: 'tok_priv_2',
      );
      final NativeQueueDiagnostics bankDiag = await source
          .getQueueDiagnostics();
      expect(bankDiag.rejectedIncomingCount, 1);
      expect(bankDiag.rejectedIncomingItems.single.sender, 'BOC');

      // At 6 days: still retained.
      now = baseTime.add(const Duration(days: 6));
      await source.cleanupExpiredFailedQueueItems(
        failedTtl: SmsSyncSettings.fixedRawSmsRetention,
      );
      expect((await source.getQueueDiagnostics()).rejectedIncomingCount, 1);

      // At 7 days: purged automatically.
      now = baseTime.add(const Duration(days: 7));
      await source.cleanupExpiredFailedQueueItems(
        failedTtl: SmsSyncSettings.fixedRawSmsRetention,
      );
      expect((await source.getQueueDiagnostics()).rejectedIncomingCount, 0);
    });

    test('MethodChannelSmsNotificationSource.cleanupExpiredFailedQueueItems forwards failedTtlMs wire contract', () async {
      const MethodChannel channel = MethodChannel(
        'com.example.finance_app/sms_notifications_methods',
      );
      final List<MethodCall> calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (MethodCall call) async {
            calls.add(call);
            return 3;
          });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });

      final MethodChannelSmsNotificationSource source =
          MethodChannelSmsNotificationSource();

      final int deletedWithTtl = await source.cleanupExpiredFailedQueueItems(
        failedTtl: const Duration(days: 4),
      );
      expect(deletedWithTtl, 3);
      expect(calls.last.method, 'cleanupExpiredFailedQueueItems');
      expect(
        (calls.last.arguments as Map<Object?, Object?>)['failedTtlMs'],
        const Duration(days: 4).inMilliseconds,
      );

      final int deletedDefault = await source.cleanupExpiredFailedQueueItems();
      expect(deletedDefault, 3);
      expect(calls.last.method, 'cleanupExpiredFailedQueueItems');
      expect(calls.last.arguments as Map<Object?, Object?>, isEmpty);
    });
  });
}
