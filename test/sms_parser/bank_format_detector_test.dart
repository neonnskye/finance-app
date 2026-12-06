import 'package:flutter_test/flutter_test.dart';

import 'package:finance_app/sms_parser/data/mock_sms_samples.dart';
import 'package:finance_app/sms_parser/domain/models/sms_bank_format.dart';
import 'package:finance_app/sms_parser/domain/services/bank_format_detector.dart';

MockSmsSample _sampleById(String id) {
  return MockSmsSamples.all.firstWhere(
    (MockSmsSample sample) => sample.id == id,
  );
}

void main() {
  const BankFormatDetector detector = BankFormatDetector();

  group('BankFormatDetector', () {
    test('detects Lanka Crest Bank from mock samples', () {
      for (final String id in [
        'sms_debit_lkr',
        'sms_pos_usd',
        'sms_missing_date',
      ]) {
        final BankFormatDetectionResult result = detector.detectSample(
          _sampleById(id),
        );
        expect(result.format, SmsBankFormat.lankaCrestBank);
        expect(result.bankName, 'Lanka Crest Bank');
        expect(result.isRecognized, isTrue);
        expect(result.matchSource, BankFormatMatchSource.senderAndContent);
        expect(result.confidence, 1.0);
      }
    });

    test(
      'detects Serendib Trust from mock samples including malformed alert',
      () {
        for (final String id in [
          'sms_credit_lkr',
          'sms_bill_no_account',
          'sms_malformed',
        ]) {
          final BankFormatDetectionResult result = detector.detectSample(
            _sampleById(id),
          );
          expect(result.format, SmsBankFormat.serendibTrust);
          expect(result.bankName, 'Serendib Trust');
          expect(result.isRecognized, isTrue);
          expect(result.matchSource, BankFormatMatchSource.senderAndContent);
          expect(result.confidence, 1.0);
        }
      },
    );

    test('detects Ceylon Horizon Bank from mock samples', () {
      for (final String id in [
        'sms_atm_withdrawal',
        'sms_credit_usd_no_account',
      ]) {
        final BankFormatDetectionResult result = detector.detectSample(
          _sampleById(id),
        );
        expect(result.format, SmsBankFormat.ceylonHorizonBank);
        expect(result.bankName, 'Ceylon Horizon Bank');
        expect(result.isRecognized, isTrue);
        expect(result.matchSource, BankFormatMatchSource.senderAndContent);
        expect(result.confidence, 1.0);
      }
    });

    test('detects bank using sender information when body omits bank name', () {
      final BankFormatDetectionResult result = detector.detect(
        sender: 'lanka-crest',
        message: 'A/C ****4102 debited by LKR 1,200.00 at City Cafe.',
      );

      expect(result.format, SmsBankFormat.lankaCrestBank);
      expect(result.isRecognized, isTrue);
      expect(result.matchSource, BankFormatMatchSource.senderOnly);
      expect(result.matchedClues, contains('sender:LANKACREST'));
    });

    test('detects bank using message content when sender is missing', () {
      final BankFormatDetectionResult result = detector.detect(
        message:
            'Ceylon Horizon Bank: ATM Cash Withdrawal of LKR 5,000.00 on '
            '2026-11-23.',
      );

      expect(result.format, SmsBankFormat.ceylonHorizonBank);
      expect(result.isRecognized, isTrue);
      expect(result.matchSource, BankFormatMatchSource.contentOnly);
      expect(result.matchedClues, contains('content:Ceylon Horizon Bank'));
    });

    test('returns unknown for unknown sender and unknown message format', () {
      final BankFormatDetectionResult sampleResult = detector.detectSample(
        _sampleById('sms_unknown_format'),
      );
      expect(sampleResult.format, SmsBankFormat.unknown);
      expect(sampleResult.isRecognized, isFalse);
      expect(sampleResult.matchSource, BankFormatMatchSource.none);
      expect(sampleResult.confidence, 0.0);

      final BankFormatDetectionResult customResult = detector.detect(
        sender: 'RANDOMTXT',
        message: 'Your parcel #88412 will arrive tomorrow afternoon.',
      );
      expect(customResult.format, SmsBankFormat.unknown);
      expect(customResult.isRecognized, isFalse);
    });

    test('keeps generic payment notifications as unknown', () {
      final BankFormatDetectionResult result = detector.detect(
        sender: 'PAYNOTICE',
        message:
            'Payment confirmation: You paid LKR 2,500.00 for your monthly '
            'gym payment. Thank you.',
      );

      expect(result.format, SmsBankFormat.unknown);
      expect(result.isRecognized, isFalse);
      expect(result.matchSource, BankFormatMatchSource.none);
    });

    test('returns unknown for empty, whitespace, incomplete, or conflicting input', () {
      expect(detector.detect(message: '').format, SmsBankFormat.unknown);
      expect(
        detector.detect(sender: 'LANKACREST', message: '   \n\t ').format,
        SmsBankFormat.unknown,
      );
      expect(
        detector.detect(sender: '', message: 'Txn alert').format,
        SmsBankFormat.unknown,
      );
      expect(
        detector
            .detect(
              sender: 'LANKACREST',
              message: 'Serendib Trust: Your Acct XX-7890 was credited.',
            )
            .format,
        SmsBankFormat.unknown,
      );
      expect(
        detector
            .detect(
              message:
                  'Transfer between Lanka Crest Bank and Ceylon Horizon Bank.',
            )
            .format,
        SmsBankFormat.unknown,
      );
    });

    test('detects Bank of Ceylon (BOC) from real SMS content and sender', () {
      const String bocSms =
          'Online Transfer Debit Rs 2700.00 From A/C No XXXXXXXXXX906. '
          'Balance available Rs 5779.13 - Thank you for banking with BOC';

      final BankFormatDetectionResult contentOnly = detector.detect(
        message: bocSms,
      );
      expect(contentOnly.format, SmsBankFormat.bankOfCeylon);
      expect(contentOnly.bankName, 'Bank of Ceylon (BOC)');
      expect(contentOnly.isRecognized, isTrue);
      expect(contentOnly.matchSource, BankFormatMatchSource.contentOnly);

      final BankFormatDetectionResult senderAndContent = detector.detect(
        sender: 'BOC',
        message: bocSms,
      );
      expect(senderAndContent.format, SmsBankFormat.bankOfCeylon);
      expect(
        senderAndContent.matchSource,
        BankFormatMatchSource.senderAndContent,
      );
      expect(senderAndContent.confidence, 1.0);
    });
  });
}
