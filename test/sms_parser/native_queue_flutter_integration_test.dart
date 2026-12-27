import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:finance_app/data/repositories/account_repository.dart';
import 'package:finance_app/data/repositories/learned_sms_template_repository.dart';
import 'package:finance_app/data/repositories/pending_sms_repository.dart';
import 'package:finance_app/data/repositories/sms_account_mapping_repository.dart';
import 'package:finance_app/data/repositories/sms_sync_settings_repository.dart';
import 'package:finance_app/data/repositories/transaction_repository.dart';
import 'package:finance_app/domain/models/account.dart';
import 'package:finance_app/domain/models/currency.dart';
import 'package:finance_app/domain/models/learned_sms_template.dart';
import 'package:finance_app/domain/models/pending_sms_transaction.dart';
import 'package:finance_app/domain/models/sms_account_mapping.dart';
import 'package:finance_app/domain/models/sms_parsing_provenance.dart';
import 'package:finance_app/domain/models/sms_sync_settings.dart';
import 'package:finance_app/domain/models/transaction_record.dart';
import 'package:finance_app/sms_parser/domain/models/llm_sms_interpretation.dart';
import 'package:finance_app/sms_parser/domain/models/parsed_sms_transaction.dart';
import 'package:finance_app/sms_parser/domain/models/sms_bank_format.dart';
import 'package:finance_app/sms_parser/domain/services/bank_format_detector.dart';
import 'package:finance_app/sms_parser/domain/services/llm_sms_api_client.dart';
import 'package:finance_app/sms_parser/domain/services/llm_sms_interpreter.dart';
import 'package:finance_app/sms_parser/domain/services/local_sms_template_matcher.dart';
import 'package:finance_app/sms_parser/domain/services/sms_background_entrypoint.dart';
import 'package:finance_app/sms_parser/domain/services/sms_candidate_template_generator.dart';
import 'package:finance_app/sms_parser/domain/services/sms_notification_source.dart';
import 'package:finance_app/sms_parser/domain/services/sms_sync_processor.dart';
import 'package:finance_app/sms_parser/domain/services/sms_template_lifecycle_service.dart';
import 'package:finance_app/sms_parser/domain/services/sms_template_validator.dart';
import 'package:finance_app/sms_parser/domain/services/sms_transaction_parser.dart';
import 'package:finance_app/ui/features/sms_sync/view_models/sms_sync_coordinator.dart';

import 'test_trusted_sender_registry.dart';

class _NativeIncomingRow {
  _NativeIncomingRow({
    required this.queueId,
    required this.notificationKey,
    required this.packageName,
    required this.sender,
    required this.body,
    required this.messageTimestampMs,
    required this.postTimeMs,
    required this.exactFingerprint,
    required this.createdAtMs,
  });

  final int queueId;
  final String notificationKey;
  final String packageName;
  final String sender;
  final String body;
  final int? messageTimestampMs;
  final int postTimeMs;
  final String exactFingerprint;
  final int createdAtMs;

  String status = 'queued';
  String? ownerToken;
  int attemptCount = 0;
  int nextRetryAtMs = 0;
  bool requiresConnectivity = false;
  String? lastError;
  String? rejectionReason;
  String? detectedBankFormat;
  int? rejectedAtMs;

  Map<String, Object?> toClaimMap() => <String, Object?>{
    'queueId': queueId,
    'notificationKey': notificationKey,
    'packageName': packageName,
    'sender': sender,
    'body': body,
    'messageTimestampMs': messageTimestampMs,
    'postTimeMs': postTimeMs,
    'receivedAt': messageTimestampMs ?? postTimeMs,
    'exactFingerprint': exactFingerprint,
    'attemptCount': attemptCount,
    'createdAtMs': createdAtMs,
  };
}

class _NativeActionRow {
  _NativeActionRow({
    required this.pendingTxId,
    required this.actionType,
    required this.notificationId,
    required this.createdAtMs,
  });

  final String pendingTxId;
  final String actionType;
  final int notificationId;
  final int createdAtMs;

  String status = 'queued';
  String? ownerToken;
  int attemptCount = 0;
  int nextRetryAtMs = 0;
  bool requiresConnectivity = false;
  String? lastError;
  String? rejectionReason;
  String? detectedBankFormat;
  int? rejectedAtMs;

  Map<String, Object?> toClaimMap() => <String, Object?>{
    'pendingTxId': pendingTxId,
    'actionType': actionType,
    'notificationId': notificationId,
    'attemptCount': attemptCount,
    'createdAtMs': createdAtMs,
  };
}

/// Faithful in-process mirror of Android `NativeIncomingSmsQueueDb` +
/// `NotificationListenerBridge` + `SmsSyncBackgroundWorker` channel behavior.
class _SimulatedAndroidBridgeHarness {
  _SimulatedAndroidBridgeHarness({required this.clock});

  static const MethodChannel methodChannel = MethodChannel(
    'com.example.finance_app/test_b45b_methods',
  );
  static const EventChannel eventChannel = EventChannel(
    'com.example.finance_app/test_b45b_events',
  );
  static const EventChannel actionEventChannel = EventChannel(
    'com.example.finance_app/test_b45b_actions',
  );
  static const MethodChannel backgroundControlChannel = MethodChannel(
    'com.example.finance_app/test_b45b_bg_control',
  );

  final DateTime Function() clock;
  final List<_NativeIncomingRow> _incomingRows = <_NativeIncomingRow>[];
  final Map<String, _NativeActionRow> _actionRows =
      <String, _NativeActionRow>{};
  final Set<String> _knownFingerprints = <String>{};
  final List<Map<String, Object?>> _bufferedEventPayloads =
      <Map<String, Object?>>[];
  final List<Map<String, Object?>> _bufferedActionPayloads =
      <Map<String, Object?>>[];
  final List<Map<String, Object?>> shownConfirmationNotifications =
      <Map<String, Object?>>[];
  final List<Map<String, Object?>> shownAddedNotifications =
      <Map<String, Object?>>[];
  final List<String> cancelledNotificationTxIds = <String>[];
  final List<String> methodCallLog = <String>[];
  final List<bool> failedRequiresConnectivityLog = <bool>[];
  final List<({bool success, int processedCount, String? error})>
  backgroundCompletions =
      <({bool success, int processedCount, String? error})>[];

  int _nextQueueId = 1;
  String? _leaseOwner;
  int _leaseExpiresAtMs = 0;
  int maxConcurrentLeases = 0;
  String _activeWorkerToken = '';
  Map<String, Object?>? _pendingNavIntent;

  MockStreamHandlerEventSink? _incomingSink;
  MockStreamHandlerEventSink? _actionSink;

