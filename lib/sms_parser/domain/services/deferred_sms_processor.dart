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
import '../../../domain/models/deferred_sms_interpretation.dart';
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
import 'sms_notification_source.dart';
import 'sms_preprocessor.dart';
import 'sms_transaction_parser.dart';
import 'sms_transaction_validator.dart';
import 'trusted_bank_sender_registry.dart';

/// Outcome summary of draining due `deferred_sms_interpretations` rows.
class DeferredSmsDrainResult {
  /// Creates a [DeferredSmsDrainResult].
  const DeferredSmsDrainResult({
    this.claimedCount = 0,
    this.resolvedPendingCount = 0,
    this.resolvedAutoRecordedCount = 0,
    this.redeferredCount = 0,
    this.discardedCount = 0,
    this.failedCount = 0,
    this.uncertainCount = 0,
    this.cleanedUpCount = 0,
    this.nextScheduledRetryAt,
  });

  /// Number of deferred rows claimed under lock.
  final int claimedCount;

  /// Number of deferred rows promoted to `pending_sms_transactions`.
  final int resolvedPendingCount;

  /// Number of deferred rows promoted and auto-recorded into ledger.
  final int resolvedAutoRecordedCount;

  /// Number of deferred rows scheduled for retry under exponential backoff.
  final int redeferredCount;

  /// Number of claimed rows discarded (e.g. non-transaction or disabled bank).
  final int discardedCount;

  /// Number of rows that hit a non-retryable failure, exhausted retries, or
  /// errored unexpectedly.
  final int failedCount;

  /// Number of rows stopped in an uncertain idempotency state (`HTTP 409`
  /// `idempotency_uncertain`) and preserved without automatic retry.
  final int uncertainCount;

  /// Number of expired or retention-aged rows cleaned up.
  final int cleanedUpCount;

  /// Earliest remaining eligible retry timestamp synced to background
  /// WorkManager after this drain cycle, or `null` when no background retry
  /// needs to be scheduled.
  final DateTime? nextScheduledRetryAt;

  /// Whether permanent ledger rows may have changed during deferred processing.
  bool get hasLedgerMutations => resolvedAutoRecordedCount > 0;
}

/// Processes due `deferred_sms_interpretations` rows with exclusive processing
/// leases, deterministic and local-template priority, optional backend-mediated
/// Cloud LLM fallback, and explicit retryable/non-retryable/uncertain failure
/// classification.
class DeferredSmsProcessor {
  /// Creates a [DeferredSmsProcessor].
  const DeferredSmsProcessor({
    required this._deferredRepository,
    required this._settingsRepository,
    required this._mappingRepository,
    required this._pendingSmsRepository,
    required this._transactionRepository,
    required this._accountRepository,
    this.notificationSource,
    this.parser = const SmsTransactionParser(),
    this.localTemplateMatcher,
    this.learnedTemplateRepository,
    this.llmSmsInterpreter,
    this.validator = const SmsTransactionValidator(),
    this.accountMatcher = const SmsAccountMatcher(),
    this.autoSyncEligibilityEvaluator = const SmsAutoSyncEligibilityEvaluator(),
    this.preprocessor = const SmsPreprocessor(),
    this.clock,
    this.batchLimit = 20,
    this.maxRetryCount = 20,
    this.staleLeaseDuration = const Duration(minutes: 2),
  });

  final DeferredSmsRepository _deferredRepository;
  final SmsSyncSettingsRepository _settingsRepository;
  final SmsAccountMappingRepository _mappingRepository;
  final PendingSmsRepository _pendingSmsRepository;
  final TransactionRepository _transactionRepository;
  final AccountRepository _accountRepository;
  final SmsNotificationSource? notificationSource;
  final SmsTransactionParser parser;
  final LocalSmsTemplateMatcher? localTemplateMatcher;
  final LearnedSmsTemplateRepository? learnedTemplateRepository;
  final LlmSmsInterpreter? llmSmsInterpreter;
  final SmsTransactionValidator validator;
  final SmsAccountMatcher accountMatcher;
  final SmsAutoSyncEligibilityEvaluator autoSyncEligibilityEvaluator;
  final SmsPreprocessor preprocessor;
  final DateTime Function()? clock;
  final int batchLimit;
  final int maxRetryCount;
  final Duration staleLeaseDuration;

