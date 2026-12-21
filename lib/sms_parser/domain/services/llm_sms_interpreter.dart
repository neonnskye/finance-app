import 'package:flutter/foundation.dart';

import '../models/incoming_sms_notification.dart';
import '../models/llm_sms_interpretation.dart';
import '../models/sms_bank_format.dart';
import 'bank_format_detector.dart';
import 'llm_sms_api_client.dart';
import 'llm_sms_response_validator.dart';
import 'sms_fingerprint.dart';
import 'sms_preprocessor.dart';
import 'sms_transaction_parser.dart';
import 'sms_transaction_validator.dart';
import 'trusted_bank_sender_registry.dart';

/// Outcome status returned by [LlmSmsInterpreter].
enum LlmInterpretationStatus {
  /// Validated `cloud_llm` interpretation ready for **Review First** queuing.
  interpretedForReview,

  /// Skipped because backend client is unconfigured/disabled or offline/transient
  /// error occurred (eligible for retry).
  retryableFailure,

  /// Blocked due to untrusted sender, conflicting identity, non-transaction SMS,
  /// or redaction loss.
  ineligibleOrUntrusted,

  /// LLM output failed deterministic validation against original SMS.
  validationRejected,

  /// Permanent non-retryable client or backend failure (for example HTTP
  /// 401/403 authentication failure, HTTP 400/422 invalid request, HTTP 409
  /// idempotency key conflict, or malformed response).
  nonRetryableFailure,

  /// Backend reported HTTP 409 `idempotency_uncertain` where an upstream call
  /// may already have completed and must not be blindly retried automatically.
  uncertainFailure,
}

/// Result returned by [LlmSmsInterpreter.interpretNotification].
class LlmInterpretationOutcome {
  /// Creates an [LlmInterpretationOutcome].
  const LlmInterpretationOutcome({
    required this.status,
    this.parseResult,
    this.validationResult,
    this.apiResponse,
    this.failureKind,
    this.httpStatus,
    this.errorCode,
    this.retryAfterSeconds,
    this.reason,
  });

  final LlmInterpretationStatus status;
  final SmsParseResult? parseResult;
  final SmsValidationResult? validationResult;
  final LlmInterpretationApiResponse? apiResponse;
  final LlmApiFailureKind? failureKind;
  final int? httpStatus;
  final String? errorCode;
  final int? retryAfterSeconds;
  final String? reason;

  bool get isInterpreted =>
      status == LlmInterpretationStatus.interpretedForReview &&
      parseResult != null &&
      parseResult!.isSuccess;
}

/// Orchestrates privacy-preserving, sender-verified, backend-mediated LLM
/// fallback for eligible bank SMS notifications.
class LlmSmsInterpreter {
  /// Creates an [LlmSmsInterpreter].
  LlmSmsInterpreter({
    required this._apiClient,
    TrustedBankSenderRegistry? senderRegistry,
    BankFormatDetector? formatDetector,
    SmsPreprocessor preprocessor = const SmsPreprocessor(),
    LlmSmsResponseValidator? responseValidator,
    SmsTransactionParser nonTransactionChecker = const SmsTransactionParser(),
    LlmTelemetryTracker? telemetryTracker,
    this.requestedModelOverride,
    this.allowLegacyUnverifiedSenders = false,
    this.isReleaseBuild = kReleaseMode,
  }) : _senderRegistry =
           senderRegistry ??
           formatDetector?.senderRegistry ??
           const TrustedBankSenderRegistry(),
       _formatDetector =
           formatDetector ??
           (senderRegistry == null
               ? const BankFormatDetector()
               : BankFormatDetector(
                   senderRegistry: senderRegistry,
                   preprocessor: preprocessor,
                   allowLegacyUnverifiedSenders: allowLegacyUnverifiedSenders,
                   isReleaseBuild: isReleaseBuild,
                 )),
       _preprocessor = preprocessor,
       _responseValidator =
           responseValidator ??
           LlmSmsResponseValidator(
             preprocessor: preprocessor,
             nonTransactionChecker: nonTransactionChecker,
           ),
       _nonTransactionChecker = nonTransactionChecker,
       telemetry = telemetryTracker ?? LlmTelemetryTracker();

