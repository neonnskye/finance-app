import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../data/repositories/account_repository.dart';
import '../../../../data/repositories/pending_sms_repository.dart';
import '../../../../data/repositories/sms_account_mapping_repository.dart';
import '../../../../data/repositories/sms_sync_settings_repository.dart';
import '../../../../data/repositories/transaction_repository.dart';
import '../../../../domain/models/account.dart';
import '../../../../domain/models/currency.dart';
import '../../../../domain/models/dashboard_transaction.dart';
import '../../../../domain/models/pending_sms_transaction.dart';
import '../../../../domain/models/sms_account_mapping.dart';
import '../../../../domain/models/sms_sync_settings.dart';
import '../../../../domain/models/transaction_record.dart';
import '../../../../sms_parser/domain/models/incoming_sms_notification.dart';
import '../../../../sms_parser/domain/services/sms_notification_source.dart';
import '../../../../sms_parser/domain/services/sms_sync_processor.dart';

/// Foreground coordinator connecting platform notification streams, app
/// lifecycle resume, persistent SMS sync settings/mappings, and [SmsSyncProcessor]
/// while keeping Dashboard, Accounts, and Transactions views synchronized.
class SmsSyncCoordinator extends ChangeNotifier {
  /// Creates an [SmsSyncCoordinator].
  SmsSyncCoordinator({
    required this._notificationSource,
    required this._settingsRepository,
    required this._mappingRepository,
    required this._pendingSmsRepository,
    required this._transactionRepository,
    required AccountRepository accountRepository,
    SmsSyncProcessor? processor,
    this._onLedgerChanged,
    DateTime Function()? clock,
    this._ownerTokenGenerator,
  }) : _clock = clock ?? DateTime.now,
       _processor =
           processor ??
           SmsSyncProcessor(
             notificationSource: _notificationSource,
             settingsRepository: _settingsRepository,
             mappingRepository: _mappingRepository,
             pendingSmsRepository: _pendingSmsRepository,
             transactionRepository: _transactionRepository,
             accountRepository: accountRepository,
             clock: clock,
           ),
       _settings = SmsSyncSettings.defaults(now: (clock ?? DateTime.now)());

  final SmsNotificationSource _notificationSource;
  final SmsSyncSettingsRepository _settingsRepository;
  final SmsAccountMappingRepository _mappingRepository;
  final PendingSmsRepository _pendingSmsRepository;
  final TransactionRepository _transactionRepository;
  final SmsSyncProcessor _processor;
  final FutureOr<void> Function()? _onLedgerChanged;
  final DateTime Function() _clock;
  final String Function()? _ownerTokenGenerator;

  SmsSyncSettings _settings;
  List<SmsAccountMapping> _mappings = const [];
  List<PendingSmsTransaction> _pendingTransactions = const [];
  NativeQueueDiagnostics _queueDiagnostics = NativeQueueDiagnostics.empty;
  NativeNotificationNavigationIntent? _pendingNavigationIntent;
  SmsSyncCycleResult? _lastCycleResult;

  bool _isNotificationAccessEnabled = false;
  bool _areAppNotificationsEnabled = false;
  bool _isLoading = true;
  bool _isSyncing = false;
  bool _isSaving = false;
  String? _errorMessage;

  bool _isInitialized = false;
  bool _isDisposed = false;
  int _ownerSequence = 0;
  int _mappingSequence = 0;

  Future<SmsSyncCycleResult?>? _activeSyncFuture;
  bool _resyncRequested = false;

  StreamSubscription<IncomingSmsNotification>? _incomingSubscription;
  StreamSubscription<SmsConfirmationNotificationAction>? _actionSubscription;
  StreamSubscription<void>? _drainSubscription;

  /// Current persisted SMS synchronization settings.
  SmsSyncSettings get settings => _settings;

  /// Configured bank-to-account SMS mappings.
  List<SmsAccountMapping> get mappings => List.unmodifiable(_mappings);

