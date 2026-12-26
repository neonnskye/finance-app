import '../../../data/repositories/account_repository.dart';
import '../../../data/repositories/learned_sms_template_repository.dart';
import '../../../data/repositories/pending_sms_repository.dart';
import '../../../data/repositories/sms_account_mapping_repository.dart';
import '../../../data/repositories/sms_sync_settings_repository.dart';
import '../../../data/repositories/transaction_repository.dart';
import '../../../domain/models/account.dart';
import '../../../domain/models/currency.dart';
import '../../../domain/models/dashboard_transaction.dart';
import '../../../domain/models/learned_sms_template.dart';
import '../../../domain/models/pending_sms_transaction.dart';
import '../../../domain/models/sms_account_mapping.dart';
import '../../../domain/models/sms_parsing_provenance.dart';
import '../../../domain/models/sms_sync_settings.dart';
import '../../../domain/models/transaction_record.dart';
import '../../../ui/core/formatters/money_formatter.dart';
import '../../../ui/features/sms_sync/models/supported_sync_bank.dart';
import '../models/incoming_sms_notification.dart';
import '../models/learned_template_spec.dart';
import '../models/parsed_sms_transaction.dart';
import '../models/sms_bank_format.dart';
import 'bank_format_detector.dart';
import 'llm_sms_api_client.dart';
import 'llm_sms_interpreter.dart';
import 'local_sms_template_matcher.dart';
import 'sms_account_matcher.dart';
import 'sms_auto_sync_eligibility_evaluator.dart';
import 'sms_duplicate_detector.dart';
import 'sms_fingerprint.dart';
import 'sms_notification_source.dart';
import 'sms_preprocessor.dart';
import 'sms_transaction_parser.dart';
import 'sms_transaction_validator.dart';
import 'trusted_bank_sender_registry.dart';

/// Summary of one serialized SMS sync drain cycle.
class SmsSyncCycleResult {
  /// Creates an [SmsSyncCycleResult].
  const SmsSyncCycleResult({
    required this.leaseAcquired,
    this.incomingClaimed = 0,
    this.incomingSkipped = 0,
    this.incomingRejected = 0,
    this.pendingSaved = 0,
    this.autoRecorded = 0,
    this.duplicatesFlagged = 0,
    this.nativeActionsProcessed = 0,
    this.scrubbedRawSmsCount = 0,
    this.failedCount = 0,
  });

  /// Whether the sync lease was acquired for this engine/owner token.
  final bool leaseAcquired;

  /// Number of incoming native queue rows claimed during the cycle.
  final int incomingClaimed;

  /// Number of incoming rows intentionally skipped and acknowledged.
  final int incomingSkipped;

  /// Number of incoming rows parked in non-retryable `'rejected'` retention.
  final int incomingRejected;

  /// Number of incoming rows saved to `pending_sms_transactions` as pending.
  final int pendingSaved;

  /// Number of incoming rows auto-recorded into `transaction_entries`.
  final int autoRecorded;

  /// Number of incoming rows flagged as possible duplicates.
  final int duplicatesFlagged;

  /// Number of native `Accept`/`Dismiss` actions processed and acknowledged.
  final int nativeActionsProcessed;

  /// Number of expired raw SMS payloads scrubbed according to retention policy.
  final int scrubbedRawSmsCount;

  /// Number of queue items or native actions marked failed for retry.
  final int failedCount;

  /// Total items handled cleanly in this cycle (reported to WorkManager).
  int get processedCount =>
      incomingSkipped +
      incomingRejected +
      pendingSaved +
      autoRecorded +
      nativeActionsProcessed;

  /// Whether permanent ledger rows (`transaction_entries`) or account balances
  /// may have changed during this cycle.
  bool get hasLedgerMutations => autoRecorded > 0 || nativeActionsProcessed > 0;
}

/// Processes native Android incoming SMS notifications and notification actions
/// into Drift (`pending_sms_transactions` and `transaction_entries`) with strict
/// lease coordination, integer minor-unit math, duplicate guards, and safe ack.
class SmsSyncProcessor {
  /// Visible Review First warning attached to transactions parsed from
  /// unverified observed sender candidates.
  static const String unverifiedSenderReviewWarning =
      'Sender not independently verified – please check this transaction '
      'before accepting.';

  /// Visible Review First warning attached to transactions explicitly confirmed
  /// by the user after a bank SMS format mismatch.
  static const String formatMismatchReviewWarning =
      'Bank SMS format differed from the standard template – please verify '
      'the extracted details before confirming.';

  /// Notification title displayed when Auto-Sync records a transaction.
  static const String transactionAddedNotificationTitle =
      'Dhare – Transaction Added';

  /// Notification title displayed when a possible duplicate SMS is detected.
  static const String duplicateTransactionNotificationTitle =
      'Dhare – Duplicate Transaction Detected';

  /// Notification title displayed when a newly received recognized-bank SMS
  /// is held as `unsupported_bank_format`.
  static const String unsupportedFormatNotificationTitle =
      'New SMS Format Needs Review';

  /// Notification body displayed when a newly received recognized-bank SMS
  /// is held as `unsupported_bank_format`.
  static const String unsupportedFormatNotificationBody =
      "We received a bank SMS in a format Dhare doesn't recognize yet. "
      'Please review and confirm the format before proceeding.';

  /// Default batch size claimed per native queue polling iteration.
  static const int defaultBatchLimit = 20;

  static const String _pendingSmsIdPrefix = 'psms_';
  static const String _transactionIdPrefix = 'txn_';
  static const String _autoSyncAccountIdPrefix = 'acc_sms_';
  static const int _pendingIdHashLength = 24;
  static const double _minorUnitsPerMajorUnit = 100.0;
  static const int _fnv1aLowOffsetBasis = 0x811c9dc5;
  static const int _fnv1aHighOffsetBasis = 0x9e3779b9;
  static const int _fnv1aPrime = 0x01000193;
  static const int _uint32Mask = 0xffffffff;

  /// Deterministic notification identifier prefix for held unsupported-format
  /// queue items.
  static String unsupportedFormatNotificationIdForQueueItem(int queueId) =>
      'unsupported_format_$queueId';

  /// Creates an [SmsSyncProcessor].
  const SmsSyncProcessor({
    required this._notificationSource,
    required this._settingsRepository,
    required this._mappingRepository,
    required this._pendingSmsRepository,
    required this._transactionRepository,
    required this._accountRepository,
    this._localTemplateMatcher,
    this._learnedTemplateRepository,
    this._llmSmsInterpreter,
    this.parser = const SmsTransactionParser(),
    this.validator = const SmsTransactionValidator(),
    this.accountMatcher = const SmsAccountMatcher(),
    this.autoSyncEligibilityEvaluator = const SmsAutoSyncEligibilityEvaluator(),
    this.duplicateDetector = const SmsDuplicateDetector(),
    this.clock,
    this.batchLimit = defaultBatchLimit,
  });

