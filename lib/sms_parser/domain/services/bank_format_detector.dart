import 'package:flutter/foundation.dart';

import '../../data/mock_sms_samples.dart';
import '../models/sms_bank_format.dart';
import 'sms_preprocessor.dart';
import 'trusted_bank_sender_registry.dart';

/// Detection policy controlling how [BankFormatDetector] identifies banks.
enum BankFormatDetectionMode {
  /// Strict production mode: identifies banks solely through
  /// [TrustedBankSenderRegistry] sender aliases and fails closed when sender
  /// is unknown, unconfigured, or conflicts with body signatures.
  strictProduction,

  /// Development and testing mode: permits content-based pattern fallback
  /// when sender is absent or unconfigured (never active in release builds).
  developmentAndTesting,
}

class _BankSignature {
  const _BankSignature({required this.format, required this.contentPatterns});

  final SmsBankFormat format;
  final List<RegExp> contentPatterns;
}

/// Identifies which supported bank format an SMS message belongs to using
/// [TrustedBankSenderRegistry] in strict production mode, or optional content
/// pattern fallback in development/testing mode.
class BankFormatDetector {
  /// Creates a strict production [BankFormatDetector] by default.
  ///
  /// Defaults to `allowLegacyUnverifiedSenders = false` so production
  /// processing requires carrier-verified sender aliases in
  /// [TrustedBankSenderRegistry]. Non-release debug/test callers may
  /// explicitly set [allowLegacyUnverifiedSenders] to `true` to permit
  /// preserved `legacyUnverified` aliases under strict cross-bank conflict
  /// checks. Release builds (`isReleaseBuild == true`) always fail closed and
  /// ignore [allowLegacyUnverifiedSenders].
  const BankFormatDetector({
    this.mode = BankFormatDetectionMode.strictProduction,
    this.senderRegistry = const TrustedBankSenderRegistry(),
    this.preprocessor = const SmsPreprocessor(),
    this.allowLegacyUnverifiedSenders = false,
    this.isReleaseBuild = kReleaseMode,
  });

  /// Creates a development/testing [BankFormatDetector] that permits
  /// content-based bank identification and legacy-unverified sender aliases
  /// when `!isReleaseBuild`.
  ///
  /// Release builds always enforce [BankFormatDetectionMode.strictProduction]
  /// and reject `legacyUnverified` aliases.
  const BankFormatDetector.development({
    this.senderRegistry = const TrustedBankSenderRegistry(),
    this.preprocessor = const SmsPreprocessor(),
    this.allowLegacyUnverifiedSenders = true,
    this.isReleaseBuild = kReleaseMode,
  }) : mode = BankFormatDetectionMode.developmentAndTesting;

  /// Configured detection mode.
  final BankFormatDetectionMode mode;

  /// Registry of trusted bank sender IDs and aliases.
  final TrustedBankSenderRegistry senderRegistry;

  /// Preprocessor used to safely normalize sender and body inputs.
  final SmsPreprocessor preprocessor;

  /// Whether preserved `legacyUnverified` sender aliases (such as BOC) are
  /// requested to be permitted in non-release builds under strict cross-bank
  /// conflict checks. Always forced to `false` in release builds.
  final bool allowLegacyUnverifiedSenders;

  /// Whether the detector is running in a release build (`kReleaseMode`).
  ///
  /// When `true`, development content-based fallback and legacy-unverified
  /// sender acceptance are forcefully disabled.
  final bool isReleaseBuild;

  /// Effective detection mode after enforcing release-build safety.
  BankFormatDetectionMode get effectiveMode =>
      isReleaseBuild ? BankFormatDetectionMode.strictProduction : mode;

  /// Effective legacy-unverified sender policy after enforcing release-build
  /// fail-closed protection.
  bool get effectiveAllowLegacyUnverifiedSenders =>
      !isReleaseBuild && allowLegacyUnverifiedSenders;