  /// Pending SMS transactions awaiting user review/confirmation.
  List<PendingSmsTransaction> get pendingTransactions =>
      List.unmodifiable(_pendingTransactions);

  /// Number of pending SMS items awaiting review.
  int get pendingCount => _pendingTransactions.length;

  /// Latest native Android staging queue counts and failure diagnostics.
  NativeQueueDiagnostics get queueDiagnostics => _queueDiagnostics;

  /// Pending navigation intent captured from tapping a Dhare notification.
  NativeNotificationNavigationIntent? get pendingNavigationIntent =>
      _pendingNavigationIntent;

  /// Result of the most recent completed queue drain cycle.
  SmsSyncCycleResult? get lastCycleResult => _lastCycleResult;

  /// Whether Android Notification Listener access is granted.
  bool get isNotificationAccessEnabled => _isNotificationAccessEnabled;

  /// Whether Dhare is permitted to post confirmation notifications.
  bool get areAppNotificationsEnabled => _areAppNotificationsEnabled;

  /// Whether initial coordinator hydration is running.
  bool get isLoading => _isLoading;

  /// Whether a foreground queue drain cycle is actively running.
  bool get isSyncing => _isSyncing;

  /// Whether settings, mapping, or confirmation mutation is saving.
  bool get isSaving => _isSaving;

  /// Latest operational error message, if any.
  String? get errorMessage => _errorMessage;

  /// Attaches platform channel listeners, loads settings/mappings/permissions,
  /// drains any queued native items, and checks pending navigation intents.
  Future<void> initialize() async {
    if (_isDisposed || _isInitialized) {
      return;
    }
    _isInitialized = true;

    _incomingSubscription = _notificationSource.incomingNotifications.listen(
      (_) => unawaited(syncPendingQueue()),
      onError: (Object _) {},
    );
    _drainSubscription = _notificationSource.drainRequests.listen(
      (_) => unawaited(syncPendingQueue()),
      onError: (Object _) {},
    );
    _actionSubscription = _notificationSource.confirmationNotificationActions
        .listen(_handleConfirmationAction, onError: (Object _) {});

    _isLoading = true;
    _errorMessage = null;
    _notifyIfActive();

    try {
      await _refreshPermissions();
      await _reloadSnapshotState();
      await _checkPendingNavigationIntent();
      await syncPendingQueue();
    } catch (_) {
      if (!_isDisposed) {
        _errorMessage = 'Failed to initialize SMS sync.';
      }
    } finally {
      if (!_isDisposed) {
        _isLoading = false;
        _notifyIfActive();
      }
    }
  }

  /// Refreshes permissions, consumes any notification navigation intent,
  /// drains newly arrived native queue items, and refreshes ledger views so
  /// background WorkManager updates become visible immediately on resume.
  Future<void> onAppResumed() async {
    if (_isDisposed) {
      return;
    }
    try {
      await _refreshPermissions();
      await _checkPendingNavigationIntent();
      final SmsSyncCycleResult? result = await syncPendingQueue();
      if (_isDisposed) {
        return;
      }
      // If background WorkManager recorded transactions while the UI was
      // paused, syncPendingQueue() sees an empty queue; always refresh ledger
      // views on resume unless syncPendingQueue() already triggered a refresh.
      if (result == null || !result.hasLedgerMutations) {
        await _onLedgerChanged?.call();
      }
    } catch (_) {
      if (!_isDisposed) {
        _errorMessage = 'Failed to refresh SMS sync on resume.';
        _notifyIfActive();
      }
    }
  }

  /// Runs a serialized queue drain under the native `native_sync_lease`.
  ///
  /// Concurrent invocations in the foreground isolate coalesce cleanly and
  /// schedule one follow-up pass if new items arrive mid-drain.
  Future<SmsSyncCycleResult?> syncPendingQueue() {
    if (_isDisposed) {
      return Future<SmsSyncCycleResult?>.value(null);
    }
    final Future<SmsSyncCycleResult?>? inFlight = _activeSyncFuture;
    if (inFlight != null) {
      _resyncRequested = true;
      return inFlight;
    }

    final Future<SmsSyncCycleResult?> run = _runSerializedSyncLoop();
    _activeSyncFuture = run;
    run.whenComplete(() {
      if (identical(_activeSyncFuture, run)) {
        _activeSyncFuture = null;
      }
    });
    return run;
  }