  final SmsNotificationSource _notificationSource;
  final SmsSyncSettingsRepository _settingsRepository;
  final SmsAccountMappingRepository _mappingRepository;
  final PendingSmsRepository _pendingSmsRepository;
  final TransactionRepository _transactionRepository;
  final AccountRepository _accountRepository;
  final LocalSmsTemplateMatcher? _localTemplateMatcher;
  final LearnedSmsTemplateRepository? _learnedTemplateRepository;
  final LlmSmsInterpreter? _llmSmsInterpreter;

  /// Parser used for incoming SMS notifications (strict production mode by
  /// default).
  final SmsTransactionParser parser;

  /// Validator used before queuing or auto-recording parsed transactions.
  final SmsTransactionValidator validator;

  /// Account matcher mapping bank SMS formats/refs to persisted accounts.
  final SmsAccountMatcher accountMatcher;

  /// Evaluator determining whether parsed transactions satisfy Auto-Sync
  /// safety gates.
  final SmsAutoSyncEligibilityEvaluator autoSyncEligibilityEvaluator;

  /// Transaction-aware duplicate detector evaluating all available SMS fields
  /// across pending and committed records.
  final SmsDuplicateDetector duplicateDetector;

  /// Optional clock override for deterministic tests.
  final DateTime Function()? clock;

  /// Maximum batch size per native queue claim.
  final int batchLimit;

  /// Drains pending native actions and incoming notifications under the native
  /// `native_sync_lease`. Returns `leaseAcquired: false` if another engine
  /// currently holds the lease.
  Future<SmsSyncCycleResult> processPendingQueue({
    required SmsEngineKind engineKind,
    required String ownerToken,
    bool releaseLeaseOnFinish = true,
    Set<int> confirmedFormatMismatchQueueIds = const <int>{},
  }) async {
    final String trimmedOwner = ownerToken.trim();
    if (trimmedOwner.isEmpty) {
      throw ArgumentError.value(
        ownerToken,
        'ownerToken',
        'ownerToken must not be empty.',
      );
    }

    final bool acquired = await _notificationSource.acquireSyncLease(
      engineKind: engineKind,
      ownerToken: trimmedOwner,
    );
    if (!acquired) {
      return const SmsSyncCycleResult(leaseAcquired: false);
    }

    int incomingClaimed = 0;
    int incomingSkipped = 0;
    int incomingRejected = 0;
    int pendingSaved = 0;
    int autoRecorded = 0;
    int duplicatesFlagged = 0;
    int nativeActionsProcessed = 0;
    int scrubbedRawSmsCount = 0;
    int failedCount = 0;

    try {
      await _notificationSource.reclaimStaleLeases();

      final SmsSyncSettings settings = await _settingsRepository.getSettings();

      final ({int processed, int failed}) actionResult =
          await _drainNativeActions(trimmedOwner);
      nativeActionsProcessed += actionResult.processed;
      failedCount += actionResult.failed;

      while (true) {
        final List<IncomingSmsNotification> batch = await _notificationSource
            .claimNextIncomingBatch(
              ownerToken: trimmedOwner,
              limit: batchLimit,
            );
        if (batch.isEmpty) {
          break;
        }
        incomingClaimed += batch.length;

        final List<SmsAccountMapping> mappings = settings.isEnabled
            ? await _mappingRepository.getMappings()
            : const [];
        List<Account> accounts = settings.isEnabled
            ? await _accountRepository.getAccounts()
            : const [];

        bool hadFailure = false;
        for (final IncomingSmsNotification notification in batch) {
          try {
            final _IncomingOutcome outcome = await _processIncomingNotification(
              notification: notification,
              settings: settings,
              mappings: mappings,
              accounts: accounts,
              confirmedFormatMismatchQueueIds: confirmedFormatMismatchQueueIds,
            );
            if (outcome.type == _IncomingOutcomeType.autoRecorded &&
                settings.isEnabled) {
              accounts = await _accountRepository.getAccounts();
            }
            switch (outcome.type) {
              case _IncomingOutcomeType.skipped:
                incomingSkipped += 1;
              case _IncomingOutcomeType.rejected:
                incomingRejected += 1;
              case _IncomingOutcomeType.savedPending:
                pendingSaved += 1;
              case _IncomingOutcomeType.savedPendingPossibleDuplicate:
                pendingSaved += 1;
                duplicatesFlagged += 1;
              case _IncomingOutcomeType.autoRecorded:
                autoRecorded += 1;
            }
            if (notification.queueId != null) {
              if (outcome.type == _IncomingOutcomeType.rejected) {
                final bool rejectedPersisted = await _notificationSource
                    .rejectIncomingNotification(
                      queueId: notification.queueId!,
                      ownerToken: trimmedOwner,
                      rejectionReason: outcome.rejectionReason!,
                      detectedBankFormat: outcome.detectedBankFormat,
                    );
                final bool isConfirmableUnsupportedFormat =
                    outcome.rejectionReason ==
                        NativeIncomingRejectionReason
                            .unsupportedBankFormat
                            .dbValue &&
                    outcome.detectedBankFormat != null &&
                    SmsBankFormat.values.any(
                      (SmsBankFormat f) =>
                          f.isKnown && f.name == outcome.detectedBankFormat,
                    );
                if (rejectedPersisted &&
                    isConfirmableUnsupportedFormat &&
                    settings.showPostRecordAlerts &&
                    notification.attemptCount == 0 &&
                    !confirmedFormatMismatchQueueIds.contains(
                      notification.queueId,
                    )) {
                  try {
                    await _notificationSource.showUnsupportedFormatNotification(
                      notificationId:
                          unsupportedFormatNotificationIdForQueueItem(
                            notification.queueId!,
                          ),
                      title: unsupportedFormatNotificationTitle,
                      body: unsupportedFormatNotificationBody,
                    );
                  } catch (_) {
                    // Never fail rejected-item retention if posting the alert throws.
                  }
                }
              } else {
                await _notificationSource.ackIncomingNotification(
                  queueId: notification.queueId!,
                  ownerToken: trimmedOwner,
                );
              }
            }
          } catch (error) {
            hadFailure = true;
            failedCount += 1;
            if (notification.queueId != null) {
              await _notificationSource.failIncomingNotification(
                queueId: notification.queueId!,
                ownerToken: trimmedOwner,
                error: error.toString(),
                requiresConnectivity:
                    error is _RetryableIncomingSmsException &&
                    error.requiresConnectivity,
              );
            }
          }
        }

        await _notificationSource.renewSyncLease(trimmedOwner);
        if (hadFailure || batch.length < batchLimit) {
          break;
        }
      }

      final DateTime now = (clock ?? DateTime.now)();
      final DateTime cutoff = now.subtract(
        SmsSyncSettings.fixedRawSmsRetention,
      );
      scrubbedRawSmsCount = await _pendingSmsRepository.scrubExpiredRawSms(
        cutoff,
      );
      await _notificationSource.cleanupExpiredFailedQueueItems(
        failedTtl: SmsSyncSettings.fixedRawSmsRetention,
      );

      if (incomingClaimed > 0) {
        await _settingsRepository.updateLastProcessedAt(now);
      }

      return SmsSyncCycleResult(
        leaseAcquired: true,
        incomingClaimed: incomingClaimed,
        incomingSkipped: incomingSkipped,
        incomingRejected: incomingRejected,
        pendingSaved: pendingSaved,
        autoRecorded: autoRecorded,
        duplicatesFlagged: duplicatesFlagged,
        nativeActionsProcessed: nativeActionsProcessed,
        scrubbedRawSmsCount: scrubbedRawSmsCount,
        failedCount: failedCount,
      );
    } finally {
      if (releaseLeaseOnFinish) {
        await _notificationSource.releaseSyncLease(trimmedOwner);
      }
    }
  }