  static final List<_BankSignature> _signatures = [
    _BankSignature(
      format: SmsBankFormat.bankOfCeylon,
      contentPatterns: [
        RegExp(r'\bbank\s+of\s+ceylon\b', caseSensitive: false),
        RegExp(
          r'\bthank\s+you\s+for\s+banking\s+with\s+boc\b',
          caseSensitive: false,
        ),
        RegExp(
          r'\bboc\b(?=\s*(?::|-|\balert\b|\bonline\b))',
          caseSensitive: false,
        ),
      ],
    ),
    _BankSignature(
      format: SmsBankFormat.commercialBankOfCeylon,
      contentPatterns: [
        RegExp(
          r'\bcommercial\s+bank(?:\s+of\s+ceylon)?\b',
          caseSensitive: false,
        ),
        RegExp(r'\bcombank\s+digital\b', caseSensitive: false),
        RegExp(
          r'^(?:SMS\s+Alert\s+.*?\bDebit|\bCredit)\s+for\s+(?:Rs\.?|LKR)\s*[0-9,]+(?:\.[0-9]{2})?\s+to\s+\d{6,}\s+at\s+\d{2}:\d{2}\s+at\s+HEAD\s+OFFICE\b',
          caseSensitive: false,
        ),
        RegExp(
          r'\bDear\s+Cardholder,\s+Purchase\s+at\s+.+?\s+for\s+(?:LKR|USD|Rs\.?)\s*[0-9,]+(?:\.[0-9]{2})?\s+on\s+\d{1,2}/\d{1,2}/\d{2,4}\s+\d{1,2}:\d{2}\s*(?:AM|PM)\s+has\s+been\s+authori[sz]ed\s+on\s+your\s+debit\s+card\s+ending\s+#?[*•X0-9]{2,}',
          caseSensitive: false,
        ),
      ],
    ),
    _BankSignature(
      format: SmsBankFormat.hattonNationalBank,
      contentPatterns: [
        RegExp(r'\bhatton\s+national(?:\s+bank)?\b', caseSensitive: false),
        RegExp(r'\bHNB\s+SMS\s+ALERT\b', caseSensitive: false),
        RegExp(r'\bHot\s*Line\s*:\s*0112462462\b', caseSensitive: false),
        RegExp(
          r'\b(?:Debit|Credit)\s+account\s*:[^,]+,\s*Location\s*:[^,]+.*,\s*Av\.Bal\s*:[^,]+,\s*Date\s*:\s*\d{2}\.\d{2}\.\d{2}\s*,\s*Time\s*:\s*\d{2}:\d{2}\b',
          caseSensitive: false,
        ),
      ],
    ),
    _BankSignature(
      format: SmsBankFormat.peoplesBank,
      contentPatterns: [
        RegExp(r"\bpeople'?s\s+(?:bank|wave)\b", caseSensitive: false),
        RegExp(
          r'\bCall\s*Centre\s+1961\b|\bCall\s+1961\b',
          caseSensitive: false,
        ),
        RegExp(
          r'\bDear\s+Sir/Madam,\s+Your\s+A/C\s+[0-9A-Za-z*.-]+\s+has\s+been\s+(?:Credited|debited)\s+by\s+(?:Rs\.?|LKR)\s*[0-9,]+(?:\.[0-9]{2})?\s*\((?:CDM|ATM)\s+@\d{2}:\d{2}\s+\d{2}/\d{2}/\d{4}\s+at\s+.+?\)\.\[Av_Bal:',
          caseSensitive: false,
        ),
      ],
    ),
    _BankSignature(
      format: SmsBankFormat.sampathBank,
      contentPatterns: [
        RegExp(r'\bsampath\s+(?:bank|vishwa)\b', caseSensitive: false),
        RegExp(
          r'^LKR\b.*?\b(?:debited\s+from\s+AC\b.*?\bvia\s+ATM\s+at\b|credited\s+to\s+AC\b.*?\bfor\b).*?\b\d{2}/\d{2}/\d{4}\s+\d{2}:\d{2}:\d{2}\s+To\s+Inq\s+Call\s+0112303050\s+Get\s+protected\s*-\s*Do\s+not\s+Share\s+OTP$',
          caseSensitive: false,
        ),
      ],
    ),
    _BankSignature(
      format: SmsBankFormat.panAsiaBank,
      contentPatterns: [
        RegExp(
          r'\bpan\s+asia\s+bank(?:ing\s+corporation)?\b',
          caseSensitive: false,
        ),
        RegExp(r'(?:^|[\s\-])0114667222\b'),
        RegExp(
          r'\bYr\s+A/C\s+\*{2,}\d+\s+(?:Debited|Credited)\s+(?:Rs\.?|LKR)\s*[0-9,]+(?:\.[0-9]{2})?:\[[^\]]+\]\s+on\s+\d{2}-\d{2}\s+\d{2}:\d{2}:\d{2}\b',
          caseSensitive: false,
        ),
      ],
    ),
    _BankSignature(
      format: SmsBankFormat.seylanBank,
      contentPatterns: [
        RegExp(r'\bSEYLAN\s+SMS\s+ALERT\b', caseSensitive: false),
        RegExp(
          r'\bSeylan\s+(?:Online|Mobile)\s+Banking\b',
          caseSensitive: false,
        ),
        RegExp(r'\bSeylan\s+Bank\b', caseSensitive: false),
        RegExp(r'\+94112008888\b'),
      ],
    ),
  ];

  /// Detects the bank SMS format for a [MockSmsSample].
  BankFormatDetectionResult detectSample(MockSmsSample sample) {
    return detect(sender: sample.sender, message: sample.message);
  }

  /// Evaluates SMS body patterns alone to identify a possible bank format
  /// without establishing any sender trust.
  ///
  /// Returns [SmsBankFormat.unknown] if zero or multiple banks match.
  SmsBankFormat detectPossibleBankFormatByContent(String message) {
    final String normalizedBody = preprocessor.normalizeBody(message);
    if (normalizedBody.isEmpty) {
      return SmsBankFormat.unknown;
    }
    final List<_BankSignature> matches = _findContentMatches(normalizedBody);
    return matches.length == 1 ? matches.single.format : SmsBankFormat.unknown;
  }