  static const List<Duration> _retryBackoff = <Duration>[
    Duration(minutes: 5),
    Duration(minutes: 15),
    Duration(hours: 1),
    Duration(hours: 6),
    Duration(hours: 24),
  ];

  /// Queries [DeferredSmsRepository.getRetryScheduleSummary] and reconciles the
  /// platform WorkManager deferred retry schedule via [notificationSource].
  ///
  /// Cancels scheduled background retry work when SMS sync is disabled or when
  /// no eligible (`queued`, `deferred`, or leased/stale `processing`) records
  /// remain. Permanently `failed`, `uncertain`, `resolved`, and `discarded`
  /// records are never scheduled.
  Future<DeferredSmsScheduleSummary> reconcileRetrySchedule({
    DateTime? now,
  }) async {
    final DateTime effectiveNow = now ?? (clock ?? DateTime.now)();
    final SmsSyncSettings settings = await _settingsRepository.getSettings();
    if (!settings.isEnabled) {
      await notificationSource?.syncDeferredRetrySchedule(nextRetryAt: null);
      return const DeferredSmsScheduleSummary(
        dueNowCount: 0,
        scheduledFutureCount: 0,
        activeProcessingCount: 0,
        staleProcessingCount: 0,
      );
    }
    final DeferredSmsScheduleSummary summary = await _deferredRepository
        .getRetryScheduleSummary(
          now: effectiveNow,
          staleAfter: staleLeaseDuration,
        );
    await notificationSource?.syncDeferredRetrySchedule(
      nextRetryAt: summary.nextWakeAt,
    );
    return summary;
  }

  /// Drains eligible deferred SMS records safely under an exclusive
  /// [processingToken].
  Future<DeferredSmsDrainResult> drainEligible({
    required String processingToken,
  }) async {
    final DateTime now = (clock ?? DateTime.now)();
    final SmsSyncSettings settings = await _settingsRepository.getSettings();
    final Duration configuredRetention = settings.rawSmsRetentionDays >= 0
        ? Duration(days: settings.rawSmsRetentionDays)
        : const Duration(days: 30);
    final int cleanedUp = await _deferredRepository.cleanupExpiredAndResolved(
      now: now,
      rawSmsRetention: configuredRetention,
      staleLeaseDuration: staleLeaseDuration,
    );

    if (!settings.isEnabled) {
      await notificationSource?.syncDeferredRetrySchedule(nextRetryAt: null);
      return DeferredSmsDrainResult(cleanedUpCount: cleanedUp);
    }

    final List<DeferredSmsInterpretation> batch = await _deferredRepository
        .claimEligibleBatch(
          processingToken: processingToken,
          now: now,
          limit: batchLimit,
          staleAfter: staleLeaseDuration,
        );
    if (batch.isEmpty) {
      final DeferredSmsScheduleSummary schedule = await reconcileRetrySchedule(
        now: now,
      );
      return DeferredSmsDrainResult(
        cleanedUpCount: cleanedUp,
        nextScheduledRetryAt: schedule.nextWakeAt,
      );
    }

    final List<SmsAccountMapping> mappings = await _mappingRepository
        .getMappings();
    final List<Account> accounts = await _accountRepository.getAccounts();

    int resolvedPending = 0;
    int resolvedAuto = 0;
    int redeferred = 0;
    int discarded = 0;
    int failed = 0;
    int uncertain = 0;

    for (final DeferredSmsInterpretation item in batch) {
      try {
        final _DeferredItemOutcome outcome = await _processClaimedItem(
          item: item,
          processingToken: processingToken,
          settings: settings,
          mappings: mappings,
          accounts: accounts,
          now: now,
        );
        switch (outcome) {
          case _DeferredItemOutcome.resolvedPending:
            resolvedPending += 1;
          case _DeferredItemOutcome.resolvedAutoRecorded:
            resolvedAuto += 1;
          case _DeferredItemOutcome.redeferred:
            redeferred += 1;
          case _DeferredItemOutcome.discarded:
            discarded += 1;
          case _DeferredItemOutcome.failed:
            failed += 1;
          case _DeferredItemOutcome.uncertain:
            uncertain += 1;
        }
      } catch (error) {
        final String safeError = _sanitizeDiagnosticError(
          'Unexpected processing error (${error.runtimeType}).',
        );
        if (item.retryCount + 1 >= maxRetryCount) {
          failed += 1;
          await _deferredRepository.markFailed(
            id: item.id,
            processingToken: processingToken,
            updatedAt: now,
            error: safeError,
          );
        } else {
          failed += 1;
          await _deferredRepository.markDeferredForRetry(
            id: item.id,
            processingToken: processingToken,
            nextRetryAt: now.add(_backoffForRetry(item.retryCount)),
            updatedAt: now,
            error: safeError,
          );
        }
      }
    }

    final DeferredSmsScheduleSummary schedule = await reconcileRetrySchedule(
      now: now,
    );

    return DeferredSmsDrainResult(
      claimedCount: batch.length,
      resolvedPendingCount: resolvedPending,
      resolvedAutoRecordedCount: resolvedAuto,
      redeferredCount: redeferred,
      discardedCount: discarded,
      failedCount: failed,
      uncertainCount: uncertain,
      cleanedUpCount: cleanedUp,
      nextScheduledRetryAt: schedule.nextWakeAt,
    );
  }