  final LlmSmsApiClient _apiClient;

  /// Underlying backend API client used for interpretation and manual health
  /// checks (holds no LLM provider credentials).
  LlmSmsApiClient get apiClient => _apiClient;
  final TrustedBankSenderRegistry _senderRegistry;
  final BankFormatDetector _formatDetector;
  final SmsPreprocessor _preprocessor;
  final LlmSmsResponseValidator _responseValidator;
  final SmsTransactionParser _nonTransactionChecker;

  /// Optional model override sent to backend (subject to backend allowlist).
  final String? requestedModelOverride;

  /// Mirrors strict vs legacy BOC sender policy. Defaults to `false` and is
  /// always forced to `false` in release builds.
  final bool allowLegacyUnverifiedSenders;

  /// Whether the interpreter is running in a release build (`kReleaseMode`).
  final bool isReleaseBuild;

  /// Effective legacy-unverified sender policy after enforcing release-build
  /// fail-closed protection across both interpreter and format detector.
  bool get effectiveAllowLegacyUnverifiedSenders =>
      !isReleaseBuild &&
      allowLegacyUnverifiedSenders &&
      _formatDetector.effectiveAllowLegacyUnverifiedSenders;

  BankFormatDetector get _effectiveFormatDetector =>
      (isReleaseBuild && !_formatDetector.isReleaseBuild)
      ? BankFormatDetector(
          mode: _formatDetector.mode,
          senderRegistry: _formatDetector.senderRegistry,
          preprocessor: _formatDetector.preprocessor,
          allowLegacyUnverifiedSenders:
              _formatDetector.allowLegacyUnverifiedSenders,
          isReleaseBuild: true,
        )
      : _formatDetector;

  /// Anonymized telemetry accumulator (never logs raw SMS or credentials).
  final LlmTelemetryTracker telemetry;

  /// Whether cloud backend fallback is currently configured & enabled.
  bool get isBackendAvailable => _apiClient.isAvailable;

