import '../../../data/repositories/learned_sms_template_repository.dart';
import '../../../domain/models/currency.dart';
import '../../../domain/models/learned_sms_template.dart';
import '../../../domain/models/pending_sms_transaction.dart';
import '../../../domain/models/transaction_record.dart';
import '../models/learned_template_spec.dart';
import '../models/parsed_sms_transaction.dart';
import '../models/sms_bank_format.dart';
import 'bank_format_detector.dart';
import 'sms_candidate_template_generator.dart';
import 'sms_preprocessor.dart';
import 'sms_sync_processor.dart';
import 'trusted_bank_sender_registry.dart';

/// Outcome status returned by [UserApprovedFormatLearner.learnAndActivateFromConfirmedFormatMismatch].
enum UserApprovedFormatLearningStatus {
  /// New user-owned structural template generated, self-verified, and activated.
  activated,

  /// Matching structural template for this user was already active.
  alreadyActive,

  /// Existing non-active template for this user was activated after explicit
  /// user format confirmation.
  reactivated,

  /// Not eligible (e.g., transaction was not a confirmed format mismatch or
  /// not manually confirmed by the user).
  ineligible,

  /// Rejected due to untrusted/conflicting sender, missing raw SMS, or inability
  /// to derive a safe bank-specific structural extraction pattern.
  rejected,
}

/// Result returned by [UserApprovedFormatLearner].
class UserApprovedFormatLearningResult {
  /// Creates a [UserApprovedFormatLearningResult].
  const UserApprovedFormatLearningResult({
    required this.status,
    this.template,
    this.reason,
  });

  /// Learning outcome status.
  final UserApprovedFormatLearningStatus status;

  /// Persisted user-owned [LearnedSmsTemplate], when created or matched.
  final LearnedSmsTemplate? template;

  /// Diagnostic reason when ineligible or rejected.
  final String? reason;

  /// Whether an active user-owned template is now ready for future matching.
  bool get isActiveForFutureMatching =>
      status == UserApprovedFormatLearningStatus.activated ||
      status == UserApprovedFormatLearningStatus.alreadyActive ||
      status == UserApprovedFormatLearningStatus.reactivated;
}

/// Persists and activates a strictly user-owned, bank-specific structural SMS
/// template when a user explicitly confirms a previously held format-mismatch
/// bank notification and confirms its extracted transaction.
///
/// Security & isolation guarantees:
/// 1. Only manually confirmed transactions originating from a held
///    `unsupportedBankFormat` message ([SmsSyncProcessor.formatMismatchReviewWarning])
///    are eligible.
/// 2. Bank identity is verified through [TrustedBankSenderRegistry] +
///    [BankFormatDetector] with zero conflicts; unknown or spoofed senders can
///    never create a template.
/// 3. The template is generated strictly from the confirmed message's redacted
///    structure via [SmsCandidateTemplateGenerator] and self-verified via
///    [SmsTemplateExecutor] — never a blanket sender trust rule.
/// 4. Storage is strictly scoped to [_templateRepository.ownerUserId] and
///    associated with the user's confirmed account ([TransactionRecord.accountId]);
///    it is never added to any global or shared registry.
class UserApprovedFormatLearner {
  /// Creates a [UserApprovedFormatLearner].
  UserApprovedFormatLearner({
    required LearnedSmsTemplateRepository templateRepository,
    TrustedBankSenderRegistry senderRegistry =
        const TrustedBankSenderRegistry(),
    BankFormatDetector formatDetector = const BankFormatDetector(),
    SmsPreprocessor preprocessor = const SmsPreprocessor(),
    SmsCandidateTemplateGenerator? candidateGenerator,
    DateTime Function()? clock,
  }) : _templateRepository = templateRepository,
       _senderRegistry = senderRegistry,
       _formatDetector = formatDetector,
       _clock = clock ?? DateTime.now,
       _candidateGenerator =
           candidateGenerator ??
           SmsCandidateTemplateGenerator(
             templateRepository: templateRepository,
             senderRegistry: senderRegistry,
             formatDetector: formatDetector,
             preprocessor: preprocessor,
             clock: clock,
           );

  final LearnedSmsTemplateRepository _templateRepository;
  final TrustedBankSenderRegistry _senderRegistry;
  final BankFormatDetector _formatDetector;
  final SmsCandidateTemplateGenerator _candidateGenerator;
  final DateTime Function() _clock;