  /// Consumes and clears [pendingNavigationIntent], if present.
  NativeNotificationNavigationIntent? consumePendingNavigationIntent() {
    final NativeNotificationNavigationIntent? intent = _pendingNavigationIntent;
    if (intent == null) {
      return null;
    }
    _pendingNavigationIntent = null;
    _notifyIfActive();
    return intent;
  }

  /// Updates master SMS synchronization enablement and triggers queue drain
  /// when enabled.
  Future<bool> setSyncEnabled(bool enabled) {
    return updateSettings(
      _settings.copyWith(isEnabled: enabled, updatedAt: _clock()),
      triggerSyncIfEnabled: enabled,
    );
  }

  /// Updates active SMS synchronization mode (`review` vs `autoSync`).
  Future<bool> setSyncMode(SmsSyncMode mode) {
    return updateSettings(
      _settings.copyWith(syncMode: mode, updatedAt: _clock()),
    );
  }

  /// Updates whether Bank of Ceylon (BOC) alerts are processed.
  Future<bool> setBocEnabled(bool enabled) {
    return updateSettings(
      _settings.copyWith(bocEnabled: enabled, updatedAt: _clock()),
    );
  }

  /// Updates whether post-Auto-Sync confirmation alerts are shown.
  Future<bool> setShowPostRecordAlerts(bool enabled) {
    return updateSettings(
      _settings.copyWith(showPostRecordAlerts: enabled, updatedAt: _clock()),
    );
  }

  /// Updates minimum parser confidence required for Auto-Sync (`0.0..1.0`).
  Future<bool> setMinAutoSyncConfidence(double confidence) {
    final double clamped = confidence.clamp(0.0, 1.0);
    return updateSettings(
      _settings.copyWith(minAutoSyncConfidence: clamped, updatedAt: _clock()),
    );
  }

  /// Updates raw SMS retention days before resolved bodies are scrubbed.
  Future<bool> setRawSmsRetentionDays(int days) {
    if (days < 0) {
      _errorMessage = 'Retention days must not be negative.';
      _notifyIfActive();
      return Future<bool>.value(false);
    }
    return updateSettings(
      _settings.copyWith(rawSmsRetentionDays: days, updatedAt: _clock()),
    );
  }

  /// Persists [nextSettings] via [SmsSyncSettingsRepository].
  Future<bool> updateSettings(
    SmsSyncSettings nextSettings, {
    bool triggerSyncIfEnabled = false,
  }) async {
    if (_isDisposed || _isSaving) {
      return false;
    }

    _isSaving = true;
    _errorMessage = null;
    _notifyIfActive();

    try {
      final SmsSyncSettings stamped = nextSettings.copyWith(
        updatedAt: _clock(),
      );
      await _settingsRepository.saveSettings(stamped);
      if (_isDisposed) {
        return false;
      }
      _settings = stamped;
      _isSaving = false;
      _notifyIfActive();

      if (triggerSyncIfEnabled && stamped.isEnabled) {
        await syncPendingQueue();
      }
      return true;
    } catch (_) {
      if (!_isDisposed) {
        _errorMessage = 'Failed to save SMS sync settings.';
        _isSaving = false;
        _notifyIfActive();
      }
      return false;
    }
  }