  void install() {
    final TestDefaultBinaryMessenger messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

    messenger.setMockMethodCallHandler(methodChannel, _handleMethodCall);
    messenger.setMockMethodCallHandler(
      backgroundControlChannel,
      _handleBackgroundControlCall,
    );

    messenger.setMockStreamHandler(
      eventChannel,
      MockStreamHandler.inline(
        onListen: (Object? args, MockStreamHandlerEventSink events) {
          _incomingSink = events;
          while (_bufferedEventPayloads.isNotEmpty) {
            events.success(_bufferedEventPayloads.removeAt(0));
          }
        },
        onCancel: (Object? args) {
          _incomingSink = null;
        },
      ),
    );

    messenger.setMockStreamHandler(
      actionEventChannel,
      MockStreamHandler.inline(
        onListen: (Object? args, MockStreamHandlerEventSink events) {
          _actionSink = events;
          _pendingNavIntent = null;
          while (_bufferedActionPayloads.isNotEmpty) {
            events.success(_bufferedActionPayloads.removeAt(0));
          }
        },
        onCancel: (Object? args) {
          _actionSink = null;
        },
      ),
    );
  }

  void uninstall() {
    final TestDefaultBinaryMessenger messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(methodChannel, null);
    messenger.setMockMethodCallHandler(backgroundControlChannel, null);
    messenger.setMockStreamHandler(eventChannel, null);
    messenger.setMockStreamHandler(actionEventChannel, null);
    MethodChannelSmsNotificationSource.setSharedMethodCallHandler(
      methodChannel,
      null,
    );
  }

  MethodChannelSmsNotificationSource createNotificationSource() {
    return const MethodChannelSmsNotificationSource(
      methodChannel: methodChannel,
      eventChannel: eventChannel,
      actionEventChannel: actionEventChannel,
    );
  }

  void setActiveWorkerToken(String token) {
    _activeWorkerToken = token;
  }

  /// Simulates Android `BankNotificationListenerService` +
  /// `NotificationListenerBridge.onIncomingNotificationCaptured`.
  bool simulateIncomingNotification({
    required String notificationKey,
    required String packageName,
    required String sender,
    required String body,
    DateTime? messageTimestamp,
    DateTime? postTime,
    bool emitToMainSinkIfForeground = true,
  }) {
    final int postTimeMs = (postTime ?? clock()).millisecondsSinceEpoch;
    final int? messageTsMs = messageTimestamp?.millisecondsSinceEpoch;
    final int effectiveTs = messageTsMs ?? postTimeMs;
    final String fingerprint =
        'fp_${notificationKey.trim()}|$effectiveTs|${body.trim()}';
    if (_knownFingerprints.contains(fingerprint)) {
      return false;
    }
    _knownFingerprints.add(fingerprint);

    final _NativeIncomingRow row = _NativeIncomingRow(
      queueId: _nextQueueId++,
      notificationKey: notificationKey.trim(),
      packageName: packageName.trim(),
      sender: sender.trim(),
      body: body.trim(),
      messageTimestampMs: messageTsMs,
      postTimeMs: postTimeMs,
      exactFingerprint: fingerprint,
      createdAtMs: clock().millisecondsSinceEpoch,
    );
    _incomingRows.add(row);

    final Map<String, Object?> payload = row.toClaimMap();
    if (emitToMainSinkIfForeground) {
      if (_incomingSink != null) {
        _incomingSink!.success(payload);
      } else {
        _bufferedEventPayloads.add(payload);
      }
    }
    return true;
  }

  /// Simulates `TransactionNotificationActionReceiver` broadcast (`accept`/`dismiss`).
  bool simulateNotificationActionBroadcast({
    required String transactionId,
    required String actionType,
    int notificationId = 1001,
    bool emitToMainSink = true,
  }) {
    if (_actionRows.containsKey(transactionId)) {
      return false;
    }
    final _NativeActionRow row = _NativeActionRow(
      pendingTxId: transactionId,
      actionType: actionType,
      notificationId: notificationId,
      createdAtMs: clock().millisecondsSinceEpoch,
    );
    _actionRows[transactionId] = row;

    final Map<String, Object?> payload = <String, Object?>{
      'action': actionType,
      'transactionId': transactionId,
      'notificationId': notificationId,
    };
    if (emitToMainSink) {
      if (_actionSink != null) {
        _actionSink!.success(payload);
      } else {
        _bufferedActionPayloads.add(payload);
      }
    }
    return true;
  }

  /// Simulates tapping a notification body (`review` or `viewDetails`) before
  /// or while Flutter runs.
  void simulateNavigationIntentTap({
    required String action,
    required String transactionId,
    int notificationId = 2002,
    Map<String, Object?>? transactionMap,
  }) {
    final Map<String, Object?> payload = <String, Object?>{
      'action': action,
      'transactionId': transactionId,
      'notificationId': notificationId,
      'transaction': ?transactionMap,
    };
    if (_actionSink != null) {
      _pendingNavIntent = null;
      _actionSink!.success(payload);
    } else {
      _pendingNavIntent = payload;
      _bufferedActionPayloads.add(payload);
    }
  }

  /// Simulates WorkManager `nudgeMainEngineDrain()` invoking `requestQueueDrain`.
  Future<void> nudgeMainEngineDrain() async {
    final ByteData callBytes = const StandardMethodCodec().encodeMethodCall(
      const MethodCall('requestQueueDrain'),
    );
    await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .handlePlatformMessage(methodChannel.name, callBytes, (_) {});
  }

  List<_NativeIncomingRow> get remainingIncomingRows =>
      List.unmodifiable(_incomingRows);

  List<_NativeActionRow> get remainingActionRows =>
      List.unmodifiable(_actionRows.values);

  String? get activeLeaseOwner => _activeLease() ? _leaseOwner : null;

  bool _activeLease() =>
      _leaseOwner != null && _leaseExpiresAtMs > clock().millisecondsSinceEpoch;

  Future<Object?> _handleBackgroundControlCall(MethodCall call) async {
    methodCallLog.add('bg:${call.method}');
    switch (call.method) {
      case 'getWorkerContext':
        return <String, Object?>{'workerToken': _activeWorkerToken};
      case 'reportBackgroundSyncComplete':
        final Map<Object?, Object?> args =
            call.arguments as Map<Object?, Object?>;
        if (args['workerToken'] != _activeWorkerToken) {
          return false;
        }
        backgroundCompletions.add((
          success: args['success'] == true,
          processedCount: (args['processedCount'] as int?) ?? 0,
          error: null,
        ));
        return true;
      case 'reportBackgroundSyncFailure':
        final Map<Object?, Object?> args =
            call.arguments as Map<Object?, Object?>;
        if (args['workerToken'] != _activeWorkerToken) {
          return false;
        }
        backgroundCompletions.add((
          success: false,
          processedCount: 0,
          error: args['error']?.toString(),
        ));
        return true;
    }
    return null;
  }

