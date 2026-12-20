import '../models/parsed_sms_transaction.dart';
import '../models/sms_bank_format.dart';

/// Immutable validation outcome for a [ParsedSmsTransaction].
class SmsValidationResult {
  /// Creates an immutable [SmsValidationResult].
  SmsValidationResult({
    List<String> errors = const [],
    List<String> warnings = const [],
  }) : errors = List.unmodifiable(errors),
       warnings = List.unmodifiable(warnings);

  /// Validation errors that block proceeding until resolved.
  final List<String> errors;

  /// Non-blocking warnings to highlight during user review.
  final List<String> warnings;

  /// Whether the transaction passed all required validation rules.
  bool get isValid => errors.isEmpty;

  /// Whether any non-blocking warnings were raised.
  bool get hasWarnings => warnings.isNotEmpty;

  /// Whether the transaction may proceed to the user review stage.
  bool get canProceedToReview => isValid;
}

/// Validates a [ParsedSmsTransaction] without mutating or guessing missing
/// values.
class SmsTransactionValidator {
  /// Creates an [SmsTransactionValidator].
  ///
  /// Supply [clock] in tests for deterministic future-date checks.
  const SmsTransactionValidator({
    this.clock,
    this.lowConfidenceThreshold = 0.75,
    this.requireKnownBankName = true,
  });

  /// Optional clock provider used for future-date checks; defaults to
  /// `DateTime.now`.
  final DateTime Function()? clock;

  /// Confidence below this threshold raises a review warning.
  final double lowConfidenceThreshold;

  /// Whether [validate] restricts `bankName` to the predefined fictional banks.
  final bool requireKnownBankName;

  static const Set<String> _supportedCurrencies = {'LKR', 'USD'};

  static final Set<String> _recognizedBankNames = SmsBankFormat.values
      .where((SmsBankFormat format) => format.isKnown)
      .map((SmsBankFormat format) => format.bankName)
      .toSet();

  static const Set<String> _meaninglessDescriptions = {
    'unavailable',
    'merchant unavailable',
    'unknown',
    'n/a',
    'na',
    'none',
    'null',
  };

  static final RegExp _punctuationOnlyPattern = RegExp(r'^[^a-zA-Z0-9]+$');

  /// Validates [transaction] and returns an immutable [SmsValidationResult].
  ///
  /// When [allowUnrecognizedBank] is `true` (or [requireKnownBankName] is
  /// `false`), any non-empty bank, merchant, or sender name other than
  /// `'Unknown Bank'` is accepted.
  SmsValidationResult validate(
    ParsedSmsTransaction transaction, {
    bool? allowUnrecognizedBank,
  }) {
    final List<String> errors = [];
    final List<String> warnings = [];
    final bool enforceKnownBank =
        !(allowUnrecognizedBank ?? !requireKnownBankName);

    _validateRequiredFields(
      transaction,
      errors,
      enforceKnownBank: enforceKnownBank,
    );
    _validateTransactionType(transaction.transactionType, errors);
    _validateAmount(transaction.amount, errors);
    _validateDateTime(transaction.occurredAt, warnings);
    _validateAccountReference(transaction.accountReference, warnings);
    _validateConfidence(transaction.confidence, errors, warnings);

    return SmsValidationResult(errors: errors, warnings: warnings);
  }

  void _validateRequiredFields(
    ParsedSmsTransaction transaction,
    List<String> errors, {
    required bool enforceKnownBank,
  }) {
    if (transaction.id.trim().isEmpty) {
      errors.add('Transaction ID must not be empty.');
    }

    if (!_supportedCurrencies.contains(transaction.currency.trim())) {
      errors.add('Currency "${transaction.currency}" is not supported.');
    }

    final String bankName = transaction.bankName.trim();
    if (enforceKnownBank) {
      if (!_recognizedBankNames.contains(bankName)) {
        errors.add('Bank name "${transaction.bankName}" is not recognized.');
      }
    } else if (bankName.isEmpty || bankName.toLowerCase() == 'unknown bank') {
      errors.add('Bank or sender name must not be empty.');
    }

    if (_isMeaninglessDescription(transaction.description)) {
      errors.add('Transaction description must not be empty or meaningless.');
    }

    if (transaction.rawSms.trim().isEmpty) {
      errors.add('Original raw SMS text must not be empty.');
    }
  }

  void _validateTransactionType(SmsTransactionType type, List<String> errors) {
    if (type == SmsTransactionType.unknown) {
      errors.add(
        'Transaction type is unknown. Select whether this is a debit or credit.',
      );
    }
  }

  void _validateAmount(double amount, List<String> errors) {
    if (amount.isNaN || amount.isInfinite) {
      errors.add('Transaction amount must be a valid finite number.');
      return;
    }
    if (amount <= 0) {
      errors.add('Transaction amount must be greater than zero.');
    }
  }

  void _validateDateTime(DateTime? occurredAt, List<String> warnings) {
    if (occurredAt == null) {
      warnings.add(
        'Transaction date is missing. Please verify or enter it during review.',
      );
      return;
    }
    final DateTime now = (clock ?? DateTime.now)();
    if (occurredAt.isAfter(now)) {
      warnings.add(
        'Transaction date is in the future. Please double-check the date.',
      );
    }
  }

  void _validateAccountReference(
    String? accountReference,
    List<String> warnings,
  ) {
    if (accountReference == null || accountReference.trim().isEmpty) {
      warnings.add('Account or card reference was not found in the SMS.');
    }
  }

  void _validateConfidence(
    double confidence,
    List<String> errors,
    List<String> warnings,
  ) {
    if (confidence.isNaN || confidence < 0.0 || confidence > 1.0) {
      errors.add('Parser confidence must be between 0.0 and 1.0.');
      return;
    }
    if (confidence < lowConfidenceThreshold) {
      warnings.add(
        'Parser confidence is low. Please verify the extracted fields carefully.',
      );
    }
  }

  static bool _isMeaninglessDescription(String description) {
    final String trimmed = description.trim();
    if (trimmed.isEmpty) {
      return true;
    }
    if (_punctuationOnlyPattern.hasMatch(trimmed)) {
      return true;
    }
    return _meaninglessDescriptions.contains(trimmed.toLowerCase());
  }
}