  Future<_DeferredItemOutcome> _processClaimedItem({
    required DeferredSmsInterpretation item,
    required String processingToken,
    required SmsSyncSettings settings,
    required List<SmsAccountMapping> mappings,
    required List<Account> accounts,
    required DateTime now,
  }) async {
    final String bodyForParsing = (item.originalBody ?? item.normalizedBody)
        .trim();
    if (bodyForParsing.isEmpty) {
      await _deferredRepository.markDiscarded(
        id: item.id,
        processingToken: processingToken,
        resolvedAt: now,
        reason: 'empty_body',
      );
      return _DeferredItemOutcome.discarded;
    }

    if (parser.isNonTransactionMessage(bodyForParsing)) {
      await _deferredRepository.markDiscarded(
        id: item.id,
        processingToken: processingToken,
        resolvedAt: now,
        reason: 'non_transaction_filtered',
      );
      return _DeferredItemOutcome.discarded;
    }

    if (item.bankFormat == SmsBankFormat.bankOfCeylon.name &&
        !settings.bocEnabled) {
      await _deferredRepository.markDiscarded(
        id: item.id,
        processingToken: processingToken,
        resolvedAt: now,
        reason: 'bank_disabled_by_settings',
      );
      return _DeferredItemOutcome.discarded;
    }

    final IncomingSmsNotification syntheticNotification =
        IncomingSmsNotification(
          notificationKey: 'deferred_${item.id}',
          packageName: 'deferred_store',
          sender: item.originalSender,
          body: bodyForParsing,
          receivedAt: item.notificationReceivedAt,
          exactFingerprint: item.idempotencyFingerprint,
        );

    final PreprocessedSms preprocessed = preprocessor.preprocess(
      sender: item.originalSender,
      body: bodyForParsing,
    );
    final BankFormatDetector effectiveDetector = parser.effectiveFormatDetector;
    final TrustedBankSenderMatchResult senderMatch = effectiveDetector
        .senderRegistry
        .resolveSender(item.originalSender);
    final BankFormatDetectionResult detection = effectiveDetector.detect(
      sender: item.originalSender,
      message: preprocessed.normalizedBody,
    );
    final bool effectiveReleaseBuild = parser.effectiveIsReleaseBuild;
    final bool allowLegacy = parser.effectiveAllowLegacyUnverifiedSenders;
    final bool legacyBlocked = senderMatch.isLegacyUnverified && !allowLegacy;
    final bool senderAllowed =
        senderMatch.isMatched && !detection.hasConflict && !legacyBlocked;

    SmsParseResult parseResult = parser.parseIncomingNotification(
      syntheticNotification,
    );

    if ((parseResult.isFailure || parseResult.transaction == null) &&
        localTemplateMatcher != null &&
        senderAllowed) {
      final SmsParseResult? learnedResult = await localTemplateMatcher!
          .tryParse(
            notification: syntheticNotification,
            preprocessed: preprocessed,
            senderMatch: senderMatch,
            detection: detection,
          );
      if (learnedResult != null &&
          learnedResult.isSuccess &&
          learnedResult.transaction != null) {
        parseResult = learnedResult;
      }
    }

    SmsValidationResult? llmValidationOverride;
    LlmInterpretationOutcome? llmOutcome;
    if ((parseResult.isFailure ||
            parseResult.transaction == null ||
            !parseResult.detection.isRecognized) &&
        llmSmsInterpreter != null) {
      if (!senderAllowed) {
        final String reasonCode = detection.hasConflict
            ? 'sender_body_conflict'
            : legacyBlocked
            ? 'legacy_unverified_sender_blocked'
            : 'llm_ineligible_or_untrusted';
        final String errorText = detection.hasConflict
            ? 'Non-retryable: sender and SMS body identify conflicting banks.'
            : legacyBlocked
            ? 'Non-retryable: legacy unverified sender alias is blocked by policy.'
            : 'Non-retryable: sender is untrusted or unconfigured.';
        await _deferredRepository.markFailed(
          id: item.id,
          processingToken: processingToken,
          updatedAt: now,
          error: errorText,
          deferralReason: reasonCode,
        );
        return _DeferredItemOutcome.failed;
      }

      llmOutcome = await llmSmsInterpreter!.interpretDeferred(
        deferred: item,
        notification: syntheticNotification,
      );
      if (llmOutcome.isInterpreted && llmOutcome.parseResult != null) {
        parseResult = llmOutcome.parseResult!;
        llmValidationOverride = llmOutcome.validationResult;
      }
    }

    if (parseResult.isFailure ||
        parseResult.transaction == null ||
        !parseResult.detection.isRecognized) {
      if (llmOutcome != null) {
        return _handleUnresolvedLlmOutcome(
          item: item,
          processingToken: processingToken,
          outcome: llmOutcome,
          now: now,
        );
      }

      final String deferredError = _sanitizeDiagnosticError(
        parseResult.errorMessage ??
            'Exceeded max local deferred retry attempts.',
      );
      if (item.retryCount + 1 >= maxRetryCount) {
        await _deferredRepository.markFailed(
          id: item.id,
          processingToken: processingToken,
          updatedAt: now,
          error: deferredError,
        );
        return _DeferredItemOutcome.failed;
      }

      await _deferredRepository.markDeferredForRetry(
        id: item.id,
        processingToken: processingToken,
        nextRetryAt: now.add(_backoffForRetry(item.retryCount)),
        updatedAt: now,
      );
      return _DeferredItemOutcome.redeferred;
    }

    final SmsBankFormat bankFormat = parseResult.detection.format;
    if (bankFormat == SmsBankFormat.bankOfCeylon && !settings.bocEnabled) {
      await _deferredRepository.markDiscarded(
        id: item.id,
        processingToken: processingToken,
        resolvedAt: now,
        reason: 'bank_disabled_by_settings',
      );
      return _DeferredItemOutcome.discarded;
    }

    final ParsedSmsTransaction parsedTx = parseResult.transaction!;
    final int? amountMinor = parsedTx.resolvedAmountMinor;
    if (amountMinor == null || amountMinor <= 0) {
      await _deferredRepository.markDiscarded(
        id: item.id,
        processingToken: processingToken,
        resolvedAt: now,
        reason: 'invalid_amount',
      );
      return _DeferredItemOutcome.discarded;
    }

    final String exactFingerprint = item.idempotencyFingerprint;
    final String pendingId = 'psms_${exactFingerprint.substring(0, 16)}';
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
        parsedTx.occurredAt ?? item.notificationReceivedAt;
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
      notificationKey: syntheticNotification.notificationKey,
      sender: item.originalSender,
      bankFormat: bankFormat.name,
      bankName: parsedTx.bankName,
      transactionType: parsedTx.transactionType.name,
      amountMinor: amountMinor,
      currency: canonicalCurrency,
      accountReference: parsedTx.accountReference,
      availableBalanceMinor: parsedTx.resolvedAvailableBalanceMinor,
      description: parsedTx.description,
      occurredAt: occurredAt,
      rawSms: bodyForParsing,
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
          parsedTx.notificationReceivedAt ?? item.notificationReceivedAt,
      createdAt: now,
    );

