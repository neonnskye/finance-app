import '../../../data/repositories/learned_sms_template_repository.dart';
import '../../../domain/models/currency.dart';
import '../../../domain/models/learned_sms_template.dart';
import '../../../domain/models/sms_parsing_provenance.dart';
import '../models/incoming_sms_notification.dart';
import '../models/learned_template_spec.dart';
import '../models/parsed_sms_transaction.dart';
import '../models/sms_bank_format.dart';
import 'bank_format_detector.dart';
import 'sms_fingerprint.dart';
import 'sms_preprocessor.dart';
import 'sms_template_executor.dart';
import 'sms_template_fingerprint_generator.dart';
import 'sms_transaction_parser.dart';
import 'trusted_bank_sender_registry.dart';

/// Reviewed transaction example supplied to [SmsCandidateTemplateGenerator].
class CandidateSmsExample {
  /// Creates a [CandidateSmsExample].
  const CandidateSmsExample({
    required this.sender,
    required this.body,
    required this.reviewedTransaction,
    this.receivedAt,
  });

  /// Original notification sender string.
  final String sender;

  /// Original notification SMS body.
  final String body;

  /// User-reviewed or ground-truth transaction extraction for this SMS.
  final ParsedSmsTransaction reviewedTransaction;

  /// Optional delivery timestamp for execution self-checks.
  final DateTime? receivedAt;
}

/// Outcome status returned by [SmsCandidateTemplateGenerator.generateAndSave].
enum CandidateGenerationStatus { created, duplicateExists, rejected }

/// Result produced by [SmsCandidateTemplateGenerator].
class CandidateGenerationResult {
  /// Creates a [CandidateGenerationResult].
  const CandidateGenerationResult({
    required this.status,
    this.template,
    this.rejectionReason,
  });

  /// Outcome status.
  final CandidateGenerationStatus status;

  /// Created or existing [LearnedSmsTemplate], when not rejected.
  final LearnedSmsTemplate? template;

  /// Human-readable reason when [status] is [CandidateGenerationStatus.rejected].
  final String? rejectionReason;
}

class _CapturedSpan {
  const _CapturedSpan({
    required this.start,
    required this.end,
    required this.kind,
    required this.pattern,
    this.isCapturing = true,
    this.metadata,
  });

  final int start;
  final int end;
  final String kind;
  final String pattern;
  final bool isCapturing;
  final String? metadata;
}

/// Generates local candidate templates (`candidate` lifecycle status) from
/// reviewed examples associated with a trusted, conflict-free bank sender.
class SmsCandidateTemplateGenerator {
  /// Creates an [SmsCandidateTemplateGenerator].
  const SmsCandidateTemplateGenerator({
    required this._templateRepository,
    this.senderRegistry = const TrustedBankSenderRegistry(),
    this.formatDetector = const BankFormatDetector(),
    this.preprocessor = const SmsPreprocessor(),
    this.fingerprintGenerator = const SmsTemplateFingerprintGenerator(),
    this.executor = const SmsTemplateExecutor(),
    this.nonTransactionChecker = const SmsTransactionParser(),
    this.clock,
  });

  final LearnedSmsTemplateRepository _templateRepository;

  /// Authoritative bank sender registry.
  final TrustedBankSenderRegistry senderRegistry;

  /// Conflict-checking detector (never infers bank identity from body alone).
  final BankFormatDetector formatDetector;

  /// Preprocessor used to normalize example bodies consistently.
  final SmsPreprocessor preprocessor;

  /// Structural fingerprint & redacted preview generator.
  final SmsTemplateFingerprintGenerator fingerprintGenerator;

  /// Template executor used to self-verify generated extraction patterns.
  final SmsTemplateExecutor executor;

  /// Deterministic non-transaction checker.
  final SmsTransactionParser nonTransactionChecker;

  /// Optional clock override for deterministic tests.
  final DateTime Function()? clock;

  static const String _monetaryNumberBody =
      r'(?<![0-9,.])(?:[0-9]{1,3}(?:,[0-9]{3})+|[0-9]{1,2}(?:,[0-9]{2})+,[0-9]{3}|[0-9]+)(?:\.[0-9]{1,2})?(?![0-9,]|\.[0-9])';