  /// Learns and activates a user-scoped structural template from a confirmed
  /// format-mismatch [reviewedPending] transaction and its committed
  /// [confirmedRecord].
  Future<UserApprovedFormatLearningResult>
  learnAndActivateFromConfirmedFormatMismatch({
    required PendingSmsTransaction reviewedPending,
    required TransactionRecord confirmedRecord,
  }) async {
    final bool isManuallyConfirmed =
        reviewedPending.status == PendingSmsStatus.confirmed &&
        confirmedRecord.source == TransactionSource.smsReview;
    if (!isManuallyConfirmed) {
      return const UserApprovedFormatLearningResult(
        status: UserApprovedFormatLearningStatus.ineligible,
        reason: 'Only manually confirmed Review First transactions may save an approved bank format.',
      );
    }

    final bool wasFormatMismatch = reviewedPending.validationWarnings.contains(
      SmsSyncProcessor.formatMismatchReviewWarning,
    );
    if (!wasFormatMismatch) {
      return const UserApprovedFormatLearningResult(
        status: UserApprovedFormatLearningStatus.ineligible,
        reason: 'Transaction did not originate from a user-confirmed bank format mismatch.',
      );
    }

    final String rawSms = (reviewedPending.rawSms ?? '').trim();
    if (rawSms.isEmpty) {
      return const UserApprovedFormatLearningResult(
        status: UserApprovedFormatLearningStatus.rejected,
        reason: 'Original SMS text is unavailable or scrubbed.',
      );
    }

    final TrustedBankSenderMatchResult senderMatch = _senderRegistry
        .resolveSender(reviewedPending.sender);
    final BankFormatDetectionResult detection = _formatDetector.detect(
      sender: reviewedPending.sender,
      message: rawSms,
    );
    if (!senderMatch.isMatched ||
        !senderMatch.format.isKnown ||
        !detection.isRecognized ||
        detection.hasConflict) {
      return const UserApprovedFormatLearningResult(
        status: UserApprovedFormatLearningStatus.rejected,
        reason: 'Sender identity must be a verified, conflict-free bank before saving a format template.',
      );
    }

    final Currency? resolvedCurrency = Currency.tryFromToken(
      confirmedRecord.currency,
    );
    if (resolvedCurrency == null) {
      return const UserApprovedFormatLearningResult(
        status: UserApprovedFormatLearningStatus.rejected,
        reason: 'Confirmed transaction currency is unsupported.',
      );
    }

    final SmsTransactionType confirmedDirection =
        confirmedRecord.transactionType == TransactionDirection.credit
        ? SmsTransactionType.credit
        : SmsTransactionType.debit;
    final int confirmedAmountMinor = confirmedRecord.amountMinor;
    if (confirmedAmountMinor <= 0) {
      return const UserApprovedFormatLearningResult(
        status: UserApprovedFormatLearningStatus.rejected,
        reason: 'Confirmed transaction amount must be positive.',
      );
    }

    final String description = confirmedRecord.description.trim();
    final ParsedSmsTransaction reviewedTx = ParsedSmsTransaction(
      id: reviewedPending.id,
      bankFormat: senderMatch.format,
      bankName: senderMatch.format.bankName,
      transactionType: confirmedDirection,
      amount: resolvedCurrency.toMajorDouble(confirmedAmountMinor),
      amountMinor: confirmedAmountMinor,
      currency: resolvedCurrency.code,
      accountReference:
          confirmedRecord.accountReference ?? reviewedPending.accountReference,
      availableBalance:
          (confirmedRecord.availableBalanceMinor ??
                  reviewedPending.availableBalanceMinor) ==
              null
          ? null
          : resolvedCurrency.toMajorDouble(
              confirmedRecord.availableBalanceMinor ??
                  reviewedPending.availableBalanceMinor!,
            ),
      availableBalanceMinor:
          confirmedRecord.availableBalanceMinor ??
          reviewedPending.availableBalanceMinor,
      description: description.isEmpty
          ? '${senderMatch.format.bankName} Transaction'
          : description,
      occurredAt: confirmedRecord.occurredAt,
      rawSms: rawSms,
      confidence: reviewedPending.confidence,
    );

    final CandidateGenerationResult generation = await _candidateGenerator
        .generateAndSave(
          examples: <CandidateSmsExample>[
            CandidateSmsExample(
              sender: reviewedPending.sender,
              body: rawSms,
              reviewedTransaction: reviewedTx,
              receivedAt:
                  reviewedPending.notificationReceivedAt ??
                  reviewedPending.createdAt,
            ),
          ],
          associatedAccountId: confirmedRecord.accountId,
        );

    if (generation.status == CandidateGenerationStatus.rejected ||
        generation.template == null) {
      return UserApprovedFormatLearningResult(
        status: UserApprovedFormatLearningStatus.rejected,
        reason: generation.rejectionReason ?? 'Unable to derive a safe structural template from this bank message.',
      );
    }

    final LearnedSmsTemplate template = generation.template!;
    final DateTime now = _clock();

    // Stamp user-approval validation metadata so the saved structural template
    // carries full audit provenance without storing any raw SMS text.
    final LearnedTemplateSpec? spec = LearnedTemplateSpec.tryFromJsonString(
      template.extractionSpecJson,
    );
    if (spec != null) {
      final int priorPositive =
          spec.validationSummary?.positivePassedCount ?? 0;
      final int positiveCount = priorPositive + 1;
      final LearnedTemplateSpec updatedSpec = spec.copyWith(
        validationSummary: TemplateValidationSummary(
          isValid: true,
          passedCount: positiveCount,
          failedCount: 0,
          positivePassedCount: positiveCount,
          totalExamples: positiveCount,
          validatedAt: now,
        ),
      );
      await _templateRepository.updateSpecJson(
        id: template.id,
        extractionSpecJson: updatedSpec.toJsonString(),
        timestamp: now,
      );
    }

    if (template.lifecycleStatus == LearnedTemplateLifecycleStatus.active &&
        template.approvedAt != null) {
      final LearnedSmsTemplate? refreshed = await _templateRepository.getById(
        template.id,
      );
      return UserApprovedFormatLearningResult(
        status: UserApprovedFormatLearningStatus.alreadyActive,
        template: refreshed ?? template,
      );
    }

    final bool transitioned = await _templateRepository.transitionLifecycle(
      id: template.id,
      nextStatus: LearnedTemplateLifecycleStatus.active,
      timestamp: now,
    );
    if (!transitioned) {
      return const UserApprovedFormatLearningResult(
        status: UserApprovedFormatLearningStatus.rejected,
        reason: 'Failed to activate user-approved bank format template.',
      );
    }

    final LearnedSmsTemplate? activeTemplate = await _templateRepository
        .getById(template.id);
    return UserApprovedFormatLearningResult(
      status: generation.status == CandidateGenerationStatus.duplicateExists
          ? UserApprovedFormatLearningStatus.reactivated
          : UserApprovedFormatLearningStatus.activated,
      template: activeTemplate ?? template,
    );
  }
}
