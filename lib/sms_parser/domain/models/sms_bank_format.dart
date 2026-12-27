/// Supported bank SMS formats recognized by the parser.
enum SmsBankFormat {
  bankOfCeylon(bankName: 'Bank of Ceylon (BOC)'),
  commercialBankOfCeylon(bankName: 'Commercial Bank of Ceylon (COMB)'),
  hattonNationalBank(bankName: 'Hatton National Bank (HNB)'),
  peoplesBank(bankName: "People's Bank (PB)"),
  sampathBank(bankName: 'Sampath Bank (SAMP)'),
  panAsiaBank(bankName: 'Pan Asia Banking Corporation (PABC)'),
  seylanBank(bankName: 'Seylan Bank'),
  unknown(bankName: 'Unknown Bank');

  const SmsBankFormat({required this.bankName});

  /// Display name of the identified bank, or `'Unknown Bank'`.
  final String bankName;

  /// Whether this format represents a recognized bank.
  bool get isKnown => this != SmsBankFormat.unknown;
}

/// Source of evidence used to identify a bank SMS format.
enum BankFormatMatchSource { senderAndContent, senderOnly, contentOnly, none }

/// Immutable result produced by bank SMS format detection.
class BankFormatDetectionResult {
  /// Creates an immutable [BankFormatDetectionResult].
  const BankFormatDetectionResult({
    required this.format,
    required this.matchSource,
    required this.confidence,
    this.matchedClues = const [],
    this.hasConflict = false,
    this.contentCandidateFormat = SmsBankFormat.unknown,
  }) : assert(
         confidence >= 0.0 && confidence <= 1.0,
         'confidence must be between 0.0 and 1.0',
       );

  /// Convenience result when no supported bank format could be verified.
  const BankFormatDetectionResult.unknown({
    this.contentCandidateFormat = SmsBankFormat.unknown,
    this.matchedClues = const [],
  }) : format = SmsBankFormat.unknown,
       matchSource = BankFormatMatchSource.none,
       confidence = 0.0,
       hasConflict = false;

  /// Result when sender and message body identify conflicting banks.
  const BankFormatDetectionResult.conflict({
    this.contentCandidateFormat = SmsBankFormat.unknown,
    this.matchedClues = const [],
  }) : format = SmsBankFormat.unknown,
       matchSource = BankFormatMatchSource.none,
       confidence = 0.0,
       hasConflict = true;

  /// Identified bank format, or [SmsBankFormat.unknown].
  final SmsBankFormat format;

  /// Which clues (sender, content, both, or neither) determined [format].
  final BankFormatMatchSource matchSource;

  /// Detection confidence in the range `0.0` to `1.0`.
  final double confidence;

  /// Diagnostic labels describing the clues that matched (for example,
  /// `'sender:BOC'`).
  final List<String> matchedClues;

  /// Whether sender and message body matched different banks.
  final bool hasConflict;

  /// Independent content-only candidate bank format inferred from message
  /// patterns alone. Never grants sender trust or enables parsing in strict
  /// production mode when [format] is [SmsBankFormat.unknown].
  final SmsBankFormat contentCandidateFormat;

  /// Display name of the detected bank.
  String get bankName => format.bankName;

  /// Whether a supported bank format was identified.
  bool get isRecognized => format.isKnown;
}