  static final RegExp _balanceClauseSpanPattern = RegExp(
    r'\b(?:Avl\.?\s*Bal|Av\.?\s*Bal|Avail\.?\s*Bal|Available\s+(?:Bal(?:ance)?|funds)|Balance\s+available|A/C\s*Bal(?:ance)?|New\s+Bal(?:ance)?|Cur(?:rent)?\s*Bal(?:ance)?|Bal(?:ance)?)\s*[:\-]?\s*(?:(LKR|USD|EUR|GBP|Rs\.?|\$)\s*)?'
    '($_monetaryNumberBody)'
    r'(?:\s*(LKR|USD|EUR|GBP|Rs\.?))?',
    caseSensitive: false,
  );

  static final RegExp _referenceSpanPattern = RegExp(
    r'\b(?:(?:Ref(?:erence)?|Txn|Transaction|Trace|Receipt|Seq)(?:\s*(?:ID|Ref|No\.?|Number|#))?|(?:Auth|Approval)\s*Code|RRN)\s*[:#\-]?\s*([A-Za-z0-9][A-Za-z0-9#/_-]{2,24})\b',
    caseSensitive: false,
  );

  static final RegExp _fallbackDateTokenPattern = RegExp(
    r'\b(?:\d{4}[-/]\d{1,2}[-/]\d{1,2}|\d{1,2}[/.-]\d{1,2}[/.-]\d{2,4}|\d{1,2}[\s-](?:Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)[a-z]*[\s-]\d{2,4})\b',
    caseSensitive: false,
  );

  static final RegExp _fallbackTimeTokenPattern = RegExp(
    r'\b\d{1,2}:\d{2}(?::\d{2})?(?:\s*(?:AM|PM))?\b',
    caseSensitive: false,
  );

  static const String _amountRegex = '($_monetaryNumberBody)';
  static const String _currencyRegex = r'(LKR|USD|EUR|GBP|Rs\.?|\$)';

