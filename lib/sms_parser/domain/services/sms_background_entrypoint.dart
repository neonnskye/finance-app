import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../data/database/app_database.dart';
import '../../../data/repositories/account_repository.dart';
import '../../../data/repositories/deferred_sms_repository.dart';
import '../../../data/repositories/learned_sms_template_repository.dart';
import '../../../data/repositories/pending_sms_repository.dart';
import '../../../data/repositories/sms_account_mapping_repository.dart';
import '../../../data/repositories/sms_sync_settings_repository.dart';
import '../../../data/repositories/transaction_repository.dart';
import '../models/llm_sms_interpretation.dart';
import 'llm_sms_api_client.dart';
import 'llm_sms_interpreter.dart';
import 'local_sms_template_matcher.dart';
import 'sms_notification_source.dart';
import 'sms_sync_processor.dart';

/// Platform channel used by the headless background isolate to exchange worker
/// context and report deterministic completion or failure to native WorkManager.
const MethodChannel smsBackgroundControlChannel = MethodChannel(
  'com.example.finance_app/sms_background_control',
);

/// Headless Dart entrypoint launched by `SmsSyncBackgroundWorker` via
/// `WorkManager` when the main UI `FlutterEngine` is unavailable.
///
/// Opens [AppDatabase], runs [SmsSyncProcessor] to drain queued notifications
/// and native actions into Drift, closes the database cleanly, and reports
/// completion or failure back to Android.
@pragma('vm:entry-point')
Future<void> smsSyncBackgroundMain() async {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();

  final AppDatabase database = AppDatabase();
  try {
    final DriftLearnedSmsTemplateRepository learnedTemplateRepository =
        DriftLearnedSmsTemplateRepository(database: database);
    const LlmBackendConfig backendConfig = LlmBackendConfig();
    final LlmSmsApiClient llmApiClient = backendConfig.isConfigured
        ? HttpLlmSmsApiClient(config: backendConfig)
        : const NoOpLlmSmsApiClient();
    final SmsSyncProcessor processor = SmsSyncProcessor(
      notificationSource: const MethodChannelSmsNotificationSource(),
      settingsRepository: DriftSmsSyncSettingsRepository(database: database),
      mappingRepository: DriftSmsAccountMappingRepository(database: database),
      pendingSmsRepository: DriftPendingSmsRepository(database: database),
      transactionRepository: DriftTransactionRepository(database: database),
      accountRepository: DriftAccountRepository(database: database),
      deferredSmsRepository: DriftDeferredSmsRepository(database: database),
      localTemplateMatcher: RepositoryLocalSmsTemplateMatcher(
        templateRepository: learnedTemplateRepository,
      ),
      learnedTemplateRepository: learnedTemplateRepository,
      llmSmsInterpreter: LlmSmsInterpreter(apiClient: llmApiClient),
    );
    await runHeadlessSmsBackgroundSync(processor: processor);
  } finally {
    await database.close();
  }
}

/// Executes a full headless background sync cycle using [processor] and
/// [controlChannel].
Future<bool> runHeadlessSmsBackgroundSync({
  required SmsSyncProcessor processor,
  MethodChannel controlChannel = smsBackgroundControlChannel,
}) {
  return runBackgroundSyncCycle(
    controlChannel: controlChannel,
    processor: (String workerToken) async {
      final SmsSyncCycleResult result = await processor.processPendingQueue(
        engineKind: SmsEngineKind.headless,
        ownerToken: workerToken,
        releaseLeaseOnFinish: false,
      );
      return result.processedCount;
    },
  );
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
