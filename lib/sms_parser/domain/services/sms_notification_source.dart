import 'dart:async';

import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../../domain/models/currency.dart';
import '../../../ui/core/formatters/money_formatter.dart';
import '../models/incoming_sms_notification.dart';
import '../models/native_sms_queue_models.dart';
import '../models/parsed_sms_transaction.dart';

export '../models/native_sms_queue_models.dart';

/// Event emitted when the user interacts with a Dhare SMS notification.
class SmsConfirmationNotificationAction {
  /// Creates an immutable [SmsConfirmationNotificationAction].
  const SmsConfirmationNotificationAction({
    required this.action,
    required this.transactionId,
    this.notificationId,
    this.transaction,
  });

  /// Selected notification action.
  final SmsConfirmationActionType action;

  /// Identifier of the target pending or confirmed transaction.
  final String transactionId;

  /// Android system notification ID, when provided by native extras.
  final int? notificationId;

  /// Optional reconstructed transaction payload carried by native extras.
  final ParsedSmsTransaction? transaction;

  /// Attempts to parse an [SmsConfirmationNotificationAction] from an untyped
  /// platform event map, returning `null` if invalid.
  static SmsConfirmationNotificationAction? tryFromMap(Object? raw) {
    if (raw is! Map<Object?, Object?>) {
      return null;
    }

    final SmsConfirmationActionType? action =
        SmsConfirmationActionType.tryFromWireValue(raw['action']);
    final Object? rawTransactionId = raw['transactionId'];
    if (action == null || rawTransactionId is! String) {
      return null;
    }

    final String transactionId = rawTransactionId.trim();
    if (transactionId.isEmpty) {
      return null;
    }

    final Object? rawNotificationId = raw['notificationId'];
    if (rawNotificationId != null &&
        (rawNotificationId is! int || rawNotificationId <= 0)) {
      return null;
    }
    final int? notificationId = rawNotificationId as int?;
    final ParsedSmsTransaction? transaction = ParsedSmsTransaction.tryFromMap(
      raw['transaction'],
    );

    return SmsConfirmationNotificationAction(
      action: action,
      transactionId: transactionId,
      notificationId: notificationId,
      transaction: transaction,
    );
  }
}

/// Abstraction for notification permissions, live streams, Android alert
/// display, and persistent native SMS queue & action coordination.
abstract interface class SmsNotificationSource {
  /// Returns whether notification listener access is currently enabled.
  Future<bool> isNotificationAccessEnabled();

  /// Opens the Android Notification Access settings screen.
  Future<bool> openNotificationAccessSettings();

  /// Returns whether Dhare is allowed to post Android notifications.
  Future<bool> areAppNotificationsEnabled();

  /// Requests Android notification posting permission when needed (API 33+).
  Future<bool> requestAppNotificationsPermission();

  /// Displays a `"Transaction Detected"` notification for [transaction] on
  /// `dhare_sms_transactions`. Set [canAccept] to `true` only when the pending
  /// transaction is valid and uniquely matched to a Dhare account.
  Future<bool> showTransactionConfirmationNotification(
    ParsedSmsTransaction transaction, {
    bool canAccept = false,
  });

  /// Displays a lower-importance `"Transaction Added"` confirmation alert on
  /// `dhare_sms_auto_added` with a `View Details` action.
  Future<bool> showTransactionAddedNotification({
    required String transactionId,
    required String title,
    required String body,
  });

  /// Displays a `"Duplicate Transaction Detected"` alert explaining that the
  /// transaction already exists and was not added again.
  Future<bool> showDuplicateTransactionNotification({
    required String transactionId,
    required String title,
    required String body,
  });

  /// Displays a `"New SMS Format Needs Review"` alert for a recognized-bank
  /// SMS held due to `unsupported_bank_format`. Tapping opens Pending SMS Review.
  ///
  /// Implementations deduplicate repeated calls for the same [notificationId]
  /// so retries or reprocessing never spam duplicate alerts.
  Future<bool> showUnsupportedFormatNotification({
    required String notificationId,
    required String title,
    required String body,
  });

  /// Dismisses any visible Dhare notification matching [notificationId] or
  /// [transactionId].
  Future<void> dismissTransactionConfirmationNotification(
    String transactionId, {
    int? notificationId,
  });

  /// Stream of live incoming notification payloads from the platform.
  Stream<IncomingSmsNotification> get incomingNotifications;

  /// Stream of user actions from Dhare confirmation notifications.
  Stream<SmsConfirmationNotificationAction> get confirmationNotificationActions;

  /// Stream of best-effort native `requestQueueDrain` nudges sent to the main
  /// engine.
  Stream<void> get drainRequests;

  /// Acquires the singleton native sync lease for [engineKind] and [ownerToken].
  Future<bool> acquireSyncLease({
    required SmsEngineKind engineKind,
    required String ownerToken,
  });

  /// Extends the active native sync lease held by [ownerToken].
  Future<bool> renewSyncLease(String ownerToken);

  /// Releases the active native sync lease held by [ownerToken].
  Future<bool> releaseSyncLease(String ownerToken);

  /// Reclaims expired `'processing'` rows and expired native sync leases.
  Future<int> reclaimStaleLeases();

  /// Claims up to [limit] due queued incoming SMS notifications for
  /// [ownerToken].
  Future<List<IncomingSmsNotification>> claimNextIncomingBatch({
    required String ownerToken,
    int limit = 20,
  });

  /// Deletes a claimed incoming notification row after Dart acknowledgement.
  Future<bool> ackIncomingNotification({
    required int queueId,
    required String ownerToken,
  });

  /// Moves a claimed incoming notification row into non-retryable `'rejected'`
  /// retention with non-PII diagnostic metadata so it is neither silently
  /// deleted nor placed into automatic retry loops.
  Future<bool> rejectIncomingNotification({
    required int queueId,
    required String ownerToken,
    required String rejectionReason,
    String? detectedBankFormat,
  });

  /// Reports a transient processing failure for a claimed incoming row.
  ///
  /// Set [requiresConnectivity] to `true` when retry depends on network
  /// availability (for example Cloud AI fallback failures), so WorkManager can
  /// constrain wakeups with `NetworkType.CONNECTED`.
  Future<bool> failIncomingNotification({
    required int queueId,
    required String ownerToken,
    required String error,
    bool requiresConnectivity = false,
  });

  /// Claims up to [limit] due queued `Accept`/`Dismiss` native notification
  /// actions for [ownerToken].
  Future<List<NativePendingAction>> claimNextNativeActions({
    required String ownerToken,
    int limit = 20,
  });

  /// Deletes a claimed native action row after Drift state resolution and
  /// optionally cancels its system notification.
  Future<bool> ackNativeAction({
    required String pendingTxId,
    required String ownerToken,
    bool cancelNotification = true,
  });

  /// Reports a failure on a claimed native action row.
  Future<bool> failNativeAction({
    required String pendingTxId,
    required String ownerToken,
    required String error,
  });