  /// Generates, self-verifies, deduplicates, and persists a `candidate`
  /// [LearnedSmsTemplate] from [examples].
  ///
  /// Never produces an active template automatically and never infers a bank
  /// identity from body text alone.
  Future<CandidateGenerationResult> generateAndSave({
    required List<CandidateSmsExample> examples,
    String? supersedesTemplateId,
    String? explicitGroupId,
    String? associatedAccountId,
  }) async {
    if (examples.isEmpty) {
      return const CandidateGenerationResult(
        status: CandidateGenerationStatus.rejected,
        rejectionReason: 'At least one reviewed example is required.',
      );
    }

    SmsBankFormat? agreedBank;
    SenderAliasVerificationStatus? verificationStatus;

    for (final CandidateSmsExample example in examples) {
      final PreprocessedSms pre = preprocessor.preprocess(
        sender: example.sender,
        body: example.body,
      );
      if (pre.isEmpty) {
        return const CandidateGenerationResult(
          status: CandidateGenerationStatus.rejected,
          rejectionReason: 'Example SMS body must not be empty.',
        );
      }

      if (nonTransactionChecker.isNonTransactionMessage(pre.normalizedBody)) {
        return const CandidateGenerationResult(
          status: CandidateGenerationStatus.rejected,
          rejectionReason: 'Non-transaction notifications (OTP, login, promo, failed) cannot generate templates.',
        );
      }

      final TrustedBankSenderMatchResult senderMatch = senderRegistry
          .resolveSender(example.sender);
      if (!senderMatch.isMatched || !senderMatch.format.isKnown) {
        return const CandidateGenerationResult(
          status: CandidateGenerationStatus.rejected,
          rejectionReason: 'Sender is unknown, unconfigured, or ambiguous in TrustedBankSenderRegistry.',
        );
      }

      final BankFormatDetectionResult detection = formatDetector.detect(
        sender: example.sender,
        message: pre.normalizedBody,
      );
      if (detection.hasConflict || !detection.isRecognized) {
        return const CandidateGenerationResult(
          status: CandidateGenerationStatus.rejected,
          rejectionReason: 'Sender conflicts with SMS body bank signatures or could not be trusted.',
        );
      }

      if (agreedBank == null) {
        agreedBank = senderMatch.format;
        verificationStatus = senderMatch.verificationStatus;
      } else if (agreedBank != senderMatch.format) {
        return const CandidateGenerationResult(
          status: CandidateGenerationStatus.rejected,
          rejectionReason: 'All examples in a candidate template must belong to the same trusted bank.',
        );
      }

      final ParsedSmsTransaction tx = example.reviewedTransaction;
      final int? amountMinor = tx.resolvedAmountMinor;
      if (amountMinor == null || amountMinor <= 0) {
        return const CandidateGenerationResult(
          status: CandidateGenerationStatus.rejected,
          rejectionReason: 'Reviewed transaction amount must be positive.',
        );
      }
      if (tx.transactionType != SmsTransactionType.debit &&
          tx.transactionType != SmsTransactionType.credit) {
        return const CandidateGenerationResult(
          status: CandidateGenerationStatus.rejected,
          rejectionReason:
              'Reviewed transaction direction must be debit or credit.',
        );
      }
      if (Currency.tryFromToken(tx.currency) == null) {
        return const CandidateGenerationResult(
          status: CandidateGenerationStatus.rejected,
          rejectionReason: 'Reviewed transaction currency is unsupported.',
        );
      }
      if (tx.description.trim().isEmpty) {
        return const CandidateGenerationResult(
          status: CandidateGenerationStatus.rejected,
          rejectionReason:
              'Reviewed transaction description must not be empty.',
        );
      }
    }

    final SmsBankFormat trustedBank = agreedBank!;
    final CandidateSmsExample primary = examples.first;
    final String primaryNormalized = preprocessor.normalizeBody(primary.body);

    final TemplateFingerprintResult fpResult = fingerprintGenerator.generate(
      bankFormat: trustedBank,
      rawBody: primaryNormalized,
      merchantOrDescriptionHint:
          _shouldHintDescription(
            primaryNormalized,
            primary.reviewedTransaction.description,
          )
          ? primary.reviewedTransaction.description
          : null,
      groupSeed: explicitGroupId,
    );

    final LearnedSmsTemplate? existingSameFp = await _templateRepository
        .getByFingerprint(fpResult.templateFingerprint);
    final List<LearnedSmsTemplate> sameBankTemplates = await _templateRepository
        .getTemplates(bankFormat: trustedBank.name);
    LearnedSmsTemplate? existingCandidateOrPending;
    LearnedSmsTemplate? existingActive;
    for (final LearnedSmsTemplate item in sameBankTemplates) {
      final bool matchesStructure =
          item.templateFingerprint == fpResult.templateFingerprint ||
          item.templateFingerprint.startsWith(
            '${fpResult.templateFingerprint}_v',
          ) ||
          item.structuralPreview == fpResult.structuralPreview;
      if (!matchesStructure) {
        continue;
      }
      if (item.lifecycleStatus == LearnedTemplateLifecycleStatus.candidate ||
          item.lifecycleStatus ==
              LearnedTemplateLifecycleStatus.pendingApproval) {
        existingCandidateOrPending ??= item;
      } else if (item.lifecycleStatus ==
          LearnedTemplateLifecycleStatus.active) {
        existingActive ??= item;
      }
    }
    final LearnedSmsTemplate? existingReusable =
        existingCandidateOrPending ?? existingActive;
    if (existingReusable != null &&
        (supersedesTemplateId == null || supersedesTemplateId.trim().isEmpty)) {
      return CandidateGenerationResult(
        status: CandidateGenerationStatus.duplicateExists,
        template: existingReusable,
      );
    }

    final LearnedTemplateSpec? builtSpec = _buildSpecFromPrimary(
      normalizedBody: primaryNormalized,
      reviewed: primary.reviewedTransaction,
      structuralPreview: fpResult.structuralPreview,
      senderTrustStatus:
          verificationStatus == SenderAliasVerificationStatus.verified
          ? 'verified'
          : 'legacy_unverified',
    );
    if (builtSpec == null || !builtSpec.hasSafeExtractionRules) {
      return const CandidateGenerationResult(
        status: CandidateGenerationStatus.rejected,
        rejectionReason: 'Unable to derive safe, unambiguous structural extraction pattern from example.',
      );
    }

    final DateTime now = (clock ?? DateTime.now)();
    String effectiveGroupId = explicitGroupId?.trim().isNotEmpty == true
        ? explicitGroupId!.trim()
        : fpResult.templateGroupId;
    int nextVersion = 1;

    if (supersedesTemplateId != null &&
        supersedesTemplateId.trim().isNotEmpty) {
      final LearnedSmsTemplate? superseded = await _templateRepository.getById(
        supersedesTemplateId.trim(),
      );
      if (superseded != null) {
        effectiveGroupId = superseded.templateGroupId;
        int maxVersion = superseded.templateVersion;
        for (final LearnedSmsTemplate item in sameBankTemplates) {
          if (item.templateGroupId == effectiveGroupId &&
              item.templateVersion > maxVersion) {
            maxVersion = item.templateVersion;
          }
        }
        nextVersion = maxVersion + 1;
      }
    } else if (existingSameFp != null) {
      effectiveGroupId = existingSameFp.templateGroupId;
      int maxVersion = existingSameFp.templateVersion;
      for (final LearnedSmsTemplate item in sameBankTemplates) {
        if (item.templateGroupId == effectiveGroupId &&
            item.templateVersion > maxVersion) {
          maxVersion = item.templateVersion;
        }
      }
      nextVersion = maxVersion + 1;
    }

    final String ownerUserId = _templateRepository.ownerUserId;
    final String? normalizedAccountId =
        associatedAccountId == null || associatedAccountId.trim().isEmpty
        ? null
        : associatedAccountId.trim();
    final String ownerPrefix =
        ownerUserId == LearnedSmsTemplate.defaultLocalOwnerUserId
        ? ''
        : '${SmsFingerprint.sha256Hex(ownerUserId).substring(0, 8)}_';
    final String templateId =
        'tpl_$ownerPrefix${trustedBank.name}_v${nextVersion}_${fpResult.templateFingerprint.substring(0, 10)}';

    final LearnedSmsTemplate candidate = LearnedSmsTemplate(
      id: templateId,
      ownerUserId: ownerUserId,
      associatedAccountId: normalizedAccountId,
      templateFingerprint: existingSameFp != null
          ? '${fpResult.templateFingerprint}_v$nextVersion'
          : fpResult.templateFingerprint,
      bankFormat: trustedBank.name,
      extractionSpecJson: builtSpec.toJsonString(),
      structuralPreview: fpResult.structuralPreview,
      templateVersion: nextVersion,
      templateGroupId: effectiveGroupId,
      supersededTemplateId: supersedesTemplateId,
      lifecycleStatus: LearnedTemplateLifecycleStatus.candidate,
      source: SmsParsingSource.learnedTemplate,
      createdAt: now,
      updatedAt: now,
    );

    // Self-check against all supplied training examples before saving.
    for (int i = 0; i < examples.length; i++) {
      final CandidateSmsExample example = examples[i];
      final TemplateExecutionResult check = executor.execute(
        template: candidate,
        notification: IncomingSmsNotification(
          notificationKey: 'gen_selfcheck_$i',
          packageName: 'candidate_generator',
          sender: example.sender,
          body: example.body,
          receivedAt: example.receivedAt ?? now,
        ),
        trustedBankFormat: trustedBank,
        overrideSpec: builtSpec,
      );
      if (!check.isSuccess || check.transaction == null) {
        return CandidateGenerationResult(
          status: CandidateGenerationStatus.rejected,
          rejectionReason:
              check.failureReason ??
              'Generated pattern failed self-verification on example ${i + 1}.',
        );
      }
      final ParsedSmsTransaction actual = check.transaction!;
      final ParsedSmsTransaction expected = example.reviewedTransaction;
      if (actual.resolvedAmountMinor != expected.resolvedAmountMinor ||
          actual.transactionType != expected.transactionType ||
          actual.currency !=
              (Currency.tryFromToken(expected.currency)?.code ??
                  expected.currency)) {
        return CandidateGenerationResult(
          status: CandidateGenerationStatus.rejected,
          rejectionReason:
              'Generated pattern mismatched amount, direction, or currency on example ${i + 1}.',
        );
      }
    }

    await _templateRepository.insertIfAbsent(candidate);
    return CandidateGenerationResult(
      status: CandidateGenerationStatus.created,
      template: candidate,
    );
  }

