import 'package:material_ui/material_ui.dart';

import '../../data/mock_sms_samples.dart';
import '../../domain/models/parsed_sms_transaction.dart';
import '../../domain/services/sms_transaction_parser.dart';
import '../../domain/services/sms_transaction_validator.dart';

/// State holder for the standalone [SmsParserDemoScreen].
class SmsParserDemoViewModel extends ChangeNotifier {
  /// Creates an [SmsParserDemoViewModel].
  SmsParserDemoViewModel({
    List<MockSmsSample> samples = MockSmsSamples.all,
    this.parser = const SmsTransactionParser(),
    this.validator = const SmsTransactionValidator(),
  }) : assert(samples.isNotEmpty, 'samples must not be empty'),
       samples = List.unmodifiable(samples),
       _selectedSample = samples.first;

  /// Predefined fictional SMS samples available for testing in the demo.
  final List<MockSmsSample> samples;

  /// Parser service used to extract transaction details from the selected SMS.
  final SmsTransactionParser parser;

  /// Validator service used to check extracted transactions.
  final SmsTransactionValidator validator;

  MockSmsSample _selectedSample;
  SmsParseResult? _parseResult;
  SmsValidationResult? _validationResult;
  ParsedSmsTransaction? _confirmedTransaction;
  bool _isDisposed = false;

  /// Currently selected mock SMS sample.
  MockSmsSample get selectedSample => _selectedSample;

  /// Latest parse result, or `null` when no parse has been run yet/since reset.
  SmsParseResult? get parseResult => _parseResult;

  /// Latest validation result when parsing succeeded; otherwise `null`.
  SmsValidationResult? get validationResult => _validationResult;

  /// Whether the user has run parsing on the current sample.
  bool get hasAttemptedParse => _parseResult != null;

  /// Extracted transaction when parsing succeeded; otherwise `null`.
  ParsedSmsTransaction? get parsedTransaction => _parseResult?.transaction;

  /// Error message when parsing failed; otherwise `null`.
  String? get parseErrorMessage =>
      _parseResult?.isFailure == true ? _parseResult?.errorMessage : null;

  /// Whether parsing succeeded and validation allows proceeding to review.
  bool get canProceedToReview =>
      (_parseResult?.isSuccess ?? false) &&
      (_validationResult?.canProceedToReview ?? false);

  /// Transaction confirmed in memory during the current demo session.
  ParsedSmsTransaction? get confirmedTransaction => _confirmedTransaction;

  /// Whether a transaction has been confirmed in memory for the current sample.
  bool get hasConfirmedTransaction => _confirmedTransaction != null;

  /// Selects a mock [sample] and clears any previous parse/validation output.
  void selectSample(MockSmsSample sample) {
    if (_selectedSample.id == sample.id && !hasAttemptedParse) {
      return;
    }
    _selectedSample = sample;
    _parseResult = null;
    _validationResult = null;
    _confirmedTransaction = null;
    _notifyIfActive();
  }

  /// Parses [selectedSample] and validates the extracted transaction if
  /// parsing succeeded.
  void parseSelectedSample() {
    final SmsParseResult result = parser.parseSample(_selectedSample);
    _parseResult = result;
    _confirmedTransaction = null;
    if (result.isSuccess && result.transaction != null) {
      _validationResult = validator.validate(result.transaction!);
    } else {
      _validationResult = null;
    }
    _notifyIfActive();
  }

  /// Stores a reviewed [transaction] in the demo's in-memory UI state if it
  /// passes validation.
  bool confirmReviewedTransaction(ParsedSmsTransaction transaction) {
    final SmsValidationResult validation = validator.validate(transaction);
    if (!validation.isValid) {
      _validationResult = validation;
      _notifyIfActive();
      return false;
    }
    _validationResult = validation;
    _confirmedTransaction = transaction;
    _notifyIfActive();
    return true;
  }

  /// Clears the current parse result and validation feedback, returning to
  /// sample selection.
  void reset() {
    if (_parseResult == null &&
        _validationResult == null &&
        _confirmedTransaction == null) {
      return;
    }
    _parseResult = null;
    _validationResult = null;
    _confirmedTransaction = null;
    _notifyIfActive();
  }

  void _notifyIfActive() {
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }
}
