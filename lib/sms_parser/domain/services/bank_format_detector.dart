import '../../data/mock_sms_samples.dart';
import '../models/sms_bank_format.dart';

class _BankSignature {
  const _BankSignature({
    required this.format,
    required this.senderAliases,
    required this.contentPatterns,
  });

  final SmsBankFormat format;
  final Set<String> senderAliases;
  final List<RegExp> contentPatterns;
}

/// Identifies which fictional bank format an SMS message belongs to using
/// sender IDs and explicit bank identifiers in the message body.
class BankFormatDetector {
  /// Creates a [BankFormatDetector].
  const BankFormatDetector();

  static final List<_BankSignature> _signatures = [
    _BankSignature(
      format: SmsBankFormat.lankaCrestBank,
      senderAliases: {'LANKACREST', 'LANKACRESTBANK'},
      contentPatterns: [
        RegExp(r'\blanka\s+crest\s+bank\b', caseSensitive: false),
      ],
    ),
    _BankSignature(
      format: SmsBankFormat.serendibTrust,
      senderAliases: {'SERENDIB', 'SERENDIBTRUST'},
      contentPatterns: [
        RegExp(r'\bserendib\s+trust(?:\s+bank)?\b', caseSensitive: false),
      ],
    ),
    _BankSignature(
      format: SmsBankFormat.ceylonHorizonBank,
      senderAliases: {'HORIZONBNK', 'CEYLONHORIZON', 'CEYLONHORIZONBANK'},
      contentPatterns: [
        RegExp(r'\bceylon\s+horizon\s+bank\b', caseSensitive: false),
      ],
    ),
    _BankSignature(
      format: SmsBankFormat.bankOfCeylon,
      senderAliases: {'BOC', 'BANKOFCEYLON', 'BOCLANKA', 'BOCSMS'},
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
      senderAliases: {},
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
          r'\bDear\s+Cardholder,\s+Purchase\s+at\s+.+?\s+for\s+(?:LKR|USD|Rs\.?)\s*[0-9,]+(?:\.[0-9]{2})?\s+on\s+\d{2}/\d{2}/\d{2}\s+\d{2}:\d{2}\s+(?:AM|PM)\s+has\s+been\s+authorised\s+on\s+your\s+debit\s+card\s+ending\s+#',
          caseSensitive: false,
        ),
      ],
    ),
    _BankSignature(
      format: SmsBankFormat.hattonNationalBank,
      senderAliases: {},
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
      senderAliases: {},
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
      senderAliases: {},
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
      senderAliases: {},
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
      senderAliases: {},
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

  /// Detects the bank SMS format from optional [sender] and [message] text.
  ///
  /// Returns an `unknown` result when [message] is empty/whitespace-only, when
  /// neither [sender] nor [message] provides clear bank evidence, or when
  /// sender and content point to conflicting banks.
  BankFormatDetectionResult detect({String? sender, required String message}) {
    final String normalizedMessage = message.trim();
    if (normalizedMessage.isEmpty) {
      return const BankFormatDetectionResult.unknown();
    }

    final String normalizedSender = _normalizeSender(sender);
    final _BankSignature? senderMatch = _matchBySender(normalizedSender);
    final _BankSignature? contentMatch = _matchByContent(normalizedMessage);

    if (senderMatch != null &&
        contentMatch != null &&
        senderMatch.format != contentMatch.format) {
      // Conflicting sender and body signatures cannot be trusted automatically.
      return const BankFormatDetectionResult.conflict();
    }

    if (senderMatch != null && contentMatch != null) {
      return BankFormatDetectionResult(
        format: senderMatch.format,
        matchSource: BankFormatMatchSource.senderAndContent,
        confidence: 1.0,
        matchedClues: List.unmodifiable([
          'sender:$normalizedSender',
          'content:${senderMatch.format.bankName}',
        ]),
      );
    }

    if (contentMatch != null) {
      return BankFormatDetectionResult(
        format: contentMatch.format,
        matchSource: BankFormatMatchSource.contentOnly,
        confidence: 0.85,
        matchedClues: List.unmodifiable([
          'content:${contentMatch.format.bankName}',
        ]),
      );
    }

    if (senderMatch != null) {
      return BankFormatDetectionResult(
        format: senderMatch.format,
        matchSource: BankFormatMatchSource.senderOnly,
        confidence: 0.8,
        matchedClues: List.unmodifiable(['sender:$normalizedSender']),
      );
    }

    return const BankFormatDetectionResult.unknown();
  }

  static String _normalizeSender(String? sender) {
    if (sender == null) {
      return '';
    }
    return sender.trim().toUpperCase().replaceAll(RegExp(r'[\s\-_]+'), '');
  }

  static _BankSignature? _matchBySender(String normalizedSender) {
    if (normalizedSender.isEmpty) {
      return null;
    }
    for (final _BankSignature signature in _signatures) {
      if (signature.senderAliases.contains(normalizedSender)) {
        return signature;
      }
    }
    return null;
  }

  static _BankSignature? _matchByContent(String message) {
    _BankSignature? matched;
    for (final _BankSignature signature in _signatures) {
      final bool hitsPattern = signature.contentPatterns.any(
        (RegExp pattern) => pattern.hasMatch(message),
      );
      if (hitsPattern) {
        if (matched != null) {
          // Ambiguous message referencing multiple supported banks.
          return null;
        }
        matched = signature;
      }
    }
    return matched;
  }
}
