import 'package:material_ui/material_ui.dart';

import '../../data/mock_sms_samples.dart';
import '../../domain/models/parsed_sms_transaction.dart';
import '../../domain/services/sms_transaction_parser.dart';
import '../../domain/services/sms_transaction_validator.dart';

/// Result of attempting to save a reviewed transaction to temporary demo
/// storage.
enum SmsAddTransactionStatus {
  added,
  duplicate,
  invalid;

  /// Whether the transaction was added to temporary storage.
  bool get isAdded => this == SmsAddTransactionStatus.added;
}

/// Per-currency aggregate totals for confirmed transactions in demo memory.
class SmsCurrencySummary {
  /// Creates an immutable [SmsCurrencySummary].
  const SmsCurrencySummary({
    required this.currency,
    required this.transactionCount,
    required this.totalDebit,
    required this.totalCredit,
  });

  /// Currency code (for example, `'LKR'` or `'USD'`).
  final String currency;

  /// Number of confirmed transactions in [currency].
  final int transactionCount;

  /// Sum of debit amounts in [currency].
  final double totalDebit;

  /// Sum of credit amounts in [currency].
  final double totalCredit;
}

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
  ParsedSmsTransaction? _lastConfirmedTransaction;
  final List<ParsedSmsTransaction> _confirmedTransactions = [];
  int _parseSequence = 0;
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

  /// Most recently confirmed transaction for the active parse step, or `null`.
  ParsedSmsTransaction? get confirmedTransaction => _lastConfirmedTransaction;

  /// Whether the active parse step has a confirmed transaction.
  bool get hasConfirmedTransaction => _lastConfirmedTransaction != null;

  /// All transactions saved in temporary in-memory storage (newest first).
  List<ParsedSmsTransaction> get confirmedTransactions =>
      List.unmodifiable(_confirmedTransactions);

  /// Total number of confirmed transactions in temporary storage.
  int get confirmedCount => _confirmedTransactions.length;

  /// Whether temporary storage contains at least one confirmed transaction.
  bool get hasConfirmedTransactions => _confirmedTransactions.isNotEmpty;

  /// Debit and credit totals grouped by currency so distinct currencies are
  /// never combined.
  List<SmsCurrencySummary> get currencySummaries {
    if (_confirmedTransactions.isEmpty) {
      return const [];
    }

    final Map<String, ({int count, double debit, double credit})> totals = {};
    for (final ParsedSmsTransaction tx in _confirmedTransactions) {
      final ({int count, double debit, double credit}) current =
          totals[tx.currency] ?? (count: 0, debit: 0.0, credit: 0.0);
      final double addedDebit = tx.transactionType == SmsTransactionType.debit
          ? tx.amount
          : 0.0;
      final double addedCredit = tx.transactionType == SmsTransactionType.credit
          ? tx.amount
          : 0.0;
      totals[tx.currency] = (
        count: current.count + 1,
        debit: current.debit + addedDebit,
        credit: current.credit + addedCredit,
      );
    }

    final List<String> currencies = totals.keys.toList()..sort();
    return currencies
        .map((String currency) {
          final ({int count, double debit, double credit}) entry =
              totals[currency]!;
          return SmsCurrencySummary(
            currency: currency,
            transactionCount: entry.count,
            totalDebit: entry.debit,
            totalCredit: entry.credit,
          );
        })
        .toList(growable: false);
  }

  /// Selects a mock [sample] and clears any previous active parse/validation
  /// output while keeping temporary confirmed history intact.
  void selectSample(MockSmsSample sample) {
    if (_selectedSample.id == sample.id && !hasAttemptedParse) {
      return;
    }
    _selectedSample = sample;
    _parseResult = null;
    _validationResult = null;
    _lastConfirmedTransaction = null;
    _notifyIfActive();
  }

  /// Parses [selectedSample] and validates the extracted transaction if
  /// parsing succeeded.
  ///
  /// Assigns a deterministic per-parse session ID suffix so separate parse
  /// attempts of identical SMS messages can be confirmed independently while
  /// repeated confirmation of the same parsed/reviewed transaction is still
  /// blocked as a duplicate.
  void parseSelectedSample() {
    final SmsParseResult result = parser.parseSample(_selectedSample);
    _lastConfirmedTransaction = null;
    if (result.isSuccess && result.transaction != null) {
      _parseSequence += 1;
      final ParsedSmsTransaction sessionTransaction = result.transaction!
          .copyWith(id: '${result.transaction!.id}_$_parseSequence');
      _parseResult = SmsParseResult.success(
        detection: result.detection,
        transaction: sessionTransaction,
      );
      _validationResult = validator.validate(sessionTransaction);
    } else {
      _parseResult = result;
      _validationResult = null;
    }
    _notifyIfActive();
  }

  /// Validates and saves a reviewed [transaction] into the demo's temporary
  /// in-memory storage, preventing duplicates and rejecting invalid entries.
  SmsAddTransactionStatus confirmReviewedTransaction(
    ParsedSmsTransaction transaction,
  ) {
    final SmsValidationResult validation = validator.validate(transaction);
    if (!validation.isValid) {
      _validationResult = validation;
      _notifyIfActive();
      return SmsAddTransactionStatus.invalid;
    }

    if (_isDuplicate(transaction)) {
      _validationResult = validation;
      _notifyIfActive();
      return SmsAddTransactionStatus.duplicate;
    }

    _validationResult = validation;
    _lastConfirmedTransaction = transaction;
    _confirmedTransactions.insert(0, transaction);
    _notifyIfActive();
    return SmsAddTransactionStatus.added;
  }

  /// Removes a single confirmed transaction with [id] from temporary storage.
  void removeConfirmedTransaction(String id) {
    final int previousLength = _confirmedTransactions.length;
    _confirmedTransactions.removeWhere(
      (ParsedSmsTransaction tx) => tx.id == id,
    );
    if (_confirmedTransactions.length == previousLength) {
      return;
    }
    if (_lastConfirmedTransaction?.id == id) {
      _lastConfirmedTransaction = null;
    }
    _notifyIfActive();
  }

  /// Removes all confirmed transactions from temporary storage.
  void clearConfirmedTransactions() {
    if (_confirmedTransactions.isEmpty && _lastConfirmedTransaction == null) {
      return;
    }
    _confirmedTransactions.clear();
    _lastConfirmedTransaction = null;
    _notifyIfActive();
  }

  /// Clears the current active parse result and validation feedback, returning
  /// to sample selection while preserving temporary confirmed history.
  void reset() {
    if (_parseResult == null &&
        _validationResult == null &&
        _lastConfirmedTransaction == null) {
      return;
    }
    _parseResult = null;
    _validationResult = null;
    _lastConfirmedTransaction = null;
    _notifyIfActive();
  }

  bool _isDuplicate(ParsedSmsTransaction candidate) {
    final String candidateId = candidate.id.trim();
    return _confirmedTransactions.any(
      (ParsedSmsTransaction existing) => existing.id.trim() == candidateId,
    );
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
