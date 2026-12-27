import 'package:flutter_test/flutter_test.dart';

import 'package:finance_app/sms_parser/domain/models/parsed_sms_transaction.dart';
import 'package:finance_app/sms_parser/domain/services/sms_notification_source.dart';
import 'package:finance_app/sms_parser/domain/services/sms_transaction_validator.dart';
import 'package:finance_app/sms_parser/ui/view_models/sms_parser_demo_view_model.dart';
import 'package:finance_app/sms_parser/ui/view_models/sms_transaction_review_view_model.dart';

ParsedSmsTransaction _sampleParsedTransaction({
  SmsTransactionType transactionType = SmsTransactionType.debit,
  double amount = 4850.0,
  String currency = 'LKR',
  String bankName = 'Bank of Ceylon (BOC)',
  String? accountReference = 'XXXXXXXXXX906',
  String description = 'Online Transfer',
  DateTime? occurredAt,
  bool omitDate = false,
  double confidence = 1.0,
}) {
  return ParsedSmsTransaction(
    id: 'sms_tx_review_1',
    transactionType: transactionType,
    amount: amount,
    currency: currency,
    bankName: bankName,
    accountReference: accountReference,
    description: description,
    occurredAt: omitDate
        ? null
        : (occurredAt ?? DateTime(2026, 11, 18, 14, 22)),
    rawSms:
        'Online Transfer Debit Rs 4850.00 From A/C No XXXXXXXXXX906. '
        'Balance available Rs 52150.00 - Thank you for banking with BOC',
    confidence: confidence,
  );
}

