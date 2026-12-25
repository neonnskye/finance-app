import '../models/sms_bank_format.dart';
import 'sms_fingerprint.dart';
import 'sms_preprocessor.dart';

/// Immutable output produced by [SmsTemplateFingerprintGenerator].
class TemplateFingerprintResult {
  /// Creates a [TemplateFingerprintResult].
  const TemplateFingerprintResult({
    required this.templateFingerprint,
    required this.structuralPreview,
    required this.templateGroupId,
    required this.bankFormat,
  });

  /// Stable SHA-256 fingerprint scoped to [bankFormat] and [structuralPreview].
  final String templateFingerprint;

  /// Redacted structural SMS skeleton free of raw amounts, account numbers,
  /// reference IDs, and timestamps.
  final String structuralPreview;

  /// Stable logical template family identifier across versions.
  final String templateGroupId;

  /// Bank format associated with this fingerprint.
  final SmsBankFormat bankFormat;
}

/// Generates stable, privacy-safe structural fingerprints and redacted
/// previews for recurring bank SMS formats.
class SmsTemplateFingerprintGenerator {
  /// Creates an [SmsTemplateFingerprintGenerator].
  const SmsTemplateFingerprintGenerator({
    this.preprocessor = const SmsPreprocessor(),
  });

  /// Preprocessor used to normalize whitespace and invisible characters cleanly.
  final SmsPreprocessor preprocessor;

  static const String _monetaryNumberBody =
      r'(?<![0-9,.])(?:[0-9]{1,3}(?:,[0-9]{3})+|[0-9]{1,2}(?:,[0-9]{2})+,[0-9]{3}|[0-9]+)(?:\.[0-9]{1,2})?(?![0-9,]|\.[0-9])';

  static final RegExp _balanceClausePattern = RegExp(
    r'\b((?:Avl\.?\s*Bal|Av\.?\s*Bal|Avail\.?\s*Bal|Available\s+(?:Bal(?:ance)?|funds)|Balance\s+available|A/C\s*Bal(?:ance)?|New\s+Bal(?:ance)?|Bal(?:ance)?)\s*[:\-]?\s*)(?:(LKR|USD|EUR|GBP|Rs\.?|\$)\s*)?'
    '$_monetaryNumberBody'
    r'(?:\s*(LKR|USD|EUR|GBP|Rs\.?))?',
    caseSensitive: false,
  );

  static final RegExp _referencePattern = RegExp(
    r'\b((?:(?:Ref(?:erence)?|Txn|Transaction|Trace|Receipt|Seq)(?:\s*(?:ID|Ref|No\.?|Number|#))?|(?:Auth|Approval)\s*Code|RRN)\s*[:#\-]?\s*)[A-Za-z0-9][A-Za-z0-9#/_-]{2,24}\b',
    caseSensitive: false,
  );

  static final RegExp _labeledAccountPattern = RegExp(
    r'\b((?:A\/C|Acct|Account|Debit\s+account|Credit\s+account|AC|Card(?:\s+ending)?)(?:\s+(?:No\.?|Number|#))?\s*[:#\-]?\s*)([*•X#0-9A-Za-z-]{3,24})',
    caseSensitive: false,
  );

  static final RegExp _maskedTokenPattern = RegExp(
    r'(?:(?<=\s)|^)[*•X#]{2,}[*•X0-9-]*\d{2,4}\b|\b\d{2,6}[*•X-]{2,}[*•X0-9-]*\d{2,4}\b',
  );

  static final RegExp _prefixCurrencyAmountPattern = RegExp(
    r'(?:\b(LKR|USD|EUR|GBP|Rs\.?)|(\$))\s*'
    '$_monetaryNumberBody',
    caseSensitive: false,
  );

  static final RegExp _suffixCurrencyAmountPattern = RegExp(
    '$_monetaryNumberBody'
    r'\s*(LKR|USD|EUR|GBP|Rs\.?)\b',
    caseSensitive: false,
  );

  static final RegExp _datePattern = RegExp(
    r'\b(?:\d{4}-\d{2}-\d{2}|\d{2}[./-]\d{2}[./-]\d{2,4}|\d{2}-\d{2})\b',
  );