  Future<Object?> _handleMethodCall(MethodCall call) async {
    methodCallLog.add(call.method);
    final int nowMs = clock().millisecondsSinceEpoch;
    final Map<Object?, Object?> args =
        (call.arguments as Map<Object?, Object?>?) ??
        const <Object?, Object?>{};

    switch (call.method) {
      case 'isNotificationAccessEnabled':
        return true;
      case 'areAppNotificationsEnabled':
        return true;
      case 'requestAppNotificationsPermission':
        return true;
      case 'showTransactionConfirmationNotification':
        shownConfirmationNotifications.add(
          args.map((Object? k, Object? v) => MapEntry(k.toString(), v)),
        );
        return true;
      case 'showTransactionAddedNotification':
        shownAddedNotifications.add(
          args.map((Object? k, Object? v) => MapEntry(k.toString(), v)),
        );
        return true;
      case 'dismissTransactionConfirmationNotification':
        final String? txId = args['transactionId']?.toString();
        if (txId != null && txId.isNotEmpty) {
          cancelledNotificationTxIds.add(txId);
        }
        return null;
      case 'acquireSyncLease':
        final String owner = (args['ownerToken'] as String?)?.trim() ?? '';
        if (owner.isEmpty) {
          return false;
        }
        if (!_activeLease() || _leaseOwner == owner) {
          _leaseOwner = owner;
          _leaseExpiresAtMs = nowMs + 120000;
          if (maxConcurrentLeases < 1) {
            maxConcurrentLeases = 1;
          }
          return true;
        }
        return false;
      case 'renewSyncLease':
        final String owner = (args['ownerToken'] as String?)?.trim() ?? '';
        if (_activeLease() && _leaseOwner == owner) {
          _leaseExpiresAtMs = nowMs + 120000;
          return true;
        }
        return false;
      case 'releaseSyncLease':
        final String owner = (args['ownerToken'] as String?)?.trim() ?? '';
        if (_leaseOwner == owner) {
          _leaseOwner = null;
          _leaseExpiresAtMs = 0;
          return true;
        }
        return false;
      case 'reclaimStaleLeases':
        return 0;
      case 'claimNextIncomingBatch':
        final String owner = (args['ownerToken'] as String?)?.trim() ?? '';
        final int limit = (args['limit'] as int?) ?? 20;
        if (!_activeLease() || _leaseOwner != owner) {
          return <Object?>[];
        }
        final List<Map<String, Object?>> batch = <Map<String, Object?>>[];
        for (final _NativeIncomingRow row in _incomingRows) {
          if (batch.length >= limit) {
            break;
          }
          if (row.status == 'queued' && row.nextRetryAtMs <= nowMs) {
            row.status = 'processing';
            row.ownerToken = owner;
            batch.add(row.toClaimMap());
          }
        }
        return batch;
      case 'ackIncomingNotification':
        final int queueId = args['queueId'] as int;
        final String owner = (args['ownerToken'] as String?)?.trim() ?? '';
        final int idx = _incomingRows.indexWhere(
          (_NativeIncomingRow r) =>
              r.queueId == queueId &&
              r.status == 'processing' &&
              r.ownerToken == owner,
        );
        if (idx < 0) {
          return false;
        }
        _incomingRows.removeAt(idx);
        return true;
      case 'rejectIncomingNotification':
        final int queueId = args['queueId'] as int;
        final String owner = (args['ownerToken'] as String?)?.trim() ?? '';
        final String reason =
            (args['rejectionReason'] as String?)?.trim() ?? '';
        final String? bankFormat = (args['detectedBankFormat'] as String?)
            ?.trim();
        if (reason.isEmpty) {
          return false;
        }
        for (final _NativeIncomingRow r in _incomingRows) {
          if (r.queueId == queueId &&
              r.status == 'processing' &&
              r.ownerToken == owner) {
            r.status = 'rejected';
            r.ownerToken = null;
            r.nextRetryAtMs = 0;
            r.requiresConnectivity = false;
            r.rejectionReason = reason;
            r.detectedBankFormat = bankFormat != null && bankFormat.isNotEmpty
                ? bankFormat
                : null;
            r.rejectedAtMs = nowMs;
            r.lastError = reason;
            return true;
          }
        }
        return false;
      case 'failIncomingNotification':
        final int queueId = args['queueId'] as int;
        final String owner = (args['ownerToken'] as String?)?.trim() ?? '';
        final String error = (args['error'] as String?) ?? 'Failed';
        final bool requiresConnectivity =
            (args['requiresConnectivity'] as bool?) ?? false;
        failedRequiresConnectivityLog.add(requiresConnectivity);
        for (final _NativeIncomingRow r in _incomingRows) {
          if (r.queueId == queueId &&
              r.status == 'processing' &&
              r.ownerToken == owner) {
            r.attemptCount += 1;
            r.ownerToken = null;
            r.lastError = error.trim();
            if (r.attemptCount >= 3) {
              r.status = 'failed';
              r.nextRetryAtMs = 0;
              r.requiresConnectivity = false;
            } else {
              r.status = 'queued';
              r.requiresConnectivity = requiresConnectivity;
              final int backoffMs = r.attemptCount == 1 ? 10000 : 60000;
              r.nextRetryAtMs = nowMs + backoffMs;
            }
            return true;
          }
        }
        return false;
      case 'claimNextNativeActions':
        final String owner = (args['ownerToken'] as String?)?.trim() ?? '';
        final int limit = (args['limit'] as int?) ?? 20;
        if (!_activeLease() || _leaseOwner != owner) {
          return <Object?>[];
        }
        final List<Map<String, Object?>> batch = <Map<String, Object?>>[];
        for (final _NativeActionRow row in _actionRows.values) {
          if (batch.length >= limit) {
            break;
          }
          if (row.status == 'queued' && row.nextRetryAtMs <= nowMs) {
            row.status = 'processing';
            row.ownerToken = owner;
            batch.add(row.toClaimMap());
          }
        }
        return batch;
      case 'ackNativeAction':
        final String txId = (args['pendingTxId'] as String?)?.trim() ?? '';
        final String owner = (args['ownerToken'] as String?)?.trim() ?? '';
        final bool cancelNotification =
            (args['cancelNotification'] as bool?) ?? true;
        final _NativeActionRow? row = _actionRows[txId];
        if (row == null ||
            row.status != 'processing' ||
            row.ownerToken != owner) {
          return false;
        }
        _actionRows.remove(txId);
        if (cancelNotification) {
          cancelledNotificationTxIds.add(txId);
        }
        return true;
      case 'failNativeAction':
        final String txId = (args['pendingTxId'] as String?)?.trim() ?? '';
        final String owner = (args['ownerToken'] as String?)?.trim() ?? '';
        final String error = (args['error'] as String?) ?? 'Action failed';
        final _NativeActionRow? row = _actionRows[txId];
        if (row == null ||
            row.status != 'processing' ||
            row.ownerToken != owner) {
          return false;
        }
        row.attemptCount += 1;
        row.ownerToken = null;
        row.lastError = error.trim();
        row.status = row.attemptCount >= 3 ? 'failed' : 'queued';
        return true;
      case 'getQueueDiagnostics':
        return <String, Object?>{
          'queuedIncomingCount': _incomingRows
              .where((_NativeIncomingRow r) => r.status == 'queued')
              .length,
          'processingIncomingCount': _incomingRows
              .where((_NativeIncomingRow r) => r.status == 'processing')
              .length,
          'failedIncomingCount': _incomingRows
              .where((_NativeIncomingRow r) => r.status == 'failed')
              .length,
          'rejectedIncomingCount': _incomingRows
              .where((_NativeIncomingRow r) => r.status == 'rejected')
              .length,
          'queuedActionCount': _actionRows.values
              .where((_NativeActionRow r) => r.status == 'queued')
              .length,
          'processingActionCount': _actionRows.values
              .where((_NativeActionRow r) => r.status == 'processing')
              .length,
          'failedActionCount': _actionRows.values
              .where((_NativeActionRow r) => r.status == 'failed')
              .length,
          'failedIncomingItems': _incomingRows
              .where((_NativeIncomingRow r) => r.status == 'failed')
              .map(
                (_NativeIncomingRow r) => <String, Object?>{
                  'queueId': r.queueId,
                  'sender': r.sender,
                  'attemptCount': r.attemptCount,
                  'lastError': r.lastError,
                  'createdAtMs': r.createdAtMs,
                },
              )
              .toList(growable: false),
          'rejectedIncomingItems': _incomingRows
              .where((_NativeIncomingRow r) => r.status == 'rejected')
              .map(
                (_NativeIncomingRow r) => <String, Object?>{
                  'queueId': r.queueId,
                  'sender': r.sender,
                  'rejectionReason': r.rejectionReason,
                  'detectedBankFormat': r.detectedBankFormat,
                  'createdAtMs': r.createdAtMs,
                  'rejectedAtMs': r.rejectedAtMs,
                },
              )
              .toList(growable: false),
          'failedActionItems': <Object?>[],
        };
      case 'retryRejectedQueueItems':
        final int? targetQueueId = args['queueId'] as int?;
        int reset = 0;
        for (final _NativeIncomingRow r in _incomingRows) {
          if (r.status == 'rejected' &&
              (targetQueueId == null || r.queueId == targetQueueId)) {
            r.status = 'queued';
            r.attemptCount = 0;
            r.nextRetryAtMs = nowMs;
            r.lastError = null;
            r.rejectionReason = null;
            r.detectedBankFormat = null;
            r.rejectedAtMs = null;
            reset += 1;
          }
        }
        return reset;
      case 'dismissRejectedQueueItem':
        final int targetQueueId = args['queueId'] as int;
        final int idx = _incomingRows.indexWhere(
          (_NativeIncomingRow r) =>
              r.queueId == targetQueueId && r.status == 'rejected',
        );
        if (idx < 0) {
          return false;
        }
        _incomingRows.removeAt(idx);
        return true;
      case 'retryFailedQueueItems':
        int reset = 0;
        for (final _NativeIncomingRow r in _incomingRows) {
          if (r.status == 'failed') {
            r.status = 'queued';
            r.attemptCount = 0;
            r.nextRetryAtMs = nowMs;
            r.lastError = null;
            reset += 1;
          }
        }
        return reset;
      case 'consumePendingNavigationIntent':
        final Map<String, Object?>? intent = _pendingNavIntent;
        _pendingNavIntent = null;
        if (intent != null) {
          _bufferedActionPayloads.removeWhere(
            (Map<String, Object?> e) =>
                e['action'] == 'review' || e['action'] == 'viewDetails',
          );
        }
        return intent;
      case 'cleanupExpiredFailedQueueItems':
        return 0;
    }
    return null;
  }
}