  /// Creates or updates a bank-to-account SMS mapping.
  Future<bool> upsertAccountMapping({
    required String bankFormat,
    String? accountReference,
    required String accountId,
    bool allowAutoSync = false,
    bool isActive = true,
  }) async {
    if (_isDisposed || _isSaving) {
      return false;
    }
    final String trimmedBank = bankFormat.trim();
    final String trimmedAccountId = accountId.trim();
    if (trimmedBank.isEmpty || trimmedAccountId.isEmpty) {
      _errorMessage = 'Bank format and account ID are required.';
      _notifyIfActive();
      return false;
    }

    _isSaving = true;
    _errorMessage = null;
    _notifyIfActive();

    try {
      final DateTime now = _clock();
      final String normalizedRef = SmsAccountMapping.normalizeAccountReference(
        accountReference,
      );
      final SmsAccountMapping mapping = SmsAccountMapping(
        id: 'map_${now.microsecondsSinceEpoch}_${++_mappingSequence}',
        bankFormat: trimmedBank,
        accountReferenceNormalized: normalizedRef,
        accountId: trimmedAccountId,
        allowAutoSync: allowAutoSync,
        isActive: isActive,
        createdAt: now,
      );
      await _mappingRepository.upsertMapping(mapping);
      if (_isDisposed) {
        return false;
      }
      _mappings = List.unmodifiable(await _mappingRepository.getMappings());
      _isSaving = false;
      _notifyIfActive();
      return true;
    } catch (_) {
      if (!_isDisposed) {
        _errorMessage = 'Failed to save account mapping.';
        _isSaving = false;
        _notifyIfActive();
      }
      return false;
    }
  }

  /// Deletes a bank-to-account SMS mapping by [mappingId].
  Future<bool> deleteAccountMapping(String mappingId) async {
    if (_isDisposed || _isSaving) {
      return false;
    }
    final String trimmedId = mappingId.trim();
    if (trimmedId.isEmpty) {
      return false;
    }

    _isSaving = true;
    _errorMessage = null;
    _notifyIfActive();

    try {
      await _mappingRepository.deleteMapping(trimmedId);
      if (_isDisposed) {
        return false;
      }
      _mappings = List.unmodifiable(await _mappingRepository.getMappings());
      _isSaving = false;
      _notifyIfActive();
      return true;
    } catch (_) {
      if (!_isDisposed) {
        _errorMessage = 'Failed to delete account mapping.';
        _isSaving = false;
        _notifyIfActive();
      }
      return false;
    }
  }

  /// Commits a pending SMS transaction atomically through
  /// [TransactionRepository.commitPendingSmsTransaction], dismisses its system
  /// alert, and refreshes ledger views.
  Future<bool> confirmPendingTransaction({
    required PendingSmsTransaction pending,
    required Account account,
    required TransactionDirection transactionType,
    required int amountMinor,
    required String description,
    required TransactionCategory category,
    required DateTime occurredAt,
    PendingSmsStatus targetStatus = PendingSmsStatus.confirmed,
  }) async {
    if (_isDisposed || _isSaving) {
      return false;
    }
    if (targetStatus == PendingSmsStatus.pending ||
        targetStatus == PendingSmsStatus.dismissed) {
      _errorMessage = 'Invalid confirmation status for pending transaction.';
      _notifyIfActive();
      return false;
    }
    final Currency? pendingCurrency = Currency.tryFromToken(pending.currency);
    if (pendingCurrency == null || pendingCurrency != account.currency) {
      _errorMessage =
          'Selected account uses ${account.currency.code}, which does not match SMS currency ${pending.currency}.';
      _notifyIfActive();
      return false;
    }
    final String trimmedDescription = description.trim();
    if (amountMinor <= 0 || trimmedDescription.isEmpty) {
      _errorMessage = 'Valid positive amount and description are required.';
      _notifyIfActive();
      return false;
    }

    _isSaving = true;
    _errorMessage = null;
    _notifyIfActive();

    try {
      final DateTime now = _clock();
      final TransactionRecord record = TransactionRecord(
        id: 'txn_${pending.id}',
        accountId: account.id,
        transactionType: transactionType,
        amountMinor: amountMinor,
        currency: account.currency.code,
        bankName: pending.bankName,
        accountReference: pending.accountReference,
        availableBalanceMinor: pending.availableBalanceMinor,
        description: trimmedDescription,
        category: category,
        occurredAt: occurredAt,
        source: TransactionSource.smsReview,
        pendingSmsId: pending.id,
        smsDedupKey: pending.exactFingerprint,
        createdAt: now,
        updatedAt: now,
      );

      final bool committed = await _transactionRepository
          .commitPendingSmsTransaction(
            pendingSmsId: pending.id,
            targetStatus: targetStatus,
            record: record,
          );
      if (_isDisposed) {
        return false;
      }

      await _notificationSource.dismissTransactionConfirmationNotification(
        pending.id,
      );
      await _reloadSnapshotState();
      if (committed) {
        await _onLedgerChanged?.call();
      }
      return committed;
    } catch (_) {
      if (!_isDisposed) {
        _errorMessage = 'Failed to confirm pending transaction.';
        _notifyIfActive();
      }
      return false;
    } finally {
      if (!_isDisposed) {
        _isSaving = false;
        _notifyIfActive();
      }
    }
  }

