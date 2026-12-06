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
      return const BankFormatDetectionResult.unknown();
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