    final bool inserted = await _pendingSmsRepository.insertIfAbsent(candidate);
    if (!inserted) {
      await _deferredRepository.markResolved(
        id: item.id,
        processingToken: processingToken,
        resolvedAt: now,
      );
      return _DeferredItemOutcome.resolvedPending;
    }

    bool learnedTemplateValidated = false;
    int learnedTemplateSuccessCount = 0;
    if (parsedTx.parsingSource == SmsParsingSource.learnedTemplate &&
        parsedTx.templateId != null) {
      final LocalSmsTemplateMatcher? matcher = localTemplateMatcher;
      final LearnedSmsTemplateRepository? tplRepo =
          learnedTemplateRepository ??
          (matcher is RepositoryLocalSmsTemplateMatcher
              ? matcher.templateRepository
              : null);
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

    if (autoSyncEligibility.isEligible) {
      final Account matchedAccount = matchResult.matchedAccount!;
      final TransactionRecord ledgerRecord = TransactionRecord(
        id: 'txn_${candidate.id}',
        accountId: matchedAccount.id,
        transactionType: TransactionDirection.fromDbValue(
          candidate.transactionType,
        ),
        amountMinor: candidate.amountMinor,
        currency: matchedAccount.currency.code,
        bankName: candidate.bankName,
        accountReference: candidate.accountReference,
        availableBalanceMinor: candidate.availableBalanceMinor,
        description: candidate.description,
        category: TransactionCategory.bills,
        occurredAt: candidate.occurredAt,
        source: TransactionSource.smsAuto,
        pendingSmsId: candidate.id,
        smsDedupKey: candidate.exactFingerprint,
        parsingSource: candidate.parsingSource,
        templateId: candidate.templateId,
        templateVersion: candidate.templateVersion,
        notificationReceivedAt: candidate.notificationReceivedAt,
        createdAt: now,
        updatedAt: now,
      );
      final bool committed = await _transactionRepository
          .commitPendingSmsTransaction(
            pendingSmsId: candidate.id,
            targetStatus: PendingSmsStatus.autoRecorded,
            record: ledgerRecord,
          );
      await _deferredRepository.markResolved(
        id: item.id,
        processingToken: processingToken,
        resolvedAt: now,
      );
      if (committed &&
          notificationSource != null &&
          settings.showPostRecordAlerts) {
        final String signedPrefix =
            ledgerRecord.transactionType == TransactionDirection.credit
            ? '+'
            : '-';
        final String formatted = MoneyFormatter.formatWithCodeMinor(
          ledgerRecord.amountMinor,
          matchedAccount.currency,
          alwaysShowDecimals: true,
        );
        await notificationSource!.showTransactionAddedNotification(
          transactionId: ledgerRecord.id,
          title: 'Dhare – Transaction Added',
          body:
              '$signedPrefix$formatted recorded to ${matchedAccount.name} '
              '(${ledgerRecord.description}).',
        );
      }
      return committed
          ? _DeferredItemOutcome.resolvedAutoRecorded
          : _DeferredItemOutcome.resolvedPending;
    }

    await _deferredRepository.markResolved(
      id: item.id,
      processingToken: processingToken,
      resolvedAt: now,
    );

    if (notificationSource != null) {
      final bool canQuickAccept =
          parsedTx.parsingSource.isEligibleForQuickAccept &&
          !SmsParsingSource.hasCloudLlmTemplateMarker(parsedTx.templateId) &&
          validation.isValid &&
          similar == null &&
          matchResult.canQuickAccept &&
          (parsedTx.transactionType == SmsTransactionType.debit ||
              parsedTx.transactionType == SmsTransactionType.credit);
      await notificationSource!.showTransactionConfirmationNotification(
        parsedTx.copyWith(
          id: candidate.id,
          currency: canonicalCurrency,
          amountMinor: amountMinor,
          occurredAt: occurredAt,
        ),
        canAccept: canQuickAccept,
      );
    }

    return _DeferredItemOutcome.resolvedPending;
  }

