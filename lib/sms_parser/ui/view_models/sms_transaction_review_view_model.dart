import 'package:material_ui/material_ui.dart';

import '../../domain/models/parsed_sms_transaction.dart';
import '../../domain/services/sms_transaction_validator.dart';

/// State holder for reviewing, editing, revalidating, and confirming a
/// [ParsedSmsTransaction] inside the standalone SMS parser demo.
class SmsTransactionReviewViewModel extends ChangeNotifier {
  /// Creates an [SmsTransactionReviewViewModel] for [originalTransaction].
  SmsTransactionReviewViewModel({
    required this.originalTransaction,
    this.validator = const SmsTransactionValidator(),
    this.allowUnrecognizedBank = false,
  }) : _draftTransaction = originalTransaction,
       _amountInput = _formatInitialAmount(originalTransaction.amount),
       _validationResult = validator.validate(
         originalTransaction,
         allowUnrecognizedBank: allowUnrecognizedBank,
       );

  /// Unedited transaction produced by the parser; `rawSms` is always read-only.
  final ParsedSmsTransaction originalTransaction;

  /// Validator used to revalidate the draft after edits.
  final SmsTransactionValidator validator;

  /// Whether non-fictional bank, merchant, or sender names are accepted.
  final bool allowUnrecognizedBank;

  ParsedSmsTransaction _draftTransaction;
  String _amountInput;
  SmsValidationResult _validationResult;
  bool _isConfirmed = false;
  bool _isDisposed = false;

  /// Current editable transaction draft.
  ParsedSmsTransaction get draftTransaction => _draftTransaction;

  /// Current text value for the amount input field.
  String get amountInput => _amountInput;

  /// Latest validation result for [draftTransaction].
  SmsValidationResult get validationResult => _validationResult;

  /// Original raw SMS text (always immutable and read-only).
  String get rawSms => originalTransaction.rawSms;

  /// Whether [draftTransaction] currently has no validation errors.
  bool get canConfirm => _validationResult.isValid;

  /// Whether the user has confirmed the current valid draft.
  bool get isConfirmed => _isConfirmed;

  /// Whether any editable field differs from [originalTransaction].
  bool get hasChanges =>
      _draftTransaction.transactionType !=
          originalTransaction.transactionType ||
      _draftTransaction.amount != originalTransaction.amount ||
      _draftTransaction.currency != originalTransaction.currency ||
      _draftTransaction.bankName != originalTransaction.bankName ||
      _draftTransaction.accountReference !=
          originalTransaction.accountReference ||
      _draftTransaction.description != originalTransaction.description ||
      _draftTransaction.occurredAt != originalTransaction.occurredAt;

  /// Updates the transaction direction (`debit` or `credit`).
  void updateTransactionType(SmsTransactionType type) {
    if (_draftTransaction.transactionType == type) {
      return;
    }
    _applyDraft(_draftTransaction.copyWith(transactionType: type));
  }

  /// Updates the amount from user text input without silently falling back to
  /// a prior valid number when the text is invalid.
  void updateAmountInput(String input) {
    _amountInput = input;
    final String normalized = input.trim().replaceAll(',', '');
    final double? parsed = normalized.isEmpty
        ? null
        : double.tryParse(normalized);
    _applyDraft(_draftTransaction.copyWith(amount: parsed ?? double.nan));
  }

  /// Updates the transaction currency code (for example `'LKR'` or `'USD'`).
  void updateCurrency(String currency) {
    final String nextCurrency = currency.trim().toUpperCase();
    if (_draftTransaction.currency == nextCurrency) {
      return;
    }
    _applyDraft(_draftTransaction.copyWith(currency: nextCurrency));
  }

  /// Updates the bank name.
  void updateBankName(String bankName) {
    final String nextBank = bankName.trim();
    if (_draftTransaction.bankName == nextBank) {
      return;
    }
    _applyDraft(_draftTransaction.copyWith(bankName: nextBank));
  }

  /// Updates the optional account/card reference; blank input clears it to `null`.
  void updateAccountReference(String reference) {
    final String trimmed = reference.trim();
    final String? nextReference = trimmed.isEmpty ? null : trimmed;
    if (_draftTransaction.accountReference == nextReference) {
      return;
    }
    _applyDraft(
      _draftTransaction.copyWith(
        accountReference: nextReference,
        clearAccountReference: nextReference == null,
      ),
    );
  }

  /// Updates the transaction description / merchant.
  void updateDescription(String description) {
    final String nextDescription = description.trim();
    if (_draftTransaction.description == nextDescription) {
      return;
    }
    _applyDraft(_draftTransaction.copyWith(description: nextDescription));
  }

  /// Updates the transaction date and time, or clears it when `null`.
  void updateOccurredAt(DateTime? occurredAt) {
    if (_draftTransaction.occurredAt == occurredAt) {
      return;
    }
    _applyDraft(
      _draftTransaction.copyWith(
        occurredAt: occurredAt,
        clearOccurredAt: occurredAt == null,
      ),
    );
  }

  /// Explicitly re-runs validation on [draftTransaction].
  SmsValidationResult revalidate() {
    _validationResult = validator.validate(
      _draftTransaction,
      allowUnrecognizedBank: allowUnrecognizedBank,
    );
    if (!_validationResult.isValid) {
      _isConfirmed = false;
    }
    _notifyIfActive();
    return _validationResult;
  }

  /// Restores all editable fields back to [originalTransaction] without
  /// confirming.
  void resetEdits() {
    _draftTransaction = originalTransaction;
    _amountInput = _formatInitialAmount(originalTransaction.amount);
    _isConfirmed = false;
    _validationResult = validator.validate(
      _draftTransaction,
      allowUnrecognizedBank: allowUnrecognizedBank,
    );
    _notifyIfActive();
  }

  /// Validates and confirms [draftTransaction].
  ///
  /// Returns the confirmed [ParsedSmsTransaction] when valid, or `null` if
  /// validation errors remain.
  ParsedSmsTransaction? confirm() {
    final SmsValidationResult result = revalidate();
    if (!result.isValid) {
      return null;
    }
    _isConfirmed = true;
    _notifyIfActive();
    return _draftTransaction;
  }

  void _applyDraft(ParsedSmsTransaction nextDraft) {
    // Always preserve the original raw SMS verbatim.
    _draftTransaction = nextDraft.copyWith(rawSms: originalTransaction.rawSms);
    _isConfirmed = false;
    _validationResult = validator.validate(
      _draftTransaction,
      allowUnrecognizedBank: allowUnrecognizedBank,
    );
    _notifyIfActive();
  }

  static String _formatInitialAmount(double amount) {
    if (amount.isNaN || amount.isInfinite) {
      return '';
    }
    return amount.toStringAsFixed(2);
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