  Future<({int processed, int failed})> _drainNativeActions(
    String ownerToken,
  ) async {
    int processed = 0;
    int failed = 0;

    while (true) {
      final List<NativePendingAction> actions = await _notificationSource
          .claimNextNativeActions(ownerToken: ownerToken, limit: batchLimit);
      if (actions.isEmpty) {
        break;
      }

      bool hadFailure = false;
      for (final NativePendingAction action in actions) {
        try {
          await _processNativeAction(action);
          await _notificationSource.ackNativeAction(
            pendingTxId: action.pendingTxId,
            ownerToken: ownerToken,
            cancelNotification: true,
          );
          processed += 1;
        } catch (error) {
          hadFailure = true;
          failed += 1;
          await _notificationSource.failNativeAction(
            pendingTxId: action.pendingTxId,
            ownerToken: ownerToken,
            error: error.toString(),
          );
        }
      }

      await _notificationSource.renewSyncLease(ownerToken);
      if (hadFailure || actions.length < batchLimit) {
        break;
      }
    }

    return (processed: processed, failed: failed);
  }

  Future<void> _processNativeAction(NativePendingAction action) async {
    final PendingSmsTransaction? pending = await _pendingSmsRepository.getById(
      action.pendingTxId,
    );
    if (pending == null) {
      return;
    }

    final DateTime now = (clock ?? DateTime.now)();

    switch (action.actionType) {
      case NativeSmsActionType.dismiss:
        if (pending.status == PendingSmsStatus.pending) {
          await _pendingSmsRepository.markDismissed(
            pending.id,
            resolvedAt: now,
          );
        }
      case NativeSmsActionType.accept:
        if (pending.status != PendingSmsStatus.pending) {
          return;
        }
        final Account? targetAccount = await _resolveEligibleAcceptAccount(
          pending,
        );
        if (targetAccount == null) {
          // Account missing, mismatched, or candidate ineligible: keep row
          // pending for manual review while dismissing the stale Accept alert.
          return;
        }
        final TransactionRecord record = _buildTransactionRecord(
          pending: pending,
          account: targetAccount,
          source: TransactionSource.smsAccept,
          now: now,
        );
        await _transactionRepository.commitPendingSmsTransaction(
          pendingSmsId: pending.id,
          targetStatus: PendingSmsStatus.accepted,
          record: record,
        );
    }
  }

  Future<Account?> _resolveEligibleAcceptAccount(
    PendingSmsTransaction pending,
  ) async {
    final SmsParsingSource? source = pending.parsingSource;
    if (source == null ||
        !source.isEligibleForQuickAccept ||
        SmsParsingSource.hasCloudLlmTemplateMarker(pending.templateId)) {
      return null;
    }
    final BankFormatDetector effectiveDetector = parser.effectiveFormatDetector;
    final TrustedBankSenderMatchResult senderMatch = effectiveDetector
        .senderRegistry
        .resolvePersistedSender(pending.sender);
    final bool allowLegacy = parser.effectiveAllowLegacyUnverifiedSenders;
    if (senderMatch.hasConflict ||
        (senderMatch.isLegacyUnverified && !allowLegacy) ||
        (effectiveDetector.effectiveMode ==
                BankFormatDetectionMode.strictProduction &&
            (!senderMatch.isMatched ||
                senderMatch.format.name != pending.bankFormat))) {
      return null;
    }
    if (pending.validationErrors.isNotEmpty ||
        pending.isPossibleDuplicate ||
        pending.amountMinor <= 0 ||
        pending.matchedAccountId == null) {
      return null;
    }
    if (pending.transactionType != TransactionDirection.debit.dbValue &&
        pending.transactionType != TransactionDirection.credit.dbValue) {
      return null;
    }
    final bool allowedMatchTier =
        pending.matchConfidence == AccountMatchConfidence.exactMapping ||
        pending.matchConfidence == AccountMatchConfidence.bankDefaultTrusted ||
        pending.matchConfidence == AccountMatchConfidence.bankDefaultUntrusted;
    if (!allowedMatchTier) {
      return null;
    }

    final Account? account = await _accountRepository.getAccountById(
      pending.matchedAccountId!,
    );
    if (account == null || account.isPhysicalCashWallet) {
      return null;
    }

    final Currency? parsedCurrency = Currency.tryFromToken(pending.currency);
    if (parsedCurrency == null || parsedCurrency != account.currency) {
      return null;
    }
    return account;
  }

