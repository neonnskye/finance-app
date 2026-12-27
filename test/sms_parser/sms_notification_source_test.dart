import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:finance_app/sms_parser/domain/models/incoming_sms_notification.dart';
import 'package:finance_app/sms_parser/domain/models/parsed_sms_transaction.dart';
import 'package:finance_app/sms_parser/domain/services/sms_notification_source.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('IncomingSmsNotification', () {
    test('supports value equality and consistent hashCode', () {
      final DateTime timestamp = DateTime(2026, 11, 18, 14, 22);
      final IncomingSmsNotification first = IncomingSmsNotification(
        notificationKey: '0|com.google.android.apps.messaging|1|null|100',
        packageName: 'com.google.android.apps.messaging',
        sender: 'BOC',
        body: 'Online Transfer Debit Rs 2700.00 From A/C No XXXXXXXXXX906.',
        receivedAt: timestamp,
      );
      final IncomingSmsNotification second = IncomingSmsNotification(
        notificationKey: '0|com.google.android.apps.messaging|1|null|100',
        packageName: 'com.google.android.apps.messaging',
        sender: 'BOC',
        body: 'Online Transfer Debit Rs 2700.00 From A/C No XXXXXXXXXX906.',
        receivedAt: timestamp,
      );
      final IncomingSmsNotification different = IncomingSmsNotification(
        notificationKey: '0|com.google.android.apps.messaging|2|null|100',
        packageName: 'com.google.android.apps.messaging',
        sender: 'BOC',
        body: 'Online Transfer Debit Rs 2700.00 From A/C No XXXXXXXXXX906.',
        receivedAt: timestamp,
      );

      expect(first, equals(second));
      expect(first.hashCode, equals(second.hashCode));
      expect(first, isNot(equals(different)));
    });

    test('tryFromMap parses valid int and ISO timestamps and trims fields', () {
      final int epochMillis = DateTime(
        2026,
        11,
        18,
        14,
        22,
      ).millisecondsSinceEpoch;
      final IncomingSmsNotification? fromInt =
          IncomingSmsNotification.tryFromMap(<Object?, Object?>{
            'notificationKey': ' key_1 ',
            'packageName': ' com.android.mms ',
            'sender': ' BOC ',
            'body': ' Debited LKR 500.00 ',
            'receivedAt': epochMillis,
          });

      expect(fromInt, isNotNull);
      expect(fromInt!.notificationKey, 'key_1');
      expect(fromInt.packageName, 'com.android.mms');
      expect(fromInt.sender, 'BOC');
      expect(fromInt.body, 'Debited LKR 500.00');
      expect(
        fromInt.receivedAt,
        DateTime.fromMillisecondsSinceEpoch(epochMillis),
      );

      final IncomingSmsNotification? fromIso =
          IncomingSmsNotification.tryFromMap(<Object?, Object?>{
            'notificationKey': 'key_2',
            'packageName': 'com.android.mms',
            'body': 'Credited Rs. 1,000.00',
            'receivedAt': '2026-11-18T09:05:00.000',
          });

      expect(fromIso, isNotNull);
      expect(fromIso!.sender, '');
      expect(fromIso.receivedAt, DateTime(2026, 11, 18, 9, 5));
    });

    test('tryFromMap returns null for malformed or incomplete payloads', () {
      expect(IncomingSmsNotification.tryFromMap(null), isNull);
      expect(IncomingSmsNotification.tryFromMap('invalid'), isNull);
      expect(IncomingSmsNotification.tryFromMap(<Object?, Object?>{}), isNull);
      expect(
        IncomingSmsNotification.tryFromMap(<Object?, Object?>{
          'notificationKey': '   ',
          'packageName': 'com.android.mms',
          'body': 'Hello',
          'receivedAt': 1000,
        }),
        isNull,
      );
      expect(
        IncomingSmsNotification.tryFromMap(<Object?, Object?>{
          'notificationKey': 'key_1',
          'packageName': 'com.android.mms',
          'sender': 123,
          'body': 'Hello',
          'receivedAt': 1000,
        }),
        isNull,
      );
      expect(
        IncomingSmsNotification.tryFromMap(<Object?, Object?>{
          'notificationKey': 'key_1',
          'packageName': 'com.android.mms',
          'body': 'Hello',
          'receivedAt': -1,
        }),
        isNull,
      );
    });

    test('effectiveTimestamp prioritizes messageTimestamp -> postTime -> receivedAt', () {
      final DateTime msgTime = DateTime(2026, 12, 5, 9, 0);
      final DateTime postTime = DateTime(2026, 12, 5, 9, 5);
      final DateTime receivedTime = DateTime(2026, 12, 5, 9, 10);

      final IncomingSmsNotification withAll = IncomingSmsNotification(
        notificationKey: 'k_all',
        packageName: 'com.android.mms',
        sender: 'BOC',
        body: 'Debit Rs 100.00',
        messageTimestamp: msgTime,
        postTime: postTime,
        receivedAt: receivedTime,
      );
      expect(withAll.effectiveTimestamp, msgTime);

      final IncomingSmsNotification withoutMessage = IncomingSmsNotification(
        notificationKey: 'k_post',
        packageName: 'com.android.mms',
        sender: 'BOC',
        body: 'Debit Rs 100.00',
        postTime: postTime,
        receivedAt: receivedTime,
      );
      expect(withoutMessage.effectiveTimestamp, postTime);

      final IncomingSmsNotification receivedOnly = IncomingSmsNotification(
        notificationKey: 'k_recv',
        packageName: 'com.android.mms',
        sender: 'BOC',
        body: 'Debit Rs 100.00',
        receivedAt: receivedTime,
      );
      expect(receivedOnly.effectiveTimestamp, receivedTime);
    });

    test('tryFromMap falls back to messageTimestampMs then postTimeMs when receivedAt is absent', () {
      final DateTime msgTime = DateTime(2026, 12, 5, 9, 0);
      final DateTime postTime = DateTime(2026, 12, 5, 9, 5);

      final IncomingSmsNotification? fromMessageTs =
          IncomingSmsNotification.tryFromMap(<Object?, Object?>{
            'notificationKey': 'k_msg',
            'packageName': 'com.android.mms',
            'sender': 'BOC',
            'body': 'Debit Rs 100.00',
            'messageTimestampMs': msgTime.millisecondsSinceEpoch,
            'postTimeMs': postTime.millisecondsSinceEpoch,
          });
      expect(fromMessageTs, isNotNull);
      expect(fromMessageTs!.receivedAt, msgTime);
      expect(fromMessageTs.effectiveTimestamp, msgTime);

      final IncomingSmsNotification? fromPostTime =
          IncomingSmsNotification.tryFromMap(<Object?, Object?>{
            'notificationKey': 'k_post_only',
            'packageName': 'com.android.mms',
            'sender': 'BOC',
            'body': 'Debit Rs 100.00',
            'postTimeMs': postTime.millisecondsSinceEpoch,
          });
      expect(fromPostTime, isNotNull);
      expect(fromPostTime!.receivedAt, postTime);
      expect(fromPostTime.effectiveTimestamp, postTime);

      expect(
        IncomingSmsNotification.tryFromMap(<Object?, Object?>{
          'notificationKey': 'k_no_ts',
          'packageName': 'com.android.mms',
          'sender': 'BOC',
          'body': 'Debit Rs 100.00',
        }),
        isNull,
      );
    });
  });

  group('MethodChannelSmsNotificationSource', () {
    const MethodChannel methodChannel = MethodChannel(
      'test/sms_notifications_methods',
    );
    const EventChannel eventChannel = EventChannel(
      'test/sms_notifications_events',
    );
    const MethodChannelSmsNotificationSource source =
        MethodChannelSmsNotificationSource(
          methodChannel: methodChannel,
          eventChannel: eventChannel,
        );

    tearDown(() {
      final TestDefaultBinaryMessenger messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(methodChannel, null);
      messenger.setMockStreamHandler(eventChannel, null);
    });

    test('returns false safely when no native plugin is registered', () async {
      expect(await source.isNotificationAccessEnabled(), isFalse);
      expect(await source.openNotificationAccessSettings(), isFalse);
      expect(await source.areAppNotificationsEnabled(), isFalse);
      expect(await source.requestAppNotificationsPermission(), isFalse);
      expect(
        await source.showTransactionConfirmationNotification(
          const ParsedSmsTransaction(
            id: 'tx_missing_plugin',
            transactionType: SmsTransactionType.debit,
            amount: 500.0,
            currency: 'LKR',
            bankName: 'BOC',
            description: 'Keells',
            rawSms: 'Debited LKR 500.00 at Keells.',
            confidence: 0.8,
          ),
        ),
        isFalse,
      );
      await source.dismissTransactionConfirmationNotification(
        'tx_missing_plugin',
      );
    });

    test('checks access and opens settings via MethodChannel', () async {
      final List<String> calls = [];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(methodChannel, (MethodCall call) async {
            calls.add(call.method);
            if (call.method == 'isNotificationAccessEnabled') {
              return true;
            }
            if (call.method == 'openNotificationAccessSettings') {
              return true;
            }
            return null;
          });

      expect(await source.isNotificationAccessEnabled(), isTrue);
      expect(await source.openNotificationAccessSettings(), isTrue);
      expect(calls, [
        'isNotificationAccessEnabled',
        'openNotificationAccessSettings',
      ]);
    });

    test('handles PlatformException cleanly in method calls', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(methodChannel, (MethodCall call) async {
            throw PlatformException(code: 'UNAVAILABLE', message: 'No access');
          });

      expect(await source.isNotificationAccessEnabled(), isFalse);
      expect(await source.openNotificationAccessSettings(), isFalse);
      expect(await source.areAppNotificationsEnabled(), isFalse);
      expect(await source.requestAppNotificationsPermission(), isFalse);
      expect(
        await source.showTransactionConfirmationNotification(
          const ParsedSmsTransaction(
            id: 'tx_missing_plugin',
            transactionType: SmsTransactionType.debit,
            amount: 500.0,
            currency: 'LKR',
            bankName: 'BOC',
            description: 'Keells',
            rawSms: 'Debited LKR 500.00 at Keells.',
            confidence: 0.8,
          ),
        ),
        isFalse,
      );
      await source.dismissTransactionConfirmationNotification(
        'tx_missing_plugin',
      );
    });

    test(
      'streams valid events and ignores malformed payloads and errors',
      () async {
        final int millis = DateTime(
          2026,
          11,
          20,
          11,
          15,
        ).millisecondsSinceEpoch;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockStreamHandler(
              eventChannel,
              MockStreamHandler.inline(
                onListen:
                    (Object? arguments, MockStreamHandlerEventSink events) {
                      events.success('malformed_string');
                      events.success(<Object?, Object?>{'body': 'missing_key'});
                      events.error(
                        code: 'STREAM_ERR',
                        message: 'Transient error',
                      );
                      events.success(<Object?, Object?>{
                        'notificationKey': 'k_valid',
                        'packageName': 'com.google.android.apps.messaging',
                        'sender': 'BOC',
                        'body': 'Online Transfer Debit Rs 2700.00.',
                        'receivedAt': millis,
                      });
                      events.endOfStream();
                    },
              ),
            );

        final List<IncomingSmsNotification> received = await source
            .incomingNotifications
            .toList();

        expect(received, hasLength(1));
        expect(received.single.notificationKey, 'k_valid');
        expect(received.single.sender, 'BOC');
      },
    );

    test(
      'default channels match Android NotificationListenerBridge contract',
      () async {
        const MethodChannelSmsNotificationSource defaultSource =
            MethodChannelSmsNotificationSource();
        const MethodChannel expectedMethodChannel = MethodChannel(
          'com.example.finance_app/sms_notifications_methods',
        );
        const EventChannel expectedEventChannel = EventChannel(
          'com.example.finance_app/sms_notifications_events',
        );

        final TestDefaultBinaryMessenger messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        addTearDown(() {
          messenger.setMockMethodCallHandler(expectedMethodChannel, null);
          messenger.setMockStreamHandler(expectedEventChannel, null);
        });

        messenger.setMockMethodCallHandler(expectedMethodChannel, (
          MethodCall call,
        ) async {
          if (call.method == 'isNotificationAccessEnabled') {
            return true;
          }
          if (call.method == 'openNotificationAccessSettings') {
            return true;
          }
          return null;
        });
        messenger.setMockStreamHandler(
          expectedEventChannel,
          MockStreamHandler.inline(
            onListen: (Object? arguments, MockStreamHandlerEventSink events) {
              events.success(<Object?, Object?>{
                'notificationKey':
                    '0|com.google.android.apps.messaging|1|null|0',
                'packageName': 'com.google.android.apps.messaging',
                'sender': 'BOC',
                'body': 'Online Transfer Credit Rs 600.00.',
                'receivedAt': 1763456520000,
              });
              events.endOfStream();
            },
          ),
        );

        expect(await defaultSource.isNotificationAccessEnabled(), isTrue);
        expect(await defaultSource.openNotificationAccessSettings(), isTrue);
        final List<IncomingSmsNotification> events = await defaultSource
            .incomingNotifications
            .toList();
        expect(events, hasLength(1));
        expect(events.single.sender, 'BOC');
      },
    );
  });

  group('FakeSmsNotificationSource', () {
    test(
      'simulates access status, settings navigation, and incoming events',
      () async {
        final FakeSmsNotificationSource fake = FakeSmsNotificationSource();
        addTearDown(fake.dispose);

        expect(await fake.isNotificationAccessEnabled(), isFalse);
        fake.setAccessEnabled(true);
        expect(await fake.isNotificationAccessEnabled(), isTrue);

        expect(await fake.openNotificationAccessSettings(), isTrue);
        expect(fake.openSettingsCallCount, 1);

        final List<IncomingSmsNotification> received = [];
        final StreamSubscription<IncomingSmsNotification> sub = fake
            .incomingNotifications
            .listen(received.add);
        addTearDown(sub.cancel);

        fake.emitRawPayload('invalid');
        fake.emitNotification(
          IncomingSmsNotification(
            notificationKey: 'fake_1',
            packageName: 'com.google.android.apps.messaging',
            sender: 'BOC',
            body: 'Online Transfer Credit Rs 600.00.',
            receivedAt: DateTime(2026, 11, 18, 9, 5),
          ),
        );

        await Future<void>.delayed(Duration.zero);
        expect(received, hasLength(1));
        expect(received.single.notificationKey, 'fake_1');
      },
    );

    test(
      'simulates confirmation notifications and Review/Dismiss actions',
      () async {
        final FakeSmsNotificationSource fake = FakeSmsNotificationSource(
          initialAccessEnabled: true,
          initialAppNotificationsEnabled: false,
        );
        addTearDown(fake.dispose);

        const ParsedSmsTransaction tx = ParsedSmsTransaction(
          id: 'tx_fake_1',
          transactionType: SmsTransactionType.debit,
          amount: 890.0,
          currency: 'LKR',
          bankName: 'PickMe',
          description: 'PickMe Ride',
          rawSms: 'PickMe: Paid LKR 890.00 for your ride.',
          confidence: 0.8,
        );

        expect(await fake.areAppNotificationsEnabled(), isFalse);
        expect(await fake.showTransactionConfirmationNotification(tx), isFalse);
        expect(fake.shownConfirmationNotifications, isEmpty);

        expect(await fake.requestAppNotificationsPermission(), isTrue);
        expect(fake.requestAppNotificationsPermissionCallCount, 1);
        expect(await fake.showTransactionConfirmationNotification(tx), isTrue);
        expect(fake.shownConfirmationNotifications, [tx]);

        final List<SmsConfirmationNotificationAction> actions = [];
        final StreamSubscription<SmsConfirmationNotificationAction> sub = fake
            .confirmationNotificationActions
            .listen(actions.add);
        addTearDown(sub.cancel);

        fake.emitConfirmationAction(
          const SmsConfirmationNotificationAction(
            action: SmsConfirmationActionType.review,
            transactionId: 'tx_fake_1',
            transaction: tx,
          ),
        );
        await fake.dismissTransactionConfirmationNotification('tx_fake_1');

        await Future<void>.delayed(Duration.zero);
        expect(actions, hasLength(1));
        expect(actions.single.action, SmsConfirmationActionType.review);
        expect(actions.single.transactionId, 'tx_fake_1');
        expect(fake.dismissedConfirmationNotificationIds, ['tx_fake_1']);
      },
    );
  });

  group('MethodChannel confirmation notifications and actions', () {
    const MethodChannel methodChannel = MethodChannel(
      'test/sms_confirm_methods',
    );
    const EventChannel eventChannel = EventChannel('test/sms_confirm_events');
    const EventChannel actionChannel = EventChannel('test/sms_confirm_actions');
    const MethodChannelSmsNotificationSource source =
        MethodChannelSmsNotificationSource(
          methodChannel: methodChannel,
          eventChannel: eventChannel,
          actionEventChannel: actionChannel,
        );

    tearDown(() {
      final TestDefaultBinaryMessenger messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(methodChannel, null);
      messenger.setMockStreamHandler(actionChannel, null);
    });

    test(
      'invokes show/dismiss notification methods and parses actions',
      () async {
        final List<MethodCall> calls = [];
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(methodChannel, (MethodCall call) async {
              calls.add(call);
              if (call.method == 'areAppNotificationsEnabled' ||
                  call.method == 'requestAppNotificationsPermission' ||
                  call.method == 'showTransactionConfirmationNotification') {
                return true;
              }
              return null;
            });

        const ParsedSmsTransaction tx = ParsedSmsTransaction(
          id: 'tx_mc_1',
          transactionType: SmsTransactionType.credit,
          amount: 2500.0,
          currency: 'LKR',
          bankName: 'FriMi',
          description: 'Cashback',
          rawSms: 'FriMi: Credited LKR 2,500.00 cashback.',
          confidence: 0.85,
        );

        expect(await source.areAppNotificationsEnabled(), isTrue);
        expect(await source.requestAppNotificationsPermission(), isTrue);
        expect(
          await source.showTransactionConfirmationNotification(tx),
          isTrue,
        );
        await source.dismissTransactionConfirmationNotification('tx_mc_1');

        expect(calls.map((MethodCall c) => c.method), [
          'areAppNotificationsEnabled',
          'requestAppNotificationsPermission',
          'showTransactionConfirmationNotification',
          'dismissTransactionConfirmationNotification',
        ]);

        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockStreamHandler(
              actionChannel,
              MockStreamHandler.inline(
                onListen:
                    (Object? arguments, MockStreamHandlerEventSink events) {
                      events.success('bad_payload');
                      events.success(<Object?, Object?>{
                        'action': 'unknown',
                        'transactionId': 'tx_mc_1',
                      });
                      events.success(<Object?, Object?>{
                        'action': 'review',
                        'transactionId': 'tx_mc_1',
                        'transaction': tx.toMap(),
                      });
                      events.success(<Object?, Object?>{
                        'action': 'dismiss',
                        'transactionId': 'tx_mc_1',
                      });
                      events.endOfStream();
                    },
              ),
            );

        final List<SmsConfirmationNotificationAction> actions = await source
            .confirmationNotificationActions
            .toList();
        expect(actions, hasLength(2));
        expect(actions[0].action, SmsConfirmationActionType.review);
        expect(actions[0].transaction?.id, 'tx_mc_1');
        expect(actions[1].action, SmsConfirmationActionType.dismiss);
        expect(actions[1].transactionId, 'tx_mc_1');
      },
    );

    test(
      'formats Dhare confirmation notification title and body for BOC',
      () async {
        Map<Object?, Object?>? capturedArgs;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(methodChannel, (MethodCall call) async {
              if (call.method == 'showTransactionConfirmationNotification') {
                capturedArgs = call.arguments as Map<Object?, Object?>?;
                return true;
              }
              return null;
            });

        const ParsedSmsTransaction bocTx = ParsedSmsTransaction(
          id: 'tx_boc_1',
          transactionType: SmsTransactionType.debit,
          amount: 2700.0,
          currency: 'LKR',
          bankName: 'Bank of Ceylon (BOC)',
          accountReference: 'XXXXXXXXXX906',
          availableBalance: 5779.13,
          description: 'Online Transfer',
          rawSms:
              'Online Transfer Debit Rs 2700.00 From A/C No XXXXXXXXXX906. '
              'Balance available Rs 5779.13 - Thank you for banking with BOC',
          confidence: 0.95,
        );

        expect(
          await source.showTransactionConfirmationNotification(bocTx),
          isTrue,
        );
        expect(capturedArgs, isNotNull);
        expect(
          capturedArgs!['notificationTitle'],
          'Dhare – Transaction Detected',
        );
        expect(
          capturedArgs!['notificationBody'],
          'LKR 2,700.00 debit detected from Bank of Ceylon.\n'
          'Description: Online Transfer',
        );
        expect(capturedArgs!['availableBalance'], 5779.13);
      },
    );

    test('serializes requiresConnectivity only when true in failIncomingNotification', () async {
      final List<Map<Object?, Object?>> calls = <Map<Object?, Object?>>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(methodChannel, (MethodCall call) async {
            if (call.method == 'failIncomingNotification') {
              calls.add(
                Map<Object?, Object?>.from(
                  call.arguments as Map<Object?, Object?>,
                ),
              );
              return true;
            }
            return null;
          });

      expect(
        await source.failIncomingNotification(
          queueId: 11,
          ownerToken: 'bg_worker_1',
          error: 'Local DB error',
        ),
        isTrue,
      );
      expect(
        await source.failIncomingNotification(
          queueId: 12,
          ownerToken: 'bg_worker_1',
          error: 'Cloud AI offline',
          requiresConnectivity: true,
        ),
        isTrue,
      );

      expect(calls, hasLength(2));
      expect(calls[0].containsKey('requiresConnectivity'), isFalse);
      expect(calls[1]['requiresConnectivity'], isTrue);
    });

    test(
      'parses observed debug sender headers safely from MethodChannel',
      () async {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(methodChannel, (MethodCall call) async {
              if (call.method == 'getObservedSenderHeaders') {
                return <Object?>[
                  <String, Object?>{
                    'rawSender': 'TEST-COMB',
                    'normalizedSender': 'TESTCOMB',
                    'packageName': 'com.samsung.android.messaging',
                    'senderSource': 'notification_title',
                    'capturedAtMs': 1700000000000,
                    'notificationChannelId': 'sms_channel_1',
                    'notificationCategory': 'msg',
                    'deviceModel': 'Samsung Galaxy A34 5G',
                    'androidVersion': '14',
                    'androidSdkInt': 34,
                    'observationCount': 3,
                    'contentCandidateFormat': 'commercialBankOfCeylon',
                  },
                  <String, Object?>{'malformed': true},
                ];
              }
              return null;
            });

        final List<ObservedNotificationSenderHeader> headers = await source
            .getObservedSenderHeaders();
        expect(headers, hasLength(1));
        expect(headers.single.rawSender, 'TEST-COMB');
        expect(headers.single.normalizedSender, 'TESTCOMB');
        expect(headers.single.packageName, 'com.samsung.android.messaging');
        expect(headers.single.senderSource, 'notification_title');
        expect(headers.single.notificationChannelId, 'sms_channel_1');
        expect(headers.single.notificationCategory, 'msg');
        expect(headers.single.deviceModel, 'Samsung Galaxy A34 5G');
        expect(headers.single.androidVersion, '14');
        expect(headers.single.androidSdkInt, 34);
        expect(headers.single.observationCount, 3);
        expect(
          headers.single.contentCandidateFormat?.name,
          'commercialBankOfCeylon',
        );
        expect(
          headers.single.capturedAt,
          DateTime.fromMillisecondsSinceEpoch(1700000000000),
        );
      },
    );
  });
}
