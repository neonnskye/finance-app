import '../../../data/repositories/learned_sms_template_repository.dart';
import '../../../domain/models/currency.dart';
import '../../../domain/models/learned_sms_template.dart';
import '../../../domain/models/pending_sms_transaction.dart';
import '../../../domain/models/sms_parsing_provenance.dart';
import '../../../domain/models/transaction_record.dart';
import '../models/learned_template_spec.dart';
import '../models/parsed_sms_transaction.dart';
import '../models/sms_bank_format.dart';
import 'bank_format_detector.dart';
import 'sms_candidate_template_generator.dart';
import 'sms_preprocessor.dart';
import 'sms_template_lifecycle_service.dart';
import 'sms_template_validator.dart';
import 'trusted_bank_sender_registry.dart';

/// Outcome status returned by [ReviewedLlmTemplateLearner].
enum ReviewedTemplateLearningStatus {
  /// New `candidate` (never `active`) template created and stored cleanly.
  candidateCreated,

  /// Existing `candidate` or `pendingApproval` template accumulated a newly
  /// reviewed positive example and was re-validated (never auto-activated).
  candidateUpdated,

  /// Matching active template already exists, or this exact SMS example was
  /// already recorded on the matching candidate.
  duplicateExists,

  /// Blocked because transaction has not been manually confirmed by the user.
  ineligibleNotReviewed,

  /// Rejected due to untrusted sender, conflict, missing SMS text, validation
  /// failure, or unsafe extraction pattern.
  rejected,
}

/// Result returned by [ReviewedLlmTemplateLearner.learnFromReviewedPending].
class ReviewedTemplateLearningResult {
  /// Creates a [ReviewedTemplateLearningResult].
  const ReviewedTemplateLearningResult({
    required this.status,
    this.template,
    this.reason,
  });

  final ReviewedTemplateLearningStatus status;
  final LearnedSmsTemplate? template;
  final String? reason;
}

/// Safely bridges user-reviewed `cloud_llm` transactions into the Phase B3
/// local template candidate workflow.
///
/// Enforces:
/// - Unreviewed (`pending` / `dismissed`) items can NEVER generate candidates.
/// - Bank identity comes strictly from [TrustedBankSenderRegistry] +
///   [BankFormatDetector] without conflicts.
/// - Candidate specs are built strictly by [SmsCandidateTemplateGenerator] —
///   never from executable code or LLM-supplied regexes.
/// - Newly created templates remain strictly in `candidate` (never auto-active)
///   and require [SmsTemplateValidator] + explicit user approval.
class ReviewedLlmTemplateLearner {
  /// Creates a [ReviewedLlmTemplateLearner].
  ReviewedLlmTemplateLearner({
    required LearnedSmsTemplateRepository templateRepository,
    TrustedBankSenderRegistry senderRegistry =
        const TrustedBankSenderRegistry(),
    BankFormatDetector formatDetector = const BankFormatDetector(),
    SmsPreprocessor preprocessor = const SmsPreprocessor(),
    SmsCandidateTemplateGenerator? candidateGenerator,
    SmsTemplateLifecycleService? lifecycleService,
    DateTime Function()? clock,
  }) : _senderRegistry = senderRegistry,
       _formatDetector = formatDetector,
       _preprocessor = preprocessor,
       _candidateGenerator =
           candidateGenerator ??
           SmsCandidateTemplateGenerator(
             templateRepository: templateRepository,
             senderRegistry: senderRegistry,
             formatDetector: formatDetector,
             preprocessor: preprocessor,
             clock: clock,
           ),
       _lifecycleService =
           lifecycleService ??
           SmsTemplateLifecycleService(
             templateRepository: templateRepository,
             senderRegistry: senderRegistry,
             validator: SmsTemplateValidator(
               senderRegistry: senderRegistry,
               formatDetector: formatDetector,
               preprocessor: preprocessor,
               clock: clock,
             ),
             clock: clock,
           );

  final TrustedBankSenderRegistry _senderRegistry;
  final BankFormatDetector _formatDetector;
  final SmsPreprocessor _preprocessor;
  final SmsCandidateTemplateGenerator _candidateGenerator;
  final SmsTemplateLifecycleService _lifecycleService;