  /// Orchestrates the full incoming-SMS pipeline for a single native queue
  /// notification:
  /// 1. Sender verification and observed-candidate resolution.
  /// 2. Deterministic parsing with learned-template, Cloud AI, and
  ///    user-confirmed format-mismatch fallbacks.
  /// 3. Parse failure classification (skip vs non-retryable rejection).
  /// 4. Validation, account matching, and duplicate evaluation.
  /// 5. Auto-Sync eligibility check, persistence, and alert dispatch.
  Future<_IncomingOutcome> _processIncomingNotification({
    required IncomingSmsNotification notification,
    required SmsSyncSettings settings,
    required List<SmsAccountMapping> mappings,
    required List<Account> accounts,
    Set<int> confirmedFormatMismatchQueueIds = const <int>{},
  }) async {
    if (!settings.isEnabled) {
      return const _IncomingOutcome.skipped();
    }

    final DateTime now = (clock ?? DateTime.now)();
    final PreprocessedSms preprocessed = parser.preprocessor.preprocess(
      sender: notification.sender,
      body: notification.body,
    );
    final BankFormatDetector effectiveDetector = parser.effectiveFormatDetector;
    final TrustedBankSenderMatchResult senderMatch = effectiveDetector
        .senderRegistry
        .resolveSender(
          notification.sender,
          packageName: notification.packageName,
          senderSource: notification.senderSource,
        );
    final bool effectiveReleaseBuild = parser.effectiveIsReleaseBuild;
    final bool allowLegacy = parser.effectiveAllowLegacyUnverifiedSenders;
    final bool senderAllowed =
        senderMatch.isMatched &&
        (!senderMatch.isLegacyUnverified || allowLegacy);

    if (senderMatch.isMatched &&
        senderMatch.format == SmsBankFormat.bankOfCeylon &&
        !settings.bocEnabled) {
      return const _IncomingOutcome.skipped();
    }

    if (preprocessed.isEmpty) {
      return const _IncomingOutcome.skipped();
    }

    ObservedSenderCandidateMatchResult? observedCandidateMatch;
    if (!senderMatch.isMatched &&
        !senderMatch.hasConflict &&
        senderMatch.status != TrustedSenderMatchStatus.untrustedSource) {
      observedCandidateMatch = effectiveDetector.senderRegistry
          .resolveObservedCandidate(notification.sender);
      if (observedCandidateMatch.hasConflict) {
        return const _IncomingOutcome.rejected(reason: 'sender_body_conflict');
      }
      if (!observedCandidateMatch.isMatched &&
          effectiveDetector.effectiveMode !=
              BankFormatDetectionMode.developmentAndTesting) {
        // Ignore non-bank senders (e.g., Airtel, telcos, merchants, personal
        // numbers) completely before entering the bank SMS parsing pipeline.
        return const _IncomingOutcome.skipped();
      }
    }

    SmsParseResult parseResult = parser.parseIncomingNotification(notification);
    bool isObservedUnverifiedCandidate = false;
    bool isUserConfirmedFormatMismatch = false;

    if (!senderAllowed &&
        !senderMatch.hasConflict &&
        senderMatch.status != TrustedSenderMatchStatus.untrustedSource &&
        !parseResult.detection.hasConflict &&
        _isUnparsed(parseResult)) {
      observedCandidateMatch ??= effectiveDetector.senderRegistry
          .resolveObservedCandidate(notification.sender);
      if (observedCandidateMatch.hasConflict) {
        return const _IncomingOutcome.rejected(reason: 'sender_body_conflict');
      }
      if (observedCandidateMatch.isMatched) {
        if (observedCandidateMatch.format == SmsBankFormat.bankOfCeylon &&
            !settings.bocEnabled) {
          return const _IncomingOutcome.skipped();
        }
        parseResult = parser.parseForObservedCandidate(
          notification: notification,
          candidateFormat: observedCandidateMatch.format,
        );
        isObservedUnverifiedCandidate = true;
      }
    }

    if (parseResult.isSuccess &&
        parseResult.detection.format == SmsBankFormat.bankOfCeylon &&
        !settings.bocEnabled) {
      return const _IncomingOutcome.skipped();
    }

    // Stage 2: Fallback parsing (local learned template -> Cloud AI ->
    // user-confirmed format mismatch).
    final _FallbackParseResolution fallbackResolution =
        await _tryFallbackParsing(
          notification: notification,
          preprocessed: preprocessed,
          senderMatch: senderMatch,
          senderAllowed: senderAllowed,
          initialResult: parseResult,
          confirmedFormatMismatchQueueIds: confirmedFormatMismatchQueueIds,
        );
    parseResult = fallbackResolution.parseResult;
    final SmsValidationResult? llmValidationOverride =
        fallbackResolution.llmValidationOverride;
    isUserConfirmedFormatMismatch =
        fallbackResolution.isUserConfirmedFormatMismatch;

    // Stage 3: Classify unparsed messages (skip non-transactions vs reject).
    final SmsBankFormat bankFormat = parseResult.detection.format;
    if (_isUnparsed(parseResult)) {
      return _classifyParseFailure(
        preprocessed: preprocessed,
        senderMatch: senderMatch,
        observedCandidateMatch: observedCandidateMatch,
        parseResult: parseResult,
        allowLegacy: allowLegacy,
        isObservedUnverifiedCandidate: isObservedUnverifiedCandidate,
      );
    }
    if (bankFormat == SmsBankFormat.bankOfCeylon && !settings.bocEnabled) {
      return const _IncomingOutcome.skipped();
    }

    final ParsedSmsTransaction parsedTx = parseResult.transaction!;
    final int? amountMinor = parsedTx.resolvedAmountMinor;
    if (amountMinor == null || amountMinor <= 0) {
      return _IncomingOutcome.rejected(
        reason: NativeIncomingRejectionReason.missingAmount.dbValue,
        bankFormat: bankFormat.name,
      );
    }

    // Stage 4: Validation, account matching, and duplicate evaluation.
    final String exactFingerprint = _resolveFingerprint(notification);
    final String pendingId = _pendingIdForFingerprint(exactFingerprint);
    final String canonicalCurrency =
        Currency.tryFromToken(parsedTx.currency)?.code ??
        parsedTx.currency.trim().toUpperCase();

    final SmsValidationResult validation =
        llmValidationOverride ??
        validator.validate(parsedTx, allowUnrecognizedBank: false);
    SmsAccountMatchResult matchResult = accountMatcher.match(
      bankFormat: bankFormat,
      accountReference: parsedTx.accountReference,
      transactionCurrency: canonicalCurrency,
      mappings: mappings,
      accounts: accounts,
    );

    final DateTime occurredAt =
        parsedTx.occurredAt ?? notification.effectiveTimestamp;
    final SmsDuplicateEvaluation duplicateEvaluation =
        await _evaluateDuplicates(
          pendingId: pendingId,
          exactFingerprint: exactFingerprint,
          parsedTx: parsedTx,
          bankFormat: bankFormat,
          amountMinor: amountMinor,
          canonicalCurrency: canonicalCurrency,
          occurredAt: occurredAt,
          matchedAccountId: matchResult.matchedAccountId,
        );
    final bool isDuplicateOrUncertain =
        duplicateEvaluation.isDuplicateOrUncertain;

    // Stage 5: Optional deterministic backing account creation for Auto-Sync.
    matchResult = await _maybeMaterializeMonitoredAccount(
      settings: settings,
      bankFormat: bankFormat,
      parsedTx: parsedTx,
      canonicalCurrency: canonicalCurrency,
      validation: validation,
      mappings: mappings,
      matchResult: matchResult,
      senderAllowed: senderAllowed,
      isObservedUnverifiedCandidate: isObservedUnverifiedCandidate,
      isDuplicateOrUncertain: isDuplicateOrUncertain,
    );

    final List<String> warnings = <String>[
      ...validation.warnings,
      if (isUserConfirmedFormatMismatch) formatMismatchReviewWarning,
      if (matchResult.warningMessage != null) matchResult.warningMessage!,
      if (isDuplicateOrUncertain)
        duplicateEvaluation.reason ??
            'Possible duplicate of an existing transaction.',
    ];

    final PendingSmsTransaction candidate = PendingSmsTransaction(
      id: pendingId,
      exactFingerprint: exactFingerprint,
      notificationKey: notification.notificationKey,
      sender: notification.sender,
      bankFormat: bankFormat.name,
      bankName: parsedTx.bankName,
      transactionType: parsedTx.transactionType.name,
      amountMinor: amountMinor,
      currency: canonicalCurrency,
      accountReference: parsedTx.accountReference,
      availableBalanceMinor: parsedTx.resolvedAvailableBalanceMinor,
      description: parsedTx.description,
      occurredAt: occurredAt,
      rawSms: notification.body,
      confidence: parsedTx.confidence,
      validationErrors: validation.errors,
      validationWarnings: warnings,
      matchedAccountId: matchResult.matchedAccountId,
      matchConfidence: matchResult.confidence,
      isPossibleDuplicate: isDuplicateOrUncertain,
      possibleDuplicateOfId: duplicateEvaluation.matchedRecordId,
      status: PendingSmsStatus.pending,
      parsingSource: parsedTx.parsingSource,
      templateId: parsedTx.templateId,
      templateVersion: parsedTx.templateVersion,
      notificationReceivedAt:
          parsedTx.notificationReceivedAt ?? notification.effectiveTimestamp,
      createdAt: now,
    );

    final bool inserted = await _pendingSmsRepository.insertIfAbsent(candidate);
    final ({bool validated, int successCount}) learnedStats =
        await _resolveLearnedTemplateStats(parsedTx);

    final SmsAutoSyncEligibilityResult autoSyncEligibility =
        autoSyncEligibilityEvaluator.evaluate(
          settings: settings,
          parseSuccess:
              parseResult.isSuccess && parseResult.transaction != null,
          bankFormat: bankFormat,
          amountMinor: amountMinor,
          transactionType: parsedTx.transactionType,
          confidence: parsedTx.confidence,
          validation: validation,
          isPossibleDuplicate: isDuplicateOrUncertain,
          accountMatch: matchResult,
          parsingSource: parsedTx.parsingSource,
          templateId: parsedTx.templateId,
          learnedTemplateValidated: learnedStats.validated,
          learnedTemplateSuccessCount: learnedStats.successCount,
          senderVerificationStatus: isObservedUnverifiedCandidate
              ? SenderAliasVerificationStatus.unconfigured
              : senderMatch.verificationStatus,
          allowLegacyUnverifiedSenders: isObservedUnverifiedCandidate
              ? false
              : allowLegacy,
          allowDevelopmentContentOnly: isObservedUnverifiedCandidate
              ? false
              : effectiveDetector.effectiveMode ==
                    BankFormatDetectionMode.developmentAndTesting,
          isReleaseBuild: isObservedUnverifiedCandidate
              ? true
              : effectiveReleaseBuild,
        );
    final bool canAutoSync =
        !isObservedUnverifiedCandidate &&
        !isUserConfirmedFormatMismatch &&
        autoSyncEligibility.isEligible;

    PendingSmsTransaction effectivePending = candidate;
    if (!inserted) {
      // Exact duplicate (already resolved or already awaiting Review First)
      // must not repost confirmation notifications or increment pendingSaved.
      // However, if a previous Auto-Sync attempt inserted the pending row and
      // failed before committing the ledger write, recover cleanly on retry.
      final PendingSmsTransaction? existingPending = await _pendingSmsRepository
          .getById(pendingId);
      if (existingPending == null ||
          existingPending.status != PendingSmsStatus.pending ||
          !canAutoSync) {
        return const _IncomingOutcome.skipped();
      }
      effectivePending = existingPending;
    }

    // Stage 6: Commit or queue and dispatch the appropriate user notification.
    if (canAutoSync) {
      return _commitAutoSyncTransaction(
        pending: effectivePending,
        matchedAccount: matchResult.matchedAccount!,
        settings: settings,
        now: now,
      );
    }

    if (isDuplicateOrUncertain) {
      await _dispatchDuplicateAlert(
        pendingId: effectivePending.id,
        parsedTx: parsedTx,
        canonicalCurrency: canonicalCurrency,
        amountMinor: amountMinor,
        settings: settings,
      );
      return const _IncomingOutcome.savedPendingPossibleDuplicate();
    }

    if (!isUserConfirmedFormatMismatch) {
      await _dispatchConfirmationNotification(
        pendingId: effectivePending.id,
        parsedTx: parsedTx,
        canonicalCurrency: canonicalCurrency,
        amountMinor: amountMinor,
        occurredAt: occurredAt,
        validation: validation,
        matchResult: matchResult,
        isObservedUnverifiedCandidate: isObservedUnverifiedCandidate,
      );
    }

    return const _IncomingOutcome.savedPending();
  }