  /// Attempts LLM-assisted interpretation of an incoming bank SMS [notification].
  Future<LlmInterpretationOutcome> interpretNotification({
    required IncomingSmsNotification notification,
    String? idempotencyKey,
  }) async {
    final PreprocessedSms pre = _preprocessor.preprocess(
      sender: notification.sender,
      body: notification.body,
    );
    if (pre.isEmpty) {
      return const LlmInterpretationOutcome(
        status: LlmInterpretationStatus.ineligibleOrUntrusted,
        reason: 'empty_sms_body',
      );
    }

    if (_nonTransactionChecker.isNonTransactionMessage(pre.normalizedBody) ||
        !SmsPreprocessor.looksLikeTransactionCandidate(pre.normalizedBody)) {
      return const LlmInterpretationOutcome(
        status: LlmInterpretationStatus.ineligibleOrUntrusted,
        reason: 'non_transaction_or_no_financial_signal',
      );
    }

    final TrustedBankSenderMatchResult senderMatch = _senderRegistry
        .resolveSender(
          notification.sender,
          packageName: notification.packageName,
          senderSource: notification.senderSource,
        );
    final BankFormatDetectionResult detection = _effectiveFormatDetector.detect(
      sender: notification.sender,
      packageName: notification.packageName,
      senderSource: notification.senderSource,
      message: pre.normalizedBody,
    );

    if (!senderMatch.isMatched ||
        !senderMatch.format.isKnown ||
        detection.hasConflict) {
      return LlmInterpretationOutcome(
        status: LlmInterpretationStatus.ineligibleOrUntrusted,
        reason: detection.hasConflict
            ? 'sender_body_conflict'
            : 'untrusted_or_unknown_sender',
      );
    }
    if (senderMatch.isLegacyUnverified &&
        !effectiveAllowLegacyUnverifiedSenders) {
      return const LlmInterpretationOutcome(
        status: LlmInterpretationStatus.ineligibleOrUntrusted,
        reason: 'legacy_unverified_sender_blocked',
      );
    }

    final CloudSanitizationResult sanitized = _preprocessor.prepareForCloud(
      pre.normalizedBody,
    );
    if (!sanitized.canSendToCloud) {
      return LlmInterpretationOutcome(
        status: LlmInterpretationStatus.ineligibleOrUntrusted,
        reason: sanitized.blockedReason ?? 'unsafe_after_redaction',
      );
    }

    if (!_apiClient.isAvailable) {
      return const LlmInterpretationOutcome(
        status: LlmInterpretationStatus.retryableFailure,
        reason: 'backend_unconfigured',
      );
    }

    final String effectiveIdempotencyKey =
        (idempotencyKey?.trim().isNotEmpty ?? false)
        ? idempotencyKey!.trim()
        : SmsFingerprint.messageContentFingerprint(
            normalizedSender: pre.normalizedSender,
            normalizedSingleLineBody: pre.normalizedSingleLine,
          );

    final LlmApiResult apiResult = await _apiClient.interpretSms(
      idempotencyKey: effectiveIdempotencyKey,
      redactedBody: sanitized.redactedBody,
      sanitizedSender: pre.normalizedSender,
      trustedBankFormat: senderMatch.format,
      notificationReceivedAt: notification.effectiveTimestamp,
      requestedModel: requestedModelOverride,
    );

    if (!apiResult.isSuccess || apiResult.response == null) {
      final LlmApiFailureKind? kind = apiResult.failureKind;
      telemetry.recordFailure(
        bankFormat: senderMatch.format,
        durationMs: 0,
        timedOut: kind == LlmApiFailureKind.timeout,
        rateLimited: kind == LlmApiFailureKind.rateLimited,
        unavailable:
            kind == LlmApiFailureKind.offline ||
            kind == LlmApiFailureKind.unconfigured,
      );
      final LlmInterpretationStatus failureStatus;
      if (apiResult.isIdempotencyUncertain) {
        failureStatus = LlmInterpretationStatus.uncertainFailure;
      } else if (apiResult.isRetryable) {
        failureStatus = LlmInterpretationStatus.retryableFailure;
      } else {
        failureStatus = LlmInterpretationStatus.nonRetryableFailure;
      }
      return LlmInterpretationOutcome(
        status: failureStatus,
        failureKind: kind,
        httpStatus: apiResult.httpStatus,
        errorCode: apiResult.errorCode,
        retryAfterSeconds: apiResult.retryAfterSeconds,
        reason: apiResult.errorMessage ?? kind?.name ?? 'api_failure',
      );
    }

    final LlmInterpretationApiResponse apiResponse = apiResult.response!;
    final LlmValidatedResult validated = _responseValidator.validate(
      apiResponse: apiResponse,
      notification: notification,
      senderMatch: senderMatch,
      detection: detection,
    );

    if (!validated.isValid || validated.transaction == null) {
      telemetry.recordFailure(
        bankFormat: senderMatch.format,
        modelIdentifier: apiResponse.modelIdentifier,
        durationMs: apiResponse.durationMs,
        validationRejected: true,
      );
      return LlmInterpretationOutcome(
        status: LlmInterpretationStatus.validationRejected,
        apiResponse: apiResponse,
        reason: validated.rejectionReason ?? 'llm_validation_rejected',
      );
    }

    telemetry.recordSuccess(
      bankFormat: senderMatch.format,
      modelIdentifier: apiResponse.modelIdentifier,
      durationMs: apiResponse.durationMs,
      usage: apiResponse.usage,
    );

    final BankFormatDetectionResult trustedDetection =
        detection.isRecognized && detection.format == senderMatch.format
        ? detection
        : BankFormatDetectionResult(
            format: senderMatch.format,
            matchSource: BankFormatMatchSource.senderOnly,
            confidence: validated.transaction!.confidence,
            matchedClues: List<String>.unmodifiable(<String>[
              'sender:${senderMatch.normalizedSender}',
              'llm_model:${apiResponse.modelIdentifier}',
            ]),
          );

    return LlmInterpretationOutcome(
      status: LlmInterpretationStatus.interpretedForReview,
      parseResult: SmsParseResult.success(
        detection: trustedDetection,
        transaction: validated.transaction!,
      ),
      validationResult: validated.validationResult,
      apiResponse: apiResponse,
    );
  }
}
