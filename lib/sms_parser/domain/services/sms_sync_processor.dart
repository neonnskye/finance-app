import '../../../data/repositories/account_repository.dart';
import '../../../data/repositories/deferred_sms_repository.dart';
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
import 'deferred_sms_processor.dart';
import 'llm_sms_interpreter.dart';
import 'local_sms_template_matcher.dart';
import 'sms_account_matcher.dart';
import 'sms_auto_sync_eligibility_evaluator.dart';
import 'sms_deferral_evaluator.dart';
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
    this.deferredCount = 0,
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

  /// Number of transaction-like incoming rows durably persisted to
  /// `deferred_sms_interpretations` before native queue acknowledgement.
  final int deferredCount;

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
      deferredCount +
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
  /// Creates an [SmsSyncProcessor].
  const SmsSyncProcessor({
    required this._notificationSource,
    required this._settingsRepository,
    required this._mappingRepository,
    required this._pendingSmsRepository,
    required this._transactionRepository,
    required this._accountRepository,
    this._deferredSmsRepository,
    this._localTemplateMatcher,
    this._learnedTemplateRepository,
    this._llmSmsInterpreter,
    this._deferredSmsProcessor,
    this.deferralEvaluator = const SmsDeferralEvaluator(),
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
  final DeferredSmsRepository? _deferredSmsRepository;
  final LocalSmsTemplateMatcher? _localTemplateMatcher;
  final LearnedSmsTemplateRepository? _learnedTemplateRepository;
  final LlmSmsInterpreter? _llmSmsInterpreter;
  final DeferredSmsProcessor? _deferredSmsProcessor;

  /// Evaluator determining whether unrecognized SMS qualify for durable
  /// offline deferral rather than non-transaction discard.
  final SmsDeferralEvaluator deferralEvaluator;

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
    int deferredCount = 0;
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
            switch (outcome) {
              case _IncomingOutcome.skipped:
                incomingSkipped += 1;
              case _IncomingOutcome.deferred:
                deferredCount += 1;
              case _IncomingOutcome.savedPending:
                pendingSaved += 1;
              case _IncomingOutcome.savedPendingPossibleDuplicate:
                pendingSaved += 1;
                duplicatesFlagged += 1;
              case _IncomingOutcome.autoRecorded:
                autoRecorded += 1;
            }
            if (notification.queueId != null) {
              await _notificationSource.ackIncomingNotification(
                queueId: notification.queueId!,
                ownerToken: trimmedOwner,
              );
            }
          } catch (error) {
            hadFailure = true;
            failedCount += 1;
            if (notification.queueId != null) {
              await _notificationSource.failIncomingNotification(
                queueId: notification.queueId!,
                ownerToken: trimmedOwner,
                error: error.toString(),
              );
            }
          }
        }

        await _notificationSource.renewSyncLease(trimmedOwner);
        if (hadFailure || batch.length < batchLimit) {
          break;
        }
      }

      if (_deferredSmsRepository != null) {
        final DeferredSmsDrainResult deferredDrain = await drainDeferredQueue(
          ownerToken: trimmedOwner,
        );
        pendingSaved += deferredDrain.resolvedPendingCount;
        autoRecorded += deferredDrain.resolvedAutoRecordedCount;
      }

      final DateTime now = (clock ?? DateTime.now)();
      if (settings.rawSmsRetentionDays >= 0) {
        final DateTime cutoff = now.subtract(
          Duration(days: settings.rawSmsRetentionDays),
        );
        scrubbedRawSmsCount = await _pendingSmsRepository.scrubExpiredRawSms(
          cutoff,
        );
        final Duration configuredRetention = Duration(
          days: settings.rawSmsRetentionDays,
        );
        const Duration maxNativeFailedTtl = Duration(days: 7);
        final Duration nativeFailedTtl =
            configuredRetention < maxNativeFailedTtl
            ? configuredRetention
            : maxNativeFailedTtl;
        await _notificationSource.cleanupExpiredFailedQueueItems(
          failedTtl: nativeFailedTtl,
        );
      }

      if (incomingClaimed > 0) {
        await _settingsRepository.updateLastProcessedAt(now);
      }

      return SmsSyncCycleResult(
        leaseAcquired: true,
        incomingClaimed: incomingClaimed,
        incomingSkipped: incomingSkipped,
        deferredCount: deferredCount,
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

  /// Drains eligible due records from `deferred_sms_interpretations` using
  /// local deterministic parsers, approved active learned templates, and
  /// optional Cloud LLM fallback, then reconciles background retry scheduling.
  Future<DeferredSmsDrainResult> drainDeferredQueue({
    required String ownerToken,
  }) async {
    final DeferredSmsProcessor? processor = _resolveDeferredProcessor();
    if (processor == null) {
      return const DeferredSmsDrainResult();
    }
    return processor.drainEligible(processingToken: ownerToken);
  }

  /// Reconciles Android WorkManager's deferred retry schedule with Drift's
  /// earliest eligible `deferred_sms_interpretations` record without draining.
  Future<DeferredSmsScheduleSummary?> reconcileDeferredRetrySchedule() async {
    final DeferredSmsProcessor? processor = _resolveDeferredProcessor();
    if (processor == null) {
      return null;
    }
    return processor.reconcileRetrySchedule();
  }

  DeferredSmsProcessor? _resolveDeferredProcessor() {
    final DeferredSmsRepository? deferredRepo = _deferredSmsRepository;
    return _deferredSmsProcessor ??
        (deferredRepo == null
            ? null
            : DeferredSmsProcessor(
                deferredRepository: deferredRepo,
                settingsRepository: _settingsRepository,
                mappingRepository: _mappingRepository,
                pendingSmsRepository: _pendingSmsRepository,
                transactionRepository: _transactionRepository,
                accountRepository: _accountRepository,
                notificationSource: _notificationSource,
                parser: parser,
                localTemplateMatcher: _localTemplateMatcher,
                learnedTemplateRepository: _resolveLearnedTemplateRepository(),
                llmSmsInterpreter: _llmSmsInterpreter,
                validator: validator,
                accountMatcher: accountMatcher,
                autoSyncEligibilityEvaluator: autoSyncEligibilityEvaluator,
                preprocessor: parser.preprocessor,
                clock: clock,
                batchLimit: batchLimit,
              ));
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
        .resolveSender(pending.sender);
    final bool allowLegacy = parser.effectiveAllowLegacyUnverifiedSenders;
    if (senderMatch.hasConflict ||
        (senderMatch.isLegacyUnverified && !allowLegacy) ||
        (effectiveDetector.effectiveMode ==
                BankFormatDetectionMode.strictProduction &&
            !senderMatch.isMatched)) {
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
      return _IncomingOutcome.skipped;
    }

    final DateTime now = (clock ?? DateTime.now)();
    final PreprocessedSms preprocessed = parser.preprocessor.preprocess(
      sender: notification.sender,
      body: notification.body,
    );
    final BankFormatDetector effectiveDetector = parser.effectiveFormatDetector;
    final TrustedBankSenderMatchResult senderMatch = effectiveDetector
        .senderRegistry
        .resolveSender(notification.sender);
    final bool effectiveReleaseBuild = parser.effectiveIsReleaseBuild;
    final bool allowLegacy = parser.effectiveAllowLegacyUnverifiedSenders;
    final bool senderAllowed =
        senderMatch.isMatched &&
        (!senderMatch.isLegacyUnverified || allowLegacy);

    if (senderAllowed &&
        senderMatch.format == SmsBankFormat.bankOfCeylon &&
        !settings.bocEnabled) {
      return _IncomingOutcome.skipped;
    }

    SmsParseResult parseResult = parser.parseIncomingNotification(notification);
    if (parseResult.isSuccess &&
        parseResult.detection.format == SmsBankFormat.bankOfCeylon &&
        !settings.bocEnabled) {
      return _IncomingOutcome.skipped;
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

    final SmsBankFormat bankFormat = parseResult.detection.format;
    if (parseResult.isFailure ||
        parseResult.transaction == null ||
        !parseResult.detection.isRecognized) {
      final DeferredSmsRepository? deferredRepo = _deferredSmsRepository;
      if (deferredRepo != null) {
        final SmsDeferralDecision deferral = deferralEvaluator.evaluate(
          notification: notification,
          preprocessed: preprocessed,
          senderMatch: senderMatch,
          detection: parseResult.detection,
          isNonTransactionMessage: parser.isNonTransactionMessage(
            preprocessed.normalizedBody,
          ),
          parseFailureReason: parseResult.failureReason,
          allowLegacyUnverifiedSenders: allowLegacy,
          isReleaseBuild: effectiveReleaseBuild,
          rawSmsRetentionDays: settings.rawSmsRetentionDays,
          now: now,
        );
        if (deferral.shouldDefer && deferral.record != null) {
          // Durably persist to Drift before returning so native queue ack only
          // executes after SQLite persistence commits.
          await deferredRepo.enqueueIfAbsent(deferral.record!);
          return _IncomingOutcome.deferred;
        }
      }
      return _IncomingOutcome.skipped;
    }
    if (bankFormat == SmsBankFormat.bankOfCeylon && !settings.bocEnabled) {
      return _IncomingOutcome.skipped;
    }

    final ParsedSmsTransaction parsedTx = parseResult.transaction!;
    final int? amountMinor = parsedTx.resolvedAmountMinor;
    if (amountMinor == null || amountMinor <= 0) {
      return _IncomingOutcome.skipped;
    }

    final String exactFingerprint = _resolveFingerprint(notification);
    final String pendingId = _pendingIdForFingerprint(exactFingerprint);
    final String canonicalCurrency =
        Currency.tryFromToken(parsedTx.currency)?.code ??
        parsedTx.currency.trim().toUpperCase();

    final SmsValidationResult validation = validator.validate(
      parsedTx,
      allowUnrecognizedBank: false,
    );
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
      return _IncomingOutcome.skipped;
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
          senderVerificationStatus: senderMatch.verificationStatus,
          allowLegacyUnverifiedSenders: allowLegacy,
          allowDevelopmentContentOnly:
              effectiveDetector.effectiveMode ==
              BankFormatDetectionMode.developmentAndTesting,
          isReleaseBuild: effectiveReleaseBuild,
        );
    final bool canAutoSync = autoSyncEligibility.isEligible;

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
          ? _IncomingOutcome.autoRecorded
          : _IncomingOutcome.skipped;
    }

    final bool canQuickAccept =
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
        ? _IncomingOutcome.savedPendingPossibleDuplicate
        : _IncomingOutcome.savedPending;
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
      id: 'txn_${pending.id}',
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
    final String sanitized = fingerprint.replaceAll(
      RegExp(r'[^a-zA-Z0-9_]'),
      '',
    );
    if (sanitized.length >= 16) {
      return 'psms_${sanitized.substring(0, 16)}';
    }
    return 'psms_${_fnv1a64Hex(fingerprint)}';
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

enum _IncomingOutcome {
  skipped,
  deferred,
  savedPending,
  savedPendingPossibleDuplicate,
  autoRecorded,
}