  /// Dismisses a pending SMS transaction without creating a ledger entry and
  /// cancels any associated system notification.
  Future<bool> dismissPendingTransaction(String pendingId) async {
    if (_isDisposed || _isSaving) {
      return false;
    }
    final String trimmedId = pendingId.trim();
    if (trimmedId.isEmpty) {
      return false;
    }

    _isSaving = true;
    _errorMessage = null;
    _notifyIfActive();

    try {
      final bool dismissed = await _pendingSmsRepository.markDismissed(
        trimmedId,
        resolvedAt: _clock(),
      );
      if (_isDisposed) {
        return false;
      }
      await _notificationSource.dismissTransactionConfirmationNotification(
        trimmedId,
      );
      await _reloadSnapshotState();
      return dismissed;
    } catch (_) {
      if (!_isDisposed) {
        _errorMessage = 'Failed to dismiss pending transaction.';
        _notifyIfActive();
      }
      return false;
    } finally {
      if (!_isDisposed) {
        _isSaving = false;
        _notifyIfActive();
      }
    }
  }

  /// Returns whether [account]'s currency matches [pending.currency].
  bool isAccountCompatible(PendingSmsTransaction pending, Account account) {
    final Currency? pendingCurrency = Currency.tryFromToken(pending.currency);
    return pendingCurrency != null && pendingCurrency == account.currency;
  }

  /// Refreshes permissions, drains any queued native items, and reloads snapshot
  /// state from local repositories.
  Future<void> refresh() async {
    if (_isDisposed) {
      return;
    }
    _errorMessage = null;
    _notifyIfActive();
    try {
      await _refreshPermissions();
      await syncPendingQueue();
      if (!_isDisposed && _activeSyncFuture == null) {
        await _reloadSnapshotState();
        _notifyIfActive();
      }
    } catch (_) {
      if (!_isDisposed) {
        _errorMessage = 'Failed to refresh pending SMS data.';
        _notifyIfActive();
      }
    }
  }

  /// Re-queues failed native items and triggers a queue drain cycle.
  Future<int> retryFailedQueueItems() async {
    if (_isDisposed) {
      return 0;
    }
    try {
      final int resetCount = await _notificationSource.retryFailedQueueItems();
      if (_isDisposed) {
        return 0;
      }
      await _reloadSnapshotState();
      if (resetCount > 0) {
        await syncPendingQueue();
      }
      return resetCount;
    } catch (_) {
      if (!_isDisposed) {
        _errorMessage = 'Failed to retry failed queue items.';
        _notifyIfActive();
      }
      return 0;
    }
  }

  /// Opens Android Notification Access system settings.
  Future<bool> openNotificationAccessSettings() {
    return _notificationSource.openNotificationAccessSettings();
  }

  /// Requests Android notification posting permission (API 33+) and refreshes
  /// status.
  Future<bool> requestAppNotificationsPermission() async {
    final bool granted = await _notificationSource
        .requestAppNotificationsPermission();
    await _refreshPermissions();
    _notifyIfActive();
    return granted;
  }

