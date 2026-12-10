import 'package:flutter_test/flutter_test.dart';

import 'package:finance_app/sms_parser/domain/models/parsed_sms_transaction.dart';
import 'package:finance_app/sms_parser/domain/services/sms_transaction_validator.dart';

ParsedSmsTransaction _buildTransaction({
  String id = 'sms_tx_001',
  SmsTransactionType transactionType = SmsTransactionType.debit,
  double amount = 4850.0,
  String currency = 'LKR',
  String bankName = 'Bank of Ceylon (BOC)',
  String? accountReference = 'XXXXXXXXXX906',
  String description = 'Online Transfer',
  DateTime? occurredAt,
  bool omitDate = false,
  String rawSms =
      'Online Transfer Debit Rs 2700.00 From A/C No XXXXXXXXXX906. '
      'Balance available Rs 5779.13 - Thank you for banking with BOC',
  double confidence = 1.0,
}) {
  return ParsedSmsTransaction(
    id: id,
    transactionType: transactionType,
    amount: amount,
    currency: currency,
    bankName: bankName,
    accountReference: accountReference,
    description: description,
    occurredAt: omitDate
        ? null
        : (occurredAt ?? DateTime(2026, 11, 18, 14, 22)),
    rawSms: rawSms,
    confidence: confidence,
  );
}