  static bool _isUnparsed(SmsParseResult result) =>
      result.isFailure ||
      result.transaction == null ||
      !result.detection.isRecognized;

  /// Attempts fallback parsing layers in strict priority order when
  /// deterministic parsing does not succeed:
  /// 1. Local user-learned template matcher.
  /// 2. Cloud AI LLM interpreter (rethrows retryable connectivity errors).
  /// 3. User-confirmed format-mismatch extraction.
  Future<_FallbackParseResolution> _tryFallbackParsing({
    required IncomingSmsNotification notification,
    required PreprocessedSms preprocessed,
    required TrustedBankSenderMatchResult senderMatch,
    required bool senderAllowed,
    required SmsParseResult initialResult,
    required Set<int> confirmedFormatMismatchQueueIds,
  }) async {
    SmsParseResult parseResult = initialResult;
    SmsValidationResult? llmValidationOverride;
    bool isUserConfirmedFormatMismatch = false;

    if (_isUnparsed(parseResult) &&
        _localTemplateMatcher != null &&
        senderAllowed &&
        !parseResult.detection.hasConflict) {
      final SmsParseResult? learnedResult = await _localTemplateMatcher
          .tryParse(
            notification: notification,
            preprocessed: preprocessed,
            senderMatch: senderMatch,
            detection: parseResult.detection,
          );
      if (learnedResult != null &&
          learnedResult.isSuccess &&
          learnedResult.transaction != null) {
        parseResult = learnedResult;
      }
    }

    if (_isUnparsed(parseResult) &&
        _llmSmsInterpreter != null &&
        senderAllowed &&
        !parseResult.detection.hasConflict) {
      final String idempotencyKey = SmsFingerprint.messageContentFingerprint(
        normalizedSender: preprocessed.normalizedSender,
        normalizedSingleLineBody: preprocessed.normalizedSingleLine,
      );
      final LlmInterpretationOutcome llmOutcome = await _llmSmsInterpreter
          .interpretNotification(
            notification: notification,
            idempotencyKey: idempotencyKey,
          );
      if (llmOutcome.isInterpreted && llmOutcome.parseResult != null) {
        parseResult = llmOutcome.parseResult!;
        llmValidationOverride = llmOutcome.validationResult;
      } else if (llmOutcome.status ==
              LlmInterpretationStatus.retryableFailure &&
          _llmSmsInterpreter.isBackendAvailable &&
          llmOutcome.failureKind != LlmApiFailureKind.unconfigured &&
          notification.queueId != null) {
        throw _RetryableIncomingSmsException(
          llmOutcome.reason ?? 'Cloud AI temporarily unavailable.',
          requiresConnectivity: true,
        );
      }
    }

    if (_isUnparsed(parseResult) &&
        parseResult.failureReason ==
            SmsParseFailureReason.unsupportedBankFormat &&
        notification.queueId != null &&
        confirmedFormatMismatchQueueIds.contains(notification.queueId) &&
        senderAllowed &&
        !senderMatch.hasConflict &&
        !parseResult.detection.hasConflict) {
      final SmsParseResult confirmedResult = parser
          .parseConfirmedFormatMismatch(
            notification: notification,
            verifiedBankFormat: senderMatch.format,
          );
      parseResult = confirmedResult;
      if (confirmedResult.isSuccess && confirmedResult.transaction != null) {
        isUserConfirmedFormatMismatch = true;
      }
    }

    return _FallbackParseResolution(
      parseResult: parseResult,
      llmValidationOverride: llmValidationOverride,
      isUserConfirmedFormatMismatch: isUserConfirmedFormatMismatch,
    );
  }