  /// Clears the latest operational error message.
  void clearError() {
    if (_errorMessage == null) {
      return;
    }
    _errorMessage = null;
    _notifyIfActive();
  }

  Future<SmsSyncCycleResult?> _runSerializedSyncLoop() async {
    SmsSyncCycleResult? latestResult;
    _isSyncing = true;
    _errorMessage = null;
    _notifyIfActive();

    try {
      do {
        _resyncRequested = false;
        final String ownerToken = _nextOwnerToken();
        final SmsSyncCycleResult result = await _processor.processPendingQueue(
          engineKind: SmsEngineKind.main,
          ownerToken: ownerToken,
          releaseLeaseOnFinish: true,
        );
        latestResult = result;
        if (_isDisposed) {
          break;
        }
        _lastCycleResult = result;
        if (result.hasLedgerMutations) {
          await _onLedgerChanged?.call();
        }
      } while (_resyncRequested && !_isDisposed);

      if (!_isDisposed) {
        await _reloadSnapshotState();
      }
      return latestResult;
    } catch (_) {
      if (!_isDisposed) {
        _errorMessage = 'Failed to synchronize SMS queue.';
      }
      return latestResult;
    } finally {
      if (!_isDisposed) {
        _isSyncing = false;
        _notifyIfActive();
      }
    }
  }

  void _handleConfirmationAction(SmsConfirmationNotificationAction action) {
    if (_isDisposed) {
      return;
    }
    switch (action.action) {
      case SmsConfirmationActionType.accept:
      case SmsConfirmationActionType.dismiss:
        // Android persists Accept/Dismiss into pending_native_actions before
        // dispatching; draining the native queue executes and acknowledges
        // atomically without duplicating commits.
        unawaited(syncPendingQueue());
      case SmsConfirmationActionType.review:
      case SmsConfirmationActionType.viewDetails:
        _pendingNavigationIntent = NativeNotificationNavigationIntent(
          action: action.action,
          transactionId: action.transactionId,
          notificationId: action.notificationId,
          transaction: action.transaction,
        );
        _notifyIfActive();
    }
  }

  Future<void> _refreshPermissions() async {
    final bool accessEnabled = await _notificationSource
        .isNotificationAccessEnabled();
    final bool appAlertsEnabled = await _notificationSource
        .areAppNotificationsEnabled();
    if (_isDisposed) {
      return;
    }
    _isNotificationAccessEnabled = accessEnabled;
    _areAppNotificationsEnabled = appAlertsEnabled;
  }

  Future<void> _checkPendingNavigationIntent() async {
    final NativeNotificationNavigationIntent? intent = await _notificationSource
        .consumePendingNavigationIntent();
    if (_isDisposed || intent == null) {
      return;
    }
    _pendingNavigationIntent = intent;
  }

  Future<void> _reloadSnapshotState() async {
    final SmsSyncSettings loadedSettings = await _settingsRepository
        .getSettings();
    final List<SmsAccountMapping> loadedMappings = await _mappingRepository
        .getMappings();
    final List<PendingSmsTransaction> loadedPending =
        await _pendingSmsRepository.getPendingTransactions(
          status: PendingSmsStatus.pending,
        );
    final NativeQueueDiagnostics loadedDiagnostics = await _notificationSource
        .getQueueDiagnostics();
    if (_isDisposed) {
      return;
    }
    _settings = loadedSettings;
    _mappings = List.unmodifiable(loadedMappings);
    _pendingTransactions = List.unmodifiable(loadedPending);
    _queueDiagnostics = loadedDiagnostics;
  }

  String _nextOwnerToken() {
    final String Function()? generator = _ownerTokenGenerator;
    if (generator != null) {
      return generator();
    }
    return 'main_${_clock().microsecondsSinceEpoch}_${++_ownerSequence}';
  }

  void _notifyIfActive() {
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    unawaited(_incomingSubscription?.cancel());
    unawaited(_drainSubscription?.cancel());
    unawaited(_actionSubscription?.cancel());
    super.dispose();
  }
}