  /// Returns counts and redacted failure items from `NativeIncomingSmsQueueDb`.
  Future<NativeQueueDiagnostics> getQueueDiagnostics();

  /// Resets failed native queue entries back to `'queued'` and returns count.
  Future<int> retryFailedQueueItems();

  /// Resets `'rejected'` incoming notifications back to `'queued'` upon
  /// explicit user retry (either all rejected rows or a specific [queueId]).
  Future<int> retryRejectedQueueItems({int? queueId});

  /// Explicitly dismisses a retained `'rejected'` incoming notification row.
  Future<bool> dismissRejectedQueueItem({required int queueId});

  /// Consumes any pending notification launch/tap navigation target (`review`
  /// or `viewDetails`).
  Future<NativeNotificationNavigationIntent?> consumePendingNavigationIntent();

  /// Removes terminal `'failed'` entries from Android's native incoming/action
  /// staging queue once their retention TTL ([failedTtl]) has elapsed.
  Future<int> cleanupExpiredFailedQueueItems({Duration? failedTtl});

  /// Returns non-body sender headers observed in debug builds to help verify
  /// carrier sender IDs on device (always returns empty in release builds).
  Future<List<ObservedNotificationSenderHeader>> getObservedSenderHeaders();
}

/// Platform channel implementation of [SmsNotificationSource] backed by
/// [NotificationListenerBridge] on Android.
class MethodChannelSmsNotificationSource implements SmsNotificationSource {
  /// Creates a [MethodChannelSmsNotificationSource].
  const MethodChannelSmsNotificationSource({
    this.methodChannel = const MethodChannel(defaultMethodChannelName),
    this.eventChannel = const EventChannel(defaultEventChannelName),
    this.actionEventChannel = const EventChannel(defaultActionEventChannelName),
  });

  /// Default method channel name for settings, notifications, and queue RPCs.
  static const String defaultMethodChannelName =
      'com.example.finance_app/sms_notifications_methods';

  /// Default event channel name for live incoming notification payloads.
  static const String defaultEventChannelName =
      'com.example.finance_app/sms_notifications_events';

  /// Default event channel name for Dhare notification action events.
  static const String defaultActionEventChannelName =
      'com.example.finance_app/sms_notifications_actions';

  static final NumberFormat _amountFormatter = NumberFormat(
    '#,##0.00',
    'en_US',
  );

  static final Expando<Map<String, _SharedDrainChannelState>> _channelStates =
      Expando<Map<String, _SharedDrainChannelState>>('dhareSmsDrainChannels');

  static final Set<String> _notifiedUnsupportedFormatIds = <String>{};

  /// Registers or clears a cooperative [MethodCall] handler on [channel] for
  /// methods other than `'requestQueueDrain'`, without colliding with
  /// [drainRequests].
  static void setSharedMethodCallHandler(
    MethodChannel channel,
    Future<Object?> Function(MethodCall call)? handler,
  ) {
    final _SharedDrainChannelState state = _stateForChannel(channel);
    state.sharedHandler = handler;
    if (state.hasDrainListeners) {
      channel.setMethodCallHandler(state.dispatch);
    } else {
      channel.setMethodCallHandler(handler);
    }
  }

  static _SharedDrainChannelState _stateForChannel(MethodChannel channel) {
    final Map<String, _SharedDrainChannelState> byName =
        _channelStates[channel.binaryMessenger] ??=
            <String, _SharedDrainChannelState>{};
    return byName.putIfAbsent(
      channel.name,
      () => _SharedDrainChannelState(channel: channel),
    );
  }

  /// Method channel used for access checks, alerts, and queue coordination.
  final MethodChannel methodChannel;

  /// Event channel used to stream incoming notification payloads.
  final EventChannel eventChannel;

  /// Event channel used to stream notification action events.
  final EventChannel actionEventChannel;

  @override
  Future<bool> isNotificationAccessEnabled() async {
    return _invokeBool('isNotificationAccessEnabled');
  }

