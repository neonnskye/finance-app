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
import 'sms_fingerprint.dart';
import 'sms_notification_source.dart';
import 'sms_preprocessor.dart';
import 'smart_categorizer.dart';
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
    this.smartCategorizer,
    this.parser = const SmsTransactionParser(),
    this.validator = const SmsTransactionValidator(),
    this.accountMatcher = const SmsAccountMatcher(),
    this.autoSyncEligibilityEvaluator = const SmsAutoSyncEligibilityEvaluator(),
    this.clock,
    this.batchLimit = 20,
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

  /// Optional 3-tier smart categorizer for parsed SMS transactions.
  final SmartCategorizer? smartCategorizer;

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
        final List<Account> accounts = settings.isEnabled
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
            );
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
                await _notificationSource.rejectIncomingNotification(
                  queueId: notification.queueId!,
                  ownerToken: trimmedOwner,
                  rejectionReason: outcome.rejectionReason!,
                  detectedBankFormat: outcome.detectedBankFormat,
                );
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

  /// Processes in-memory simulated [notifications] through the exact same
  /// parsing, [SmartCategorizer], duplicate-check, and pending/auto-sync
  /// pipeline used for live device notifications.
  Future<SmsSyncCycleResult> processSimulatedNotifications(
    List<IncomingSmsNotification> notifications, {
    bool forceEnabled = true,
  }) async {
    final SmsSyncSettings rawSettings = await _settingsRepository.getSettings();
    final SmsSyncSettings effectiveSettings =
        forceEnabled && !rawSettings.isEnabled
        ? rawSettings.copyWith(isEnabled: true)
        : rawSettings;
    final List<SmsAccountMapping> mappings = await _mappingRepository
        .getMappings();
    final List<Account> accounts = await _accountRepository.getAccounts();

    int incomingSkipped = 0;
    int incomingRejected = 0;
    int pendingSaved = 0;
    int autoRecorded = 0;
    int duplicatesFlagged = 0;
    int failedCount = 0;

    for (final IncomingSmsNotification notification in notifications) {
      try {
        final _IncomingOutcome outcome = await _processIncomingNotification(
          notification: notification,
          settings: effectiveSettings,
          mappings: mappings,
          accounts: accounts,
        );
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
      } catch (_) {
        failedCount += 1;
      }
    }

    return SmsSyncCycleResult(
      leaseAcquired: true,
      incomingClaimed: notifications.length,
      incomingSkipped: incomingSkipped,
      incomingRejected: incomingRejected,
      pendingSaved: pendingSaved,
      autoRecorded: autoRecorded,
      duplicatesFlagged: duplicatesFlagged,
      failedCount: failedCount,
    );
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

  Future<_IncomingOutcome> _processIncomingNotification({
    required IncomingSmsNotification notification,
    required SmsSyncSettings settings,
    required List<SmsAccountMapping> mappings,
    required List<Account> accounts,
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

    SmsParseResult parseResult = parser.parseIncomingNotification(notification);
    bool isObservedUnverifiedCandidate = false;
    ObservedSenderCandidateMatchResult? observedCandidateMatch;

    if (!senderAllowed &&
        !senderMatch.hasConflict &&
        senderMatch.status != TrustedSenderMatchStatus.untrustedSource &&
        !parseResult.detection.hasConflict &&
        (parseResult.isFailure ||
            parseResult.transaction == null ||
            !parseResult.detection.isRecognized)) {
      observedCandidateMatch = effectiveDetector.senderRegistry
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

    if ((parseResult.isFailure ||
            parseResult.transaction == null ||
            !parseResult.detection.isRecognized) &&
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

    SmsValidationResult? llmValidationOverride;
    if ((parseResult.isFailure ||
            parseResult.transaction == null ||
            !parseResult.detection.isRecognized) &&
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

    final SmsBankFormat bankFormat = parseResult.detection.format;
    if (parseResult.isFailure ||
        parseResult.transaction == null ||
        !parseResult.detection.isRecognized) {
      final String sanitizedBodyForNonTxCheck = preprocessed.normalizedBody
          .replaceFirst(
            RegExp(
              r'\s*To\s+Inq\s+Call\s+0112303050\s+Get\s+protected\s*-\s*Do\s+not\s+Share\s+OTP\s*$',
              caseSensitive: false,
            ),
            '',
          )
          .trim();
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

      if (looksFinancial) {
        return _IncomingOutcome.rejected(
          reason: NativeIncomingRejectionReason.unknownSender.dbValue,
          bankFormat: diagnosticBankFormat,
        );
      }

      return const _IncomingOutcome.skipped();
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

    final String exactFingerprint = _resolveFingerprint(notification);
    final String pendingId = _pendingIdForFingerprint(exactFingerprint);
    final String canonicalCurrency =
        Currency.tryFromToken(parsedTx.currency)?.code ??
        parsedTx.currency.trim().toUpperCase();

    final SmsValidationResult validation =
        llmValidationOverride ??
        validator.validate(parsedTx, allowUnrecognizedBank: false);
    final SmsAccountMatchResult matchResult = accountMatcher.match(
      bankFormat: bankFormat,
      accountReference: parsedTx.accountReference,
      transactionCurrency: canonicalCurrency,
      mappings: mappings,
      accounts: accounts,
    );

    final DateTime occurredAt =
        parsedTx.occurredAt ?? notification.effectiveTimestamp;
    final PendingSmsTransaction? similar = await _pendingSmsRepository
        .findRecentSimilar(
          bankName: parsedTx.bankName,
          transactionType: parsedTx.transactionType.name,
          amountMinor: amountMinor,
          currency: canonicalCurrency,
          accountReference: parsedTx.accountReference,
          matchedAccountId: matchResult.matchedAccountId,
          occurredAt: occurredAt,
          excludeFingerprint: exactFingerprint,
        );

    final List<String> warnings = <String>[
      ...validation.warnings,
      if (matchResult.warningMessage != null) matchResult.warningMessage!,
      if (similar != null)
        'Possible duplicate of a similar recent transaction.',
    ];

    String? suggestedCategoryName;
    if (smartCategorizer != null &&
        parsedTx.transactionType != SmsTransactionType.credit) {
      suggestedCategoryName = await smartCategorizer!.categorize(
        merchantOrDescription: parsedTx.description,
        rawSms: notification.body,
      );
    }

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
      categoryName: suggestedCategoryName,
      occurredAt: occurredAt,
      rawSms: notification.body,
      confidence: parsedTx.confidence,
      validationErrors: validation.errors,
      validationWarnings: warnings,
      matchedAccountId: matchResult.matchedAccountId,
      matchConfidence: matchResult.confidence,
      isPossibleDuplicate: similar != null,
      possibleDuplicateOfId: similar?.id,
      status: PendingSmsStatus.pending,
      parsingSource: parsedTx.parsingSource,
      templateId: parsedTx.templateId,
      templateVersion: parsedTx.templateVersion,
      notificationReceivedAt:
          parsedTx.notificationReceivedAt ?? notification.effectiveTimestamp,
      createdAt: now,
    );

    final bool inserted = await _pendingSmsRepository.insertIfAbsent(candidate);
    if (!inserted) {
      // Exact duplicate (whether still pending or already resolved) must not
      // repost confirmation notifications or increment pendingSaved.
      return const _IncomingOutcome.skipped();
    }
    final PendingSmsTransaction effectivePending = candidate;

    bool learnedTemplateValidated = false;
    int learnedTemplateSuccessCount = 0;
    if (parsedTx.parsingSource == SmsParsingSource.learnedTemplate &&
        parsedTx.templateId != null) {
      final LearnedSmsTemplateRepository? tplRepo =
          _resolveLearnedTemplateRepository();
      final LearnedSmsTemplate? usedTemplate = tplRepo == null
          ? null
          : await tplRepo.getById(parsedTx.templateId!);
      if (usedTemplate != null && usedTemplate.isUsableForLiveParsing) {
        final LearnedTemplateSpec? spec = LearnedTemplateSpec.tryFromJsonString(
          usedTemplate.extractionSpecJson,
        );
        learnedTemplateValidated = spec?.validationSummary?.isValid ?? false;
        learnedTemplateSuccessCount = usedTemplate.successCount;
      }
    }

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
          isPossibleDuplicate: similar != null,
          accountMatch: matchResult,
          parsingSource: parsedTx.parsingSource,
          templateId: parsedTx.templateId,
          learnedTemplateValidated: learnedTemplateValidated,
          learnedTemplateSuccessCount: learnedTemplateSuccessCount,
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
        !isObservedUnverifiedCandidate && autoSyncEligibility.isEligible;

    if (canAutoSync) {
      final Account matchedAccount = matchResult.matchedAccount!;
      final TransactionRecord ledgerRecord = _buildTransactionRecord(
        pending: effectivePending,
        account: matchedAccount,
        source: TransactionSource.smsAuto,
        now: now,
      );
      final bool committed = await _transactionRepository
          .commitPendingSmsTransaction(
            pendingSmsId: effectivePending.id,
            targetStatus: PendingSmsStatus.autoRecorded,
            record: ledgerRecord,
          );
      if (committed && settings.showPostRecordAlerts) {
        final String signedPrefix =
            ledgerRecord.transactionType == TransactionDirection.credit
            ? '+'
            : '-';
        final String formatted = MoneyFormatter.formatWithCodeMinor(
          ledgerRecord.amountMinor,
          matchedAccount.currency,
          alwaysShowDecimals: true,
        );
        await _notificationSource.showTransactionAddedNotification(
          transactionId: ledgerRecord.id,
          title: 'Dhare – Transaction Added',
          body:
              '$signedPrefix$formatted recorded to ${matchedAccount.name} '
              '(${ledgerRecord.description}).',
        );
      }
      return committed
          ? const _IncomingOutcome.autoRecorded()
          : const _IncomingOutcome.skipped();
    }

    final bool canQuickAccept =
        !isObservedUnverifiedCandidate &&
        parsedTx.parsingSource.isEligibleForQuickAccept &&
        !SmsParsingSource.hasCloudLlmTemplateMarker(parsedTx.templateId) &&
        validation.isValid &&
        similar == null &&
        matchResult.canQuickAccept &&
        (parsedTx.transactionType == SmsTransactionType.debit ||
            parsedTx.transactionType == SmsTransactionType.credit);

    final ParsedSmsTransaction notificationTx = parsedTx.copyWith(
      id: effectivePending.id,
      currency: canonicalCurrency,
      amountMinor: amountMinor,
      occurredAt: occurredAt,
    );
    await _notificationSource.showTransactionConfirmationNotification(
      notificationTx,
      canAccept: canQuickAccept,
    );

    return similar != null
        ? const _IncomingOutcome.savedPendingPossibleDuplicate()
        : const _IncomingOutcome.savedPending();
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
    final String? resolvedCategoryName = SmartCategorizer.normalizeCategoryName(
      pending.categoryName,
    );
    final String? categoryId = resolvedCategoryName != null
        ? SmartCategorizer.categoryIdForName(resolvedCategoryName)
        : null;
    final TransactionCategory legacyCategory = resolvedCategoryName != null
        ? SmartCategorizer.legacyCategoryForName(resolvedCategoryName)
        : TransactionCategory.bills;
    return TransactionRecord(
      id: 'txn_${pending.id}',
      accountId: account.id,
      transactionType: direction,
      amountMinor: pending.amountMinor,
      currency: account.currency.code,
      bankName: pending.bankName,
      accountReference: pending.accountReference,
      availableBalanceMinor: pending.availableBalanceMinor,
      description: pending.description,
      category: legacyCategory,
      categoryId: categoryId,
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
    return 'psms_${SmsFingerprint.sha256Hex(fingerprint).substring(0, 24)}';
  }

  static String _fnv1a64Hex(String input) {
    int low = 0x811c9dc5;
    int high = 0x9e3779b9;
    for (final int unit in input.codeUnits) {
      low = ((low ^ unit) * 0x01000193) & 0xffffffff;
      high = ((high ^ (unit + low)) * 0x01000193) & 0xffffffff;
    }
    return '${high.toRadixString(16).padLeft(8, '0')}'
        '${low.toRadixString(16).padLeft(8, '0')}';
  }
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