  /// Classifies an unparsed SMS as either safely skipped (non-transaction or
  /// non-financial noise) or rejected into non-retryable retention with a
  /// structured diagnostic reason.
  _IncomingOutcome _classifyParseFailure({
    required PreprocessedSms preprocessed,
    required TrustedBankSenderMatchResult senderMatch,
    required ObservedSenderCandidateMatchResult? observedCandidateMatch,
    required SmsParseResult parseResult,
    required bool allowLegacy,
    required bool isObservedUnverifiedCandidate,
  }) {
    final SmsBankFormat bankFormat = parseResult.detection.format;
    final String sanitizedBodyForNonTxCheck =
        SmsTransactionParser.stripKnownBankSecurityFooters(
          preprocessed.normalizedBody,
        );
    if (parser.isNonTransactionMessage(sanitizedBodyForNonTxCheck) ||
        (sanitizedBodyForNonTxCheck == preprocessed.normalizedBody &&
            parseResult.failureReason ==
                SmsParseFailureReason.nonTransactionMessage)) {
      return const _IncomingOutcome.skipped();
    }
    if (senderMatch.hasConflict || parseResult.detection.hasConflict) {
      return _IncomingOutcome.rejected(
        reason: NativeIncomingRejectionReason.senderBodyConflict.dbValue,
        bankFormat: senderMatch.isMatched ? senderMatch.format.name : null,
      );
    }

    final bool looksFinancial = SmsPreprocessor.looksLikeTransactionCandidate(
      preprocessed.normalizedBody,
    );
    final SmsBankFormat candidateBank = bankFormat.isKnown
        ? bankFormat
        : parseResult.detection.contentCandidateFormat;
    final String? diagnosticBankFormat = candidateBank.isKnown
        ? candidateBank.name
        : null;

    if (senderMatch.status == TrustedSenderMatchStatus.untrustedSource) {
      if (looksFinancial ||
          parseResult.failureReason == SmsParseFailureReason.missingAmount) {
        return _IncomingOutcome.rejected(
          reason: NativeIncomingRejectionReason.unverifiedSender.dbValue,
          bankFormat: diagnosticBankFormat,
        );
      }
      return const _IncomingOutcome.skipped();
    }

    if (senderMatch.isMatched &&
        senderMatch.isLegacyUnverified &&
        !allowLegacy &&
        !isObservedUnverifiedCandidate) {
      if (looksFinancial ||
          parseResult.failureReason == SmsParseFailureReason.missingAmount) {
        return _IncomingOutcome.rejected(
          reason: NativeIncomingRejectionReason.unverifiedSender.dbValue,
          bankFormat: senderMatch.format.name,
        );
      }
      return const _IncomingOutcome.skipped();
    }

    if (senderMatch.isMatched || isObservedUnverifiedCandidate) {
      final SmsBankFormat resolvedBank = senderMatch.isMatched
          ? senderMatch.format
          : observedCandidateMatch!.format;
      if (!looksFinancial &&
          parseResult.failureReason != SmsParseFailureReason.missingAmount) {
        return const _IncomingOutcome.skipped();
      }
      return _IncomingOutcome.rejected(
        reason: _rejectionReasonForFailure(parseResult.failureReason),
        bankFormat: resolvedBank.name,
      );
    }

    return const _IncomingOutcome.skipped();
  }

  /// Evaluates the parsed incoming transaction against non-dismissed pending
  /// items and committed ledger transactions to guard against duplicates.
  Future<SmsDuplicateEvaluation> _evaluateDuplicates({
    required String pendingId,
    required String exactFingerprint,
    required ParsedSmsTransaction parsedTx,
    required SmsBankFormat bankFormat,
    required int amountMinor,
    required String canonicalCurrency,
    required DateTime occurredAt,
    required String? matchedAccountId,
  }) async {
    final List<PendingSmsTransaction> allPendingRows =
        await _pendingSmsRepository.getPendingTransactions();
    final List<TransactionRecord> ledgerRows = await _transactionRepository
        .getTransactions();

    final SmsDuplicateCandidate incomingCandidate =
        SmsDuplicateCandidate.fromParsed(
          id: pendingId,
          exactFingerprint: exactFingerprint,
          parsed: parsedTx,
          bankFormat: bankFormat,
          amountMinor: amountMinor,
          currency: canonicalCurrency,
          occurredAt: occurredAt,
          matchedAccountId: matchedAccountId,
        );
    final List<SmsDuplicateCandidate> existingPendingCandidates = allPendingRows
        .where(
          (PendingSmsTransaction p) => p.status != PendingSmsStatus.dismissed,
        )
        .map(SmsDuplicateCandidate.fromPending)
        .toList(growable: false);
    final List<SmsDuplicateCandidate> existingLedgerCandidates = ledgerRows
        .map(SmsDuplicateCandidate.fromLedgerRecord)
        .toList(growable: false);

    return duplicateDetector.evaluate(
      incoming: incomingCandidate,
      existingPending: existingPendingCandidates,
      existingLedger: existingLedgerCandidates,
    );
  }