  @override
  Future<bool> openNotificationAccessSettings() async {
    try {
      final bool? opened = await methodChannel.invokeMethod<bool>(
        'openNotificationAccessSettings',
      );
      return opened ?? true;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  @override
  Future<bool> areAppNotificationsEnabled() async {
    return _invokeBool('areAppNotificationsEnabled');
  }

  @override
  Future<bool> requestAppNotificationsPermission() async {
    return _invokeBool('requestAppNotificationsPermission');
  }

  @override
  Future<bool> showTransactionConfirmationNotification(
    ParsedSmsTransaction transaction, {
    bool canAccept = false,
  }) async {
    final String formattedAmount = _formatTransactionAmount(transaction);
    final String typeLabel = transaction.transactionType.label.toLowerCase();
    final String bankLabel = _notificationBankLabel(transaction.bankName);
    const String title = 'Dhare – Transaction Detected';
    final String body =
        '$formattedAmount $typeLabel detected from $bankLabel.\n'
        'Description: ${transaction.description}';

    final Map<String, Object?> payload = <String, Object?>{
      ...transaction.toMap(),
      'canAccept': canAccept,
      'notificationTitle': title,
      'notificationBody': body,
    };

    return _invokeBool('showTransactionConfirmationNotification', payload);
  }

  @override
  Future<bool> showTransactionAddedNotification({
    required String transactionId,
    required String title,
    required String body,
  }) async {
    final String trimmedId = transactionId.trim();
    if (trimmedId.isEmpty) {
      return false;
    }
    return _invokeBool('showTransactionAddedNotification', <String, Object?>{
      'id': trimmedId,
      'notificationTitle': title,
      'notificationBody': body,
    });
  }

  @override
  Future<bool> showDuplicateTransactionNotification({
    required String transactionId,
    required String title,
    required String body,
  }) async {
    final String trimmedId = transactionId.trim();
    if (trimmedId.isEmpty) {
      return false;
    }
    return _invokeBool(
      'showDuplicateTransactionNotification',
      <String, Object?>{
        'id': trimmedId,
        'notificationTitle': title,
        'notificationBody': body,
      },
    );
  }

  @override
  Future<bool> showUnsupportedFormatNotification({
    required String notificationId,
    required String title,
    required String body,
  }) async {
    final String trimmedId = notificationId.trim();
    if (trimmedId.isEmpty ||
        _notifiedUnsupportedFormatIds.contains(trimmedId)) {
      return false;
    }
    final bool shown = await _invokeBool(
      'showUnsupportedFormatNotification',
      <String, Object?>{
        'id': trimmedId,
        'notificationTitle': title,
        'notificationBody': body,
      },
    );
    if (shown) {
      _notifiedUnsupportedFormatIds.add(trimmedId);
    }
    return shown;
  }

  static String _formatTransactionAmount(ParsedSmsTransaction transaction) {
    final Currency? resolvedCurrency = Currency.tryFromToken(
      transaction.currency,
    );
    final int? amountMinor = transaction.resolvedAmountMinor;
    if (resolvedCurrency != null && amountMinor != null) {
      return MoneyFormatter.formatWithCodeMinor(
        amountMinor,
        resolvedCurrency,
        alwaysShowDecimals: true,
      );
    }
    return '${transaction.currency} ${_amountFormatter.format(transaction.amount)}';
  }

  static String _notificationBankLabel(String bankName) {
    if (bankName == 'Bank of Ceylon (BOC)') {
      return 'Bank of Ceylon';
    }
    return bankName;
  }

  @override
  Future<void> dismissTransactionConfirmationNotification(
    String transactionId, {
    int? notificationId,
  }) async {
    try {
      await methodChannel.invokeMethod<void>(
        'dismissTransactionConfirmationNotification',
        <String, Object?>{
          'transactionId': transactionId,
          'notificationId': ?notificationId,
        },
      );
    } on PlatformException {
      // Ignore transient platform failures when dismissing notifications.
    } on MissingPluginException {
      // No-op when running without an Android host (e.g. unit tests).
    }
  }

  @override
  Stream<IncomingSmsNotification> get incomingNotifications {
    return eventChannel
        .receiveBroadcastStream()
        .handleError((Object error) {
          // Swallow platform stream errors so malformed/missing plugin events
          // never crash listeners.
        })
        .map(IncomingSmsNotification.tryFromMap)
        .where((IncomingSmsNotification? notification) => notification != null)
        .cast<IncomingSmsNotification>();
  }

  @override
  Stream<SmsConfirmationNotificationAction>
  get confirmationNotificationActions {
    return actionEventChannel
        .receiveBroadcastStream()
        .handleError((Object error) {
          // Swallow platform stream errors so malformed/missing plugin events
          // never crash listeners.
        })
        .map(SmsConfirmationNotificationAction.tryFromMap)
        .where((SmsConfirmationNotificationAction? action) => action != null)
        .cast<SmsConfirmationNotificationAction>();
  }

  @override
  Stream<void> get drainRequests {
    final _SharedDrainChannelState state = _stateForChannel(methodChannel);
    return state.stream;
  }

  @override
  Future<bool> acquireSyncLease({
    required SmsEngineKind engineKind,
    required String ownerToken,
  }) async {
    final String trimmedOwner = ownerToken.trim();
    if (trimmedOwner.isEmpty) {
      return false;
    }
    return _invokeBool('acquireSyncLease', <String, Object?>{
      'engineKind': engineKind.dbValue,
      'ownerToken': trimmedOwner,
    });
  }

  @override
  Future<bool> renewSyncLease(String ownerToken) async {
    final String trimmedOwner = ownerToken.trim();
    if (trimmedOwner.isEmpty) {
      return false;
    }
    return _invokeBool('renewSyncLease', <String, Object?>{
      'ownerToken': trimmedOwner,
    });
  }

  @override
  Future<bool> releaseSyncLease(String ownerToken) async {
    final String trimmedOwner = ownerToken.trim();
    if (trimmedOwner.isEmpty) {
      return false;
    }
    return _invokeBool('releaseSyncLease', <String, Object?>{
      'ownerToken': trimmedOwner,
    });
  }

  @override
  Future<int> reclaimStaleLeases() async {
    return _invokeInt('reclaimStaleLeases');
  }

  @override
  Future<List<IncomingSmsNotification>> claimNextIncomingBatch({
    required String ownerToken,
    int limit = 20,
  }) async {
    final String trimmedOwner = ownerToken.trim();
    if (trimmedOwner.isEmpty) {
      return const [];
    }
    try {
      final List<Object?>? rawList = await methodChannel
          .invokeListMethod<Object?>(
            'claimNextIncomingBatch',
            <String, Object?>{
              'ownerToken': trimmedOwner,
              'limit': limit.clamp(1, 100),
            },
          );
      if (rawList == null) {
        return const [];
      }
      final List<IncomingSmsNotification> parsed = [];
      for (final Object? entry in rawList) {
        final IncomingSmsNotification? item =
            IncomingSmsNotification.tryFromMap(entry);
        if (item != null) {
          parsed.add(item);
        }
      }
      return List.unmodifiable(parsed);
    } on PlatformException {
      return const [];
    } on MissingPluginException {
      return const [];
    }
  }

  @override
  Future<bool> ackIncomingNotification({
    required int queueId,
    required String ownerToken,
  }) async {
    final String trimmedOwner = ownerToken.trim();
    if (queueId < 0 || trimmedOwner.isEmpty) {
      return false;
    }
    return _invokeBool('ackIncomingNotification', <String, Object?>{
      'queueId': queueId,
      'ownerToken': trimmedOwner,
    });
  }

  @override
  Future<bool> rejectIncomingNotification({
    required int queueId,
    required String ownerToken,
    required String rejectionReason,
    String? detectedBankFormat,
  }) async {
    final String trimmedOwner = ownerToken.trim();
    final String trimmedReason = rejectionReason.trim();
    if (queueId < 0 || trimmedOwner.isEmpty || trimmedReason.isEmpty) {
      return false;
    }
    final String? trimmedBank = detectedBankFormat?.trim();
    return _invokeBool('rejectIncomingNotification', <String, Object?>{
      'queueId': queueId,
      'ownerToken': trimmedOwner,
      'rejectionReason': trimmedReason,
      if (trimmedBank != null && trimmedBank.isNotEmpty)
        'detectedBankFormat': trimmedBank,
    });
  }

  @override
  Future<bool> failIncomingNotification({
    required int queueId,
    required String ownerToken,
    required String error,
    bool requiresConnectivity = false,
  }) async {
    final String trimmedOwner = ownerToken.trim();
    if (queueId < 0 || trimmedOwner.isEmpty) {
      return false;
    }
    return _invokeBool('failIncomingNotification', <String, Object?>{
      'queueId': queueId,
      'ownerToken': trimmedOwner,
      'error': error.trim(),
      if (requiresConnectivity) 'requiresConnectivity': true,
    });
  }

  @override
  Future<List<NativePendingAction>> claimNextNativeActions({
    required String ownerToken,
    int limit = 20,
  }) async {
    final String trimmedOwner = ownerToken.trim();
    if (trimmedOwner.isEmpty) {
      return const [];
    }
    try {
      final List<Object?>? rawList = await methodChannel
          .invokeListMethod<Object?>(
            'claimNextNativeActions',
            <String, Object?>{
              'ownerToken': trimmedOwner,
              'limit': limit.clamp(1, 100),
            },
          );
      if (rawList == null) {
        return const [];
      }
      final List<NativePendingAction> parsed = [];
      for (final Object? entry in rawList) {
        final NativePendingAction? item = NativePendingAction.tryFromMap(entry);
        if (item != null) {
          parsed.add(item);
        }
      }
      return List.unmodifiable(parsed);
    } on PlatformException {
      return const [];
    } on MissingPluginException {
      return const [];
    }
  }

  @override
  Future<bool> ackNativeAction({
    required String pendingTxId,
    required String ownerToken,
    bool cancelNotification = true,
  }) async {
    final String trimmedId = pendingTxId.trim();
    final String trimmedOwner = ownerToken.trim();
    if (trimmedId.isEmpty || trimmedOwner.isEmpty) {
      return false;
    }
    return _invokeBool('ackNativeAction', <String, Object?>{
      'pendingTxId': trimmedId,
      'ownerToken': trimmedOwner,
      'cancelNotification': cancelNotification,
    });
  }

  @override
  Future<bool> failNativeAction({
    required String pendingTxId,
    required String ownerToken,
    required String error,
  }) async {
    final String trimmedId = pendingTxId.trim();
    final String trimmedOwner = ownerToken.trim();
    if (trimmedId.isEmpty || trimmedOwner.isEmpty) {
      return false;
    }
    return _invokeBool('failNativeAction', <String, Object?>{
      'pendingTxId': trimmedId,
      'ownerToken': trimmedOwner,
      'error': error.trim(),
    });
  }

  @override
  Future<NativeQueueDiagnostics> getQueueDiagnostics() async {
    try {
      final Object? raw = await methodChannel.invokeMethod<Object?>(
        'getQueueDiagnostics',
      );
      return NativeQueueDiagnostics.fromMap(raw);
    } on PlatformException {
      return NativeQueueDiagnostics.empty;
    } on MissingPluginException {
      return NativeQueueDiagnostics.empty;
    }
  }

  @override
  Future<int> retryFailedQueueItems() async {
    return _invokeInt('retryFailedQueueItems');
  }

  @override
  Future<int> retryRejectedQueueItems({int? queueId}) async {
    return _invokeInt('retryRejectedQueueItems', <String, Object?>{
      if (queueId != null && queueId >= 0) 'queueId': queueId,
    });
  }

  @override
  Future<bool> dismissRejectedQueueItem({required int queueId}) async {
    if (queueId < 0) {
      return false;
    }
    return _invokeBool('dismissRejectedQueueItem', <String, Object?>{
      'queueId': queueId,
    });
  }

  @override
  Future<NativeNotificationNavigationIntent?>
  consumePendingNavigationIntent() async {
    try {
      final Object? raw = await methodChannel.invokeMethod<Object?>(
        'consumePendingNavigationIntent',
      );
      return NativeNotificationNavigationIntent.tryFromMap(raw);
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  @override
  Future<int> cleanupExpiredFailedQueueItems({Duration? failedTtl}) {
    return _invokeInt('cleanupExpiredFailedQueueItems', <String, Object?>{
      if (failedTtl != null) 'failedTtlMs': failedTtl.inMilliseconds,
    });
  }

  @override
  Future<List<ObservedNotificationSenderHeader>>
  getObservedSenderHeaders() async {
    try {
      final List<Object?>? rawList = await methodChannel
          .invokeListMethod<Object?>('getObservedSenderHeaders');
      if (rawList == null) {
        return const <ObservedNotificationSenderHeader>[];
      }
      final List<ObservedNotificationSenderHeader> parsed = [];
      for (final Object? entry in rawList) {
        final ObservedNotificationSenderHeader? item =
            ObservedNotificationSenderHeader.tryFromMap(entry);
        if (item != null) {
          parsed.add(item);
        }
      }
      return List.unmodifiable(parsed);
    } on PlatformException {
      return const <ObservedNotificationSenderHeader>[];
    } on MissingPluginException {
      return const <ObservedNotificationSenderHeader>[];
    }
  }

  Future<bool> _invokeBool(String method, [Object? arguments]) async {
    try {
      final bool? result = await methodChannel.invokeMethod<bool>(
        method,
        arguments,
      );
      return result ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<int> _invokeInt(String method, [Object? arguments]) async {
    try {
      final int? result = await methodChannel.invokeMethod<int>(
        method,
        arguments,
      );
      return result ?? 0;
    } on PlatformException {
      return 0;
    } on MissingPluginException {
      return 0;
    }
  }
}

class _SharedDrainChannelState {
  _SharedDrainChannelState({required this.channel}) {
    _controller = StreamController<void>.broadcast(
      onListen: _handleListen,
      onCancel: _handleCancel,
    );
  }

  final MethodChannel channel;
  late final StreamController<void> _controller;
  Future<Object?> Function(MethodCall call)? sharedHandler;

  Stream<void> get stream => _controller.stream;

  bool get hasDrainListeners => _controller.hasListener;

  void _handleListen() {
    channel.setMethodCallHandler(dispatch);
  }

  void _handleCancel() {
    if (_controller.hasListener) {
      return;
    }
    // Restore any cooperative fallback handler when drain listeners detach.
    // When no cooperative handler is registered, avoid calling
    // setMethodCallHandler(null) unconditionally so an externally replaced
    // handler cannot be removed unexpectedly; unhandled methods still raise
    // MissingPluginException via dispatch().
    if (sharedHandler != null) {
      channel.setMethodCallHandler(sharedHandler);
    }
  }

  Future<Object?> dispatch(MethodCall call) async {
    if (call.method == 'requestQueueDrain') {
      if (_controller.hasListener) {
        _controller.add(null);
      }
      return null;
    }
    final Future<Object?> Function(MethodCall call)? delegate = sharedHandler;
    if (delegate != null) {
      return delegate(call);
    }
    throw MissingPluginException(
      'No implementation found for method ${call.method} '
      'on channel ${channel.name}',
    );
  }
}

class _FakeIncomingEntry {
  _FakeIncomingEntry({required this.notification});

  final IncomingSmsNotification notification;
  String status = 'queued';
  String? ownerToken;
  int attemptCount = 0;
  DateTime? nextRetryAt;
  bool requiresConnectivity = false;
  String? lastError;
  String? rejectionReason;
  String? detectedBankFormat;
  DateTime? rejectedAt;
}

class _FakeNativeActionEntry {
  _FakeNativeActionEntry({required this.action});

  final NativePendingAction action;
  String status = 'queued';
  String? ownerToken;
  int attemptCount = 0;
  String? lastError;
}

/// Recorded call arguments for `"Transaction Added"` alerts in tests.
class FakeShownAddedNotification {
  /// Creates a [FakeShownAddedNotification].
  const FakeShownAddedNotification({
    required this.transactionId,
    required this.title,
    required this.body,
  });

  /// Confirmed transaction ID.
  final String transactionId;

  /// Alert title.
  final String title;

  /// Alert body.
  final String body;
}

/// In-memory fake [SmsNotificationSource] for unit tests and non-Android
/// environments, faithfully mirroring native lease, owner-token, action, and
/// failure semantics.
class FakeSmsNotificationSource implements SmsNotificationSource {
  /// Creates a [FakeSmsNotificationSource].
  FakeSmsNotificationSource({
    bool initialAccessEnabled = false,
    bool initialAppNotificationsEnabled = true,
    DateTime Function()? clock,
    this.enforceRetryBackoff = false,
    this.deduplicateProcessedFingerprints = false,
  }) : _accessEnabled = initialAccessEnabled,
       _appNotificationsEnabled = initialAppNotificationsEnabled,
       _clock = clock ?? DateTime.now;

  static const Duration _leaseDuration = Duration(seconds: 120);

  final DateTime Function() _clock;

  /// Whether failed incoming notifications wait for native retry backoff
  /// delays (`10s` then `60s`) before being claimable again.
  final bool enforceRetryBackoff;

  /// Whether [ackIncomingNotification] and [dismissRejectedQueueItem] cache
  /// processed `exactFingerprint`s to block repeated OS callbacks (matching
  /// Android's `processed_incoming_fingerprints`). Disabled by default so
  /// unit tests exercising Drift's `PendingSmsRepository` duplicate guard can
  /// re-enqueue identical fingerprints directly.
  final bool deduplicateProcessedFingerprints;
  final StreamController<IncomingSmsNotification> _controller =
      StreamController<IncomingSmsNotification>.broadcast();
  final StreamController<SmsConfirmationNotificationAction> _actionController =
      StreamController<SmsConfirmationNotificationAction>.broadcast();
  final StreamController<void> _drainController =
      StreamController<void>.broadcast();

  bool _accessEnabled;
  bool _appNotificationsEnabled;
  int _openSettingsCallCount = 0;
  int _requestAppNotificationsPermissionCallCount = 0;
  int _nextQueueId = 1;
  String? _activeLeaseOwner;
  SmsEngineKind? _activeLeaseKind;
  DateTime? _activeLeaseExpiresAt;
  NativeNotificationNavigationIntent? _pendingNavigationIntent;

  final List<ParsedSmsTransaction> _shownConfirmationNotifications = [];
  final List<bool> _shownConfirmationCanAcceptFlags = [];
  final List<FakeShownAddedNotification> _shownAddedNotifications = [];
  final List<FakeShownAddedNotification> _shownDuplicateNotifications = [];
  final List<FakeShownAddedNotification> _shownUnsupportedFormatNotifications =
      [];
  final Set<String> _notifiedUnsupportedFormatIds = <String>{};
  final List<String> _dismissedConfirmationNotificationIds = [];

  final List<_FakeIncomingEntry> _incomingQueue = [];
  final Map<String, _FakeNativeActionEntry> _actionQueue = {};
  final Map<String, DateTime> _processedFingerprints = {};
  final List<ObservedNotificationSenderHeader> _observedSenderHeaders = [];

  /// Replaces simulated debug sender headers returned by
  /// [getObservedSenderHeaders] in tests.
  void setObservedSenderHeadersForTesting(
    Iterable<ObservedNotificationSenderHeader> headers,
  ) {
    _observedSenderHeaders
      ..clear()
      ..addAll(headers);
  }

  /// Number of times [openNotificationAccessSettings] was invoked.
  int get openSettingsCallCount => _openSettingsCallCount;

  /// Number of times [requestAppNotificationsPermission] was invoked.
  int get requestAppNotificationsPermissionCallCount =>
      _requestAppNotificationsPermissionCallCount;

  /// All transactions for which a Dhare confirmation notification was shown.
  List<ParsedSmsTransaction> get shownConfirmationNotifications =>
      List.unmodifiable(_shownConfirmationNotifications);

  /// `canAccept` flag passed for each shown confirmation notification.
  List<bool> get shownConfirmationCanAcceptFlags =>
      List.unmodifiable(_shownConfirmationCanAcceptFlags);

  /// All `"Transaction Added"` alerts posted via Auto-Sync.
  List<FakeShownAddedNotification> get shownAddedNotifications =>
      List.unmodifiable(_shownAddedNotifications);

  /// All `"Duplicate Transaction Detected"` alerts posted when a duplicate SMS
  /// is blocked from creating another transaction.
  List<FakeShownAddedNotification> get shownDuplicateNotifications =>
      List.unmodifiable(_shownDuplicateNotifications);

  /// All `"New SMS Format Needs Review"` alerts posted for newly received
  /// unsupported bank SMS formats.
  List<FakeShownAddedNotification> get shownUnsupportedFormatNotifications =>
      List.unmodifiable(_shownUnsupportedFormatNotifications);

  /// Transaction IDs dismissed via [dismissTransactionConfirmationNotification].
  List<String> get dismissedConfirmationNotificationIds =>
      List.unmodifiable(_dismissedConfirmationNotificationIds);

  /// Active lease owner in simulated `native_sync_lease`.
  String? get activeLeaseOwner {
    _clearExpiredLeaseIfNeeded();
    return _activeLeaseOwner;
  }

  /// Active lease engine kind in simulated `native_sync_lease`.
  SmsEngineKind? get activeLeaseKind {
    _clearExpiredLeaseIfNeeded();
    return _activeLeaseKind;
  }

  void _clearExpiredLeaseIfNeeded() {
    final DateTime? expiresAt = _activeLeaseExpiresAt;
    if (expiresAt != null && !_clock().isBefore(expiresAt)) {
      _activeLeaseOwner = null;
      _activeLeaseKind = null;
      _activeLeaseExpiresAt = null;
    }
  }

  /// Updates the simulated notification access state.
  void setAccessEnabled(bool enabled) {
    _accessEnabled = enabled;
  }

  /// Updates the simulated app notification posting permission state.
  void setAppNotificationsEnabled(bool enabled) {
    _appNotificationsEnabled = enabled;
  }

  /// Enqueues an incoming SMS notification into the simulated persistent
  /// native queue and optionally emits it on [incomingNotifications].
  IncomingSmsNotification enqueueIncomingForSync(
    IncomingSmsNotification notification, {
    bool emitLiveEvent = true,
  }) {
    final int assignedId = notification.queueId ?? _nextQueueId++;
    final String? explicitFingerprint = notification.exactFingerprint?.trim();
    final String fingerprint =
        (explicitFingerprint != null && explicitFingerprint.isNotEmpty)
        ? explicitFingerprint
        : 'fake_fp_${notification.notificationKey.trim()}|'
              '${notification.effectiveTimestamp.millisecondsSinceEpoch}|'
              '${notification.body.trim()}';
    final IncomingSmsNotification stored = IncomingSmsNotification(
      notificationKey: notification.notificationKey,
      packageName: notification.packageName,
      sender: notification.sender,
      senderSource: notification.senderSource,
      body: notification.body,
      receivedAt: notification.receivedAt,
      queueId: assignedId,
      exactFingerprint: fingerprint,
      messageTimestamp: notification.messageTimestamp,
      postTime: notification.postTime,
      attemptCount: notification.attemptCount,
      createdAt: notification.createdAt ?? DateTime.now(),
    );
    final DateTime? processedExpiry = deduplicateProcessedFingerprints
        ? _processedFingerprints[fingerprint]
        : null;
    final bool alreadyProcessed =
        processedExpiry != null && processedExpiry.isAfter(_clock());
    final bool duplicateFingerprint = _incomingQueue.any(
      (_FakeIncomingEntry entry) =>
          entry.notification.exactFingerprint == fingerprint,
    );
    if (!alreadyProcessed && !duplicateFingerprint) {
      _incomingQueue.add(_FakeIncomingEntry(notification: stored));
      if (emitLiveEvent && !_controller.isClosed) {
        _controller.add(stored);
      }
    }
    return stored;
  }

  /// Atomically enqueues a simulated `Accept` or `Dismiss` action matching
  /// `pending_tx_id PRIMARY KEY` mutual exclusion.
  bool enqueueNativeActionForSync(NativePendingAction action) {
    if (_actionQueue.containsKey(action.pendingTxId)) {
      return false;
    }
    _actionQueue[action.pendingTxId] = _FakeNativeActionEntry(action: action);
    return true;
  }

  /// Simulates a main-looper `requestQueueDrain` wakeup from native WorkManager.
  void emitDrainRequest() {
    if (!_drainController.isClosed) {
      _drainController.add(null);
    }
  }

  /// Configures a pending navigation intent to be returned by
  /// [consumePendingNavigationIntent].
  void setPendingNavigationIntent(NativeNotificationNavigationIntent? intent) {
    _pendingNavigationIntent = intent;
  }

  /// Emits a valid [notification] to active live-stream listeners.
  void emitNotification(IncomingSmsNotification notification) {
    if (!_controller.isClosed) {
      _controller.add(notification);
    }
  }

  /// Emits a simulated notification action event.
  void emitConfirmationAction(SmsConfirmationNotificationAction action) {
    if (!_actionController.isClosed) {
      _actionController.add(action);
    }
  }

  /// Parses an untyped [payload] and emits it if valid; ignores malformed input.
  void emitRawPayload(Object? payload) {
    final IncomingSmsNotification? parsed = IncomingSmsNotification.tryFromMap(
      payload,
    );
    if (parsed != null) {
      emitNotification(parsed);
    }
  }

  @override
  Future<bool> isNotificationAccessEnabled() async => _accessEnabled;

  @override
  Future<bool> openNotificationAccessSettings() async {
    _openSettingsCallCount += 1;
    return true;
  }

  @override
  Future<bool> areAppNotificationsEnabled() async => _appNotificationsEnabled;

  @override
  Future<bool> requestAppNotificationsPermission() async {
    _requestAppNotificationsPermissionCallCount += 1;
    _appNotificationsEnabled = true;
    return true;
  }

  @override
  Future<bool> showTransactionConfirmationNotification(
    ParsedSmsTransaction transaction, {
    bool canAccept = false,
  }) async {
    if (!_appNotificationsEnabled) {
      return false;
    }
    _shownConfirmationNotifications.add(transaction);
    _shownConfirmationCanAcceptFlags.add(canAccept);
    return true;
  }

  @override
  Future<bool> showTransactionAddedNotification({
    required String transactionId,
    required String title,
    required String body,
  }) async {
    if (!_appNotificationsEnabled) {
      return false;
    }
    _shownAddedNotifications.add(
      FakeShownAddedNotification(
        transactionId: transactionId,
        title: title,
        body: body,
      ),
    );
    return true;
  }

  @override
  Future<bool> showDuplicateTransactionNotification({
    required String transactionId,
    required String title,
    required String body,
  }) async {
    if (!_appNotificationsEnabled) {
      return false;
    }
    _shownDuplicateNotifications.add(
      FakeShownAddedNotification(
        transactionId: transactionId,
        title: title,
        body: body,
      ),
    );
    return true;
  }

  @override
  Future<bool> showUnsupportedFormatNotification({
    required String notificationId,
    required String title,
    required String body,
  }) async {
    final String trimmedId = notificationId.trim();
    if (!_appNotificationsEnabled ||
        trimmedId.isEmpty ||
        _notifiedUnsupportedFormatIds.contains(trimmedId)) {
      return false;
    }
    _notifiedUnsupportedFormatIds.add(trimmedId);
    _shownUnsupportedFormatNotifications.add(
      FakeShownAddedNotification(
        transactionId: trimmedId,
        title: title,
        body: body,
      ),
    );
    return true;
  }

  @override
  Future<void> dismissTransactionConfirmationNotification(
    String transactionId, {
    int? notificationId,
  }) async {
    _dismissedConfirmationNotificationIds.add(transactionId);
  }

  @override
  Stream<IncomingSmsNotification> get incomingNotifications =>
      _controller.stream;

  @override
  Stream<SmsConfirmationNotificationAction>
  get confirmationNotificationActions => _actionController.stream;

  @override
  Stream<void> get drainRequests => _drainController.stream;

  @override
  Future<bool> acquireSyncLease({
    required SmsEngineKind engineKind,
    required String ownerToken,
  }) async {
    final String trimmed = ownerToken.trim();
    if (trimmed.isEmpty) {
      return false;
    }
    _clearExpiredLeaseIfNeeded();
    if (_activeLeaseOwner != null && _activeLeaseOwner != trimmed) {
      return false;
    }
    _activeLeaseOwner = trimmed;
    _activeLeaseKind = engineKind;
    _activeLeaseExpiresAt = _clock().add(_leaseDuration);
    return true;
  }

  @override
  Future<bool> renewSyncLease(String ownerToken) async {
    _clearExpiredLeaseIfNeeded();
    if (_activeLeaseOwner != null && _activeLeaseOwner == ownerToken.trim()) {
      _activeLeaseExpiresAt = _clock().add(_leaseDuration);
      return true;
    }
    return false;
  }

  @override
  Future<bool> releaseSyncLease(String ownerToken) async {
    if (_activeLeaseOwner != null && _activeLeaseOwner == ownerToken.trim()) {
      _activeLeaseOwner = null;
      _activeLeaseKind = null;
      _activeLeaseExpiresAt = null;
      return true;
    }
    return false;
  }

  @override
  Future<int> reclaimStaleLeases() async {
    int reclaimed = 0;
    for (final _FakeIncomingEntry entry in _incomingQueue) {
      if (entry.status == 'processing') {
        entry.attemptCount += 1;
        entry.ownerToken = null;
        entry.status = entry.attemptCount >= 3 ? 'failed' : 'queued';
        entry.lastError =
            'Recovered stale processing lease after interruption.';
        reclaimed += 1;
      }
    }
    for (final _FakeNativeActionEntry entry in _actionQueue.values) {
      if (entry.status == 'processing') {
        entry.attemptCount += 1;
        entry.ownerToken = null;
        entry.status = entry.attemptCount >= 3 ? 'failed' : 'queued';
        entry.lastError = 'Recovered stale action lease after interruption.';
        reclaimed += 1;
      }
    }
    return reclaimed;
  }

  @override
  Future<List<IncomingSmsNotification>> claimNextIncomingBatch({
    required String ownerToken,
    int limit = 20,
  }) async {
    final String trimmed = ownerToken.trim();
    _clearExpiredLeaseIfNeeded();
    if (trimmed.isEmpty || _activeLeaseOwner != trimmed) {
      return const [];
    }
    final DateTime now = _clock();
    final List<IncomingSmsNotification> claimed = [];
    for (final _FakeIncomingEntry entry in _incomingQueue) {
      if (claimed.length >= limit) {
        break;
      }
      if (entry.status == 'queued' &&
          (entry.nextRetryAt == null || !entry.nextRetryAt!.isAfter(now))) {
        entry.status = 'processing';
        entry.ownerToken = trimmed;
        claimed.add(entry.notification);
      }
    }
    return List.unmodifiable(claimed);
  }

  @override
  Future<bool> ackIncomingNotification({
    required int queueId,
    required String ownerToken,
  }) async {
    final int index = _incomingQueue.indexWhere(
      (_FakeIncomingEntry entry) =>
          entry.notification.queueId == queueId &&
          entry.status == 'processing' &&
          entry.ownerToken == ownerToken.trim(),
    );
    if (index < 0) {
      return false;
    }
    final String? fp = _incomingQueue[index].notification.exactFingerprint;
    _incomingQueue.removeAt(index);
    if (fp != null && fp.isNotEmpty) {
      _processedFingerprints[fp] = _clock().add(defaultFailedNativeQueueTtl);
    }
    return true;
  }

  @override
  Future<bool> rejectIncomingNotification({
    required int queueId,
    required String ownerToken,
    required String rejectionReason,
    String? detectedBankFormat,
  }) async {
    final String safeReason = rejectionReason.trim();
    if (safeReason.isEmpty) {
      return false;
    }
    for (final _FakeIncomingEntry entry in _incomingQueue) {
      if (entry.notification.queueId == queueId &&
          entry.status == 'processing' &&
          entry.ownerToken == ownerToken.trim()) {
        entry.status = 'rejected';
        entry.ownerToken = null;
        entry.nextRetryAt = null;
        entry.requiresConnectivity = false;
        entry.rejectionReason = safeReason;
        final String? trimmedBank = detectedBankFormat?.trim();
        entry.detectedBankFormat = trimmedBank != null && trimmedBank.isNotEmpty
            ? trimmedBank
            : null;
        entry.rejectedAt = _clock();
        entry.lastError = safeReason;
        return true;
      }
    }
    return false;
  }

  @override
  Future<bool> failIncomingNotification({
    required int queueId,
    required String ownerToken,
    required String error,
    bool requiresConnectivity = false,
  }) async {
    for (final _FakeIncomingEntry entry in _incomingQueue) {
      if (entry.notification.queueId == queueId &&
          entry.status == 'processing' &&
          entry.ownerToken == ownerToken.trim()) {
        entry.attemptCount += 1;
        entry.ownerToken = null;
        entry.lastError = error.trim();
        if (entry.attemptCount >= 3) {
          entry.status = 'failed';
          entry.nextRetryAt = null;
          entry.requiresConnectivity = false;
        } else {
          entry.status = 'queued';
          entry.requiresConnectivity = requiresConnectivity;
          if (enforceRetryBackoff) {
            final Duration delay = entry.attemptCount == 1
                ? const Duration(seconds: 10)
                : const Duration(seconds: 60);
            entry.nextRetryAt = _clock().add(delay);
          } else {
            entry.nextRetryAt = null;
          }
        }
        return true;
      }
    }
    return false;
  }

  @override
  Future<List<NativePendingAction>> claimNextNativeActions({
    required String ownerToken,
    int limit = 20,
  }) async {
    final String trimmed = ownerToken.trim();
    _clearExpiredLeaseIfNeeded();
    if (trimmed.isEmpty || _activeLeaseOwner != trimmed) {
      return const [];
    }
    final List<NativePendingAction> claimed = [];
    for (final _FakeNativeActionEntry entry in _actionQueue.values) {
      if (claimed.length >= limit) {
        break;
      }
      if (entry.status == 'queued') {
        entry.status = 'processing';
        entry.ownerToken = trimmed;
        claimed.add(entry.action);
      }
    }
    return List.unmodifiable(claimed);
  }

  @override
  Future<bool> ackNativeAction({
    required String pendingTxId,
    required String ownerToken,
    bool cancelNotification = true,
  }) async {
    final _FakeNativeActionEntry? entry = _actionQueue[pendingTxId.trim()];
    if (entry == null ||
        entry.status != 'processing' ||
        entry.ownerToken != ownerToken.trim()) {
      return false;
    }
    _actionQueue.remove(pendingTxId.trim());
    if (cancelNotification) {
      _dismissedConfirmationNotificationIds.add(pendingTxId.trim());
    }
    return true;
  }

  @override
  Future<bool> failNativeAction({
    required String pendingTxId,
    required String ownerToken,
    required String error,
  }) async {
    final _FakeNativeActionEntry? entry = _actionQueue[pendingTxId.trim()];
    if (entry == null ||
        entry.status != 'processing' ||
        entry.ownerToken != ownerToken.trim()) {
      return false;
    }
    entry.attemptCount += 1;
    entry.ownerToken = null;
    entry.lastError = error.trim();
    entry.status = entry.attemptCount >= 3 ? 'failed' : 'queued';
    return true;
  }

  @override
  Future<NativeQueueDiagnostics> getQueueDiagnostics() async {
    final int inQueued = _incomingQueue
        .where((_FakeIncomingEntry e) => e.status == 'queued')
        .length;
    final int inProc = _incomingQueue
        .where((_FakeIncomingEntry e) => e.status == 'processing')
        .length;
    final List<FailedIncomingQueueItem> inFailed = _incomingQueue
        .where((_FakeIncomingEntry e) => e.status == 'failed')
        .map(
          (_FakeIncomingEntry e) => FailedIncomingQueueItem(
            queueId: e.notification.queueId ?? 0,
            sender: _sanitizeSenderForDiagnostics(e.notification.sender),
            attemptCount: e.attemptCount,
            lastError: e.lastError,
            createdAt: e.notification.createdAt ?? e.notification.receivedAt,
          ),
        )
        .toList(growable: false);
    final List<RejectedIncomingQueueItem> inRejected = _incomingQueue
        .where((_FakeIncomingEntry e) => e.status == 'rejected')
        .map((_FakeIncomingEntry e) {
          final NativeIncomingRejectionReason parsedReason =
              NativeIncomingRejectionReason.fromDbValue(e.rejectionReason);
          return RejectedIncomingQueueItem(
            queueId: e.notification.queueId ?? 0,
            sender: _sanitizeSenderForDiagnostics(e.notification.sender),
            rejectionReason: parsedReason,
            rawRejectionReason:
                e.rejectionReason ??
                NativeIncomingRejectionReason.unsupportedBankFormat.dbValue,
            detectedBankFormat: e.detectedBankFormat,
            rawBody: parsedReason.isFormatMismatch ? e.notification.body : null,
            createdAt: e.notification.createdAt ?? e.notification.receivedAt,
            rejectedAt: e.rejectedAt,
          );
        })
        .toList(growable: false);

    final int actQueued = _actionQueue.values
        .where((_FakeNativeActionEntry e) => e.status == 'queued')
        .length;
    final int actProc = _actionQueue.values
        .where((_FakeNativeActionEntry e) => e.status == 'processing')
        .length;
    final List<FailedNativeActionItem> actFailed = _actionQueue.values
        .where((_FakeNativeActionEntry e) => e.status == 'failed')
        .map(
          (_FakeNativeActionEntry e) => FailedNativeActionItem(
            pendingTxId: e.action.pendingTxId,
            actionType: e.action.actionType,
            attemptCount: e.attemptCount,
            lastError: e.lastError,
            createdAt: e.action.createdAt,
          ),
        )
        .toList(growable: false);

    return NativeQueueDiagnostics(
      queuedIncomingCount: inQueued,
      processingIncomingCount: inProc,
      failedIncomingCount: inFailed.length,
      rejectedIncomingCount: inRejected.length,
      queuedActionCount: actQueued,
      processingActionCount: actProc,
      failedActionCount: actFailed.length,
      failedIncomingItems: List.unmodifiable(inFailed),
      rejectedIncomingItems: List.unmodifiable(inRejected),
      failedActionItems: List.unmodifiable(actFailed),
    );
  }

  static String _sanitizeSenderForDiagnostics(String rawSender) {
    final String trimmed = rawSender.trim();
    if (trimmed.isEmpty) {
      return '';
    }
    final bool phoneCandidate = RegExp(r'^[+()0-9\s.-]+$').hasMatch(trimmed);
    final String digitsOnly = trimmed.replaceAll(RegExp(r'[^0-9]'), '');
    if (phoneCandidate && digitsOnly.length >= 7) {
      final String tail = digitsOnly.length > 4
          ? digitsOnly.substring(digitsOnly.length - 4)
          : digitsOnly;
      return '<PHONE:****$tail>';
    }
    return trimmed.length > 64 ? trimmed.substring(0, 64) : trimmed;
  }

  @override
  Future<int> retryFailedQueueItems() async {
    int count = 0;
    for (final _FakeIncomingEntry entry in _incomingQueue) {
      if (entry.status == 'failed') {
        entry.status = 'queued';
        entry.attemptCount = 0;
        entry.ownerToken = null;
        entry.nextRetryAt = null;
        entry.requiresConnectivity = false;
        entry.lastError = null;
        count += 1;
      }
    }
    for (final _FakeNativeActionEntry entry in _actionQueue.values) {
      if (entry.status == 'failed') {
        entry.status = 'queued';
        entry.attemptCount = 0;
        entry.ownerToken = null;
        entry.lastError = null;
        count += 1;
      }
    }
    return count;
  }

  @override
  Future<int> retryRejectedQueueItems({int? queueId}) async {
    int count = 0;
    for (final _FakeIncomingEntry entry in _incomingQueue) {
      if (entry.status == 'rejected' &&
          (queueId == null || entry.notification.queueId == queueId)) {
        entry.status = 'queued';
        entry.attemptCount = 0;
        entry.ownerToken = null;
        entry.nextRetryAt = null;
        entry.requiresConnectivity = false;
        entry.lastError = null;
        entry.rejectionReason = null;
        entry.detectedBankFormat = null;
        entry.rejectedAt = null;
        count += 1;
      }
    }
    return count;
  }

  @override
  Future<bool> dismissRejectedQueueItem({required int queueId}) async {
    final int index = _incomingQueue.indexWhere(
      (_FakeIncomingEntry entry) =>
          entry.notification.queueId == queueId && entry.status == 'rejected',
    );
    if (index < 0) {
      return false;
    }
    final String? fp = _incomingQueue[index].notification.exactFingerprint;
    _incomingQueue.removeAt(index);
    if (fp != null && fp.isNotEmpty) {
      _processedFingerprints[fp] = _clock().add(defaultFailedNativeQueueTtl);
    }
    return true;
  }

  @override
  Future<NativeNotificationNavigationIntent?>
  consumePendingNavigationIntent() async {
    final NativeNotificationNavigationIntent? next = _pendingNavigationIntent;
    _pendingNavigationIntent = null;
    return next;
  }

  /// Default bounded TTL for terminal `'failed'` native queue records.
  static const Duration defaultFailedNativeQueueTtl = Duration(days: 7);

  int _cleanupExpiredFailedQueueCalls = 0;
  Duration? _lastCleanupFailedTtl;

  /// Number of times [cleanupExpiredFailedQueueItems] was invoked in tests.
  int get cleanupExpiredFailedQueueCalls => _cleanupExpiredFailedQueueCalls;

  /// Most recent [failedTtl] passed to [cleanupExpiredFailedQueueItems].
  Duration? get lastCleanupFailedTtl => _lastCleanupFailedTtl;

  @override
  Future<int> cleanupExpiredFailedQueueItems({Duration? failedTtl}) async {
    _cleanupExpiredFailedQueueCalls += 1;
    _lastCleanupFailedTtl = failedTtl;
    final Duration ttl = failedTtl ?? defaultFailedNativeQueueTtl;
    final DateTime cutoff = _clock().subtract(
      ttl.isNegative ? Duration.zero : ttl,
    );
    final int beforeIncoming = _incomingQueue.length;
    _incomingQueue.removeWhere(
      (_FakeIncomingEntry e) =>
          (e.status == 'failed' || e.status == 'rejected') &&
          e.ownerToken == null &&
          !(e.notification.createdAt ?? e.notification.effectiveTimestamp)
              .isAfter(cutoff),
    );
    final int beforeActions = _actionQueue.length;
    _actionQueue.removeWhere(
      (String _, _FakeNativeActionEntry e) =>
          e.status == 'failed' &&
          e.ownerToken == null &&
          !e.action.createdAt.isAfter(cutoff),
    );
    _processedFingerprints.removeWhere(
      (String _, DateTime expiresAt) => !expiresAt.isAfter(_clock()),
    );
    return (beforeIncoming - _incomingQueue.length) +
        (beforeActions - _actionQueue.length);
  }

  @override
  Future<List<ObservedNotificationSenderHeader>>
  getObservedSenderHeaders() async {
    return List.unmodifiable(_observedSenderHeaders);
  }

  /// Releases stream resources held by this fake source.
  Future<void> dispose() async {
    await _controller.close();
    await _actionController.close();
    await _drainController.close();
  }
}