  static final RegExp _timePattern = RegExp(
    r'\b\d{1,2}:\d{2}(?::\d{2})?(?:\s*(?:AM|PM))?\b',
    caseSensitive: false,
  );

  static final RegExp _standaloneDigitsPattern = RegExp(
    r'(?<![<A-Za-z0-9])\d{2,}(?![>A-Za-z0-9])',
  );

  /// Generates a structural [TemplateFingerprintResult] for [rawBody] under
  /// [bankFormat].
  ///
  /// Throws [ArgumentError] if [bankFormat] is [SmsBankFormat.unknown] or if
  /// the normalized body is empty.
  TemplateFingerprintResult generate({
    required SmsBankFormat bankFormat,
    required String rawBody,
    String? merchantOrDescriptionHint,
    String? groupSeed,
  }) {
    if (!bankFormat.isKnown) {
      throw ArgumentError.value(
        bankFormat,
        'bankFormat',
        'Template fingerprinting requires a known bank format.',
      );
    }

    final String normalized = preprocessor.normalizeBody(rawBody);
    if (normalized.isEmpty) {
      throw ArgumentError.value(
        rawBody,
        'rawBody',
        'SMS body must not be empty.',
      );
    }

    String working = normalized;

    // Preserve explicit description placeholder if caller supplies a known
    // merchant/location value so examples differing only by merchant group cleanly.
    final String trimmedDesc = merchantOrDescriptionHint?.trim() ?? '';
    if (trimmedDesc.length >= 2) {
      working = working.replaceAll(
        RegExp(RegExp.escape(trimmedDesc), caseSensitive: false),
        '<DESC>',
      );
    }

    // 1. Replace available balance clauses before transaction amounts.
    working = working.replaceAllMapped(_balanceClausePattern, (Match m) {
      final String label = m.group(1)!.trim();
      final bool hasCurrency = m.group(2) != null || m.group(3) != null;
      return hasCurrency ? '$label <BAL_CUR> <BALANCE>' : '$label <BALANCE>';
    });

    // 2. Replace transaction reference tokens before numbers/accounts.
    working = working.replaceAllMapped(_referencePattern, (Match m) {
      return '${m.group(1)!.trim()} <REF>';
    });

    // 3. Replace labeled account/card references & masked tokens.
    working = working.replaceAllMapped(_labeledAccountPattern, (Match m) {
      return '${m.group(1)!.trim()} <ACCOUNT>';
    });
    working = working.replaceAll(_maskedTokenPattern, '<ACCOUNT>');

    // 4. Replace prefixed and suffixed monetary amounts.
    working = working.replaceAll(
      _prefixCurrencyAmountPattern,
      '<CUR> <AMOUNT>',
    );
    working = working.replaceAll(
      _suffixCurrencyAmountPattern,
      '<AMOUNT> <CUR>',
    );

    // 5. Replace timestamps & dates while keeping punctuation boundaries.
    working = working.replaceAll(_timePattern, '<TIME>');
    working = working.replaceAll(_datePattern, '<DATE>');

    // 6. Collapse remaining numeric IDs so raw digits never leak into preview.
    working = working.replaceAll(_standaloneDigitsPattern, '<NUM>');

    // Canonical single-line structural skeleton.
    final String structuralPreview = working
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    final String fingerprint = SmsFingerprint.templateFingerprint(
      bankFormat: bankFormat.name,
      structuralPreview: structuralPreview,
    );

    final String effectiveGroupInput = groupSeed?.trim().isNotEmpty == true
        ? '${bankFormat.name}|${groupSeed!.trim()}'
        : '${bankFormat.name}|$structuralPreview';
    final String groupDigest = SmsFingerprint.sha256Hex(effectiveGroupInput);

    return TemplateFingerprintResult(
      templateFingerprint: fingerprint,
      structuralPreview: structuralPreview,
      templateGroupId: 'grp_${groupDigest.substring(0, 12)}',
      bankFormat: bankFormat,
    );
  }
}