  static bool _shouldHintDescription(String body, String description) {
    final String desc = description.trim();
    if (desc.length < 2) {
      return false;
    }
    return body.toLowerCase().contains(desc.toLowerCase());
  }

  LearnedTemplateSpec? _buildSpecFromPrimary({
    required String normalizedBody,
    required ParsedSmsTransaction reviewed,
    required String structuralPreview,
    required String senderTrustStatus,
  }) {
    final Currency? reviewedCurrency = Currency.tryFromToken(reviewed.currency);
    final int? amountMinor = reviewed.resolvedAmountMinor;
    if (reviewedCurrency == null || amountMinor == null || amountMinor <= 0) {
      return null;
    }

    final List<_CapturedSpan> spans = <_CapturedSpan>[];
    bool overlaps(int start, int end) {
      for (final _CapturedSpan s in spans) {
        if (start < s.end && end > s.start) {
          return true;
        }
      }
      return false;
    }

    // 1. Mark available balance clause first so balance amounts are never
    // mistaken for transaction amounts.
    if (reviewed.resolvedAvailableBalanceMinor != null) {
      for (final Match m in _balanceClauseSpanPattern.allMatches(
        normalizedBody,
      )) {
        final String balDigits = m.group(2)!;
        final int? balMinor = reviewedCurrency.tryParseMinorUnits(balDigits);
        if (balMinor != reviewed.resolvedAvailableBalanceMinor) {
          continue;
        }
        final int numStart = m.start + m.group(0)!.indexOf(balDigits);
        final int numEnd = numStart + balDigits.length;
        if (!overlaps(numStart, numEnd)) {
          spans.add(
            _CapturedSpan(
              start: numStart,
              end: numEnd,
              kind: 'balance',
              pattern: _amountRegex,
            ),
          );
        }
        if (m.group(1) != null) {
          final String cTok = m.group(1)!;
          final int cStart = m.start + m.group(0)!.indexOf(cTok);
          final int cEnd = cStart + cTok.length;
          if (!overlaps(cStart, cEnd)) {
            spans.add(
              _CapturedSpan(
                start: cStart,
                end: cEnd,
                kind: 'balance_currency',
                pattern: _currencyRegex,
              ),
            );
          }
        } else if (m.group(3) != null) {
          final String cTok = m.group(3)!;
          final int cStart = m.start + m.group(0)!.lastIndexOf(cTok);
          final int cEnd = cStart + cTok.length;
          if (!overlaps(cStart, cEnd)) {
            spans.add(
              _CapturedSpan(
                start: cStart,
                end: cEnd,
                kind: 'balance_currency',
                pattern: _currencyRegex,
              ),
            );
          }
        }
        break;
      }
    }

    // 2. Mark reference number spans as non-capturing variable tokens so they
    // are never mistaken for transaction amounts or account refs.
    for (final Match m in _referenceSpanPattern.allMatches(normalizedBody)) {
      final String refTok = m.group(1)!;
      final int rStart = m.start + m.group(0)!.lastIndexOf(refTok);
      final int rEnd = rStart + refTok.length;
      if (!overlaps(rStart, rEnd)) {
        spans.add(
          _CapturedSpan(
            start: rStart,
            end: rEnd,
            kind: 'ref',
            pattern: r'[A-Za-z0-9#/_-]+',
            isCapturing: false,
          ),
        );
      }
    }

    // 3. Locate account reference span before amount so account numbers are
    // never chosen as amounts. Supports both exact matches and normalized
    // masked account suffixes (e.g. '****906' matching 'XXXXXXXXXX906' or
    // 'ending 906').
    final String? accRef = reviewed.accountReference?.trim();
    if (accRef != null && accRef.isNotEmpty) {
      final int idx = normalizedBody.indexOf(accRef);
      if (idx >= 0 && !overlaps(idx, idx + accRef.length)) {
        spans.add(
          _CapturedSpan(
            start: idx,
            end: idx + accRef.length,
            kind: 'account',
            pattern: r'([*•X#0-9A-Za-z.-]+)',
          ),
        );
      } else {
        final RegExpMatch? suffixDigits = RegExp(r'(\d{3,4})$')
            .firstMatch(accRef);
        if (suffixDigits != null) {
          final String tail = RegExp.escape(suffixDigits.group(1)!);
          final RegExp accountContextPattern = RegExp(
            '(?:(?:A/C|Acc(?:ount)?|Card)(?:\\s*(?:No\\.?|Number|#))?(?:\\s+ending(?:\\s+in)?)?\\s*[:#-]?\\s*)([*•Xx#0-9-]*$tail)\\b',
            caseSensitive: false,
          );
          final RegExpMatch? m = accountContextPattern.firstMatch(
            normalizedBody,
          );
          if (m != null && m.group(1) != null) {
            final String token = m.group(1)!;
            final int tokStart = m.start + m.group(0)!.lastIndexOf(token);
            final int tokEnd = tokStart + token.length;
            if (!overlaps(tokStart, tokEnd)) {
              spans.add(
                _CapturedSpan(
                  start: tokStart,
                  end: tokEnd,
                  kind: 'account',
                  pattern: r'([*•X#0-9A-Za-z.-]+)',
                ),
              );
            }
          }
        }
      }
    }

    // 4. Locate exact transaction amount + currency outside balance/ref/account.
    bool foundAmount = false;
    final RegExp amountSearchPattern = RegExp(
      r'(?:(LKR|USD|EUR|GBP|Rs\.?|\$)\s*)?'
      '($_monetaryNumberBody)'
      r'(?:\s*(LKR|USD|EUR|GBP|Rs\.?))?',
      caseSensitive: false,
    );
    for (final Match m in amountSearchPattern.allMatches(normalizedBody)) {
      final String numText = m.group(2)!;
      final int numStart = m.start + m.group(0)!.indexOf(numText);
      final int numEnd = numStart + numText.length;
      if (overlaps(numStart, numEnd)) {
        continue;
      }
      final int? parsedMinor = reviewedCurrency.tryParseMinorUnits(numText);
      if (parsedMinor != amountMinor) {
        continue;
      }
      final String? cTok = m.group(1) ?? m.group(3);
      if (cTok != null) {
        final Currency? c = Currency.tryFromToken(cTok);
        if (c != reviewedCurrency) {
          continue;
        }
        final int cStart = m.group(1) != null
            ? m.start
            : m.start + m.group(0)!.lastIndexOf(cTok);
        final int cEnd = cStart + cTok.length;
        if (!overlaps(cStart, cEnd)) {
          spans.add(
            _CapturedSpan(
              start: cStart,
              end: cEnd,
              kind: 'currency',
              pattern: _currencyRegex,
            ),
          );
        }
      }
      spans.add(
        _CapturedSpan(
          start: numStart,
          end: numEnd,
          kind: 'amount',
          pattern: _amountRegex,
        ),
      );
      foundAmount = true;
      break;
    }
    if (!foundAmount) {
      return null;
    }

    // 5. Locate date & time spans if occurredAt was explicitly present, and
    // parameterize any remaining literal date/time tokens (e.g. when occurredAt
    // came from notification delivery timestamp or an alternate date format)
    // so subsequent messages on different dates/times still match safely.
    String? detectedDateFormat;
    String? detectedTimeFormat;
    bool hasDateSpan = false;
    bool hasTimeSpan = false;
    final DateTime? occ = reviewed.occurredAt;
    if (occ != null) {
      final ({int start, int end, String format, String regex})? dateMatch =
          _findDateSpan(normalizedBody, occ, overlaps);
      if (dateMatch != null) {
        detectedDateFormat = dateMatch.format;
        hasDateSpan = true;
        spans.add(
          _CapturedSpan(
            start: dateMatch.start,
            end: dateMatch.end,
            kind: 'date',
            pattern: dateMatch.regex,
            metadata: dateMatch.format,
          ),
        );
      }
      final ({int start, int end, String format, String regex})? timeMatch =
          _findTimeSpan(normalizedBody, occ, overlaps);
      if (timeMatch != null) {
        detectedTimeFormat = timeMatch.format;
        hasTimeSpan = true;
        spans.add(
          _CapturedSpan(
            start: timeMatch.start,
            end: timeMatch.end,
            kind: 'time',
            pattern: timeMatch.regex,
            metadata: timeMatch.format,
          ),
        );
      }
    }
    if (!hasDateSpan) {
      for (final Match m in _fallbackDateTokenPattern.allMatches(
        normalizedBody,
      )) {
        if (!overlaps(m.start, m.end)) {
          spans.add(
            _CapturedSpan(
              start: m.start,
              end: m.end,
              kind: 'date_literal',
              pattern: r'(?:\d{4}[-/]\d{1,2}[-/]\d{1,2}|\d{1,2}[/.-]\d{1,2}[/.-]\d{2,4}|\d{1,2}[\s-](?:Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)[a-z]*[\s-]\d{2,4})',
              isCapturing: false,
            ),
          );
          break;
        }
      }
    }
    if (!hasTimeSpan) {
      for (final Match m in _fallbackTimeTokenPattern.allMatches(
        normalizedBody,
      )) {
        if (!overlaps(m.start, m.end)) {
          spans.add(
            _CapturedSpan(
              start: m.start,
              end: m.end,
              kind: 'time_literal',
              pattern: r'\d{1,2}:\d{2}(?::\d{2})?(?:\s*(?:AM|PM))?',
              isCapturing: false,
            ),
          );
          break;
        }
      }
    }

    // 6. Locate variable description span if present outside already-captured
    // spans; otherwise keep staticDescription.
    final String trimmedDesc = reviewed.description.trim();
    String? staticDescription;
    if (trimmedDesc.length >= 2) {
      final int descIdx = normalizedBody.toLowerCase().indexOf(
        trimmedDesc.toLowerCase(),
      );
      if (descIdx >= 0 && !overlaps(descIdx, descIdx + trimmedDesc.length)) {
        // Keep staticDescription when the SMS uses fixed header wording like
        // "Online Transfer" rather than a variable merchant slot.
        if (!normalizedBody.startsWith(trimmedDesc)) {
          spans.add(
            _CapturedSpan(
              start: descIdx,
              end: descIdx + trimmedDesc.length,
              kind: 'description',
              pattern: r'(.+?)',
            ),
          );
        } else {
          staticDescription = trimmedDesc;
        }
      } else {
        staticDescription = trimmedDesc;
      }
    }

    spans.sort(
      (_CapturedSpan a, _CapturedSpan b) => a.start.compareTo(b.start),
    );

    final StringBuffer patternBuffer = StringBuffer('^');
    int cursor = 0;
    int groupIndex = 0;
    int? currencyGroup;
    int? amountGroup;
    int? accountGroup;
    int? balanceCurrencyGroup;
    int? balanceGroup;
    int? dateGroup;
    int? timeGroup;
    int? descriptionGroup;

    for (final _CapturedSpan span in spans) {
      if (span.start > cursor) {
        patternBuffer.write(
          _escapeLiteralSegment(normalizedBody.substring(cursor, span.start)),
        );
      }
      patternBuffer.write(span.pattern);
      if (span.isCapturing) {
        groupIndex += 1;
        switch (span.kind) {
          case 'currency':
            currencyGroup = groupIndex;
          case 'amount':
            amountGroup = groupIndex;
          case 'account':
            accountGroup = groupIndex;
          case 'balance_currency':
            balanceCurrencyGroup = groupIndex;
          case 'balance':
            balanceGroup = groupIndex;
          case 'date':
            dateGroup = groupIndex;
          case 'time':
            timeGroup = groupIndex;
          case 'description':
            descriptionGroup = groupIndex;
        }
      }
      cursor = span.end;
    }
    if (cursor < normalizedBody.length) {
      patternBuffer.write(
        _escapeLiteralSegment(normalizedBody.substring(cursor)),
      );
    }
    patternBuffer.write(r'$');

    if (amountGroup == null) {
      return null;
    }

    final Map<String, String> extractedFieldSummary = <String, String>{
      'direction': reviewed.transactionType.name,
      'currency': reviewedCurrency.code,
      'amount': 'captured',
      'accountReference': accountGroup != null ? 'captured' : 'none',
      'availableBalance': balanceGroup != null ? 'captured' : 'none',
      'date': dateGroup != null ? (detectedDateFormat ?? 'captured') : 'none',
      'time': timeGroup != null ? (detectedTimeFormat ?? 'captured') : 'none',
      'description': descriptionGroup != null
          ? 'variable'
          : (staticDescription ?? 'static'),
    };

    return LearnedTemplateSpec(
      bodyPattern: patternBuffer.toString(),
      structuralPreview: structuralPreview,
      direction: reviewed.transactionType.name,
      defaultCurrency: reviewedCurrency.code,
      currencyGroup: currencyGroup,
      amountGroup: amountGroup,
      accountGroup: accountGroup,
      balanceCurrencyGroup: balanceCurrencyGroup,
      balanceGroup: balanceGroup,
      dateGroup: dateGroup,
      dateFormat: detectedDateFormat,
      timeGroup: timeGroup,
      timeFormat: detectedTimeFormat,
      descriptionGroup: descriptionGroup,
      staticDescription: staticDescription,
      senderTrustStatusAtCreation: senderTrustStatus,
      extractedFieldSummary: extractedFieldSummary,
    );
  }