  /// Returns `true` if [message] matches content signatures belonging to any
  /// bank other than [expectedBank].
  bool hasConflictingBodyForBank(SmsBankFormat expectedBank, String message) {
    final String normalizedBody = preprocessor.normalizeBody(message);
    if (normalizedBody.isEmpty || !expectedBank.isKnown) {
      return false;
    }
    final List<_BankSignature> matches = _findContentMatches(normalizedBody);
    return matches.any((_BankSignature sig) => sig.format != expectedBank);
  }

  /// Detects the bank SMS format from optional [sender], delivery
  /// [packageName]/[senderSource], and [message] text.
  ///
  /// Check 1 (sender identity) and Check 2 (content pattern) run
  /// independently: in [BankFormatDetectionMode.strictProduction] (the default
  /// and always enforced when [isReleaseBuild] is `true`), only senders verified
  /// in [senderRegistry] are trusted; message content alone never establishes
  /// sender trust even when [BankFormatDetectionResult.contentCandidateFormat]
  /// identifies a possible bank.
  BankFormatDetectionResult detect({
    String? sender,
    String? packageName,
    String? senderSource,
    required String message,
  }) {
    final PreprocessedSms preprocessed = preprocessor.preprocess(
      sender: sender,
      body: message,
    );
    if (preprocessed.isEmpty) {
      return const BankFormatDetectionResult.unknown();
    }

    // Independent Check 1: sender identity verification.
    final TrustedBankSenderMatchResult senderMatch = senderRegistry
        .resolveSender(
          preprocessed.rawSender,
          packageName: packageName,
          senderSource: senderSource,
        );

    // Independent Check 2: content-based candidate format identification.
    final List<_BankSignature> contentMatches = _findContentMatches(
      preprocessed.normalizedBody,
    );
    final SmsBankFormat contentCandidate = contentMatches.length == 1
        ? contentMatches.single.format
        : SmsBankFormat.unknown;

    if (senderMatch.hasConflict) {
      return BankFormatDetectionResult.conflict(
        contentCandidateFormat: contentCandidate,
      );
    }

    if (senderMatch.isMatched) {
      if (senderMatch.isLegacyUnverified &&
          !effectiveAllowLegacyUnverifiedSenders) {
        return BankFormatDetectionResult.unknown(
          contentCandidateFormat: contentCandidate,
        );
      }

      final bool hasConflictingBody = contentMatches.any(
        (_BankSignature sig) => sig.format != senderMatch.format,
      );
      if (hasConflictingBody) {
        // Conflicting sender and body signatures cannot be trusted automatically.
        return BankFormatDetectionResult.conflict(
          contentCandidateFormat: contentCandidate,
        );
      }

      final bool matchesOwnContent =
          contentMatches.length == 1 &&
          contentMatches.single.format == senderMatch.format;
      if (matchesOwnContent) {
        return BankFormatDetectionResult(
          format: senderMatch.format,
          matchSource: BankFormatMatchSource.senderAndContent,
          confidence: 1.0,
          matchedClues: List.unmodifiable([
            'sender:${senderMatch.normalizedSender}',
            'senderType:${senderMatch.identifierType?.name ?? 'alphanumeric'}',
            'verification:${senderMatch.verificationStatus.name}',
            'content:${senderMatch.format.bankName}',
          ]),
          contentCandidateFormat: contentCandidate,
        );
      }

      return BankFormatDetectionResult(
        format: senderMatch.format,
        matchSource: BankFormatMatchSource.senderOnly,
        confidence: 0.8,
        matchedClues: List.unmodifiable([
          'sender:${senderMatch.normalizedSender}',
          'senderType:${senderMatch.identifierType?.name ?? 'alphanumeric'}',
          'verification:${senderMatch.verificationStatus.name}',
        ]),
        contentCandidateFormat: contentCandidate,
      );
    }

    if (effectiveMode == BankFormatDetectionMode.strictProduction) {
      return BankFormatDetectionResult.unknown(
        contentCandidateFormat: contentCandidate,
      );
    }

    if (contentCandidate.isKnown) {
      return BankFormatDetectionResult(
        format: contentCandidate,
        matchSource: BankFormatMatchSource.contentOnly,
        confidence: 0.85,
        matchedClues: List.unmodifiable([
          'content:${contentCandidate.bankName}',
        ]),
        contentCandidateFormat: contentCandidate,
      );
    }

    return const BankFormatDetectionResult.unknown();
  }

  static List<_BankSignature> _findContentMatches(String message) {
    final List<_BankSignature> matches = <_BankSignature>[];
    for (final _BankSignature signature in _signatures) {
      final bool hitsPattern = signature.contentPatterns.any(
        (RegExp pattern) => pattern.hasMatch(message),
      );
      if (hitsPattern) {
        matches.add(signature);
      }
    }
    return matches;
  }
}
