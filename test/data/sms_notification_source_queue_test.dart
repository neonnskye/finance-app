import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:finance_app/sms_parser/domain/models/incoming_sms_notification.dart';
import 'package:finance_app/sms_parser/domain/models/parsed_sms_transaction.dart';
import 'package:finance_app/sms_parser/domain/services/sms_notification_source.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const MethodChannel testMethodChannel = MethodChannel(
    'com.example.finance_app/test_3b2_methods',
  );
  const EventChannel testEventChannel = EventChannel(
    'com.example.finance_app/test_3b2_events',
  );
  const EventChannel testActionChannel = EventChannel(
    'com.example.finance_app/test_3b2_actions',
  );

  late MethodChannelSmsNotificationSource source;

  setUp(() {
    source = const MethodChannelSmsNotificationSource(
      methodChannel: testMethodChannel,
      eventChannel: testEventChannel,
      actionEventChannel: testActionChannel,
    );
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(testMethodChannel, null);
    MethodChannelSmsNotificationSource.setSharedMethodCallHandler(
      testMethodChannel,
      null,
    );
    testMethodChannel.setMethodCallHandler(null);
  });

  group('MethodChannelSmsNotificationSource native queue integration', () {
    test(
      'maps claimed incoming notifications with full native queue metadata',
      () async {
        final List<MethodCall> calls = [];
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(testMethodChannel, (
              MethodCall call,
            ) async {
              calls.add(call);
              if (call.method == 'acquireSyncLease') {
                return true;
              }
              if (call.method == 'claimNextIncomingBatch') {
                return <Object?>[
                  <String, Object?>{
                    'queueId': 42,
                    'notificationKey': '0|com.android.mms|1|null|1000',
                    'packageName': 'com.google.android.apps.messaging',
                    'sender': 'BOC',
                    'body':
                        'Online Transfer Debit Rs 2700.00 From A/C No XXXXXXXXXX906. '
                        'Balance available Rs 5779.13 - Thank you for banking with BOC',
                    'messageTimestampMs': 1700000000000,
                    'postTimeMs': 1700000000500,
                    'receivedAt': 1700000000000,
                    'exactFingerprint': 'abc123sha256',
                    'attemptCount': 1,
                    'createdAtMs': 1700000000600,
                  },
                  // Malformed entry must be skipped safely without crashing.
                  <String, Object?>{'queueId': 99, 'body': ''},
                ];
              }
              if (call.method == 'ackIncomingNotification') {
                final Map<Object?, Object?> args =
                    call.arguments as Map<Object?, Object?>;
                return args['ownerToken'] == 'main_worker_1' &&
                    args['queueId'] == 42;
              }
              if (call.method == 'releaseSyncLease') {
                return true;
              }
              return null;
            });

        expect(
          await source.acquireSyncLease(
            engineKind: SmsEngineKind.main,
            ownerToken: 'main_worker_1',
          ),
          isTrue,
        );

        final List<IncomingSmsNotification> batch = await source
            .claimNextIncomingBatch(ownerToken: 'main_worker_1', limit: 15);
        expect(batch, hasLength(1));
        final IncomingSmsNotification item = batch.single;
        expect(item.queueId, 42);
        expect(item.isFromNativeQueue, isTrue);
        expect(item.exactFingerprint, 'abc123sha256');
        expect(item.sender, 'BOC');
        expect(item.attemptCount, 1);
        expect(
          item.messageTimestamp,
          DateTime.fromMillisecondsSinceEpoch(1700000000000),
        );
        expect(
          item.postTime,
          DateTime.fromMillisecondsSinceEpoch(1700000000500),
        );
        expect(
          item.createdAt,
          DateTime.fromMillisecondsSinceEpoch(1700000000600),
        );

        // Wrong owner token must not ack.
        expect(
          await source.ackIncomingNotification(
            queueId: 42,
            ownerToken: 'wrong_worker',
          ),
          isFalse,
        );
        expect(
          await source.ackIncomingNotification(
            queueId: 42,
            ownerToken: 'main_worker_1',
          ),
          isTrue,
        );
        expect(await source.releaseSyncLease('main_worker_1'), isTrue);

        expect(calls[0].method, 'acquireSyncLease');
        expect(calls[0].arguments, <String, Object?>{
          'engineKind': 'main',
          'ownerToken': 'main_worker_1',
        });
      },
    );

    test('maps claimed native actions, diagnostics, retries, and navigation intent', () async {
      final List<MethodCall> calls = [];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(testMethodChannel, (MethodCall call) async {
            calls.add(call);
            return switch (call.method) {
              'claimNextNativeActions' => <Object?>[
                <String, Object?>{
                  'pendingTxId': 'pending_boc_1',
                  'actionType': 'accept',
                  'notificationId': 7711,
                  'attemptCount': 2,
                  'createdAtMs': 1700000100000,
                },
              ],
              'ackNativeAction' => true,
              'getQueueDiagnostics' => <String, Object?>{
                'queuedIncomingCount': 2,
                'processingIncomingCount': 1,
                'failedIncomingCount': 1,
                'queuedActionCount': 1,
                'processingActionCount': 0,
                'failedActionCount': 1,
                'failedIncomingItems': <Object?>[
                  <String, Object?>{
                    'queueId': 9,
                    'sender': 'BOC',
                    'attemptCount': 3,
                    'lastError': 'SQLite timeout',
                    'createdAtMs': 1700000000000,
                  },
                ],
                'failedActionItems': <Object?>[
                  <String, Object?>{
                    'pendingTxId': 'pending_old',
                    'actionType': 'dismiss',
                    'attemptCount': 3,
                    'lastError': 'Crash recovery exhausted',
                    'createdAtMs': 1700000050000,
                  },
                ],
              },
              'retryFailedQueueItems' => 2,
              'consumePendingNavigationIntent' => <String, Object?>{
                'action': 'viewDetails',
                'transactionId': 'confirmed_tx_9',
                'notificationId': 8899,
              },
              _ => null,
            };
          });

      final List<NativePendingAction> actions = await source
          .claimNextNativeActions(ownerToken: 'bg_1');
      expect(actions, hasLength(1));
      expect(actions.single.pendingTxId, 'pending_boc_1');
      expect(actions.single.actionType, NativeSmsActionType.accept);
      expect(actions.single.notificationId, 7711);
      expect(actions.single.attemptCount, 2);

      expect(
        await source.ackNativeAction(
          pendingTxId: 'pending_boc_1',
          ownerToken: 'bg_1',
          cancelNotification: true,
        ),
        isTrue,
      );

      final NativeQueueDiagnostics diag = await source.getQueueDiagnostics();
      expect(diag.queuedIncomingCount, 2);
      expect(diag.totalFailedCount, 2);
      expect(diag.hasFailures, isTrue);
      expect(diag.failedIncomingItems.single.sender, 'BOC');
      expect(
        diag.failedActionItems.single.actionType,
        NativeSmsActionType.dismiss,
      );

      expect(await source.retryFailedQueueItems(), 2);

      final NativeNotificationNavigationIntent? nav = await source
          .consumePendingNavigationIntent();
      expect(nav, isNotNull);
      expect(nav!.action, SmsConfirmationActionType.viewDetails);
      expect(nav.transactionId, 'confirmed_tx_9');
      expect(nav.notificationId, 8899);
    });

    test('passes canAccept, minor-unit formatting, added alert, and handles exceptions safely', () async {
      final List<MethodCall> calls = [];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(testMethodChannel, (MethodCall call) async {
            calls.add(call);
            return true;
          });

      const ParsedSmsTransaction tx = ParsedSmsTransaction(
        id: 'pending_tx_1',
        transactionType: SmsTransactionType.debit,
        amount: 2700.0,
        amountMinor: 270000,
        currency: 'LKR',
        bankName: 'Bank of Ceylon (BOC)',
        description: 'Online Transfer',
        rawSms: 'Online Transfer Debit Rs 2700.00 ...',
        confidence: 0.95,
      );

      expect(
        await source.showTransactionConfirmationNotification(
          tx,
          canAccept: true,
        ),
        isTrue,
      );
      expect(
        await source.showTransactionAddedNotification(
          transactionId: 'confirmed_1',
          title: 'Dhare – Transaction Added',
          body: 'LKR 2,700.00 debit recorded.',
        ),
        isTrue,
      );

      final Map<Object?, Object?> detectedArgs =
          calls[0].arguments as Map<Object?, Object?>;
      expect(detectedArgs['canAccept'], isTrue);
      expect(detectedArgs['amountMinor'], 270000);
      expect(
        detectedArgs['notificationBody'].toString(),
        contains('LKR 2,700.00 debit detected from Bank of Ceylon.'),
      );
      expect(calls[1].method, 'showTransactionAddedNotification');

      // Verify PlatformException fallback returns safe defaults cleanly.
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(testMethodChannel, (MethodCall call) async {
            throw PlatformException(code: 'ERR', message: 'boom');
          });

      expect(
        await source.claimNextIncomingBatch(ownerToken: 'main_1'),
        isEmpty,
      );
      expect(await source.reclaimStaleLeases(), 0);
      expect((await source.getQueueDiagnostics()).totalFailedCount, 0);
      expect(await source.consumePendingNavigationIntent(), isNull);
    });

    test(
      'drainRequests emits on native requestQueueDrain invocation',
      () async {
        int drainCount = 0;
        final sub = source.drainRequests.listen((_) {
          drainCount += 1;
        });
        addTearDown(sub.cancel);

        final ByteData encoded = const StandardMethodCodec().encodeMethodCall(
          const MethodCall('requestQueueDrain'),
        );
        await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .handlePlatformMessage(testMethodChannel.name, encoded, (_) {});

        await Future<void>.delayed(Duration.zero);
        expect(drainCount, 1);
      },
    );

    test('drainRequests preserves shared and external handlers across listen/cancel', () async {
      final List<String> sharedCalls = [];
      MethodChannelSmsNotificationSource.setSharedMethodCallHandler(
        testMethodChannel,
        (MethodCall call) async {
          sharedCalls.add(call.method);
          return 'handled:${call.method}';
        },
      );

      int drainCount = 0;
      final sub = source.drainRequests.listen((_) {
        drainCount += 1;
      });

      final ByteData drainMsg = const StandardMethodCodec().encodeMethodCall(
        const MethodCall('requestQueueDrain'),
      );
      final ByteData otherMsg = const StandardMethodCodec().encodeMethodCall(
        const MethodCall('customNativeCallback'),
      );

      await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(testMethodChannel.name, drainMsg, (_) {});

      Object? otherReply;
      await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(testMethodChannel.name, otherMsg, (
            ByteData? reply,
          ) {
            if (reply != null) {
              otherReply = const StandardMethodCodec().decodeEnvelope(reply);
            }
          });

      await Future<void>.delayed(Duration.zero);
      expect(drainCount, 1);
      expect(sharedCalls, ['customNativeCallback']);
      expect(otherReply, 'handled:customNativeCallback');

      // After cancelling drainRequests, shared handler remains active.
      await sub.cancel();
      Object? postCancelReply;
      await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(testMethodChannel.name, otherMsg, (
            ByteData? reply,
          ) {
            if (reply != null) {
              postCancelReply = const StandardMethodCodec().decodeEnvelope(
                reply,
              );
            }
          });
      expect(sharedCalls, ['customNativeCallback', 'customNativeCallback']);
      expect(postCancelReply, 'handled:customNativeCallback');

      // Also ensure cancelling never removes an external raw handler set
      // directly on the channel while drainRequests was active.
      MethodChannelSmsNotificationSource.setSharedMethodCallHandler(
        testMethodChannel,
        null,
      );
      final sub2 = source.drainRequests.listen((_) {});
      final List<String> externalCalls = [];
      testMethodChannel.setMethodCallHandler((MethodCall call) async {
        externalCalls.add(call.method);
        return 'external_ok';
      });
      await sub2.cancel();

      Object? externalReply;
      await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(testMethodChannel.name, otherMsg, (
            ByteData? reply,
          ) {
            if (reply != null) {
              externalReply = const StandardMethodCodec().decodeEnvelope(reply);
            }
          });
      expect(externalCalls, ['customNativeCallback']);
      expect(externalReply, 'external_ok');
    });

    test(
      'defensively validates negative counts and invalid notification IDs',
      () {
        expect(
          FailedIncomingQueueItem.tryFromMap(<String, Object?>{
            'queueId': 1,
            'sender': 'BOC',
            'attemptCount': -1,
            'createdAtMs': 1700000000000,
          }),
          isNull,
        );
        expect(
          FailedIncomingQueueItem.tryFromMap(<String, Object?>{
            'queueId': -5,
            'sender': 'BOC',
            'attemptCount': 1,
            'createdAtMs': 1700000000000,
          }),
          isNull,
        );
        expect(
          FailedIncomingQueueItem.tryFromMap(<String, Object?>{
            'queueId': 1,
            'sender': 'BOC',
            'attemptCount': 0,
            'createdAtMs': 1700000000000,
          }),
          isNotNull,
        );

        expect(
          FailedNativeActionItem.tryFromMap(<String, Object?>{
            'pendingTxId': 'tx_1',
            'actionType': 'accept',
            'attemptCount': -2,
            'createdAtMs': 1700000000000,
          }),
          isNull,
        );
        expect(
          FailedNativeActionItem.tryFromMap(<String, Object?>{
            'pendingTxId': 'tx_1',
            'actionType': 'dismiss',
            'attemptCount': 3,
            'createdAtMs': 1700000000000,
          }),
          isNotNull,
        );

        expect(
          NativePendingAction.tryFromMap(<String, Object?>{
            'pendingTxId': 'tx_1',
            'actionType': 'accept',
            'notificationId': 0,
            'createdAtMs': 1700000000000,
          }),
          isNull,
        );
        expect(
          NativePendingAction.tryFromMap(<String, Object?>{
            'pendingTxId': 'tx_1',
            'actionType': 'accept',
            'notificationId': 10,
            'attemptCount': -1,
            'createdAtMs': 1700000000000,
          }),
          isNull,
        );

        expect(
          NativeNotificationNavigationIntent.tryFromMap(<String, Object?>{
            'action': 'review',
            'transactionId': 'tx_1',
            'notificationId': 0,
          }),
          isNull,
        );
        expect(
          NativeNotificationNavigationIntent.tryFromMap(<String, Object?>{
            'action': 'review',
            'transactionId': 'tx_1',
            'notificationId': -9,
          }),
          isNull,
        );
        expect(
          NativeNotificationNavigationIntent.tryFromMap(<String, Object?>{
            'action': 'review',
            'transactionId': 'tx_1',
            'notificationId': 'not_an_int',
          }),
          isNull,
        );

        final NativeNotificationNavigationIntent? withoutNotifId =
            NativeNotificationNavigationIntent.tryFromMap(<String, Object?>{
              'action': 'viewDetails',
              'transactionId': 'tx_1',
            });
        expect(withoutNotifId, isNotNull);
        expect(withoutNotifId!.notificationId, isNull);

        expect(
          SmsConfirmationNotificationAction.tryFromMap(<String, Object?>{
            'action': 'review',
            'transactionId': 'tx_1',
            'notificationId': -1,
          }),
          isNull,
        );
      },
    );
  });

  group('FakeSmsNotificationSource persistent queue simulation', () {
    test(
      'enforces owner tokens, mutual exclusion, and failure recovery',
      () async {
        final FakeSmsNotificationSource fake = FakeSmsNotificationSource();
        addTearDown(fake.dispose);

        final IncomingSmsNotification stored = fake.enqueueIncomingForSync(
          IncomingSmsNotification(
            notificationKey: 'k1',
            packageName: 'com.android.mms',
            sender: 'BOC',
            body: 'Online Transfer Debit Rs 2700.00',
            receivedAt: DateTime(2026, 12, 5, 10, 30),
          ),
          emitLiveEvent: false,
        );
        expect(stored.queueId, isNotNull);

        expect(
          await fake.acquireSyncLease(
            engineKind: SmsEngineKind.main,
            ownerToken: 'owner_a',
          ),
          isTrue,
        );
        expect(
          await fake.acquireSyncLease(
            engineKind: SmsEngineKind.headless,
            ownerToken: 'owner_b',
          ),
          isFalse,
        );

        final List<IncomingSmsNotification> batch = await fake
            .claimNextIncomingBatch(ownerToken: 'owner_a');
        expect(batch, hasLength(1));

        expect(
          await fake.ackIncomingNotification(
            queueId: batch.single.queueId!,
            ownerToken: 'owner_b',
          ),
          isFalse,
        );
        expect(
          await fake.ackIncomingNotification(
            queueId: batch.single.queueId!,
            ownerToken: 'owner_a',
          ),
          isTrue,
        );

        // Enqueue Accept then conflicting Dismiss -> Accept wins.
        expect(
          fake.enqueueNativeActionForSync(
            NativePendingAction(
              pendingTxId: 'p1',
              actionType: NativeSmsActionType.accept,
              notificationId: 10,
              createdAt: DateTime(2026, 12, 5),
            ),
          ),
          isTrue,
        );
        expect(
          fake.enqueueNativeActionForSync(
            NativePendingAction(
              pendingTxId: 'p1',
              actionType: NativeSmsActionType.dismiss,
              notificationId: 10,
              createdAt: DateTime(2026, 12, 5),
            ),
          ),
          isFalse,
        );

        // Fail 3 times -> enters failed diagnostics and recovers on retry.
        for (int i = 0; i < 3; i++) {
          final List<NativePendingAction> claimed = await fake
              .claimNextNativeActions(ownerToken: 'owner_a');
          expect(claimed, hasLength(1));
          expect(
            await fake.failNativeAction(
              pendingTxId: 'p1',
              ownerToken: 'owner_a',
              error: 'Attempt $i failed',
            ),
            isTrue,
          );
        }
        final NativeQueueDiagnostics diag = await fake.getQueueDiagnostics();
        expect(diag.failedActionCount, 1);
        expect(await fake.retryFailedQueueItems(), 1);
        expect((await fake.getQueueDiagnostics()).queuedActionCount, 1);
      },
    );

    test('enqueueIncomingForSync reuses trimmed exactFingerprint and avoids body collisions in fallback', () async {
      final FakeSmsNotificationSource fake = FakeSmsNotificationSource();
      addTearDown(fake.dispose);

      final DateTime ts = DateTime(2026, 12, 5, 11, 0);

      // Explicit exactFingerprint is trimmed and reused for dedup.
      final IncomingSmsNotification explicitFirst = fake.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'k_exp_1',
          packageName: 'com.android.mms',
          sender: 'BOC',
          body: 'Online Transfer Debit Rs 100.00',
          exactFingerprint: '  native_sha256_abc  ',
          receivedAt: ts,
        ),
        emitLiveEvent: false,
      );
      expect(explicitFirst.exactFingerprint, 'native_sha256_abc');

      fake.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'k_exp_2',
          packageName: 'com.android.mms',
          sender: 'BOC',
          body: 'Online Transfer Debit Rs 200.00',
          exactFingerprint: 'native_sha256_abc',
          receivedAt: ts.add(const Duration(minutes: 1)),
        ),
        emitLiveEvent: false,
      );

      // Different bodies with identical notificationKey + timestamp must NOT collide.
      final IncomingSmsNotification bodyA = fake.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'k_shared',
          packageName: 'com.android.mms',
          sender: 'BOC',
          body: 'Online Transfer Debit Rs 500.00',
          receivedAt: ts,
        ),
        emitLiveEvent: false,
      );
      final IncomingSmsNotification bodyB = fake.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'k_shared',
          packageName: 'com.android.mms',
          sender: 'BOC',
          body: 'Online Transfer Debit Rs 750.00',
          receivedAt: ts,
        ),
        emitLiveEvent: false,
      );
      expect(bodyA.exactFingerprint, isNot(equals(bodyB.exactFingerprint)));

      // Untrimmed whitespace duplicate of bodyA is deduplicated.
      fake.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: '  k_shared  ',
          packageName: 'com.android.mms',
          sender: 'BOC',
          body: '  Online Transfer Debit Rs 500.00  ',
          receivedAt: ts,
        ),
        emitLiveEvent: false,
      );

      final NativeQueueDiagnostics diag = await fake.getQueueDiagnostics();
      expect(diag.queuedIncomingCount, 3);
    });

    test('claim operations require active matching lease (unleased, non-owner, released, and expired)', () async {
      DateTime now = DateTime(2026, 12, 5, 10, 0, 0);
      final FakeSmsNotificationSource fake = FakeSmsNotificationSource(
        clock: () => now,
      );
      addTearDown(fake.dispose);

      fake.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'k_lease_1',
          packageName: 'com.android.mms',
          sender: 'BOC',
          body: 'Online Transfer Debit Rs 1,200.00',
          receivedAt: now,
        ),
        emitLiveEvent: false,
      );
      expect(
        fake.enqueueNativeActionForSync(
          NativePendingAction(
            pendingTxId: 'p_lease_1',
            actionType: NativeSmsActionType.accept,
            notificationId: 21,
            createdAt: now,
          ),
        ),
        isTrue,
      );

      // 1. No active lease -> both claims return empty.
      expect(await fake.claimNextIncomingBatch(ownerToken: 'owner_a'), isEmpty);
      expect(await fake.claimNextNativeActions(ownerToken: 'owner_a'), isEmpty);

      // 2. Another owner holds the lease -> non-owner returns empty.
      expect(
        await fake.acquireSyncLease(
          engineKind: SmsEngineKind.main,
          ownerToken: 'owner_a',
        ),
        isTrue,
      );
      expect(await fake.claimNextIncomingBatch(ownerToken: 'owner_b'), isEmpty);
      expect(await fake.claimNextNativeActions(ownerToken: 'owner_b'), isEmpty);

      // 3. Released lease -> former owner returns empty.
      expect(await fake.releaseSyncLease('owner_a'), isTrue);
      expect(await fake.claimNextIncomingBatch(ownerToken: 'owner_a'), isEmpty);
      expect(await fake.claimNextNativeActions(ownerToken: 'owner_a'), isEmpty);

      // 4. Expired lease (120 seconds) -> returns empty until re-acquired.
      expect(
        await fake.acquireSyncLease(
          engineKind: SmsEngineKind.main,
          ownerToken: 'owner_a',
        ),
        isTrue,
      );
      now = now.add(const Duration(seconds: 120));
      expect(fake.activeLeaseOwner, isNull);
      expect(await fake.claimNextIncomingBatch(ownerToken: 'owner_a'), isEmpty);
      expect(await fake.claimNextNativeActions(ownerToken: 'owner_a'), isEmpty);

      // Re-acquiring succeeds and allows claiming both queues.
      expect(
        await fake.acquireSyncLease(
          engineKind: SmsEngineKind.main,
          ownerToken: 'owner_a',
        ),
        isTrue,
      );
      expect(
        await fake.claimNextIncomingBatch(ownerToken: 'owner_a'),
        hasLength(1),
      );
      expect(
        await fake.claimNextNativeActions(ownerToken: 'owner_a'),
        hasLength(1),
      );
    });

    test('forwards rejectIncomingNotification, retryRejectedQueueItems, and dismissRejectedQueueItem wire contracts and parses rejected diagnostics', () async {
      const MethodChannel testMethodChannel = MethodChannel(
        'com.example.finance_app/test_b48_methods',
      );
      final List<MethodCall> calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(testMethodChannel, (MethodCall call) async {
            calls.add(call);
            return switch (call.method) {
              'rejectIncomingNotification' => true,
              'retryRejectedQueueItems' => 2,
              'dismissRejectedQueueItem' => true,
              'getQueueDiagnostics' => <String, Object?>{
                'queuedIncomingCount': 0,
                'processingIncomingCount': 0,
                'failedIncomingCount': 0,
                'rejectedIncomingCount': 1,
                'queuedActionCount': 0,
                'processingActionCount': 0,
                'failedActionCount': 0,
                'failedIncomingItems': const <Object?>[],
                'rejectedIncomingItems': <Object?>[
                  <String, Object?>{
                    'queueId': 15,
                    'sender': 'BOC',
                    'rejectionReason': 'unverified_sender',
                    'detectedBankFormat': 'bankOfCeylon',
                    'createdAtMs': 1700000000000,
                    'rejectedAtMs': 1700000001000,
                  },
                ],
                'failedActionItems': const <Object?>[],
              },
              _ => null,
            };
          });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(testMethodChannel, null);
      });

      const MethodChannelSmsNotificationSource source =
          MethodChannelSmsNotificationSource(methodChannel: testMethodChannel);

      expect(
        await source.rejectIncomingNotification(
          queueId: 15,
          ownerToken: 'main_1',
          rejectionReason: 'unverified_sender',
          detectedBankFormat: 'bankOfCeylon',
        ),
        isTrue,
      );
      expect(calls.last.method, 'rejectIncomingNotification');
      expect(calls.last.arguments, <String, Object?>{
        'queueId': 15,
        'ownerToken': 'main_1',
        'rejectionReason': 'unverified_sender',
        'detectedBankFormat': 'bankOfCeylon',
      });

      final NativeQueueDiagnostics diag = await source.getQueueDiagnostics();
      expect(diag.rejectedIncomingCount, 1);
      expect(diag.hasRejectedItems, isTrue);
      expect(diag.rejectedIncomingItems.single.sender, 'BOC');
      expect(
        diag.rejectedIncomingItems.single.rejectionReason,
        NativeIncomingRejectionReason.unverifiedSender,
      );

      expect(await source.retryRejectedQueueItems(queueId: 15), 2);
      expect(calls.last.method, 'retryRejectedQueueItems');
      expect(calls.last.arguments, <String, Object?>{'queueId': 15});

      expect(await source.dismissRejectedQueueItem(queueId: 15), isTrue);
      expect(calls.last.method, 'dismissRejectedQueueItem');
      expect(calls.last.arguments, <String, Object?>{'queueId': 15});
    });
  });
}