  /// Materializes a deterministic backing bank account when Auto-Sync is
  /// active, all safety gates pass, no existing account matched, and an active
  /// `allowAutoSync` monitored-bank rule is configured.
  Future<SmsAccountMatchResult> _maybeMaterializeMonitoredAccount({
    required SmsSyncSettings settings,
    required SmsBankFormat bankFormat,
    required ParsedSmsTransaction parsedTx,
    required String canonicalCurrency,
    required SmsValidationResult validation,
    required List<SmsAccountMapping> mappings,
    required SmsAccountMatchResult matchResult,
    required bool senderAllowed,
    required bool isObservedUnverifiedCandidate,
    required bool isDuplicateOrUncertain,
  }) async {
    final Currency? parsedCurrency = Currency.tryFromToken(canonicalCurrency);
    final bool qualifies =
        settings.syncMode == SmsSyncMode.autoSync &&
        !isObservedUnverifiedCandidate &&
        senderAllowed &&
        validation.isValid &&
        !isDuplicateOrUncertain &&
        parsedTx.confidence >= settings.minAutoSyncConfidence &&
        (parsedTx.transactionType == SmsTransactionType.debit ||
            parsedTx.transactionType == SmsTransactionType.credit) &&
        parsedTx.parsingSource != SmsParsingSource.cloudLlm &&
        !SmsParsingSource.hasCloudLlmTemplateMarker(parsedTx.templateId) &&
        parsedCurrency != null &&
        matchResult.status == SmsAccountMatchStatus.unmatched &&
        matchResult.mapping == null;
    if (!qualifies) {
      return matchResult;
    }

    final SmsAccountMapping? activeRule =
        SmsAccountMatcher.findActiveMonitoredBankRule(
          bankFormat: bankFormat,
          accountReference: parsedTx.accountReference,
          mappings: mappings,
        );
    final String? targetType = SmsAccountMapping.normalizeTargetAccountType(
      activeRule?.targetAccountType,
    );
    if (activeRule == null || !activeRule.allowAutoSync || targetType == null) {
      return matchResult;
    }

    final Account? materialized = await _ensureAutoSyncMonitoredBankAccount(
      bankFormat: bankFormat,
      targetType: targetType,
      currency: parsedCurrency,
    );
    if (materialized == null) {
      return matchResult;
    }

    final List<Account> refreshedAccounts = await _accountRepository
        .getAccounts();
    return accountMatcher.match(
      bankFormat: bankFormat,
      accountReference: parsedTx.accountReference,
      transactionCurrency: canonicalCurrency,
      mappings: mappings,
      accounts: refreshedAccounts,
    );
  }

  /// Resolves validation status and historical success count for a learned
  /// template used during parsing.
  Future<({bool validated, int successCount})> _resolveLearnedTemplateStats(
    ParsedSmsTransaction parsedTx,
  ) async {
    if (parsedTx.parsingSource != SmsParsingSource.learnedTemplate ||
        parsedTx.templateId == null) {
      return (validated: false, successCount: 0);
    }
    final LearnedSmsTemplateRepository? tplRepo =
        _resolveLearnedTemplateRepository();
    final LearnedSmsTemplate? usedTemplate = tplRepo == null
        ? null
        : await tplRepo.getById(parsedTx.templateId!);
    if (usedTemplate == null || !usedTemplate.isUsableForLiveParsing) {
      return (validated: false, successCount: 0);
    }
    final LearnedTemplateSpec? spec = LearnedTemplateSpec.tryFromJsonString(
      usedTemplate.extractionSpecJson,
    );
    return (
      validated: spec?.validationSummary?.isValid ?? false,
      successCount: usedTemplate.successCount,
    );
  }

  /// Commits an Auto-Sync transaction atomically and posts a post-record alert
  /// when enabled.
  Future<_IncomingOutcome> _commitAutoSyncTransaction({
    required PendingSmsTransaction pending,
    required Account matchedAccount,
    required SmsSyncSettings settings,
    required DateTime now,
  }) async {
    final TransactionRecord ledgerRecord = _buildTransactionRecord(
      pending: pending,
      account: matchedAccount,
      source: TransactionSource.smsAuto,
      now: now,
    );
    final bool committed = await _transactionRepository
        .commitPendingSmsTransaction(
          pendingSmsId: pending.id,
          targetStatus: PendingSmsStatus.autoRecorded,
          record: ledgerRecord,
        );
    if (committed && settings.showPostRecordAlerts) {
      final bool isCredit =
          ledgerRecord.transactionType == TransactionDirection.credit;
      final String summary = _formatTransactionAlertSummary(
        bankName: ledgerRecord.bankName,
        isCredit: isCredit,
        amountMinor: ledgerRecord.amountMinor,
        currency: matchedAccount.currency,
        currencyCodeFallback: matchedAccount.currency.code,
      );
      try {
        await _notificationSource.showTransactionAddedNotification(
          transactionId: ledgerRecord.id,
          title: transactionAddedNotificationTitle,
          body: summary,
        );
      } catch (_) {
        // Never fail or retry an already-committed ledger write if posting
        // the post-record notification throws.
      }
    }
    return committed
        ? const _IncomingOutcome.autoRecorded()
        : const _IncomingOutcome.skipped();
  }

  /// Posts a privacy-safe alert when a possible duplicate transaction is
  /// held in Pending SMS Review.
  Future<void> _dispatchDuplicateAlert({
    required String pendingId,
    required ParsedSmsTransaction parsedTx,
    required String canonicalCurrency,
    required int amountMinor,
    required SmsSyncSettings settings,
  }) async {
    if (!settings.showPostRecordAlerts) {
      return;
    }
    final String summary = _formatTransactionAlertSummary(
      bankName: parsedTx.bankName,
      isCredit: parsedTx.transactionType == SmsTransactionType.credit,
      amountMinor: amountMinor,
      currency: Currency.tryFromToken(canonicalCurrency),
      currencyCodeFallback: canonicalCurrency,
    );
    try {
      await _notificationSource.showDuplicateTransactionNotification(
        transactionId: pendingId,
        title: duplicateTransactionNotificationTitle,
        body: '$summary already exists and was not added again.',
      );
    } catch (_) {
      // Never fail duplicate flagging if posting the alert throws.
    }
  }

  /// Posts an interactive confirmation notification for a pending SMS
  /// transaction awaiting Review First confirmation.
  Future<void> _dispatchConfirmationNotification({
    required String pendingId,
    required ParsedSmsTransaction parsedTx,
    required String canonicalCurrency,
    required int amountMinor,
    required DateTime occurredAt,
    required SmsValidationResult validation,
    required SmsAccountMatchResult matchResult,
    required bool isObservedUnverifiedCandidate,
  }) async {
    final bool canQuickAccept =
        !isObservedUnverifiedCandidate &&
        parsedTx.parsingSource.isEligibleForQuickAccept &&
        !SmsParsingSource.hasCloudLlmTemplateMarker(parsedTx.templateId) &&
        validation.isValid &&
        matchResult.canQuickAccept &&
        (parsedTx.transactionType == SmsTransactionType.debit ||
            parsedTx.transactionType == SmsTransactionType.credit);

    final ParsedSmsTransaction notificationTx = parsedTx.copyWith(
      id: pendingId,
      currency: canonicalCurrency,
      amountMinor: amountMinor,
      occurredAt: occurredAt,
    );
    await _notificationSource.showTransactionConfirmationNotification(
      notificationTx,
      canAccept: canQuickAccept,
    );
  }

