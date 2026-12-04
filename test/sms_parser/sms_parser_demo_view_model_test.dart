import 'package:flutter_test/flutter_test.dart';

import 'package:finance_app/sms_parser/data/mock_sms_samples.dart';
import 'package:finance_app/sms_parser/domain/models/parsed_sms_transaction.dart';
import 'package:finance_app/sms_parser/domain/models/sms_bank_format.dart';
import 'package:finance_app/sms_parser/domain/services/sms_transaction_parser.dart';
import 'package:finance_app/sms_parser/domain/services/sms_transaction_validator.dart';
import 'package:finance_app/sms_parser/ui/view_models/sms_parser_demo_view_model.dart';

MockSmsSample _sampleById(String id) {
  return MockSmsSamples.all.firstWhere(
    (MockSmsSample sample) => sample.id == id,
  );
}

class _ErrorProducingParser extends SmsTransactionParser {
  const _ErrorProducingParser();

  @override
  SmsParseResult parseSample(MockSmsSample sample) {
    return SmsParseResult.success(
      detection: const BankFormatDetectionResult(
        format: SmsBankFormat.lankaCrestBank,
        matchSource: BankFormatMatchSource.senderAndContent,
        confidence: 1.0,
      ),
      transaction: ParsedSmsTransaction(
        id: 'tx_invalid',
        transactionType: SmsTransactionType.unknown,
        amount: 0.0,
        currency: 'LKR',
        bankName: 'Lanka Crest Bank',
        description: '',
        rawSms: sample.message,
        confidence: 0.5,
      ),
    );
  }
}

void main() {
  final DateTime fixedNow = DateTime(2026, 11, 25, 12, 0);

  SmsParserDemoViewModel createViewModel({SmsTransactionParser? parser}) {
    return SmsParserDemoViewModel(
      parser: parser ?? const SmsTransactionParser(),
      validator: SmsTransactionValidator(clock: () => fixedNow),
    );
  }

  group('SmsParserDemoViewModel', () {
    test(
      'starts with initial sample selected and no parse or validation state',
      () {
        final SmsParserDemoViewModel viewModel = createViewModel();
        addTearDown(viewModel.dispose);

        expect(viewModel.samples, isNotEmpty);
        expect(viewModel.selectedSample.id, MockSmsSamples.all.first.id);
        expect(viewModel.hasAttemptedParse, isFalse);
        expect(viewModel.parseResult, isNull);
        expect(viewModel.parsedTransaction, isNull);
        expect(viewModel.validationResult, isNull);
        expect(viewModel.parseErrorMessage, isNull);
        expect(viewModel.canProceedToReview, isFalse);
      },
    );

    test('selecting a sample updates selection and clears prior results', () {
      final SmsParserDemoViewModel viewModel = createViewModel();
      addTearDown(viewModel.dispose);

      viewModel.parseSelectedSample();
      expect(viewModel.hasAttemptedParse, isTrue);

      final MockSmsSample creditSample = _sampleById('sms_credit_lkr');
      viewModel.selectSample(creditSample);

      expect(viewModel.selectedSample.id, 'sms_credit_lkr');
      expect(viewModel.hasAttemptedParse, isFalse);
      expect(viewModel.parseResult, isNull);
      expect(viewModel.validationResult, isNull);
    });

    test('parses and validates a valid SMS sample', () {
      final SmsParserDemoViewModel viewModel = createViewModel();
      addTearDown(viewModel.dispose);

      viewModel.selectSample(_sampleById('sms_debit_lkr'));
      viewModel.parseSelectedSample();

      expect(viewModel.hasAttemptedParse, isTrue);
      expect(viewModel.parseResult?.isSuccess, isTrue);
      expect(viewModel.parsedTransaction?.bankName, 'Lanka Crest Bank');
      expect(viewModel.parsedTransaction?.amount, 4850.0);
      expect(viewModel.validationResult?.isValid, isTrue);
      expect(viewModel.validationResult?.errors, isEmpty);
      expect(viewModel.validationResult?.warnings, isEmpty);
      expect(viewModel.canProceedToReview, isTrue);
    });

    test('handles malformed SMS with failure message and no transaction', () {
      final SmsParserDemoViewModel viewModel = createViewModel();
      addTearDown(viewModel.dispose);

      viewModel.selectSample(_sampleById('sms_malformed'));
      viewModel.parseSelectedSample();

      expect(viewModel.hasAttemptedParse, isTrue);
      expect(viewModel.parseResult?.isFailure, isTrue);
      expect(
        viewModel.parseResult?.failureReason,
        SmsParseFailureReason.missingAmount,
      );
      expect(viewModel.parseErrorMessage, isNotNull);
      expect(viewModel.parsedTransaction, isNull);
      expect(viewModel.validationResult, isNull);
      expect(viewModel.canProceedToReview, isFalse);
    });

    test('handles unknown SMS format with failure message', () {
      final SmsParserDemoViewModel viewModel = createViewModel();
      addTearDown(viewModel.dispose);

      viewModel.selectSample(_sampleById('sms_unknown_format'));
      viewModel.parseSelectedSample();

      expect(viewModel.hasAttemptedParse, isTrue);
      expect(viewModel.parseResult?.isFailure, isTrue);
      expect(
        viewModel.parseResult?.failureReason,
        SmsParseFailureReason.unsupportedBankFormat,
      );
      expect(viewModel.parseErrorMessage, isNotNull);
      expect(viewModel.parsedTransaction, isNull);
      expect(viewModel.validationResult, isNull);
      expect(viewModel.canProceedToReview, isFalse);
    });

    test('surfaces validation warnings while allowing review progression', () {
      final SmsParserDemoViewModel viewModel = createViewModel();
      addTearDown(viewModel.dispose);

      viewModel.selectSample(_sampleById('sms_missing_date'));
      viewModel.parseSelectedSample();

      expect(viewModel.parsedTransaction, isNotNull);
      expect(viewModel.parsedTransaction?.occurredAt, isNull);
      expect(viewModel.validationResult?.isValid, isTrue);
      expect(viewModel.validationResult?.errors, isEmpty);
      expect(viewModel.validationResult?.hasWarnings, isTrue);
      expect(viewModel.canProceedToReview, isTrue);
    });

    test('surfaces validation errors and warnings and blocks progression', () {
      final SmsParserDemoViewModel viewModel = createViewModel(
        parser: const _ErrorProducingParser(),
      );
      addTearDown(viewModel.dispose);

      viewModel.parseSelectedSample();

      expect(viewModel.parsedTransaction, isNotNull);
      expect(viewModel.validationResult?.isValid, isFalse);
      expect(viewModel.validationResult?.errors, isNotEmpty);
      expect(viewModel.validationResult?.warnings, isNotEmpty);
      expect(viewModel.canProceedToReview, isFalse);
    });

    test('reset clears parsed result and validation feedback', () {
      final SmsParserDemoViewModel viewModel = createViewModel();
      addTearDown(viewModel.dispose);

      viewModel.selectSample(_sampleById('sms_pos_usd'));
      viewModel.parseSelectedSample();
      expect(viewModel.hasAttemptedParse, isTrue);
      expect(viewModel.parsedTransaction, isNotNull);
      expect(viewModel.validationResult, isNotNull);

      viewModel.reset();

      expect(viewModel.selectedSample.id, 'sms_pos_usd');
      expect(viewModel.hasAttemptedParse, isFalse);
      expect(viewModel.parseResult, isNull);
      expect(viewModel.parsedTransaction, isNull);
      expect(viewModel.validationResult, isNull);
      expect(viewModel.canProceedToReview, isFalse);
    });
  });
}