  /// Attempts to generate a `candidate` template from a user-confirmed
  /// [reviewedPending] transaction (and optional finalized [confirmedRecord]).
  ///
  /// Optionally validates against [additionalValidationExamples] if provided
  /// while ALWAYS leaving the template in `candidate` state for explicit user
  /// review and activation.
  Future<ReviewedTemplateLearningResult> learnFromReviewedPending({
    required PendingSmsTransaction reviewedPending,
    TransactionRecord? confirmedRecord,
    List<TemplateValidationExample>? additionalValidationExamples,
  }) async {
    final bool isManuallyConfirmed =
        reviewedPending.status == PendingSmsStatus.confirmed &&
        (confirmedRecord == null ||
            confirmedRecord.source == TransactionSource.smsReview);
    if (!isManuallyConfirmed) {
      return const ReviewedTemplateLearningResult(
        status: ReviewedTemplateLearningStatus.ineligibleNotReviewed,
        reason: 'Only manually confirmed Cloud LLM interpretations may generate or update template candidates.',
      );
    }

    if (reviewedPending.parsingSource != SmsParsingSource.cloudLlm) {
      return const ReviewedTemplateLearningResult(
        status: ReviewedTemplateLearningStatus.rejected,
        reason: 'Source transaction is not a cloud LLM interpretation.',
      );
    }

    final String rawSms = (reviewedPending.rawSms ?? '').trim();
    if (rawSms.isEmpty) {
      return const ReviewedTemplateLearningResult(
        status: ReviewedTemplateLearningStatus.rejected,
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
      return const ReviewedTemplateLearningResult(
        status: ReviewedTemplateLearningStatus.rejected,
        reason: 'Bank sender identity must be trusted and conflict-free to generate a candidate template.',
      );
    }

    final Currency? resolvedCurrency = Currency.tryFromToken(
      confirmedRecord?.currency ?? reviewedPending.currency,
    );
    if (resolvedCurrency == null) {
      return const ReviewedTemplateLearningResult(
        status: ReviewedTemplateLearningStatus.rejected,
        reason: 'Unsupported currency for template candidate generation.',
      );
    }

    final int effectiveAmountMinor =
        confirmedRecord?.amountMinor ?? reviewedPending.amountMinor;
    if (effectiveAmountMinor <= 0) {
      return const ReviewedTemplateLearningResult(
        status: ReviewedTemplateLearningStatus.rejected,
        reason: 'Transaction amount must be positive.',
      );
    }

    final SmsTransactionType effectiveType = confirmedRecord != null
        ? (confirmedRecord.transactionType == TransactionDirection.credit
              ? SmsTransactionType.credit
              : SmsTransactionType.debit)
        : (reviewedPending.transactionType == 'credit'
              ? SmsTransactionType.credit
              : SmsTransactionType.debit);

    final String effectiveDesc =
        (confirmedRecord?.description ?? reviewedPending.description).trim();
    final DateTime effectiveOccurredAt =
        confirmedRecord?.occurredAt ?? reviewedPending.occurredAt;

    final ParsedSmsTransaction reviewedTx = ParsedSmsTransaction(
      id: 'reviewed_${reviewedPending.id}',
      transactionType: effectiveType,
      amount: resolvedCurrency.toMajorDouble(effectiveAmountMinor),
      amountMinor: effectiveAmountMinor,
      currency: resolvedCurrency.code,
      bankName: senderMatch.format.bankName,
      bankFormat: senderMatch.format,
      accountReference:
          confirmedRecord?.accountReference ?? reviewedPending.accountReference,
      availableBalance:
          (confirmedRecord?.availableBalanceMinor ??
                  reviewedPending.availableBalanceMinor) ==
              null
          ? null
          : resolvedCurrency.toMajorDouble(
              confirmedRecord?.availableBalanceMinor ??
                  reviewedPending.availableBalanceMinor!,
            ),
      availableBalanceMinor:
          confirmedRecord?.availableBalanceMinor ??
          reviewedPending.availableBalanceMinor,
      description: effectiveDesc,
      occurredAt: effectiveOccurredAt,
      rawSms: rawSms,
      confidence: 0.85,
      parsingSource: SmsParsingSource.learnedTemplate,
      notificationReceivedAt: reviewedPending.notificationReceivedAt,
    );

    final PreprocessedSms preprocessed = _preprocessor.preprocess(
      sender: reviewedPending.sender,
      body: rawSms,
    );
    final String positiveExampleFp =
        SmsTemplateValidator.computePositiveExampleFingerprint(
          bankFormat: senderMatch.format,
          normalizedSender: preprocessed.normalizedSender,
          normalizedSingleLineBody: preprocessed.normalizedSingleLine,
        );
    final String? sourceSmsFp =
        SmsTemplateValidator.computeSourceSmsFingerprint(
          bankFormat: senderMatch.format,
          exactFingerprint: reviewedPending.exactFingerprint,
        );
    final TemplateValidationExample positiveExample =
        TemplateValidationExample.positive(
          sender: reviewedPending.sender,
          body: rawSms,
          expectedDirection: effectiveType,
          expectedAmountMinor: effectiveAmountMinor,
          expectedCurrency: resolvedCurrency.code,
          expectedAccountReference: reviewedTx.accountReference,
          expectedDescription: effectiveDesc,
          expectedAvailableBalanceMinor: reviewedTx.availableBalanceMinor,
          expectedOccurredAt: effectiveOccurredAt,
          receivedAt: reviewedPending.notificationReceivedAt,
        );

    final CandidateGenerationResult genResult = await _candidateGenerator
        .generateAndSave(
          examples: <CandidateSmsExample>[
            CandidateSmsExample(
              sender: reviewedPending.sender,
              body: rawSms,
              reviewedTransaction: reviewedTx,
              receivedAt: reviewedPending.notificationReceivedAt,
            ),
          ],
        );

    switch (genResult.status) {
      case CandidateGenerationStatus.rejected:
        return ReviewedTemplateLearningResult(
          status: ReviewedTemplateLearningStatus.rejected,
          reason: genResult.rejectionReason,
        );
      case CandidateGenerationStatus.duplicateExists:
        final LearnedSmsTemplate? existing = genResult.template;
        if (existing == null) {
          return ReviewedTemplateLearningResult(
            status: ReviewedTemplateLearningStatus.rejected,
            reason:
                genResult.rejectionReason ??
                'Matching template candidate could not be loaded.',
          );
        }
        if (existing.bankFormat != senderMatch.format.name) {
          return const ReviewedTemplateLearningResult(
            status: ReviewedTemplateLearningStatus.rejected,
            reason: 'Existing template belongs to a different bank format and cannot share examples.',
          );
        }
        if (existing.lifecycleStatus == LearnedTemplateLifecycleStatus.active) {
          return ReviewedTemplateLearningResult(
            status: ReviewedTemplateLearningStatus.duplicateExists,
            template: existing,
            reason: 'An active template already covers this SMS format.',
          );
        }
        if (existing.lifecycleStatus !=
                LearnedTemplateLifecycleStatus.candidate &&
            existing.lifecycleStatus !=
                LearnedTemplateLifecycleStatus.pendingApproval) {
          return ReviewedTemplateLearningResult(
            status: ReviewedTemplateLearningStatus.rejected,
            template: existing,
            reason:
                'Existing template is ${existing.lifecycleStatus.name} and cannot accept new examples.',
          );
        }

        final LearnedTemplateSpec? existingSpec =
            LearnedTemplateSpec.tryFromJsonString(existing.extractionSpecJson);
        if (existingSpec == null || !existingSpec.hasSafeExtractionRules) {
          return ReviewedTemplateLearningResult(
            status: ReviewedTemplateLearningStatus.rejected,
            template: existing,
            reason: 'Existing candidate extraction specification is invalid.',
          );
        }

        final bool alreadyRecordedContent = existingSpec
            .verifiedPositiveExampleFingerprints
            .contains(positiveExampleFp);
        final bool alreadyRecordedSource =
            sourceSmsFp != null &&
            existingSpec.verifiedSourceSmsFingerprints.contains(sourceSmsFp);
        if (alreadyRecordedContent || alreadyRecordedSource) {
          return ReviewedTemplateLearningResult(
            status: ReviewedTemplateLearningStatus.duplicateExists,
            template: existing,
            reason: 'This reviewed SMS has already contributed an example to the candidate template.',
          );
        }

        final TemplateLifecycleMutationResult revalidated =
            await _lifecycleService.validateTemplate(
              templateId: existing.id,
              examples: <TemplateValidationExample>[
                positiveExample,
                ...?additionalValidationExamples,
              ],
              mergeWithPriorVerifiedExamples: true,
              newSourceSmsFingerprint: sourceSmsFp,
            );
        final TemplateValidationReport? report = revalidated.validationReport;
        final bool exampleAccepted =
            report != null &&
            report.failedCount == 0 &&
            report.verifiedPositiveFingerprints.contains(positiveExampleFp);
        if (!exampleAccepted) {
          return ReviewedTemplateLearningResult(
            status: ReviewedTemplateLearningStatus.rejected,
            template: revalidated.template ?? existing,
            reason: revalidated.errorMessage ?? 'Reviewed SMS failed validation against the existing candidate.',
          );
        }

        return ReviewedTemplateLearningResult(
          status: ReviewedTemplateLearningStatus.candidateUpdated,
          template: revalidated.template ?? existing,
        );
      case CandidateGenerationStatus.created:
        final LearnedSmsTemplate created = genResult.template!;
        // Run non-activating baseline validation so UI shows exact validation
        // counts and incomplete-dataset warning until multi-example checks pass.
        final TemplateLifecycleMutationResult validated =
            await _lifecycleService.validateTemplate(
              templateId: created.id,
              examples: <TemplateValidationExample>[
                positiveExample,
                ...?additionalValidationExamples,
              ],
              newSourceSmsFingerprint: sourceSmsFp,
            );
        return ReviewedTemplateLearningResult(
          status: ReviewedTemplateLearningStatus.candidateCreated,
          template: validated.template ?? created,
        );
    }
  }
}