  static String _escapeLiteralSegment(String segment) {
    final StringBuffer out = StringBuffer();
    final RegExp ws = RegExp(r'\s+');
    int cursor = 0;
    for (final Match m in ws.allMatches(segment)) {
      if (m.start > cursor) {
        out.write(RegExp.escape(segment.substring(cursor, m.start)));
      }
      out.write(r'\s+');
      cursor = m.end;
    }
    if (cursor < segment.length) {
      out.write(RegExp.escape(segment.substring(cursor)));
    }
    return out.toString();
  }

  static ({int start, int end, String format, String regex})? _findDateSpan(
    String text,
    DateTime dt,
    bool Function(int start, int end) overlaps,
  ) {
    final String dd = dt.day.toString().padLeft(2, '0');
    final String mm = dt.month.toString().padLeft(2, '0');
    final String yyyy = dt.year.toString().padLeft(4, '0');
    final String yy = (dt.year % 100).toString().padLeft(2, '0');

    final List<({String literal, String format, String regex})> candidates = [
      (
        literal: '$yyyy-$mm-$dd',
        format: 'yyyy-MM-dd',
        regex: r'(\d{4}-\d{2}-\d{2})',
      ),
      (
        literal: '$dd/$mm/$yyyy',
        format: 'dd/MM/yyyy',
        regex: r'(\d{1,2}/\d{1,2}/\d{4})',
      ),
      (
        literal: '$dd/$mm/$yy',
        format: 'dd/MM/yy',
        regex: r'(\d{1,2}/\d{1,2}/\d{2})',
      ),
      (
        literal: '$dd.$mm.$yy',
        format: 'dd.MM.yy',
        regex: r'(\d{1,2}\.\d{1,2}\.\d{2})',
      ),
      (
        literal: '$dd-$mm-$yyyy',
        format: 'dd-MM-yyyy',
        regex: r'(\d{1,2}-\d{1,2}-\d{4})',
      ),
      (literal: '$dd-$mm', format: 'dd-MM', regex: r'(\d{2}-\d{2})'),
    ];

    for (final c in candidates) {
      final int idx = text.indexOf(c.literal);
      if (idx >= 0 && !overlaps(idx, idx + c.literal.length)) {
        return (
          start: idx,
          end: idx + c.literal.length,
          format: c.format,
          regex: c.regex,
        );
      }
    }
    return null;
  }

