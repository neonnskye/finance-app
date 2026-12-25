import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../data/repositories/account_repository.dart';
import '../../../../data/repositories/learned_sms_template_repository.dart';
import '../../../../data/repositories/pending_sms_repository.dart';
import '../../../../data/repositories/sms_account_mapping_repository.dart';
import '../../../../data/repositories/sms_sync_settings_repository.dart';
import '../../../../data/repositories/transaction_repository.dart';
import '../../../../domain/models/account.dart';
import '../../../../domain/models/currency.dart';
import '../../../../domain/models/dashboard_transaction.dart';
import '../../../../domain/models/pending_sms_transaction.dart';
import '../../../../domain/models/sms_account_mapping.dart';
import '../../../../domain/models/sms_parsing_provenance.dart';
import '../../../../domain/models/sms_sync_settings.dart';
import '../../../../domain/models/transaction_record.dart';
import '../../../../sms_parser/domain/models/incoming_sms_notification.dart';
import '../../../../sms_parser/domain/models/llm_sms_interpretation.dart';
import '../../../../sms_parser/domain/models/sms_bank_format.dart';
import '../../../../sms_parser/domain/services/llm_sms_api_client.dart';
import '../../../../sms_parser/domain/services/llm_sms_interpreter.dart';
import '../../../../sms_parser/domain/services/local_sms_template_matcher.dart';
import '../../../../sms_parser/domain/services/reviewed_llm_template_learner.dart';
import '../../../../sms_parser/domain/services/sms_account_matcher.dart';
import '../../../../sms_parser/domain/services/sms_notification_source.dart';
import '../../../../sms_parser/domain/services/sms_sync_processor.dart';
import '../../../../sms_parser/domain/services/user_approved_format_learner.dart';
import '../models/supported_sync_bank.dart';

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
    required this._accountRepository,
    LocalSmsTemplateMatcher? localTemplateMatcher,
    LearnedSmsTemplateRepository? learnedTemplateRepository,
    LlmSmsInterpreter? llmSmsInterpreter,
    LlmSmsApiClient? llmApiClient,
    this._backendHealthChecker,
    this._reviewedTemplateLearner,
    this._userApprovedFormatLearner,
    SmsSyncProcessor? processor,
    this._onLedgerChanged,
    DateTime Function()? clock,
    this._ownerTokenGenerator,
  }) : _clock = clock ?? DateTime.now,
       _llmApiClient = llmApiClient ?? llmSmsInterpreter?.apiClient,
       _learnedTemplateRepository =
           learnedTemplateRepository ??
           (localTemplateMatcher is RepositoryLocalSmsTemplateMatcher
               ? localTemplateMatcher.templateRepository
               : null),
       _processor =
           processor ??
           SmsSyncProcessor(
             notificationSource: _notificationSource,
             settingsRepository: _settingsRepository,
             mappingRepository: _mappingRepository,
             pendingSmsRepository: _pendingSmsRepository,
             transactionRepository: _transactionRepository,
             accountRepository: _accountRepository,
             localTemplateMatcher:
                 localTemplateMatcher ??
                 (learnedTemplateRepository == null
                     ? null
                     : RepositoryLocalSmsTemplateMatcher(
                         templateRepository: learnedTemplateRepository,
                         clock: clock,
                       )),
             learnedTemplateRepository: learnedTemplateRepository,
             llmSmsInterpreter: llmSmsInterpreter,
             clock: clock,
           ),
       _settings = SmsSyncSettings.defaults(now: (clock ?? DateTime.now)());

  final SmsNotificationSource _notificationSource;
  final SmsSyncSettingsRepository _settingsRepository;
  final SmsAccountMappingRepository _mappingRepository;
  final PendingSmsRepository _pendingSmsRepository;
  final TransactionRepository _transactionRepository;
  final AccountRepository _accountRepository;
  final LlmSmsApiClient? _llmApiClient;
  final Future<BackendHealthCheckResult> Function()? _backendHealthChecker;
  final LearnedSmsTemplateRepository? _learnedTemplateRepository;
  final ReviewedLlmTemplateLearner? _reviewedTemplateLearner;
  final UserApprovedFormatLearner? _userApprovedFormatLearner;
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
  BackendHealthCheckResult? _backendHealthResult;

  bool _isNotificationAccessEnabled = false;
  bool _areAppNotificationsEnabled = false;
  bool _isLoading = true;
  bool _isSyncing = false;
  bool _isSaving = false;
  bool _isCheckingBackendHealth = false;
  String? _errorMessage;

  bool _isInitialized = false;
  bool _isDisposed = false;
  int _ownerSequence = 0;
  int _mappingSequence = 0;

  Future<SmsSyncCycleResult?>? _activeSyncFuture;
  bool _resyncRequested = false;
  bool _refreshLedgerOnNextSync = false;
  final Set<int> _pendingConfirmedFormatMismatchQueueIds = <int>{};
  final Set<int> _confirmingRejectedQueueIds = <int>{};

  StreamSubscription<IncomingSmsNotification>? _incomingSubscription;
  StreamSubscription<SmsConfirmationNotificationAction>? _actionSubscription;
  StreamSubscription<void>? _drainSubscription;

  /// Current persisted SMS synchronization settings.
  SmsSyncSettings get settings => _settings;

  /// Optional repository for managing locally learned SMS templates.
  LearnedSmsTemplateRepository? get learnedTemplateRepository =>
      _learnedTemplateRepository;

  /// Whether a Cloud AI backend client is currently configured.
  bool get isBackendConfigured => _llmApiClient?.isAvailable ?? false;

  /// Latest manual Cloud AI backend health check result, if checked.
  BackendHealthCheckResult? get backendHealthResult => _backendHealthResult;

  /// Whether a manual backend health check is currently in flight.
  bool get isCheckingBackendHealth => _isCheckingBackendHealth;

  /// Returns the coordinator's current timestamp (supports deterministic tests).
  DateTime currentTime() => _clock();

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
      (_) => unawaited(syncPendingQueue(refreshLedgerOnFinish: true)),
      onError: (Object _) {},
    );
    _drainSubscription = _notificationSource.drainRequests.listen(
      (_) => unawaited(syncPendingQueue(refreshLedgerOnFinish: true)),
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
      await _reconcileMappingAutoSyncWithMode(_settings.syncMode);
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
      if (await _refreshPermissions()) {
        _notifyIfActive();
      }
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

  /// Refreshes Android notification listener and app notification permission
  /// state without triggering a queue sync cycle.
  Future<void> refreshPermissions() async {
    if (_isDisposed) {
      return;
    }
    try {
      if (await _refreshPermissions()) {
        _notifyIfActive();
      }
    } catch (_) {
      // Permission probes fail closed via NotificationListenerBridge defaults.
    }
  }

  /// Runs a serialized queue drain under the native `native_sync_lease`.
  ///
  /// Concurrent invocations in the foreground isolate coalesce cleanly and
  /// schedule one follow-up pass if new items arrive mid-drain.
  Future<SmsSyncCycleResult?> syncPendingQueue({
    Set<int> confirmedFormatMismatchQueueIds = const <int>{},
    bool refreshLedgerOnFinish = false,
  }) {
    if (_isDisposed) {
      return Future<SmsSyncCycleResult?>.value(null);
    }
    if (refreshLedgerOnFinish) {
      _refreshLedgerOnNextSync = true;
    }
    if (confirmedFormatMismatchQueueIds.isNotEmpty) {
      _pendingConfirmedFormatMismatchQueueIds.addAll(
        confirmedFormatMismatchQueueIds,
      );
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
  ///
  /// Propagates `allowAutoSync` consistently (`true` for [SmsSyncMode.autoSync],
  /// `false` for [SmsSyncMode.review]) across all active monitored-bank
  /// mappings so existing, edited, and newly added mappings stay aligned with
  /// the global Processing Mode selector while preserving all sender
  /// verification, validation, and duplicate guards.
  Future<bool> setSyncMode(SmsSyncMode mode) async {
    final bool saved = await updateSettings(
      _settings.copyWith(syncMode: mode, updatedAt: _clock()),
    );
    if (!saved || _isDisposed) {
      return saved;
    }
    await _reconcileMappingAutoSyncWithMode(mode);
    return saved;
  }

  Future<void> _reconcileMappingAutoSyncWithMode(SmsSyncMode mode) async {
    final bool targetAllowAutoSync = mode == SmsSyncMode.autoSync;
    try {
      final List<SmsAccountMapping> current = await _mappingRepository
          .getMappings();
      bool changed = false;
      for (final SmsAccountMapping mapping in current) {
        if (mapping.isActive && mapping.allowAutoSync != targetAllowAutoSync) {
          await _mappingRepository.upsertMapping(
            mapping.copyWith(allowAutoSync: targetAllowAutoSync),
          );
          changed = true;
        }
      }
      if (changed && !_isDisposed) {
        _mappings = List.unmodifiable(await _mappingRepository.getMappings());
        _notifyIfActive();
      }
    } catch (_) {
      // Keep the saved global setting even if mapping propagation fails.
    }
  }

  /// Updates whether post-Auto-Sync confirmation alerts are shown.
  Future<bool> setShowPostRecordAlerts(bool enabled) {
    return updateSettings(
      _settings.copyWith(showPostRecordAlerts: enabled, updatedAt: _clock()),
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
        rawSmsRetentionDays: SmsSyncSettings.fixedRawSmsRetentionDays,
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

  /// Creates or updates a monitored bank SMS rule.
  Future<bool> upsertAccountMapping({
    required String bankFormat,
    String? accountReference,
    String? accountId,
    String? targetAccountType,
    bool? allowAutoSync,
    bool isActive = true,
  }) async {
    if (_isDisposed || _isSaving) {
      return false;
    }
    final String trimmedBank = bankFormat.trim();
    final String? trimmedAccountId = accountId?.trim();
    final String? normalizedAccountId =
        trimmedAccountId == null || trimmedAccountId.isEmpty
        ? null
        : trimmedAccountId;
    final String? normalizedTargetType =
        SmsAccountMapping.normalizeTargetAccountType(targetAccountType);
    if (trimmedBank.isEmpty ||
        (normalizedAccountId == null && normalizedTargetType == null)) {
      _errorMessage = 'Bank format and account type or account are required.';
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
      final bool effectiveAllowAutoSync =
          allowAutoSync ?? (_settings.syncMode == SmsSyncMode.autoSync);
      final SmsAccountMapping mapping = SmsAccountMapping(
        id: 'map_${now.microsecondsSinceEpoch}_${++_mappingSequence}',
        bankFormat: trimmedBank,
        accountReferenceNormalized: normalizedRef,
        accountId: normalizedAccountId,
        targetAccountType: normalizedTargetType,
        allowAutoSync: effectiveAllowAutoSync,
        isActive: isActive,
        createdAt: now,
      );
      await _mappingRepository.upsertMapping(mapping);
      if (_isDisposed) {
        return false;
      }
      if (trimmedBank == 'bankOfCeylon' && !_settings.bocEnabled) {
        final SmsSyncSettings enabledSettings = _settings.copyWith(
          bocEnabled: true,
          rawSmsRetentionDays: SmsSyncSettings.fixedRawSmsRetentionDays,
          updatedAt: now,
        );
        await _settingsRepository.saveSettings(enabledSettings);
        if (_isDisposed) {
          return false;
        }
        _settings = enabledSettings;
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
  ///
  /// When [account] is omitted (`null`), the destination is resolved from live
  /// persisted accounts and the user's active monitored-bank configuration
  /// (materializing the single backing bank account if needed without creating
  /// duplicates).
  Future<bool> confirmPendingTransaction({
    required PendingSmsTransaction pending,
    Account? account,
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
    final TransactionDirection detectedDirection =
        pending.transactionType == TransactionDirection.credit.dbValue
        ? TransactionDirection.credit
        : TransactionDirection.debit;
    if (transactionType != detectedDirection) {
      _errorMessage =
          'Transaction direction (${detectedDirection.dbValue}) is determined '
          'from the bank notification and cannot be changed.';
      _notifyIfActive();
      return false;
    }
    final String trimmedDescription = description.trim();
    if (amountMinor <= 0 || trimmedDescription.isEmpty) {
      _errorMessage = 'Valid positive amount and description are required.';
      _notifyIfActive();
      return false;
    }

    Account? resolvedAccount = account;
    if (resolvedAccount != null) {
      if (resolvedAccount.isPhysicalCashWallet) {
        _errorMessage =
            'Cash on Hand wallets cannot receive bank SMS transactions.';
        _notifyIfActive();
        return false;
      }
      final Currency? pendingCurrency = Currency.tryFromToken(pending.currency);
      if (pendingCurrency == null ||
          pendingCurrency != resolvedAccount.currency) {
        _errorMessage =
            'Selected account uses ${resolvedAccount.currency.code}, which does not match SMS currency ${pending.currency}.';
        _notifyIfActive();
        return false;
      }
      if (!SmsAccountMatcher.isAccountEligibleForPending(
        pending: pending,
        account: resolvedAccount,
      )) {
        _errorMessage =
            'Selected account "${resolvedAccount.name}" does not belong to ${pending.bankName}. '
            'Please select a matching ${pending.bankName} account.';
        _notifyIfActive();
        return false;
      }
    }

    _isSaving = true;
    _errorMessage = null;
    _notifyIfActive();

    try {
      if (resolvedAccount == null) {
        resolvedAccount = await _resolveOrCreateAccountForPending(pending);
        if (_isDisposed) {
          return false;
        }
        if (resolvedAccount == null) {
          _errorMessage ??=
              'Unable to resolve an eligible ${pending.bankName} (${pending.currency}) account.';
          _notifyIfActive();
          return false;
        }
      }

      if (resolvedAccount.isPhysicalCashWallet ||
          !SmsAccountMatcher.isAccountEligibleForPending(
            pending: pending,
            account: resolvedAccount,
          )) {
        _errorMessage =
            'Selected account "${resolvedAccount.name}" is not eligible for '
            '${pending.bankName} (${pending.currency}).';
        _notifyIfActive();
        return false;
      }

      final DateTime now = _clock();
      final TransactionRecord record = TransactionRecord(
        id: 'txn_${pending.id}',
        accountId: resolvedAccount.id,
        transactionType: detectedDirection,
        amountMinor: amountMinor,
        currency: resolvedAccount.currency.code,
        bankName: pending.bankName,
        accountReference: pending.accountReference,
        availableBalanceMinor: pending.availableBalanceMinor,
        description: trimmedDescription,
        category: category,
        occurredAt: occurredAt,
        source: TransactionSource.smsReview,
        pendingSmsId: pending.id,
        smsDedupKey: pending.exactFingerprint,
        parsingSource: pending.parsingSource,
        templateId: pending.templateId,
        templateVersion: pending.templateVersion,
        notificationReceivedAt: pending.notificationReceivedAt,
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
      if (committed &&
          pending.validationWarnings.contains(
            SmsSyncProcessor.formatMismatchReviewWarning,
          )) {
        final UserApprovedFormatLearner? formatLearner =
            _userApprovedFormatLearner ??
            (_learnedTemplateRepository == null
                ? null
                : UserApprovedFormatLearner(
                    templateRepository: _learnedTemplateRepository,
                    senderRegistry:
                        _processor.parser.formatDetector.senderRegistry,
                    formatDetector: _processor.parser.formatDetector,
                    clock: _clock,
                  ));
        if (formatLearner != null) {
          try {
            await formatLearner.learnAndActivateFromConfirmedFormatMismatch(
              reviewedPending: pending.copyWith(status: targetStatus),
              confirmedRecord: record,
            );
          } catch (_) {
            // Format template persistence failure must never roll back or
            // block a confirmed ledger transaction.
          }
        }
      }
      if (committed && pending.parsingSource == SmsParsingSource.cloudLlm) {
        final ReviewedLlmTemplateLearner? learner =
            _reviewedTemplateLearner ??
            (_learnedTemplateRepository == null
                ? null
                : ReviewedLlmTemplateLearner(
                    templateRepository: _learnedTemplateRepository,
                    clock: _clock,
                  ));
        if (learner != null) {
          try {
            await learner.learnFromReviewedPending(
              reviewedPending: pending.copyWith(status: targetStatus),
              confirmedRecord: record,
            );
          } catch (_) {
            // Candidate learning failure must never roll back or block confirmed ledger writes.
          }
        }
      }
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

  /// Resolves an existing eligible account or materializes the single backing
  /// bank account for an active monitored-bank configuration.
  Future<Account?> _resolveOrCreateAccountForPending(
    PendingSmsTransaction pending,
  ) async {
    final List<Account> liveAccounts = await _accountRepository.getAccounts();
    final List<SmsAccountMapping> liveMappings = await _mappingRepository
        .getMappings();
    final SmsReviewAccountResolution resolution =
        SmsAccountMatcher.resolveReviewAccountDestination(
          pending: pending,
          accounts: liveAccounts,
          mappings: liveMappings,
        );
    if (resolution.status == SmsReviewAccountStatus.resolvedExistingAccount &&
        resolution.account != null) {
      return resolution.account;
    }
    if (resolution.status !=
            SmsReviewAccountStatus.resolvedMonitoredBankDestination ||
        resolution.bankFormat == null ||
        resolution.targetAccountType == null ||
        resolution.currency == null) {
      _errorMessage = resolution.warningMessage;
      return null;
    }

    final SmsBankFormat bankFormat = resolution.bankFormat!;
    final String targetType = resolution.targetAccountType!;
    final Currency currency = resolution.currency!;
    final String deterministicId =
        'acc_sms_${bankFormat.name}_${targetType}_${currency.name}';

    // Guard against duplicate creation if the backing account already exists.
    final Account? existingById = await _accountRepository.getAccountById(
      deterministicId,
    );
    if (existingById != null &&
        SmsAccountMatcher.isAccountEligibleForPending(
          pending: pending,
          account: existingById,
        )) {
      return existingById;
    }

    final SupportedSyncBank? supportedBank = SupportedSyncBank.tryById(
      bankFormat.name,
    );
    final String typeLabel = targetType == 'current' ? 'Current' : 'Savings';
    final Account created = Account(
      id: deterministicId,
      name: supportedBank?.displayName ?? bankFormat.bankName,
      subtitle: typeLabel,
      color: SupportedSyncBank.badgeColorForId(bankFormat.name),
      balanceMinor: 0,
      currency: currency,
      type: AccountType.bank,
      transactionCount: 0,
      isPrimary: false,
    );
    await _accountRepository.addAccount(created);
    return created;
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
      } else {
        _notifyIfActive();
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

  /// Explicitly re-queues retained `'rejected'` incoming notifications (all or
  /// a single [queueId]) and triggers a queue drain cycle, rechecking sender
  /// verification, bank settings, and parser eligibility.
  Future<int> retryRejectedQueueItems({int? queueId}) async {
    if (_isDisposed) {
      return 0;
    }
    try {
      final int resetCount = await _notificationSource.retryRejectedQueueItems(
        queueId: queueId,
      );
      if (_isDisposed) {
        return 0;
      }
      await _reloadSnapshotState();
      if (resetCount > 0) {
        await syncPendingQueue();
      } else {
        _notifyIfActive();
      }
      return resetCount;
    } catch (_) {
      if (!_isDisposed) {
        _errorMessage = 'Failed to retry rejected notifications.';
        _notifyIfActive();
      }
      return 0;
    }
  }

  /// Explicitly confirms a held bank message rejected solely due to a bank SMS
  /// format mismatch (`unsupported_bank_format`) from a recognized bank sender,
  /// routing it safely into Pending SMS Review with full validation, duplicate
  /// detection, and account matching.
  ///
  /// Never allows confirming security or sender-validation failures
  /// (`unverifiedSender`, `unknownSender`, `senderBodyConflict`).
  Future<bool> confirmHeldFormatMismatchItem(
    RejectedIncomingQueueItem item,
  ) async {
    if (_isDisposed ||
        _isSaving ||
        _confirmingRejectedQueueIds.contains(item.queueId)) {
      return false;
    }
    if (!item.canConfirmFormatMismatch) {
      _errorMessage =
          'This held notification cannot be confirmed because it failed '
          'sender or security validation.';
      _notifyIfActive();
      return false;
    }
    _confirmingRejectedQueueIds.add(item.queueId);
    // Register queueId BEFORE resetting the rejected row to 'queued' so no
    // concurrent drain can claim the item without format-confirmation context.
    _pendingConfirmedFormatMismatchQueueIds.add(item.queueId);
    try {
      final int resetCount = await _notificationSource.retryRejectedQueueItems(
        queueId: item.queueId,
      );
      if (_isDisposed) {
        return false;
      }
      if (resetCount <= 0) {
        _pendingConfirmedFormatMismatchQueueIds.remove(item.queueId);
        await _reloadSnapshotState();
        _notifyIfActive();
        return false;
      }
      final SmsSyncCycleResult? result = await syncPendingQueue(
        confirmedFormatMismatchQueueIds: <int>{item.queueId},
      );
      if (_isDisposed) {
        return false;
      }
      final bool stillHeld = _queueDiagnostics.rejectedIncomingItems.any(
        (RejectedIncomingQueueItem rejected) =>
            rejected.queueId == item.queueId,
      );
      if (stillHeld) {
        _errorMessage =
            'Could not extract a valid transaction from this bank message.';
        _notifyIfActive();
        return false;
      }
      final bool movedToPending = (result?.pendingSaved ?? 0) > 0;
      if (movedToPending) {
        await _notificationSource.dismissTransactionConfirmationNotification(
          SmsSyncProcessor.unsupportedFormatNotificationIdForQueueItem(
            item.queueId,
          ),
        );
      }
      return movedToPending;
    } catch (_) {
      _pendingConfirmedFormatMismatchQueueIds.remove(item.queueId);
      if (!_isDisposed) {
        _errorMessage = 'Failed to confirm held bank notification.';
        _notifyIfActive();
      }
      return false;
    } finally {
      _confirmingRejectedQueueIds.remove(item.queueId);
    }
  }

  /// Explicitly dismisses a retained `'rejected'` incoming notification row
  /// without exposing or importing its contents.
  Future<bool> dismissRejectedQueueItem(int queueId) async {
    if (_isDisposed) {
      return false;
    }
    try {
      final bool dismissed = await _notificationSource.dismissRejectedQueueItem(
        queueId: queueId,
      );
      if (_isDisposed) {
        return false;
      }
      if (dismissed) {
        await _notificationSource.dismissTransactionConfirmationNotification(
          SmsSyncProcessor.unsupportedFormatNotificationIdForQueueItem(queueId),
        );
      }
      await _reloadSnapshotState();
      _notifyIfActive();
      return dismissed;
    } catch (_) {
      if (!_isDisposed) {
        _errorMessage = 'Failed to dismiss rejected notification.';
        _notifyIfActive();
      }
      return false;
    }
  }

  /// Runs a manual, non-sensitive Cloud AI backend health check (`GET /health`).
  ///
  /// Never polls automatically, never leaks credentials or raw backend errors,
  /// and preserves safe NoOp behaviour when the backend is unconfigured.
  Future<BackendHealthCheckResult> checkBackendHealth() async {
    if (_isDisposed) {
      return BackendHealthCheckResult(
        state: BackendHealthCheckState.notConfigured,
        checkedAt: _clock(),
      );
    }
    if (_isCheckingBackendHealth) {
      return _backendHealthResult ??
          BackendHealthCheckResult(
            state: isBackendConfigured
                ? BackendHealthCheckState.unavailable
                : BackendHealthCheckState.notConfigured,
            checkedAt: _clock(),
          );
    }

    _isCheckingBackendHealth = true;
    _notifyIfActive();

    try {
      final Future<BackendHealthCheckResult> Function()? customChecker =
          _backendHealthChecker;
      final BackendHealthCheckResult result = customChecker != null
          ? await customChecker()
          : await LlmBackendHealthChecker.check(_llmApiClient, clock: _clock);
      if (!_isDisposed) {
        _backendHealthResult = result;
      }
      return result;
    } catch (_) {
      final BackendHealthCheckResult fallback = BackendHealthCheckResult(
        state: isBackendConfigured
            ? BackendHealthCheckState.unavailable
            : BackendHealthCheckState.notConfigured,
        checkedAt: _clock(),
      );
      if (!_isDisposed) {
        _backendHealthResult = fallback;
      }
      return fallback;
    } finally {
      if (!_isDisposed) {
        _isCheckingBackendHealth = false;
        _notifyIfActive();
      }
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
        final bool forceLedgerRefresh = _refreshLedgerOnNextSync;
        _refreshLedgerOnNextSync = false;
        final Set<int> confirmedIds = Set<int>.of(
          _pendingConfirmedFormatMismatchQueueIds,
        );
        _pendingConfirmedFormatMismatchQueueIds.clear();
        final String ownerToken = _nextOwnerToken();
        final SmsSyncCycleResult result = await _processor.processPendingQueue(
          engineKind: SmsEngineKind.main,
          ownerToken: ownerToken,
          releaseLeaseOnFinish: true,
          confirmedFormatMismatchQueueIds: confirmedIds,
        );
        latestResult = result;
        if (_isDisposed) {
          break;
        }
        _lastCycleResult = result;
        if (result.hasLedgerMutations ||
            !result.leaseAcquired ||
            forceLedgerRefresh) {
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

  Future<bool> _refreshPermissions() async {
    final bool accessEnabled = await _notificationSource
        .isNotificationAccessEnabled();
    final bool appAlertsEnabled = await _notificationSource
        .areAppNotificationsEnabled();
    if (_isDisposed) {
      return false;
    }
    final bool changed =
        _isNotificationAccessEnabled != accessEnabled ||
        _areAppNotificationsEnabled != appAlertsEnabled;
    _isNotificationAccessEnabled = accessEnabled;
    _areAppNotificationsEnabled = appAlertsEnabled;
    return changed;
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