class _FlakyPendingSmsRepository implements PendingSmsRepository {
  _FlakyPendingSmsRepository(this._delegate);

  final InMemoryPendingSmsRepository _delegate;
  bool failNextInsert = false;

  @override
  Future<PendingSmsTransaction?> findRecentSimilar({
    required String bankName,
    required String transactionType,
    required int amountMinor,
    required String currency,
    String? accountReference,
    String? matchedAccountId,
    required DateTime occurredAt,
    required String excludeFingerprint,
    Duration window = const Duration(minutes: 5),
  }) => _delegate.findRecentSimilar(
    bankName: bankName,
    transactionType: transactionType,
    amountMinor: amountMinor,
    currency: currency,
    accountReference: accountReference,
    matchedAccountId: matchedAccountId,
    occurredAt: occurredAt,
    excludeFingerprint: excludeFingerprint,
    window: window,
  );

  @override
  Future<PendingSmsTransaction?> getById(String id) => _delegate.getById(id);

  @override
  Future<List<PendingSmsTransaction>> getPendingTransactions({
    PendingSmsStatus? status,
  }) => _delegate.getPendingTransactions(status: status);

  @override
  Future<bool> insertIfAbsent(PendingSmsTransaction pending) {
    if (failNextInsert) {
      failNextInsert = false;
      throw StateError('Simulated Drift SQLITE_BUSY write failure');
    }
    return _delegate.insertIfAbsent(pending);
  }

  @override
  Future<bool> markDismissed(String id, {DateTime? resolvedAt}) =>
      _delegate.markDismissed(id, resolvedAt: resolvedAt);

  @override
  Future<int> scrubExpiredRawSms(DateTime cutoff) =>
      _delegate.scrubExpiredRawSms(cutoff);
}

class _FakeCloudLlmClient implements LlmSmsApiClient {
  _FakeCloudLlmClient(this.handler);

  LlmApiResult Function(String redactedBody, SmsBankFormat trustedFormat)
  handler;
  int requestCount = 0;

  @override
  bool get isAvailable => true;