  static ({int start, int end, String format, String regex})? _findTimeSpan(
    String text,
    DateTime dt,
    bool Function(int start, int end) overlaps,
  ) {
    final String hh = dt.hour.toString().padLeft(2, '0');
    final String mi = dt.minute.toString().padLeft(2, '0');
    final String ss = dt.second.toString().padLeft(2, '0');
    final String amPm = dt.hour >= 12 ? 'PM' : 'AM';
    final int h12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final String hh12 = h12.toString().padLeft(2, '0');

    final List<({String literal, String format, String regex})> candidates = [
      (
        literal: '$hh12:$mi:$ss $amPm',
        format: 'hh:mm:ss a',
        regex: r'(\d{1,2}:\d{2}:\d{2}\s*(?:AM|PM))',
      ),
      (
        literal: '$hh12:$mi $amPm',
        format: 'hh:mm a',
        regex: r'(\d{1,2}:\d{2}\s*(?:AM|PM))',
      ),
      (
        literal: '$hh:$mi:$ss',
        format: 'HH:mm:ss',
        regex: r'(\d{1,2}:\d{2}:\d{2})',
      ),
      (literal: '$hh:$mi', format: 'HH:mm', regex: r'(\d{1,2}:\d{2})'),
    ];

    for (final c in candidates) {
      final int idx = text.toUpperCase().indexOf(c.literal.toUpperCase());
      if (idx >= 0 && !overlaps(idx, idx + c.literal.length)) {
        return (
          start: idx,
          end: idx + c.literal.length,
          format: c.format,
          regex: c.regex,
        );
      }
    }
    return null;
  }
}