  /// Formats a privacy-safe single-line alert summary
  /// (`Bank · Credit/Debit · +/-CURRENCY AMOUNT`).
  static String _formatTransactionAlertSummary({
    required String bankName,
    required bool isCredit,
    required int amountMinor,
    required Currency? currency,
    required String currencyCodeFallback,
  }) {
    final String directionLabel = isCredit ? 'Credit' : 'Debit';
    final String signedPrefix = isCredit ? '+' : '-';
    final String formatted = currency == null
        ? '$currencyCodeFallback '
              '${(amountMinor / _minorUnitsPerMajorUnit).toStringAsFixed(2)}'
        : MoneyFormatter.formatWithCodeMinor(
            amountMinor,
            currency,
            alwaysShowDecimals: true,
          );
    return '$bankName · $directionLabel · $signedPrefix$formatted';
  }

  Future<Account?> _ensureAutoSyncMonitoredBankAccount({
    required SmsBankFormat bankFormat,
    required String targetType,
    required Currency currency,
  }) async {
    final String deterministicId =
        '$_autoSyncAccountIdPrefix${bankFormat.name}_${targetType}_${currency.name}';
    final Account? existing = await _accountRepository.getAccountById(
      deterministicId,
    );
    if (existing != null) {
      return existing.isPhysicalCashWallet ? null : existing;
    }
    final SupportedSyncBank? supportedBank = SupportedSyncBank.tryById(
      bankFormat.name,
    );
    final Account created = Account(
      id: deterministicId,
      name: supportedBank?.displayName ?? bankFormat.bankName,
      subtitle: targetType == 'current' ? 'Current' : 'Savings',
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

  static String _rejectionReasonForFailure(SmsParseFailureReason? reason) {
    return switch (reason) {
      SmsParseFailureReason.missingAmount =>
        NativeIncomingRejectionReason.missingAmount.dbValue,
      SmsParseFailureReason.unknownTransactionType =>
        NativeIncomingRejectionReason.unknownTransactionType.dbValue,
      SmsParseFailureReason.missingDescription =>
        NativeIncomingRejectionReason.missingDescription.dbValue,
      _ => NativeIncomingRejectionReason.unsupportedBankFormat.dbValue,
    };
  }

  TransactionRecord _buildTransactionRecord({
    required PendingSmsTransaction pending,
    required Account account,
    required TransactionSource source,
    required DateTime now,
  }) {
    final TransactionDirection direction = TransactionDirection.fromDbValue(
      pending.transactionType,
    );
    return TransactionRecord(
      id: '$_transactionIdPrefix${pending.id}',
      accountId: account.id,
      transactionType: direction,
      amountMinor: pending.amountMinor,
      currency: account.currency.code,
      bankName: pending.bankName,
      accountReference: pending.accountReference,
      availableBalanceMinor: pending.availableBalanceMinor,
      description: pending.description,
      category: TransactionCategory.bills,
      occurredAt: pending.occurredAt,
      source: source,
      pendingSmsId: pending.id,
      smsDedupKey: pending.exactFingerprint,
      parsingSource: pending.parsingSource,
      templateId: pending.templateId,
      templateVersion: pending.templateVersion,
      notificationReceivedAt: pending.notificationReceivedAt,
      createdAt: now,
      updatedAt: now,
    );
  }

  LearnedSmsTemplateRepository? _resolveLearnedTemplateRepository() {
    if (_learnedTemplateRepository != null) {
      return _learnedTemplateRepository;
    }
    final LocalSmsTemplateMatcher? matcher = _localTemplateMatcher;
    if (matcher is RepositoryLocalSmsTemplateMatcher) {
      return matcher.templateRepository;
    }
    return null;
  }

  static String _resolveFingerprint(IncomingSmsNotification notification) {
    final String? nativeFp = notification.exactFingerprint?.trim();
    if (nativeFp != null && nativeFp.isNotEmpty) {
      return nativeFp;
    }
    final String composite =
        '${notification.notificationKey.trim()}|'
        '${notification.effectiveTimestamp.millisecondsSinceEpoch}|'
        '${notification.sender.trim()}|'
        '${notification.body.trim()}';
    return _fnv1a64Hex(composite);
  }

  static String _pendingIdForFingerprint(String fingerprint) {
    final String hashPrefix = SmsFingerprint.sha256Hex(fingerprint)
        .substring(0, _pendingIdHashLength);
    return '$_pendingSmsIdPrefix$hashPrefix';
  }

  static String _fnv1a64Hex(String input) {
    int low = _fnv1aLowOffsetBasis;
    int high = _fnv1aHighOffsetBasis;
    for (final int unit in input.codeUnits) {
      low = ((low ^ unit) * _fnv1aPrime) & _uint32Mask;
      high = ((high ^ (unit + low)) * _fnv1aPrime) & _uint32Mask;
    }
    return '${high.toRadixString(16).padLeft(8, '0')}'
        '${low.toRadixString(16).padLeft(8, '0')}';
  }
}

class _FallbackParseResolution {
  const _FallbackParseResolution({
    required this.parseResult,
    required this.llmValidationOverride,
    required this.isUserConfirmedFormatMismatch,
  });

  final SmsParseResult parseResult;
  final SmsValidationResult? llmValidationOverride;
  final bool isUserConfirmedFormatMismatch;
}

enum _IncomingOutcomeType {
  skipped,
  rejected,
  savedPending,
  savedPendingPossibleDuplicate,
  autoRecorded,
}

class _IncomingOutcome {
  const _IncomingOutcome._({
    required this.type,
    this.rejectionReason,
    this.detectedBankFormat,
  });

  const _IncomingOutcome.skipped() : this._(type: _IncomingOutcomeType.skipped);

  const _IncomingOutcome.rejected({required String reason, String? bankFormat})
    : this._(
        type: _IncomingOutcomeType.rejected,
        rejectionReason: reason,
        detectedBankFormat: bankFormat,
      );

  const _IncomingOutcome.savedPending()
    : this._(type: _IncomingOutcomeType.savedPending);

  const _IncomingOutcome.savedPendingPossibleDuplicate()
    : this._(type: _IncomingOutcomeType.savedPendingPossibleDuplicate);

  const _IncomingOutcome.autoRecorded()
    : this._(type: _IncomingOutcomeType.autoRecorded);

  final _IncomingOutcomeType type;
  final String? rejectionReason;
  final String? detectedBankFormat;
}

class _RetryableIncomingSmsException implements Exception {
  const _RetryableIncomingSmsException(
    this.message, {
    this.requiresConnectivity = false,
  });

  final String message;
  final bool requiresConnectivity;

  @override
  String toString() => message;
}