void main() {
  final DateTime fixedNow = DateTime(2026, 11, 20, 12, 0);
  final SmsTransactionValidator validator = SmsTransactionValidator(
    clock: () => fixedNow,
  );

  group('SmsTransactionValidator', () {
    test('accepts a valid debit transaction with no errors or warnings', () {
      final SmsValidationResult result = validator.validate(
        _buildTransaction(transactionType: SmsTransactionType.debit),
      );

      expect(result.isValid, isTrue);
      expect(result.canProceedToReview, isTrue);
      expect(result.errors, isEmpty);
      expect(result.warnings, isEmpty);
    });

    test('accepts a valid credit transaction with no errors or warnings', () {
      final SmsValidationResult result = validator.validate(
        _buildTransaction(
          transactionType: SmsTransactionType.credit,
          amount: 85000.0,
          bankName: 'Sampath Bank (SAMP)',
          accountReference: '8122',
          description: 'paari kandy',
        ),
      );

      expect(result.isValid, isTrue);
      expect(result.canProceedToReview, isTrue);
      expect(result.errors, isEmpty);
      expect(result.warnings, isEmpty);
    });

    test('rejects empty transaction ID', () {
      final SmsValidationResult result = validator.validate(
        _buildTransaction(id: '   '),
      );

      expect(result.isValid, isFalse);
      expect(result.canProceedToReview, isFalse);
      expect(result.errors, hasLength(1));
    });

    test('rejects zero and negative amounts', () {
      final SmsValidationResult zeroResult = validator.validate(
        _buildTransaction(amount: 0.0),
      );
      expect(zeroResult.isValid, isFalse);
      expect(zeroResult.canProceedToReview, isFalse);
      expect(zeroResult.errors, hasLength(1));

      final SmsValidationResult negativeResult = validator.validate(
        _buildTransaction(amount: -150.0),
      );
      expect(negativeResult.isValid, isFalse);
      expect(negativeResult.canProceedToReview, isFalse);
      expect(negativeResult.errors, hasLength(1));
    });

    test('rejects NaN and infinite amounts', () {
      final SmsValidationResult nanResult = validator.validate(
        _buildTransaction(amount: double.nan),
      );
      expect(nanResult.isValid, isFalse);
      expect(nanResult.canProceedToReview, isFalse);
      expect(nanResult.errors, hasLength(1));

      final SmsValidationResult infiniteResult = validator.validate(
        _buildTransaction(amount: double.infinity),
      );
      expect(infiniteResult.isValid, isFalse);
      expect(infiniteResult.canProceedToReview, isFalse);
      expect(infiniteResult.errors, hasLength(1));
    });

    test('rejects unsupported currency', () {
      final SmsValidationResult result = validator.validate(
        _buildTransaction(currency: 'EUR'),
      );

      expect(result.isValid, isFalse);
      expect(result.canProceedToReview, isFalse);
      expect(result.errors, hasLength(1));
    });

    test('rejects unrecognized bank name', () {
      final SmsValidationResult result = validator.validate(
        _buildTransaction(bankName: 'Unknown Bank'),
      );

      expect(result.isValid, isFalse);
      expect(result.canProceedToReview, isFalse);
      expect(result.errors, hasLength(1));
    });

    test('rejects empty or meaningless description', () {
      final SmsValidationResult emptyResult = validator.validate(
        _buildTransaction(description: '  '),
      );
      expect(emptyResult.isValid, isFalse);
      expect(emptyResult.canProceedToReview, isFalse);

      final SmsValidationResult placeholderResult = validator.validate(
        _buildTransaction(description: 'Merchant unavailable'),
      );
      expect(placeholderResult.isValid, isFalse);
      expect(placeholderResult.canProceedToReview, isFalse);
    });

    test('rejects unknown transaction type', () {
      final SmsValidationResult result = validator.validate(
        _buildTransaction(transactionType: SmsTransactionType.unknown),
      );

      expect(result.isValid, isFalse);
      expect(result.canProceedToReview, isFalse);
      expect(result.errors, hasLength(1));
    });

    test('rejects empty raw SMS', () {
      final SmsValidationResult result = validator.validate(
        _buildTransaction(rawSms: '   '),
      );

      expect(result.isValid, isFalse);
      expect(result.canProceedToReview, isFalse);
      expect(result.errors, hasLength(1));
    });

    test('produces warning (not error) for missing date', () {
      final SmsValidationResult result = validator.validate(
        _buildTransaction(omitDate: true),
      );

      expect(result.isValid, isTrue);
      expect(result.canProceedToReview, isTrue);
      expect(result.errors, isEmpty);
      expect(result.hasWarnings, isTrue);
      expect(result.warnings, hasLength(1));
    });

    test('produces warning (not error) for future transaction date', () {
      final SmsValidationResult result = validator.validate(
        _buildTransaction(occurredAt: DateTime(2026, 11, 21, 9, 0)),
      );

      expect(result.isValid, isTrue);
      expect(result.canProceedToReview, isTrue);
      expect(result.errors, isEmpty);
      expect(result.hasWarnings, isTrue);
      expect(result.warnings, hasLength(1));
    });

    test('produces warning (not error) for missing account reference', () {
      final SmsValidationResult result = validator.validate(
        _buildTransaction(accountReference: null),
      );

      expect(result.isValid, isTrue);
      expect(result.canProceedToReview, isTrue);
      expect(result.errors, isEmpty);
      expect(result.hasWarnings, isTrue);
      expect(result.warnings, hasLength(1));
    });

    test('produces warning (not error) for low confidence', () {
      final SmsValidationResult result = validator.validate(
        _buildTransaction(confidence: 0.55),
      );

      expect(result.isValid, isTrue);
      expect(result.canProceedToReview, isTrue);
      expect(result.errors, isEmpty);
      expect(result.hasWarnings, isTrue);
      expect(result.warnings, hasLength(1));
    });

    test('collects multiple errors in a single transaction', () {
      final SmsValidationResult result = validator.validate(
        _buildTransaction(
          id: '',
          transactionType: SmsTransactionType.unknown,
          amount: -10.0,
          currency: 'GBP',
          bankName: 'Other Bank',
          description: '---',
          rawSms: '',
        ),
      );

      expect(result.isValid, isFalse);
      expect(result.canProceedToReview, isFalse);
      expect(result.errors.length, 7);
    });

    test('allows proceeding when multiple warnings occur without errors', () {
      final SmsValidationResult result = validator.validate(
        _buildTransaction(
          omitDate: true,
          accountReference: null,
          confidence: 0.6,
        ),
      );

      expect(result.isValid, isTrue);
      expect(result.canProceedToReview, isTrue);
      expect(result.errors, isEmpty);
      expect(result.warnings.length, 3);
    });

    test('does not modify the original transaction during validation', () {
      final ParsedSmsTransaction original = _buildTransaction(
        amount: 1234.567,
        accountReference: null,
        omitDate: true,
        confidence: 0.6,
      );

      final SmsValidationResult result = validator.validate(original);

      expect(result.canProceedToReview, isTrue);
      expect(original.id, 'sms_tx_001');
      expect(original.transactionType, SmsTransactionType.debit);
      expect(original.amount, 1234.567);
      expect(original.currency, 'LKR');
      expect(original.bankName, 'Bank of Ceylon (BOC)');
      expect(original.accountReference, isNull);
      expect(original.description, 'Online Transfer');
      expect(original.occurredAt, isNull);
      expect(original.confidence, 0.6);
    });
  });
}
