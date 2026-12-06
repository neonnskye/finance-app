import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:finance_app/sms_parser/domain/services/sms_background_entrypoint.dart';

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
}
