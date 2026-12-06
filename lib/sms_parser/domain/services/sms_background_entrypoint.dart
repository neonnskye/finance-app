import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Platform channel used by the headless background isolate to exchange worker
/// context and report deterministic completion or failure to native WorkManager.
const MethodChannel smsBackgroundControlChannel = MethodChannel(
  'com.example.finance_app/sms_background_control',
);

/// Headless Dart entrypoint launched by `SmsSyncBackgroundWorker` via
/// `WorkManager` when the main UI `FlutterEngine` is unavailable.
///
/// Sub-Phase 3B.1 initializes the background Flutter binding/plugins and
/// reports deterministic completion or failure back to Android without
/// consuming or discarding queued notifications (full processing logic is wired
/// in Sub-Phases 3B.2 and 3B.3).
@pragma('vm:entry-point')
Future<void> smsSyncBackgroundMain() async {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  await runBackgroundSyncCycle();
}

/// Executes a single coordinated background worker handshake and completion
/// cycle on [controlChannel].
Future<bool> runBackgroundSyncCycle({
  MethodChannel controlChannel = smsBackgroundControlChannel,
  Future<int> Function(String workerToken)? processor,
}) async {
  String workerToken = '';
  try {
    final Map<Object?, Object?>? context = await controlChannel
        .invokeMapMethod<Object?, Object?>('getWorkerContext');
    final Object? rawToken = context?['workerToken'];
    if (rawToken is String) {
      workerToken = rawToken.trim();
    }

    final int processedCount = processor == null
        ? 0
        : await processor(workerToken);

    await controlChannel.invokeMethod<bool>('reportBackgroundSyncComplete', {
      'workerToken': workerToken,
      'processedCount': processedCount,
      'success': true,
    });
    return true;
  } catch (error) {
    try {
      await controlChannel.invokeMethod<bool>('reportBackgroundSyncFailure', {
        'workerToken': workerToken,
        'error': error.toString(),
      });
    } on PlatformException {
      // Ignore secondary channel failure while tearing down background engine.
    } on MissingPluginException {
      // Ignore when running outside an attached Android background worker.
    }
    return false;
  }
}