  Future<_DeferredItemOutcome> _handleUnresolvedLlmOutcome({
    required DeferredSmsInterpretation item,
    required String processingToken,
    required LlmInterpretationOutcome outcome,
    required DateTime now,
  }) async {
    final String safeReason = _sanitizeDiagnosticError(
      outcome.reason ?? outcome.status.name,
    );

    switch (outcome.status) {
      case LlmInterpretationStatus.retryableFailure:
        if (item.retryCount + 1 >= maxRetryCount) {
          await _deferredRepository.markFailed(
            id: item.id,
            processingToken: processingToken,
            updatedAt: now,
            error: safeReason,
          );
          return _DeferredItemOutcome.failed;
        }
        final Duration delay = _retryDelayForOutcome(
          retryCount: item.retryCount,
          retryAfterSeconds: outcome.retryAfterSeconds,
        );
        await _deferredRepository.markDeferredForRetry(
          id: item.id,
          processingToken: processingToken,
          nextRetryAt: now.add(delay),
          updatedAt: now,
          error: safeReason,
        );
        return _DeferredItemOutcome.redeferred;

      case LlmInterpretationStatus.uncertainFailure:
        await _deferredRepository.markFailed(
          id: item.id,
          processingToken: processingToken,
          updatedAt: now,
          error: _sanitizeDiagnosticError(
            'Uncertain idempotency state (HTTP 409 idempotency_uncertain): $safeReason',
          ),
          deferralReason: DeferredSmsInterpretation.uncertainIdempotencyReason,
        );
        return _DeferredItemOutcome.uncertain;

      case LlmInterpretationStatus.validationRejected:
        await _deferredRepository.markFailed(
          id: item.id,
          processingToken: processingToken,
          updatedAt: now,
          error: _sanitizeDiagnosticError('Validation rejected: $safeReason'),
          deferralReason: 'llm_validation_rejected',
        );
        return _DeferredItemOutcome.failed;

      case LlmInterpretationStatus.ineligibleOrUntrusted:
        await _deferredRepository.markFailed(
          id: item.id,
          processingToken: processingToken,
          updatedAt: now,
          error: _sanitizeDiagnosticError(
            'Ineligible for cloud interpretation: $safeReason',
          ),
          deferralReason: 'llm_ineligible_or_untrusted',
        );
        return _DeferredItemOutcome.failed;

      case LlmInterpretationStatus.nonRetryableFailure:
      case LlmInterpretationStatus.interpretedForReview:
        final bool isAuthFailure =
            outcome.failureKind == LlmApiFailureKind.unauthorized ||
            outcome.httpStatus == 401 ||
            outcome.httpStatus == 403;
        final String deferralReason = isAuthFailure
            ? 'llm_auth_failed'
            : 'llm_non_retryable_failure';
        final String statusSuffix = outcome.httpStatus != null
            ? ' (HTTP ${outcome.httpStatus})'
            : '';
        await _deferredRepository.markFailed(
          id: item.id,
          processingToken: processingToken,
          updatedAt: now,
          error: _sanitizeDiagnosticError(
            'Non-retryable failure$statusSuffix: $safeReason',
          ),
          deferralReason: deferralReason,
        );
        return _DeferredItemOutcome.failed;
    }
  }

