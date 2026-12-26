/// Immutable result produced by [SmsPreprocessor] keeping the original raw SMS
/// untouched alongside normalized working representations.
class PreprocessedSms {
  /// Creates an immutable [PreprocessedSms].
  const PreprocessedSms({
    required this.rawBody,
    required this.normalizedBody,
    required this.normalizedSingleLine,
    required this.rawSender,
    required this.normalizedSender,
  });

  /// Original unedited SMS body.
  final String rawBody;

  /// Safe normalized multiline working text for deterministic parsing.
  final String normalizedBody;

  /// Normalized single-line representation with all whitespace collapsed.
  final String normalizedSingleLine;

  /// Original raw sender string, if supplied.
  final String? rawSender;

  /// Normalized uppercase sender token with separators and invisible characters
  /// removed.
  final String normalizedSender;

  /// Whether [normalizedBody] is empty after normalization.
  bool get isEmpty => normalizedBody.isEmpty;
}

/// Normalizes incoming SMS senders and bodies safely without mutating the
/// original raw SMS or distorting monetary amounts, dates, or reference tokens.
class SmsPreprocessor {
  /// Creates an [SmsPreprocessor].
  const SmsPreprocessor();

  // Invisible formatting characters safe to remove unconditionally (excluding
  // ZWJ `\u200D`, which is handled carefully so Indic conjuncts remain intact).
  static final RegExp _unconditionalInvisiblePattern = RegExp(
    '[\u200B\u200C\u200E\u200F\u202A-\u202E\u2060-\u2064\u2066-\u2069\uFEFF\u00AD]',
  );

  // Strip ZWJ when it is not immediately between Indic script characters
  // (Sinhala U+0D80..U+0DFF or Tamil U+0B80..U+0BFF).
  static final RegExp _nonIndicZwjPattern = RegExp(
    r'(?<![\u0D80-\u0DFF\u0B80-\u0BFF])\u200D|\u200D(?![\u0D80-\u0DFF\u0B80-\u0BFF])',
  );

  // Non-standard Unicode space characters normalized to ASCII space.
  static final RegExp _unicodeSpacePattern = RegExp(
    '[\u00A0\u1680\u2000-\u200A\u202F\u205F\u3000]',
  );

  static final RegExp _horizontalWhitespacePattern = RegExp(r'[ \t\f\v]+');
  static final RegExp _excessNewlinesPattern = RegExp(r'\n{3,}');
  static final RegExp _anyWhitespacePattern = RegExp(r'\s+');
  static final RegExp _senderSeparatorPattern = RegExp(r'[\s\-_]+');
  static final RegExp _numericSenderCandidatePattern = RegExp(
    r'^[+0-9\s\-_().]+$',
  );
  static final RegExp _numericSenderSeparatorPattern = RegExp(r'[\s\-_().]+');
  static final RegExp _canonicalNumericSenderPattern = RegExp(r'^\+?\d+$');
  static final RegExp _currencyAmountCandidatePattern = RegExp(
    r'(?:(?:\b(?:LKR|USD|EUR|GBP|Rs\.?)\s*|\$\s*)[0-9]{1,3}(?:,[0-9]{2,3})*(?:\.[0-9]{1,2})?|\b[0-9]{1,3}(?:,[0-9]{2,3})*(?:\.[0-9]{1,2})?\s*(?:LKR|USD|Rs\.?)\b)',
    caseSensitive: false,
  );
  static final RegExp _transactionSignalCandidatePattern = RegExp(
    r'\b(?:debited|debit|credited|credit(?!\s+card\s+offer)|purchased|purchase|withdrawn|withdrawal|spent|paid|transferred|transfer|deposited|deposit|payment|received|charged|balance|avl\.?\s*bal|a/c|acct|account|atm|cdm|ceft|lankapay)\b',
    caseSensitive: false,
  );
  static final RegExp _promoCandidatePattern = RegExp(
    r'\b(?:\d{1,3}\s*%\s*off|promo(?:tion(?:al)?)?|discount\s+code|coupon|unsubscribe|opt[\s-]?out|flash\s+sale|special\s+offer)\b',
    caseSensitive: false,
  );
  static final RegExp _strongTransactionVerbPattern = RegExp(
    r'\b(?:debited|credited|purchased|withdrawn|withdrawal|spent|paid|transferred|deposited|charged|avl\.?\s*bal|a/c\s+no\.?)\b',
    caseSensitive: false,
  );

  /// Returns `true` when [normalizedBody] carries strong transaction signals
  /// (currency + amount alongside transaction/account terminology) and is not
  /// a pure promo.
  static bool looksLikeTransactionCandidate(String normalizedBody) {
    final String trimmed = normalizedBody.trim();
    if (trimmed.isEmpty) {
      return false;
    }
    if (_promoCandidatePattern.hasMatch(trimmed) &&
        !_strongTransactionVerbPattern.hasMatch(trimmed)) {
      return false;
    }
    return _currencyAmountCandidatePattern.hasMatch(trimmed) &&
        _transactionSignalCandidatePattern.hasMatch(trimmed);
  }

