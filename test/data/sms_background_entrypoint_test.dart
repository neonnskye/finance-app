import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:finance_app/data/repositories/account_repository.dart';
import 'package:finance_app/data/repositories/pending_sms_repository.dart';
import 'package:finance_app/data/repositories/sms_account_mapping_repository.dart';
import 'package:finance_app/data/repositories/sms_sync_settings_repository.dart';
import 'package:finance_app/data/repositories/transaction_repository.dart';
import 'package:finance_app/domain/models/account.dart';
import 'package:finance_app/domain/models/currency.dart';
import 'package:finance_app/domain/models/sms_account_mapping.dart';
import 'package:finance_app/domain/models/sms_sync_settings.dart';
import 'package:finance_app/sms_parser/domain/models/incoming_sms_notification.dart';
import 'package:finance_app/sms_parser/domain/models/sms_bank_format.dart';
import 'package:finance_app/sms_parser/domain/services/bank_format_detector.dart';
import 'package:finance_app/sms_parser/domain/services/sms_background_entrypoint.dart';
import 'package:finance_app/sms_parser/domain/services/sms_transaction_parser.dart';
import 'package:finance_app/sms_parser/domain/services/sms_notification_source.dart';
import 'package:finance_app/sms_parser/domain/services/sms_sync_processor.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const MethodChannel testChannel = MethodChannel(
    'com.example.finance_app/test_sms_background_control',
  );

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(testChannel, null);
  });

  test(
    'runBackgroundSyncCycle reads worker context and reports completion',
    () async {
      final List<MethodCall> calls = [];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(testChannel, (MethodCall call) async {
            calls.add(call);
            if (call.method == 'getWorkerContext') {
              return <String, Object?>{'workerToken': 'bg_worker_123'};
            }
            if (call.method == 'reportBackgroundSyncComplete') {
              return true;
            }
            return null;
          });

      final bool ok = await runBackgroundSyncCycle(controlChannel: testChannel);

      expect(ok, isTrue);
      expect(calls.map((MethodCall c) => c.method), [
        'getWorkerContext',
        'reportBackgroundSyncComplete',
      ]);
      expect(calls[1].arguments, <String, Object?>{
        'workerToken': 'bg_worker_123',
        'processedCount': 0,
        'success': true,
      });
    },
  );

  test(
    'runBackgroundSyncCycle reports failure when background processor throws',
    () async {
      final List<MethodCall> calls = [];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(testChannel, (MethodCall call) async {
            calls.add(call);
            if (call.method == 'getWorkerContext') {
              return <String, Object?>{'workerToken': 'bg_worker_err'};
            }
            if (call.method == 'reportBackgroundSyncFailure') {
              return true;
            }
            return null;
          });

      final bool ok = await runBackgroundSyncCycle(
        controlChannel: testChannel,
        processor: (String token) async {
          expect(token, 'bg_worker_err');
          throw StateError('Simulated SQLite lock failure');
        },
      );

      expect(ok, isFalse);
      expect(calls.map((MethodCall c) => c.method), [
        'getWorkerContext',
        'reportBackgroundSyncFailure',
      ]);
      final Map<Object?, Object?> args =
          calls[1].arguments as Map<Object?, Object?>;
      expect(args['workerToken'], 'bg_worker_err');
      expect(
        args['error'].toString(),
        contains('Simulated SQLite lock failure'),
      );
    },
  );

  test('runHeadlessSmsBackgroundSync processes queued incoming SMS via SmsSyncProcessor without releasing worker lease early', () async {
    final DateTime now = DateTime(2026, 12, 6, 13, 0);
    final List<MethodCall> controlCalls = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(testChannel, (MethodCall call) async {
          controlCalls.add(call);
          if (call.method == 'getWorkerContext') {
            return <String, Object?>{'workerToken': 'bg_worker_live'};
          }
          if (call.method == 'reportBackgroundSyncComplete') {
            return true;
          }
          return null;
        });

    final InMemoryAccountRepository accountRepo = InMemoryAccountRepository(
      initialAccounts: const [
        Account(
          id: 'acc_boc',
          name: 'Bank of Ceylon',
          color: Color(0xFFF59E0B),
          balanceMinor: 500000,
          currency: Currency.lkr,
        ),
      ],
    );
    final InMemoryPendingSmsRepository pendingRepo =
        InMemoryPendingSmsRepository();
    final InMemoryTransactionRepository txRepo = InMemoryTransactionRepository(
      accountRepository: accountRepo,
      pendingSmsRepository: pendingRepo,
    );
    final InMemorySmsSyncSettingsRepository settingsRepo =
        InMemorySmsSyncSettingsRepository(
          initialSettings: SmsSyncSettings(
            isEnabled: true,
            syncMode: SmsSyncMode.autoSync,
            updatedAt: now,
          ),
        );
    final InMemorySmsAccountMappingRepository mappingRepo =
        InMemorySmsAccountMappingRepository(
          initial: [
            SmsAccountMapping(
              id: 'map_boc',
              bankFormat: SmsBankFormat.bankOfCeylon.name,
              accountReferenceNormalized: 'XXXXXXXXXX906',
              accountId: 'acc_boc',
              allowAutoSync: true,
              createdAt: now,
            ),
          ],
        );

    final FakeSmsNotificationSource fakeSource = FakeSmsNotificationSource(
      clock: () => now,
    );
    addTearDown(fakeSource.dispose);
    await fakeSource.acquireSyncLease(
      engineKind: SmsEngineKind.headless,
      ownerToken: 'bg_worker_live',
    );
    fakeSource.enqueueIncomingForSync(
      IncomingSmsNotification(
        notificationKey: 'bg_k_1',
        packageName: 'com.google.android.apps.messaging',
        sender: 'BOC',
        body:
            'Online Transfer Debit Rs 1200.00 From A/C No XXXXXXXXXX906. '
            'Balance available Rs 3800.00 - Thank you for banking with BOC',
        receivedAt: now,
        exactFingerprint: 'fp_bg_1',
      ),
    );

    final SmsSyncProcessor processor = SmsSyncProcessor(
      notificationSource: fakeSource,
      settingsRepository: settingsRepo,
      mappingRepository: mappingRepo,
      pendingSmsRepository: pendingRepo,
      transactionRepository: txRepo,
      accountRepository: accountRepo,
      parser: const SmsTransactionParser(
        formatDetector: BankFormatDetector(allowLegacyUnverifiedSenders: true),
      ),
      clock: () => now,
    );

    final bool ok = await runHeadlessSmsBackgroundSync(
      processor: processor,
      controlChannel: testChannel,
    );

    expect(ok, isTrue);
    // Native worker owns releasing headless lease on worker teardown.
    expect(fakeSource.activeLeaseOwner, 'bg_worker_live');
    expect(await txRepo.getTransactions(), hasLength(1));
    expect((await accountRepo.getAccountById('acc_boc'))!.balanceMinor, 380000);
    expect(controlCalls.last.method, 'reportBackgroundSyncComplete');
    expect(controlCalls.last.arguments, <String, Object?>{
      'workerToken': 'bg_worker_live',
      'processedCount': 1,
      'success': true,
    });
  });
}