  @override
  Future<LlmApiResult> interpretSms({
    required String idempotencyKey,
    required String redactedBody,
    required String sanitizedSender,
    required SmsBankFormat trustedBankFormat,
    required DateTime notificationReceivedAt,
    String? expectedCurrencyHint,
    String? requestedModel,
  }) async {
    requestCount += 1;
    return handler(redactedBody, trustedBankFormat);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Phase B4.5B — Native Android Queue <-> Flutter Integration', () {
    late DateTime now;
    late _SimulatedAndroidBridgeHarness bridge;
    late InMemoryAccountRepository accountRepo;
    late InMemoryPendingSmsRepository pendingBaseRepo;
    late _FlakyPendingSmsRepository pendingRepo;
    late InMemoryTransactionRepository txRepo;
    late InMemorySmsSyncSettingsRepository settingsRepo;
    late InMemorySmsAccountMappingRepository mappingRepo;
    late InMemoryLearnedSmsTemplateRepository templateRepo;
    late _FakeCloudLlmClient llmClient;
    late MethodChannelSmsNotificationSource source;
    late SmsTransactionParser strictParser;
    late SmsSyncProcessor processor;

    setUp(() async {
      now = DateTime(2026, 12, 21, 10, 0);
      bridge = _SimulatedAndroidBridgeHarness(clock: () => now)..install();
      accountRepo = InMemoryAccountRepository(
        initialAccounts: const [
          Account(
            id: 'acc_boc',
            name: 'Bank of Ceylon',
            subtitle: 'Savings •••• 0906',
            color: Color(0xFFF59E0B),
            balanceMinor: 1000000, // LKR 10,000.00
            currency: Currency.lkr,
          ),
        ],
      );
      pendingBaseRepo = InMemoryPendingSmsRepository();
      pendingRepo = _FlakyPendingSmsRepository(pendingBaseRepo);
      txRepo = InMemoryTransactionRepository(
        accountRepository: accountRepo,
        pendingSmsRepository: pendingBaseRepo,
      );
      settingsRepo = InMemorySmsSyncSettingsRepository(
        initialSettings: SmsSyncSettings(
          isEnabled: true,
          syncMode: SmsSyncMode.review,
          minAutoSyncConfidence: 0.85,
          bocEnabled: true,
          showPostRecordAlerts: true,
          rawSmsRetentionDays: 7,
          updatedAt: now,
        ),
      );
      mappingRepo = InMemorySmsAccountMappingRepository(
        initial: [
          SmsAccountMapping(
            id: 'map_boc_906',
            bankFormat: SmsBankFormat.bankOfCeylon.name,
            accountReferenceNormalized: 'XXXXXXXXXX906',
            accountId: 'acc_boc',
            allowAutoSync: true,
            createdAt: now,
          ),
          SmsAccountMapping(
            id: 'map_boc_xx9906',
            bankFormat: SmsBankFormat.bankOfCeylon.name,
            accountReferenceNormalized: 'XX9906',
            accountId: 'acc_boc',
            allowAutoSync: true,
            createdAt: now,
          ),
        ],
      );
      templateRepo = InMemoryLearnedSmsTemplateRepository();
      llmClient = _FakeCloudLlmClient(
        (String redactedBody, SmsBankFormat bank) => const LlmApiResult.success(
          LlmInterpretationApiResponse(
            modelIdentifier: 'mock/b45b-test-model',
            durationMs: 18,
            extraction: LlmExtractionPayload(
              transactionType: 'debit',
              amount: 3450.0,
              currency: 'LKR',
              accountReference: null,
              description: 'Ceylon Roasters',
              transactionDate: '2026-12-21',
              extractionConfidence: 0.96,
            ),
          ),
        ),
      );
      source = bridge.createNotificationSource();
      strictParser = SmsTransactionParser(
        formatDetector: BankFormatDetector(
          senderRegistry: buildSyntheticSevenBankRegistry(),
        ),
      );
      processor = SmsSyncProcessor(
        notificationSource: source,
        settingsRepository: settingsRepo,
        mappingRepository: mappingRepo,
        pendingSmsRepository: pendingRepo,
        transactionRepository: txRepo,
        accountRepository: accountRepo,
        localTemplateMatcher: RepositoryLocalSmsTemplateMatcher(
          templateRepository: templateRepo,
        ),
        learnedTemplateRepository: templateRepo,
        llmSmsInterpreter: LlmSmsInterpreter(
          apiClient: llmClient,
          formatDetector: strictParser.formatDetector,
        ),
        parser: strictParser,
        clock: () => now,
      );
    });

    tearDown(() {
      bridge.uninstall();
    });

    test('1. Foreground running Flutter receives EventChannel SMS, persists pending Review First tx, acks native row, and commits on native Accept action', () async {
      final SmsSyncCoordinator coordinator = SmsSyncCoordinator(
        notificationSource: source,
        settingsRepository: settingsRepo,
        mappingRepository: mappingRepo,
        pendingSmsRepository: pendingRepo,
        transactionRepository: txRepo,
        accountRepository: accountRepo,
        learnedTemplateRepository: templateRepo,
        processor: processor,
        clock: () => now,
      );
      addTearDown(coordinator.dispose);

      await coordinator.initialize();
      expect(coordinator.pendingTransactions, isEmpty);

      final bool enqueued = bridge.simulateIncomingNotification(
        notificationKey: 'nk_fg_1',
        packageName: 'com.google.android.apps.messaging',
        sender: SyntheticTestSenders.boc,
        body:
            'Online Transfer Debit Rs 2700.00 From A/C No XXXXXXXXXX906. '
            'Balance available Rs 7300.00 - Thank you for banking with BOC',
        messageTimestamp: now,
      );
      expect(enqueued, isTrue);

      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(coordinator.pendingTransactions, hasLength(1));
      final PendingSmsTransaction pending =
          coordinator.pendingTransactions.single;
      expect(pending.parsingSource, SmsParsingSource.deterministic);
      expect(pending.amountMinor, 270000);
      expect(bridge.remainingIncomingRows, isEmpty);
      expect(bridge.activeLeaseOwner, isNull);
      expect(bridge.shownConfirmationNotifications, hasLength(1));
      expect(bridge.shownConfirmationNotifications.single['canAccept'], isTrue);
      expect(await txRepo.getTransactions(), isEmpty);

      // User taps native "Accept" action on notification.
      bridge.simulateNotificationActionBroadcast(
        transactionId: pending.id,
        actionType: 'accept',
        notificationId: 7001,
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(bridge.remainingActionRows, isEmpty);
      expect(bridge.cancelledNotificationTxIds, contains(pending.id));
      final List<TransactionRecord> txns = await txRepo.getTransactions();
      expect(txns, hasLength(1));
      expect(txns.single.source, TransactionSource.smsAccept);
      expect(
        (await accountRepo.getAccountById('acc_boc'))!.balanceMinor,
        730000,
      );
    });

    test('2. Engine startup recovers pre-existing queued rows and buffered events without dropping or duplicating SMS', () async {
      // SMS arrives while Android UI / EventSink is still starting up.
      bridge.simulateIncomingNotification(
        notificationKey: 'nk_cold_1',
        packageName: 'com.google.android.apps.messaging',
        sender: SyntheticTestSenders.boc,
        body:
            'Online Transfer Debit Rs 1500.00 From A/C No XXXXXXXXXX906. '
            'Balance available Rs 8500.00 - Thank you for banking with BOC',
        messageTimestamp: now,
      );
      // Exact same message reposted by status bar -> native dedupe drops it.
      final bool dupEnqueued = bridge.simulateIncomingNotification(
        notificationKey: 'nk_cold_1',
        packageName: 'com.google.android.apps.messaging',
        sender: SyntheticTestSenders.boc,
        body:
            'Online Transfer Debit Rs 1500.00 From A/C No XXXXXXXXXX906. '
            'Balance available Rs 8500.00 - Thank you for banking with BOC',
        messageTimestamp: now,
        postTime: now.add(const Duration(seconds: 3)),
      );
      expect(dupEnqueued, isFalse);
      expect(bridge.remainingIncomingRows, hasLength(1));

      final SmsSyncCoordinator coordinator = SmsSyncCoordinator(
        notificationSource: source,
        settingsRepository: settingsRepo,
        mappingRepository: mappingRepo,
        pendingSmsRepository: pendingRepo,
        transactionRepository: txRepo,
        accountRepository: accountRepo,
        learnedTemplateRepository: templateRepo,
        processor: processor,
        clock: () => now,
      );
      addTearDown(coordinator.dispose);

      await coordinator.initialize();
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(coordinator.pendingTransactions, hasLength(1));
      expect(coordinator.pendingTransactions.single.amountMinor, 150000);
      expect(bridge.remainingIncomingRows, isEmpty);
    });

    test('3. Background headless worker drains Auto-Sync deterministic, approved learned template, and Cloud LLM SMS while keeping Cloud LLM strictly manual Review First', () async {
      // Enable Auto-Sync on settings & mapping to prove deterministic auto-records
      // while Cloud LLM STILL stays in manual Review First with canAccept=false.
      await settingsRepo.saveSettings(
        SmsSyncSettings(
          isEnabled: true,
          syncMode: SmsSyncMode.autoSync,
          minAutoSyncConfidence: 0.80,
          bocEnabled: true,
          showPostRecordAlerts: true,
          rawSmsRetentionDays: 7,
          updatedAt: now,
        ),
      );

      // Seed an approved learned template for a second BOC format.
      final SmsCandidateTemplateGenerator generator =
          SmsCandidateTemplateGenerator(
            templateRepository: templateRepo,
            senderRegistry: strictParser.formatDetector.senderRegistry,
            formatDetector: strictParser.formatDetector,
            clock: () => now,
          );
      final SmsTemplateLifecycleService lifecycle = SmsTemplateLifecycleService(
        templateRepository: templateRepo,
        senderRegistry: strictParser.formatDetector.senderRegistry,
        validator: SmsTemplateValidator(
          senderRegistry: strictParser.formatDetector.senderRegistry,
        ),
        clock: () => now,
      );
      final DateTime tplOccurred1 = DateTime(2026, 12, 21, 9, 0);
      final DateTime tplOccurred2 = DateTime(2026, 12, 21, 9, 30);
      const String tplBody1 =
          'BOC Alert: Wallet Debit of LKR 1,000.00 on A/C XX9906 at Cafe A on 21/12/2026 09:00 Avl Bal LKR 99,000.00';
      const String tplBody2 =
          'BOC Alert: Wallet Debit of LKR 2,000.00 on A/C XX9906 at Cafe B on 21/12/2026 09:30 Avl Bal LKR 97,000.00';
      final CandidateGenerationResult genResult = await generator
          .generateAndSave(
            examples: [
              CandidateSmsExample(
                sender: SyntheticTestSenders.boc,
                body: tplBody1,
                receivedAt: tplOccurred1.add(const Duration(minutes: 2)),
                reviewedTransaction: ParsedSmsTransaction(
                  id: 'rev_1',
                  transactionType: SmsTransactionType.debit,
                  amount: 1000.0,
                  amountMinor: 100000,
                  currency: 'LKR',
                  bankName: SmsBankFormat.bankOfCeylon.bankName,
                  bankFormat: SmsBankFormat.bankOfCeylon,
                  accountReference: 'XX9906',
                  description: 'Cafe A',
                  availableBalanceMinor: 9900000,
                  occurredAt: tplOccurred1,
                  rawSms: tplBody1,
                  confidence: 0.92,
                ),
              ),
              CandidateSmsExample(
                sender: SyntheticTestSenders.boc,
                body: tplBody2,
                receivedAt: tplOccurred2.add(const Duration(minutes: 2)),
                reviewedTransaction: ParsedSmsTransaction(
                  id: 'rev_2',
                  transactionType: SmsTransactionType.debit,
                  amount: 2000.0,
                  amountMinor: 200000,
                  currency: 'LKR',
                  bankName: SmsBankFormat.bankOfCeylon.bankName,
                  bankFormat: SmsBankFormat.bankOfCeylon,
                  accountReference: 'XX9906',
                  description: 'Cafe B',
                  availableBalanceMinor: 9700000,
                  occurredAt: tplOccurred2,
                  rawSms: tplBody2,
                  confidence: 0.92,
                ),
              ),
            ],
          );
      expect(genResult.template, isNotNull, reason: genResult.rejectionReason);
      final LearnedSmsTemplate candidateTpl = genResult.template!;
      final TemplateLifecycleMutationResult approveResult = await lifecycle
          .approveAndActivate(
            templateId: candidateTpl.id,
            validationExamples: [
              TemplateValidationExample.positive(
                sender: SyntheticTestSenders.boc,
                body: tplBody1,
                expectedDirection: SmsTransactionType.debit,
                expectedAmountMinor: 100000,
                expectedCurrency: 'LKR',
                expectedAccountReference: 'XX9906',
                expectedDescription: 'Cafe A',
                expectedAvailableBalanceMinor: 9900000,
                expectedOccurredAt: tplOccurred1,
              ),
              TemplateValidationExample.positive(
                sender: SyntheticTestSenders.boc,
                body: tplBody2,
                expectedDirection: SmsTransactionType.debit,
                expectedAmountMinor: 200000,
                expectedCurrency: 'LKR',
                expectedAccountReference: 'XX9906',
                expectedDescription: 'Cafe B',
                expectedAvailableBalanceMinor: 9700000,
                expectedOccurredAt: tplOccurred2,
              ),
            ],
          );
      expect(
        approveResult.succeeded,
        isTrue,
        reason: approveResult.errorMessage,
      );

      // App in background -> enqueue 3 queued SMS without foreground sink:
      // (a) Deterministic BOC -> eligible for Auto-Sync
      // (b) Learned template BOC -> processed by local learned matcher
      // (c) Novel trusted BOC -> resolved directly by Cloud LLM (NEVER Auto-Sync!)
      bridge.simulateIncomingNotification(
        notificationKey: 'nk_bg_det',
        packageName: 'com.google.android.apps.messaging',
        sender: SyntheticTestSenders.boc,
        body:
            'Online Transfer Debit Rs 500.00 From A/C No XXXXXXXXXX906. '
            'Balance available Rs 9500.00 - Thank you for banking with BOC',
        messageTimestamp: now,
        emitToMainSinkIfForeground: false,
      );
      bridge.simulateIncomingNotification(
        notificationKey: 'nk_bg_tpl',
        packageName: 'com.google.android.apps.messaging',
        sender: SyntheticTestSenders.boc,
        body: 'BOC Alert: Wallet Debit of LKR 750.00 on A/C XX9906 at Bakery on 21/12/2026 09:45 Avl Bal LKR 96,250.00',
        messageTimestamp: now.add(const Duration(seconds: 5)),
        emitToMainSinkIfForeground: false,
      );
      bridge.simulateIncomingNotification(
        notificationKey: 'nk_bg_llm',
        packageName: 'com.google.android.apps.messaging',
        sender: SyntheticTestSenders.boc,
        body: 'BOC priority spending notice: LKR 3,450.00 deducted at Ceylon Roasters from account ending 906 on 21-12-2026.',
        messageTimestamp: now.add(const Duration(seconds: 10)),
        emitToMainSinkIfForeground: false,
      );

      const String workerToken = 'bg_worker_b45b_1';
      bridge.setActiveWorkerToken(workerToken);
      await source.acquireSyncLease(
        engineKind: SmsEngineKind.headless,
        ownerToken: workerToken,
      );

      final bool ok = await runHeadlessSmsBackgroundSync(
        processor: processor,
        controlChannel: _SimulatedAndroidBridgeHarness.backgroundControlChannel,
      );

      expect(ok, isTrue);
      // Headless entrypoint leaves lease release to native SmsSyncBackgroundWorker.finally.
      expect(bridge.activeLeaseOwner, workerToken);
      expect(bridge.backgroundCompletions, hasLength(1));
      expect(bridge.backgroundCompletions.single.success, isTrue);
      expect(bridge.remainingIncomingRows, isEmpty);
      expect(llmClient.requestCount, 1);

      // Deterministic SMS auto-recorded (500.00 -> Transaction Added notification shown).
      final List<TransactionRecord> txns = await txRepo.getTransactions();
      expect(txns, hasLength(1));
      expect(txns.single.amountMinor, 50000);
      expect(txns.single.source, TransactionSource.smsAuto);
      expect(bridge.shownAddedNotifications, hasLength(1));

      // Cloud LLM SMS MUST remain pending for manual review with canAccept == false!
      final List<PendingSmsTransaction> pendingRows = await pendingRepo
          .getPendingTransactions(status: PendingSmsStatus.pending);
      final PendingSmsTransaction llmPending = pendingRows.singleWhere(
        (PendingSmsTransaction p) =>
            p.parsingSource == SmsParsingSource.cloudLlm,
      );
      expect(llmPending.amountMinor, 345000);
      expect(
        bridge.shownConfirmationNotifications.any(
          (Map<String, Object?> m) =>
              m['id'] == llmPending.id && m['canAccept'] == false,
        ),
        isTrue,
      );
      // Auto-Sync NEVER creates a Cloud LLM transaction.
      expect(
        txns.any(
          (TransactionRecord r) => r.parsingSource == SmsParsingSource.cloudLlm,
        ),
        isFalse,
      );
    });

    test('4. Burst of multiple close-together notifications coalesces cleanly, flags similar duplicates, and never drops valid SMS', () async {
      final SmsSyncCoordinator coordinator = SmsSyncCoordinator(
        notificationSource: source,
        settingsRepository: settingsRepo,
        mappingRepository: mappingRepo,
        pendingSmsRepository: pendingRepo,
        transactionRepository: txRepo,
        accountRepository: accountRepo,
        learnedTemplateRepository: templateRepo,
        processor: processor,
        clock: () => now,
      );
      addTearDown(coordinator.dispose);

      await coordinator.initialize();

      // Fire 3 rapid EventChannel arrivals back-to-back within same tick.
      bridge.simulateIncomingNotification(
        notificationKey: 'nk_burst_1',
        packageName: 'com.google.android.apps.messaging',
        sender: SyntheticTestSenders.boc,
        body:
            'Online Transfer Debit Rs 800.00 From A/C No XXXXXXXXXX906. '
            'Balance available Rs 9200.00 - Thank you for banking with BOC',
        messageTimestamp: now,
      );
      // Distinct key + slightly different timestamp, same amount within 5m -> flagged possible duplicate!
      bridge.simulateIncomingNotification(
        notificationKey: 'nk_burst_2',
        packageName: 'com.google.android.apps.messaging',
        sender: SyntheticTestSenders.boc,
        body:
            'Online Transfer Debit Rs 800.00 From A/C No XXXXXXXXXX906. '
            'Balance available Rs 8400.00 - Thank you for banking with BOC',
        messageTimestamp: now.add(const Duration(seconds: 20)),
      );
      bridge.simulateIncomingNotification(
        notificationKey: 'nk_burst_3',
        packageName: 'com.google.android.apps.messaging',
        sender: SyntheticTestSenders.boc,
        body:
            'Online Transfer Debit Rs 1250.00 From A/C No XXXXXXXXXX906. '
            'Balance available Rs 7150.00 - Thank you for banking with BOC',
        messageTimestamp: now.add(const Duration(seconds: 40)),
      );

      await Future<void>.delayed(const Duration(milliseconds: 80));

      expect(bridge.maxConcurrentLeases, 1);
      expect(bridge.remainingIncomingRows, isEmpty);
      expect(coordinator.pendingTransactions, hasLength(3));
      expect(
        coordinator.pendingTransactions
            .where((PendingSmsTransaction p) => p.isPossibleDuplicate)
            .length,
        1,
      );
    });

    test('5. Transient processing failure prevents premature ack, respects backoff + requestQueueDrain retry, and honors lease ownership', () async {
      final SmsSyncCoordinator coordinator = SmsSyncCoordinator(
        notificationSource: source,
        settingsRepository: settingsRepo,
        mappingRepository: mappingRepo,
        pendingSmsRepository: pendingRepo,
        transactionRepository: txRepo,
        accountRepository: accountRepo,
        learnedTemplateRepository: templateRepo,
        processor: processor,
        clock: () => now,
      );
      addTearDown(coordinator.dispose);

      await coordinator.initialize();
      pendingRepo.failNextInsert = true;

      bridge.simulateIncomingNotification(
        notificationKey: 'nk_retry_1',
        packageName: 'com.google.android.apps.messaging',
        sender: SyntheticTestSenders.boc,
        body:
            'Online Transfer Debit Rs 2100.00 From A/C No XXXXXXXXXX906. '
            'Balance available Rs 7900.00 - Thank you for banking with BOC',
        messageTimestamp: now,
      );

      await Future<void>.delayed(const Duration(milliseconds: 50));

      // Failed persistence must NOT ack native row; attemptCount == 1 in backoff.
      expect(coordinator.pendingTransactions, isEmpty);
      expect(bridge.remainingIncomingRows, hasLength(1));
      expect(bridge.remainingIncomingRows.single.status, 'queued');
      expect(bridge.remainingIncomingRows.single.attemptCount, 1);

      // Wrong owner cannot ack or claim this native row.
      expect(
        await source.ackIncomingNotification(
          queueId: bridge.remainingIncomingRows.single.queueId,
          ownerToken: 'rogue_owner',
        ),
        isFalse,
      );

      // Before 10s backoff elapses, drain nudge does not prematurely re-claim.
      now = now.add(const Duration(seconds: 5));
      await bridge.nudgeMainEngineDrain();
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(coordinator.pendingTransactions, isEmpty);
      expect(bridge.remainingIncomingRows, hasLength(1));

      // After 10s backoff elapses, native requestQueueDrain succeeds cleanly!
      now = now.add(const Duration(seconds: 6));
      await bridge.nudgeMainEngineDrain();
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(coordinator.pendingTransactions, hasLength(1));
      expect(coordinator.pendingTransactions.single.amountMinor, 210000);
      expect(bridge.remainingIncomingRows, isEmpty);
    });

    test('6. Rejects malformed, OTP/login, and untrusted SMS without leaking raw SMS or secrets into queue diagnostics', () async {
      // 1. Untrusted sender containing tempting monetary words.
      bridge.simulateIncomingNotification(
        notificationKey: 'nk_untrusted',
        packageName: 'com.google.android.apps.messaging',
        sender: 'UNKNOWN-PROMO',
        body: 'Debited LKR 9999.00 from your wallet Bearer sk-secret-1234',
        messageTimestamp: now,
        emitToMainSinkIfForeground: false,
      );
      // 2. OTP from trusted BOC sender.
      bridge.simulateIncomingNotification(
        notificationKey: 'nk_otp',
        packageName: 'com.google.android.apps.messaging',
        sender: SyntheticTestSenders.boc,
        body: 'Your BOC OTP is 482910 for Rs 5000.00 payment. Do not share.',
        messageTimestamp: now.add(const Duration(seconds: 1)),
        emitToMainSinkIfForeground: false,
      );
      // 3. Trusted sender with malformed/missing amount.
      bridge.simulateIncomingNotification(
        notificationKey: 'nk_no_amount',
        packageName: 'com.google.android.apps.messaging',
        sender: SyntheticTestSenders.boc,
        body: 'Dear customer, please visit nearest BOC branch for KYC update.',
        messageTimestamp: now.add(const Duration(seconds: 2)),
        emitToMainSinkIfForeground: false,
      );

      final SmsSyncCycleResult cycle = await processor.processPendingQueue(
        engineKind: SmsEngineKind.main,
        ownerToken: 'main_sec_check',
        releaseLeaseOnFinish: true,
      );

      expect(cycle.incomingClaimed, 3);
      expect(cycle.incomingSkipped, 2);
      expect(cycle.incomingRejected, 1);
      expect(llmClient.requestCount, 0);
      expect(await pendingRepo.getPendingTransactions(), isEmpty);
      expect(await txRepo.getTransactions(), isEmpty);
      expect(bridge.remainingIncomingRows, hasLength(1));
      final NativeQueueDiagnostics rejDiag = await source.getQueueDiagnostics();
      expect(rejDiag.rejectedIncomingCount, 1);
      expect(rejDiag.rejectedIncomingItems.single.sender, 'UNKNOWN-PROMO');
      expect(
        rejDiag.rejectedIncomingItems.single.rejectionReason.dbValue,
        'unknown_sender',
      );
      expect(
        await source.dismissRejectedQueueItem(
          queueId: rejDiag.rejectedIncomingItems.single.queueId,
        ),
        isTrue,
      );
      expect(bridge.remainingIncomingRows, isEmpty);

      // Verify failure diagnostic records never expose raw SMS body.
      bridge.simulateIncomingNotification(
        notificationKey: 'nk_diag_privacy',
        packageName: 'com.google.android.apps.messaging',
        sender: SyntheticTestSenders.boc,
        body: 'Online Transfer Debit Rs 1234.00 From A/C No 001122334455 SECRET_BODY',
        messageTimestamp: now.add(const Duration(seconds: 5)),
        emitToMainSinkIfForeground: false,
      );
      for (int i = 0; i < 3; i++) {
        now = now.add(const Duration(seconds: 65));
        await source.acquireSyncLease(
          engineKind: SmsEngineKind.main,
          ownerToken: 'diag_owner',
        );
        final claimed = await source.claimNextIncomingBatch(
          ownerToken: 'diag_owner',
        );
        expect(claimed, hasLength(1));
        await source.failIncomingNotification(
          queueId: claimed.single.queueId!,
          ownerToken: 'diag_owner',
          error: 'SQLite constraint failure',
        );
      }
      await source.releaseSyncLease('diag_owner');

      final NativeQueueDiagnostics diag = await source.getQueueDiagnostics();
      expect(diag.failedIncomingCount, 1);
      final FailedIncomingQueueItem failedItem =
          diag.failedIncomingItems.single;
      expect(failedItem.sender, SyntheticTestSenders.boc);
      expect(failedItem.lastError, 'SQLite constraint failure');
      expect(bridge.failedRequiresConnectivityLog.last, isFalse);
    });

    test('7. Offline Cloud LLM failure remains safely queued under native backoff and recovers to Review First without Auto-Sync when network returns', () async {
      await settingsRepo.saveSettings(
        SmsSyncSettings(
          isEnabled: true,
          syncMode: SmsSyncMode.autoSync,
          minAutoSyncConfidence: 0.80,
          bocEnabled: true,
          showPostRecordAlerts: true,
          rawSmsRetentionDays: 7,
          updatedAt: now,
        ),
      );

      llmClient.handler = (String _, SmsBankFormat _) =>
          const LlmApiResult.failure(
            failureKind: LlmApiFailureKind.offline,
            errorMessage: 'Network offline',
          );

      bridge.simulateIncomingNotification(
        notificationKey: 'nk_offline_1',
        packageName: 'com.google.android.apps.messaging',
        sender: SyntheticTestSenders.boc,
        body: 'BOC priority spending notice: LKR 3,450.00 deducted at Ceylon Roasters from account ending 906 on 21-12-2026.',
        messageTimestamp: now,
        emitToMainSinkIfForeground: false,
      );

      bridge.setActiveWorkerToken('bg_offline_1');
      await source.acquireSyncLease(
        engineKind: SmsEngineKind.headless,
        ownerToken: 'bg_offline_1',
      );
      expect(
        await runHeadlessSmsBackgroundSync(
          processor: processor,
          controlChannel:
              _SimulatedAndroidBridgeHarness.backgroundControlChannel,
        ),
        isTrue,
      );
      await source.releaseSyncLease('bg_offline_1');

      expect(llmClient.requestCount, 1);
      expect(bridge.failedRequiresConnectivityLog.last, isTrue);
      expect(bridge.remainingIncomingRows, hasLength(1));
      expect(bridge.remainingIncomingRows.single.status, 'queued');
      expect(bridge.remainingIncomingRows.single.requiresConnectivity, isTrue);
      expect(bridge.remainingIncomingRows.single.attemptCount, 1);
      expect(
        bridge.remainingIncomingRows.single.nextRetryAtMs,
        now.millisecondsSinceEpoch + 10000,
      );

      // Connectivity returns + native retry backoff elapses -> headless recovery resolves for Review First.
      now = now.add(const Duration(seconds: 11));
      llmClient.handler = (String _, SmsBankFormat _) =>
          const LlmApiResult.success(
            LlmInterpretationApiResponse(
              modelIdentifier: 'mock/b45c-recovery-model',
              durationMs: 14,
              extraction: LlmExtractionPayload(
                transactionType: 'debit',
                amount: 3450.0,
                currency: 'LKR',
                accountReference: null,
                description: 'Ceylon Roasters',
                transactionDate: '2026-12-21',
                extractionConfidence: 0.96,
              ),
            ),
          );

      bridge.setActiveWorkerToken('bg_online_2');
      await source.acquireSyncLease(
        engineKind: SmsEngineKind.headless,
        ownerToken: 'bg_online_2',
      );
      expect(
        await runHeadlessSmsBackgroundSync(
          processor: processor,
          controlChannel:
              _SimulatedAndroidBridgeHarness.backgroundControlChannel,
        ),
        isTrue,
      );
      await source.releaseSyncLease('bg_online_2');

      expect(llmClient.requestCount, 2);
      expect(bridge.remainingIncomingRows, isEmpty);

      // Cloud LLM result MUST remain in manual Review First, never Auto-Sync!
      expect(await txRepo.getTransactions(), isEmpty);
      final List<PendingSmsTransaction> pendingRows = await pendingRepo
          .getPendingTransactions(status: PendingSmsStatus.pending);
      expect(pendingRows, hasLength(1));
      expect(pendingRows.single.parsingSource, SmsParsingSource.cloudLlm);
      expect(
        bridge.shownConfirmationNotifications.single['canAccept'],
        isFalse,
      );
    });
  });
}