  /// Preprocesses [body] and optional [sender] without altering raw inputs.
  PreprocessedSms preprocess({String? sender, required String body}) {
    final String normalized = normalizeBody(body);
    return PreprocessedSms(
      rawBody: body,
      normalizedBody: normalized,
      normalizedSingleLine: normalizeSingleLine(normalized),
      rawSender: sender,
      normalizedSender: normalizeSender(sender),
    );
  }

  /// Normalizes [rawBody] into safe multiline text while preserving amounts,
  /// dates, descriptions, and meaningful punctuation.
  String normalizeBody(String rawBody) {
    if (rawBody.isEmpty) {
      return '';
    }
    String working = rawBody
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .replaceAll(_unconditionalInvisiblePattern, '')
        .replaceAll(_nonIndicZwjPattern, '')
        .replaceAll(_unicodeSpacePattern, ' ');

    working = _normalizeFullwidthAscii(working);

    final List<String> lines = working.split('\n');
    final List<String> cleanedLines = <String>[];
    for (final String line in lines) {
      final String collapsed = line
          .replaceAll(_horizontalWhitespacePattern, ' ')
          .trim();
      cleanedLines.add(collapsed);
    }

    return cleanedLines
        .join('\n')
        .replaceAll(_excessNewlinesPattern, '\n\n')
        .trim();
  }

  /// Collapses all normalized whitespace (including newlines) into single
  /// ASCII spaces.
  String normalizeSingleLine(String body) {
    final String normalized = normalizeBody(body);
    if (normalized.isEmpty) {
      return '';
    }
    return normalized.replaceAll(_anyWhitespacePattern, ' ').trim();
  }

  /// Returns `true` when [sender] is a pure numeric sender ID (dedicated bank
  /// phone number or short code) containing only digits, an optional leading
  /// `+`, and harmless visual formatting separators (`spaces`, `-`, `_`, `(`,
  /// `)`, `.`).
  static bool isNumericSenderCandidate(String? sender) {
    return const SmsPreprocessor().normalizeNumericSender(sender).isNotEmpty;
  }

  /// Safely normalizes a numeric sender ID (dedicated bank phone number or
  /// short code) by removing invisible characters, fullwidth ASCII, and
  /// harmless formatting separators (`spaces`, `-`, `_`, `(`, `)`, `.`) while
  /// preserving an optional leading `+`.
  ///
  /// Returns `''` if [sender] contains letters, multiple/misplaced `+` signs,
  /// or no digits. Never performs partial matching or strips country prefixes.
  String normalizeNumericSender(String? sender) {
    if (sender == null || sender.isEmpty) {
      return '';
    }
    final String cleaned = _normalizeFullwidthAscii(
      sender
          .replaceAll(_unconditionalInvisiblePattern, '')
          .replaceAll(_nonIndicZwjPattern, '')
          .replaceAll(_unicodeSpacePattern, ' '),
    ).trim();
    if (cleaned.isEmpty || !_numericSenderCandidatePattern.hasMatch(cleaned)) {
      return '';
    }
    final String compact = cleaned.replaceAll(
      _numericSenderSeparatorPattern,
      '',
    );
    if (!_canonicalNumericSenderPattern.hasMatch(compact)) {
      return '';
    }
    return compact;
  }

  /// Normalizes [sender] consistently for trusted registry lookup.
  ///
  /// Supports both numeric sender IDs (preserving optional leading `+` and
  /// stripping harmless phone formatting characters) and alphanumeric sender
  /// IDs (uppercasing and stripping harmless separators).
  String normalizeSender(String? sender) {
    if (sender == null || sender.isEmpty) {
      return '';
    }
    final String numeric = normalizeNumericSender(sender);
    if (numeric.isNotEmpty) {
      return numeric;
    }
    final String cleaned = _normalizeFullwidthAscii(
      sender
          .replaceAll(_unconditionalInvisiblePattern, '')
          .replaceAll(_nonIndicZwjPattern, '')
          .replaceAll(_unicodeSpacePattern, ' '),
    );
    return cleaned.trim().toUpperCase().replaceAll(_senderSeparatorPattern, '');
  }

  static String _normalizeFullwidthAscii(String input) {
    final StringBuffer buffer = StringBuffer();
    for (int i = 0; i < input.length; i++) {
      final int codeUnit = input.codeUnitAt(i);
      if (codeUnit >= 0xFF01 && codeUnit <= 0xFF5E) {
        buffer.writeCharCode(codeUnit - 0xFEE0);
      } else {
        buffer.writeCharCode(codeUnit);
      }
    }
    return buffer.toString();
  }
}
