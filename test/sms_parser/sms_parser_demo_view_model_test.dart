import 'package:flutter_test/flutter_test.dart';

import 'package:finance_app/sms_parser/data/mock_sms_samples.dart';
import 'package:finance_app/sms_parser/domain/models/parsed_sms_transaction.dart';
import 'package:finance_app/sms_parser/domain/models/sms_bank_format.dart';
import 'package:finance_app/sms_parser/domain/services/sms_notification_source.dart';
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
        format: SmsBankFormat.bankOfCeylon,
        matchSource: BankFormatMatchSource.senderAndContent,
        confidence: 1.0,
      ),
      transaction: ParsedSmsTransaction(
        id: 'tx_invalid',
        transactionType: SmsTransactionType.unknown,
        amount: 0.0,
        currency: 'LKR',
        bankName: 'Bank of Ceylon (BOC)',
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
    final FakeSmsNotificationSource notificationSource =
        FakeSmsNotificationSource();
    addTearDown(notificationSource.dispose);
    return SmsParserDemoViewModel(
      parser: parser ?? const SmsTransactionParser.development(),
      validator: SmsTransactionValidator(clock: () => fixedNow),
      notificationSource: notificationSource,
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

      final MockSmsSample creditSample = _sampleById('sms_pb_cdm_credit');
      viewModel.selectSample(creditSample);

      expect(viewModel.selectedSample.id, 'sms_pb_cdm_credit');
      expect(viewModel.hasAttemptedParse, isFalse);
      expect(viewModel.parseResult, isNull);
      expect(viewModel.validationResult, isNull);
    });

    test('parses and validates a valid SMS sample', () {
      final SmsParserDemoViewModel viewModel = createViewModel();
      addTearDown(viewModel.dispose);

      viewModel.selectSample(_sampleById('sms_hnb_purchase'));
      viewModel.parseSelectedSample();

      expect(viewModel.hasAttemptedParse, isTrue);
      expect(viewModel.parseResult?.isSuccess, isTrue);
      expect(
        viewModel.parsedTransaction?.bankName,
        'Hatton National Bank (HNB)',
      );
      expect(viewModel.parsedTransaction?.amount, 4530.0);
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

      viewModel.selectSample(_sampleById('sms_boc_debit'));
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

      viewModel.selectSample(_sampleById('sms_sampath_atm_debit'));
      viewModel.parseSelectedSample();
      expect(viewModel.hasAttemptedParse, isTrue);
      expect(viewModel.parsedTransaction, isNotNull);
      expect(viewModel.validationResult, isNotNull);

      viewModel.reset();

      expect(viewModel.selectedSample.id, 'sms_sampath_atm_debit');
      expect(viewModel.hasAttemptedParse, isFalse);
      expect(viewModel.parseResult, isNull);
      expect(viewModel.parsedTransaction, isNull);
      expect(viewModel.validationResult, isNull);
      expect(viewModel.canProceedToReview, isFalse);
    });

    test('adds multiple confirmed transactions and computes per-currency summaries', () {
      final SmsParserDemoViewModel viewModel = createViewModel();
      addTearDown(viewModel.dispose);

      expect(viewModel.confirmedCount, 0);
      expect(viewModel.confirmedTransactions, isEmpty);
      expect(viewModel.currencySummaries, isEmpty);

      final ParsedSmsTransaction lkrDebit = ParsedSmsTransaction(
        id: 'tx_lkr_1',
        transactionType: SmsTransactionType.debit,
        amount: 4530.0,
        currency: 'LKR',
        bankName: 'Hatton National Bank (HNB)',
        accountReference: '1980***9498',
        description: 'SUPER MART, LK',
        occurredAt: DateTime(2026, 11, 16, 20, 33),
        rawSms: _sampleById('sms_hnb_purchase').message,
        confidence: 1.0,
      );
      final ParsedSmsTransaction lkrCredit = ParsedSmsTransaction(
        id: 'tx_lkr_2',
        transactionType: SmsTransactionType.credit,
        amount: 1000.0,
        currency: 'LKR',
        bankName: "People's Bank (PB)",
        accountReference: '053-2001****18',
        description: 'CDM · Nawalapitiya',
        occurredAt: DateTime(2026, 9, 4, 9, 20),
        rawSms: _sampleById('sms_pb_cdm_credit').message,
        confidence: 1.0,
      );
      final ParsedSmsTransaction usdDebit = ParsedSmsTransaction(
        id: 'tx_usd_1',
        transactionType: SmsTransactionType.debit,
        amount: 29.99,
        currency: 'USD',
        bankName: 'Bank of Ceylon (BOC)',
        accountReference: 'XXXXXXXXXX906',
        description: 'CloudHost Studio',
        occurredAt: DateTime(2026, 11, 20, 11, 15),
        rawSms: 'Online Transfer Debit USD 29.99',
        confidence: 1.0,
      );

      expect(
        viewModel.confirmReviewedTransaction(lkrDebit),
        SmsAddTransactionStatus.added,
      );
      expect(
        viewModel.confirmReviewedTransaction(lkrCredit),
        SmsAddTransactionStatus.added,
      );
      expect(
        viewModel.confirmReviewedTransaction(usdDebit),
        SmsAddTransactionStatus.added,
      );

      expect(viewModel.confirmedCount, 3);
      expect(viewModel.hasConfirmedTransactions, isTrue);
      expect(viewModel.confirmedTransactions.first.id, 'tx_usd_1');

      final List<SmsCurrencySummary> summaries = viewModel.currencySummaries;
      expect(summaries, hasLength(2));

      final SmsCurrencySummary lkrSummary = summaries.firstWhere(
        (SmsCurrencySummary s) => s.currency == 'LKR',
      );
      expect(lkrSummary.transactionCount, 2);
      expect(lkrSummary.totalDebit, 4530.0);
      expect(lkrSummary.totalCredit, 1000.0);

      final SmsCurrencySummary usdSummary = summaries.firstWhere(
        (SmsCurrencySummary s) => s.currency == 'USD',
      );
      expect(usdSummary.transactionCount, 1);
      expect(usdSummary.totalDebit, 29.99);
      expect(usdSummary.totalCredit, 0.0);
    });

    test('prevents repeated same-ID confirmation while allowing identical SMS '
        'with distinct IDs and rejecting invalid transactions', () {
      final SmsParserDemoViewModel viewModel = createViewModel();
      addTearDown(viewModel.dispose);

      final ParsedSmsTransaction valid = ParsedSmsTransaction(
        id: 'tx_dup_1',
        transactionType: SmsTransactionType.debit,
        amount: 2700.0,
        currency: 'LKR',
        bankName: 'Bank of Ceylon (BOC)',
        accountReference: 'XXXXXXXXXX906',
        description: 'Online Transfer',
        rawSms: _sampleById('sms_boc_debit').message,
        confidence: 0.95,
      );

      expect(
        viewModel.confirmReviewedTransaction(valid),
        SmsAddTransactionStatus.added,
      );
      expect(
        viewModel.confirmReviewedTransaction(valid),
        SmsAddTransactionStatus.duplicate,
      );
      expect(
        viewModel.confirmReviewedTransaction(valid.copyWith(id: ' tx_dup_1 ')),
        SmsAddTransactionStatus.duplicate,
      );
      expect(viewModel.confirmedCount, 1);

      // A second legitimate transaction with identical SMS and fields but a
      // separate identity is stored as its own entry.
      expect(
        viewModel.confirmReviewedTransaction(valid.copyWith(id: 'tx_dup_2')),
        SmsAddTransactionStatus.added,
      );
      expect(viewModel.confirmedCount, 2);

      final ParsedSmsTransaction invalid = valid.copyWith(
        id: 'tx_bad_1',
        amount: 0.0,
        description: '',
      );
      expect(
        viewModel.confirmReviewedTransaction(invalid),
        SmsAddTransactionStatus.invalid,
      );
      expect(viewModel.confirmedCount, 2);
    });

    test(
      'preserves confirmed history and summaries across selectSample and reset',
      () {
        final SmsParserDemoViewModel viewModel = createViewModel();
        addTearDown(viewModel.dispose);

        viewModel.parseSelectedSample();
        final ParsedSmsTransaction parsed = viewModel.parsedTransaction!;
        expect(
          viewModel.confirmReviewedTransaction(parsed),
          SmsAddTransactionStatus.added,
        );
        expect(viewModel.confirmedCount, 1);

        viewModel.selectSample(_sampleById('sms_pb_cdm_credit'));
        expect(viewModel.hasAttemptedParse, isFalse);
        expect(viewModel.confirmedCount, 1);
        expect(viewModel.currencySummaries, hasLength(1));

        viewModel.parseSelectedSample();
        viewModel.reset();
        expect(viewModel.hasAttemptedParse, isFalse);
        expect(viewModel.confirmedCount, 1);
        expect(viewModel.confirmedTransactions.single.id, parsed.id);
        expect(viewModel.currencySummaries.single.totalDebit, 4530.0);
      },
    );

    test('confirmedTransactions list cannot be modified externally', () {
      final SmsParserDemoViewModel viewModel = createViewModel();
      addTearDown(viewModel.dispose);

      expect(
        () => viewModel.confirmedTransactions.add(
          ParsedSmsTransaction(
            id: 'tx_ext',
            transactionType: SmsTransactionType.debit,
            amount: 100.0,
            currency: 'LKR',
            bankName: 'Bank of Ceylon (BOC)',
            description: 'External',
            rawSms: 'raw',
            confidence: 1.0,
          ),
        ),
        throwsUnsupportedError,
      );
    });

    test('allows two separate parse-and-confirm cycles on identical SMS while '
        'blocking repeated confirmation of the same reviewed transaction', () {
      final SmsParserDemoViewModel viewModel = createViewModel();
      addTearDown(viewModel.dispose);

      viewModel.selectSample(_sampleById('sms_boc_debit'));

      // First parse & confirm attempt.
      viewModel.parseSelectedSample();
      final ParsedSmsTransaction firstParsed = viewModel.parsedTransaction!;
      expect(
        viewModel.confirmReviewedTransaction(firstParsed),
        SmsAddTransactionStatus.added,
      );

      // Accidental repeated confirmation of that same reviewed transaction.
      expect(
        viewModel.confirmReviewedTransaction(firstParsed),
        SmsAddTransactionStatus.duplicate,
      );
      expect(viewModel.confirmedCount, 1);

      // Second separate parse & confirm attempt on the identical SMS sample.
      viewModel.parseSelectedSample();
      final ParsedSmsTransaction secondParsed = viewModel.parsedTransaction!;
      expect(secondParsed.rawSms, firstParsed.rawSms);
      expect(secondParsed.id, isNot(firstParsed.id));
      expect(
        viewModel.confirmReviewedTransaction(secondParsed),
        SmsAddTransactionStatus.added,
      );
      expect(viewModel.confirmedCount, 2);
    });

    test('removes individual transactions and clears all transactions', () {
      final SmsParserDemoViewModel viewModel = createViewModel();
      addTearDown(viewModel.dispose);

      final ParsedSmsTransaction first = ParsedSmsTransaction(
        id: 'tx_rm_1',
        transactionType: SmsTransactionType.debit,
        amount: 1000.0,
        currency: 'LKR',
        bankName: 'Bank of Ceylon (BOC)',
        description: 'Merchant One',
        rawSms: 'raw_1',
        confidence: 1.0,
      );
      final ParsedSmsTransaction second = ParsedSmsTransaction(
        id: 'tx_rm_2',
        transactionType: SmsTransactionType.credit,
        amount: 2500.0,
        currency: 'LKR',
        bankName: 'Sampath Bank (SAMP)',
        description: 'Merchant Two',
        rawSms: 'raw_2',
        confidence: 1.0,
      );

      viewModel.confirmReviewedTransaction(first);
      viewModel.confirmReviewedTransaction(second);
      expect(viewModel.confirmedCount, 2);

      viewModel.removeConfirmedTransaction('tx_rm_1');
      expect(viewModel.confirmedCount, 1);
      expect(viewModel.confirmedTransactions.single.id, 'tx_rm_2');

      viewModel.clearConfirmedTransactions();
      expect(viewModel.confirmedCount, 0);
      expect(viewModel.confirmedTransactions, isEmpty);
      expect(viewModel.currencySummaries, isEmpty);
      expect(viewModel.confirmedTransaction, isNull);
    });
  });
}