  static Duration _backoffForRetry(int retryCount) {
    final int idx = retryCount.clamp(0, _retryBackoff.length - 1);
    return _retryBackoff[idx];
  }

  static Duration _retryDelayForOutcome({
    required int retryCount,
    int? retryAfterSeconds,
  }) {
    final Duration backoff = _backoffForRetry(retryCount);
    if (retryAfterSeconds == null || retryAfterSeconds <= 0) {
      return backoff;
    }
    final Duration providerDelay = Duration(
      seconds: retryAfterSeconds.clamp(1, const Duration(hours: 24).inSeconds),
    );
    return providerDelay > backoff ? providerDelay : backoff;
  }

  static String _sanitizeDiagnosticError(String raw) {
    final String cleaned = raw
        .replaceAll(
          RegExp(r'Bearer\s+\S+|sk-[A-Za-z0-9_-]{6,}', caseSensitive: false),
          '[REDACTED]',
        )
        .replaceAll(RegExp(r'[\x00-\x1F\x7F]+'), ' ')
        .trim();
    if (cleaned.isEmpty) {
      return 'Deferred interpretation error.';
    }
    if (cleaned.length <= 240) {
      return cleaned;
    }
    return cleaned.substring(0, 240);
  }
}

enum _DeferredItemOutcome {
  resolvedPending,
  resolvedAutoRecorded,
  redeferred,
  discarded,
  failed,
  uncertain,
}