void main() {
  final DateTime fixedNow = DateTime(2026, 11, 25, 12, 0);
  final SmsTransactionValidator validator = SmsTransactionValidator(
    clock: () => fixedNow,
  );

  group('SmsTransactionReviewViewModel', () {
    test(
      'opens review flow with parsed transaction and validates initially',
      () {
        final ParsedSmsTransaction original = _sampleParsedTransaction();
        final SmsTransactionReviewViewModel viewModel =
            SmsTransactionReviewViewModel(
              originalTransaction: original,
              validator: validator,
            );
        addTearDown(viewModel.dispose);

        expect(viewModel.draftTransaction.id, original.id);
        expect(viewModel.amountInput, '4850.00');
        expect(viewModel.rawSms, original.rawSms);
        expect(viewModel.validationResult.isValid, isTrue);
        expect(viewModel.canConfirm, isTrue);
        expect(viewModel.isConfirmed, isFalse);
        expect(viewModel.hasChanges, isFalse);
      },
    );

    test('edits individual fields while keeping raw SMS unchanged', () {
      final ParsedSmsTransaction original = _sampleParsedTransaction();
      final SmsTransactionReviewViewModel viewModel =
          SmsTransactionReviewViewModel(
            originalTransaction: original,
            validator: validator,
          );
      addTearDown(viewModel.dispose);

      final DateTime editedDate = DateTime(2026, 11, 19, 9, 30);

      viewModel.updateTransactionType(SmsTransactionType.credit);
      viewModel.updateAmountInput('1250.50');
      viewModel.updateCurrency('usd');
      viewModel.updateBankName('Sampath Bank (SAMP)');
      viewModel.updateAccountReference('8122');
      viewModel.updateDescription('Freelance Refund');
      viewModel.updateOccurredAt(editedDate);

      final ParsedSmsTransaction draft = viewModel.draftTransaction;
      expect(draft.transactionType, SmsTransactionType.credit);
      expect(draft.amount, 1250.50);
      expect(draft.currency, 'USD');
      expect(draft.bankName, 'Sampath Bank (SAMP)');
      expect(draft.accountReference, '8122');
      expect(draft.description, 'Freelance Refund');
      expect(draft.occurredAt, editedDate);
      expect(draft.rawSms, original.rawSms);
      expect(viewModel.rawSms, original.rawSms);
      expect(viewModel.hasChanges, isTrue);
    });

    test('revalidates after editing and does not accept invalid amount', () {
      final SmsTransactionReviewViewModel viewModel =
          SmsTransactionReviewViewModel(
            originalTransaction: _sampleParsedTransaction(),
            validator: validator,
          );
      addTearDown(viewModel.dispose);

      viewModel.updateAmountInput('not-a-number');
      expect(viewModel.validationResult.isValid, isFalse);
      expect(viewModel.canConfirm, isFalse);

      viewModel.updateAmountInput('995.00');
      final SmsValidationResult revalidated = viewModel.revalidate();
      expect(revalidated.isValid, isTrue);
      expect(viewModel.draftTransaction.amount, 995.0);
      expect(viewModel.canConfirm, isTrue);
    });

    test('validation errors prevent confirmation until fixed', () {
      final SmsTransactionReviewViewModel viewModel =
          SmsTransactionReviewViewModel(
            originalTransaction: _sampleParsedTransaction(),
            validator: validator,
          );
      addTearDown(viewModel.dispose);

      viewModel.updateDescription('   ');
      viewModel.updateCurrency('EUR');

      expect(viewModel.validationResult.isValid, isFalse);
      expect(viewModel.validationResult.errors.length, 2);
      expect(viewModel.canConfirm, isFalse);
      expect(viewModel.confirm(), isNull);
      expect(viewModel.isConfirmed, isFalse);

      viewModel.updateDescription('Corrected Merchant');
      viewModel.updateCurrency('LKR');

      expect(viewModel.canConfirm, isTrue);
      final ParsedSmsTransaction? confirmed = viewModel.confirm();
      expect(confirmed, isNotNull);
      expect(viewModel.isConfirmed, isTrue);
    });

    test('warnings allow confirmation without blocking', () {
      final SmsTransactionReviewViewModel viewModel =
          SmsTransactionReviewViewModel(
            originalTransaction: _sampleParsedTransaction(
              accountReference: null,
              omitDate: true,
              confidence: 0.6,
            ),
            validator: validator,
          );
      addTearDown(viewModel.dispose);

      expect(viewModel.validationResult.isValid, isTrue);
      expect(viewModel.validationResult.hasWarnings, isTrue);
      expect(viewModel.canConfirm, isTrue);

      final ParsedSmsTransaction? confirmed = viewModel.confirm();
      expect(confirmed, isNotNull);
      expect(viewModel.isConfirmed, isTrue);
    });

    test('confirm succeeds and preserves raw SMS unchanged', () {
      final ParsedSmsTransaction original = _sampleParsedTransaction();
      final SmsTransactionReviewViewModel viewModel =
          SmsTransactionReviewViewModel(
            originalTransaction: original,
            validator: validator,
          );
      addTearDown(viewModel.dispose);

      viewModel.updateDescription('Green Valley Supermarket');
      final ParsedSmsTransaction? confirmed = viewModel.confirm();

      expect(confirmed, isNotNull);
      expect(confirmed!.description, 'Green Valley Supermarket');
      expect(confirmed.rawSms, original.rawSms);
      expect(viewModel.isConfirmed, isTrue);
    });

    test('resetEdits restores original values and cancellation leaves demo unconfirmed', () {
      final ParsedSmsTransaction original = _sampleParsedTransaction();
      final SmsTransactionReviewViewModel reviewViewModel =
          SmsTransactionReviewViewModel(
            originalTransaction: original,
            validator: validator,
          );
      addTearDown(reviewViewModel.dispose);

      reviewViewModel.updateAmountInput('100.00');
      reviewViewModel.updateDescription('Temporary Edit');
      expect(reviewViewModel.hasChanges, isTrue);

      reviewViewModel.resetEdits();

      expect(reviewViewModel.hasChanges, isFalse);
      expect(reviewViewModel.draftTransaction.amount, original.amount);
      expect(
        reviewViewModel.draftTransaction.description,
        original.description,
      );
      expect(reviewViewModel.amountInput, '4850.00');
      expect(reviewViewModel.isConfirmed, isFalse);

      final FakeSmsNotificationSource notificationSource =
          FakeSmsNotificationSource();
      addTearDown(notificationSource.dispose);
      final SmsParserDemoViewModel demoViewModel = SmsParserDemoViewModel(
        validator: validator,
        notificationSource: notificationSource,
      );
      addTearDown(demoViewModel.dispose);
      demoViewModel.parseSelectedSample();
      expect(demoViewModel.confirmedTransaction, isNull);
      expect(demoViewModel.hasConfirmedTransaction, isFalse);
    });
  });
}
