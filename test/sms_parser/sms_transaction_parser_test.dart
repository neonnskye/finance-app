import 'package:flutter_test/flutter_test.dart';

import 'package:finance_app/sms_parser/data/mock_sms_samples.dart';
import 'package:finance_app/sms_parser/domain/models/parsed_sms_transaction.dart';
import 'package:finance_app/sms_parser/domain/models/sms_bank_format.dart';
import 'package:finance_app/sms_parser/domain/services/sms_transaction_parser.dart';

MockSmsSample _sampleById(String id) {
  return MockSmsSamples.all.firstWhere(
    (MockSmsSample sample) => sample.id == id,
  );
}

void main() {
  const SmsTransactionParser parser = SmsTransactionParser();

  group('SmsTransactionParser mock samples', () {
    test('parses Lanka Crest Bank debit purchase', () {
      final MockSmsSample sample = _sampleById('sms_debit_lkr');
      final SmsParseResult result = parser.parseSample(sample);

      expect(result.isSuccess, isTrue);
      final ParsedSmsTransaction tx = result.transaction!;
      expect(tx.transactionType, SmsTransactionType.debit);
      expect(tx.amount, 4850.0);
      expect(tx.currency, 'LKR');
      expect(tx.bankName, 'Lanka Crest Bank');
      expect(tx.accountReference, '****4102');
      expect(tx.description, 'Green Valley Mart');
      expect(tx.occurredAt, DateTime(2026, 11, 18, 14, 22));
      expect(tx.rawSms, sample.message);
      expect(tx.confidence, 1.0);
    });

    test('parses Serendib Trust salary credit', () {
      final MockSmsSample sample = _sampleById('sms_credit_lkr');
      final SmsParseResult result = parser.parseSample(sample);

      expect(result.isSuccess, isTrue);
      final ParsedSmsTransaction tx = result.transaction!;
      expect(tx.transactionType, SmsTransactionType.credit);
      expect(tx.amount, 85000.0);
      expect(tx.currency, 'LKR');
      expect(tx.bankName, 'Serendib Trust');
      expect(tx.accountReference, 'XX-7890');
      expect(tx.description, 'Salary Deposit from Crestline Tech');
      expect(tx.occurredAt, DateTime(2026, 11, 18, 9, 5));
      expect(tx.confidence, 1.0);
    });

    test('parses Ceylon Horizon Bank ATM withdrawal', () {
      final MockSmsSample sample = _sampleById('sms_atm_withdrawal');
      final SmsParseResult result = parser.parseSample(sample);

      expect(result.isSuccess, isTrue);
      final ParsedSmsTransaction tx = result.transaction!;
      expect(tx.transactionType, SmsTransactionType.debit);
      expect(tx.amount, 10000.0);
      expect(tx.currency, 'LKR');
      expect(tx.bankName, 'Ceylon Horizon Bank');
      expect(tx.accountReference, 'Card ending 3318');
      expect(tx.description, 'Kandy Central ATM');
      expect(tx.occurredAt, DateTime(2026, 11, 19, 17, 40));
      expect(tx.confidence, 1.0);
    });

    test('parses Lanka Crest Bank USD POS payment without capturing ref', () {
      final MockSmsSample sample = _sampleById('sms_pos_usd');
      final SmsParseResult result = parser.parseSample(sample);

      expect(result.isSuccess, isTrue);
      final ParsedSmsTransaction tx = result.transaction!;
      expect(tx.transactionType, SmsTransactionType.debit);
      expect(tx.amount, 29.99);
      expect(tx.currency, 'USD');
      expect(tx.bankName, 'Lanka Crest Bank');
      expect(tx.accountReference, '•••• 6541');
      expect(tx.description, 'CloudHost Studio');
      expect(tx.occurredAt, DateTime(2026, 11, 20, 11, 15));
      expect(tx.accountReference, isNot(contains('90421')));
    });

    test('parses Serendib Trust utility bill payment without account ref', () {
      final MockSmsSample sample = _sampleById('sms_bill_no_account');
      final SmsParseResult result = parser.parseSample(sample);

      expect(result.isSuccess, isTrue);
      final ParsedSmsTransaction tx = result.transaction!;
      expect(tx.transactionType, SmsTransactionType.debit);
      expect(tx.amount, 3240.0);
      expect(tx.currency, 'LKR');
      expect(tx.bankName, 'Serendib Trust');
      expect(tx.accountReference, isNull);
      expect(tx.description, 'Starlight Telecom');
      expect(tx.occurredAt, DateTime(2026, 11, 21, 8, 30));
      expect(tx.confidence, closeTo(0.95, 0.0001));
    });

    test(
      'parses Ceylon Horizon Bank incoming USD transfer without account ref',
      () {
        final MockSmsSample sample = _sampleById('sms_credit_usd_no_account');
        final SmsParseResult result = parser.parseSample(sample);

        expect(result.isSuccess, isTrue);
        final ParsedSmsTransaction tx = result.transaction!;
        expect(tx.transactionType, SmsTransactionType.credit);
        expect(tx.amount, 240.50);
        expect(tx.currency, 'USD');
        expect(tx.bankName, 'Ceylon Horizon Bank');
        expect(tx.accountReference, isNull);
        expect(tx.description, 'Northwind Design Co');
        expect(tx.occurredAt, DateTime(2026, 11, 22, 16, 5));
        expect(tx.confidence, closeTo(0.95, 0.0001));
      },
    );

    test('parses missing-date purchase and keeps occurredAt as null', () {
      final MockSmsSample sample = _sampleById('sms_missing_date');
      final SmsParseResult result = parser.parseSample(sample);

      expect(result.isSuccess, isTrue);
      final ParsedSmsTransaction tx = result.transaction!;
      expect(tx.transactionType, SmsTransactionType.debit);
      expect(tx.amount, 1750.0);
      expect(tx.currency, 'LKR');
      expect(tx.bankName, 'Lanka Crest Bank');
      expect(tx.accountReference, '****4102');
      expect(tx.description, 'Metro Roast Cafe');
      expect(tx.occurredAt, isNull);
      expect(tx.confidence, closeTo(0.95, 0.0001));
    });

    test('fails cleanly on incomplete/malformed SMS', () {
      final MockSmsSample sample = _sampleById('sms_malformed');
      final SmsParseResult result = parser.parseSample(sample);

      expect(result.isFailure, isTrue);
      expect(result.transaction, isNull);
      expect(result.detection.format, SmsBankFormat.serendibTrust);
      expect(result.failureReason, SmsParseFailureReason.missingAmount);
    });

    test('fails cleanly on unknown bank format SMS', () {
      final MockSmsSample sample = _sampleById('sms_unknown_format');
      final SmsParseResult result = parser.parseSample(sample);

      expect(result.isFailure, isTrue);
      expect(result.transaction, isNull);
      expect(result.detection.format, SmsBankFormat.unknown);
      expect(result.failureReason, SmsParseFailureReason.unsupportedBankFormat);
    });
  });

  group('SmsTransactionParser edge cases', () {
    test('excludes available balance when transaction amount is missing', () {
      final SmsParseResult result = parser.parse(
        sender: 'LANKACREST',
        message:
            'Lanka Crest Bank: A/C ****4102 debited at Green Valley Mart. '
            'Avl Bal: LKR 52,150.00.',
      );

      expect(result.isFailure, isTrue);
      expect(result.transaction, isNull);
      expect(result.failureReason, SmsParseFailureReason.missingAmount);
    });

    test(
      'does not mistake numeric reference numbers for account ref or amount',
      () {
        final SmsParseResult result = parser.parse(
          sender: 'HORIZONBNK',
          message:
              'Ceylon Horizon Bank: Incoming transfer of USD 125.00 received '
              'from Brightline Labs on 2026-11-24 10:15. Ref: 445566.',
        );

        expect(result.isSuccess, isTrue);
        final ParsedSmsTransaction tx = result.transaction!;
        expect(tx.amount, 125.0);
        expect(tx.accountReference, isNull);
      },
    );

    test('returns null occurredAt for invalid calendar dates', () {
      final SmsParseResult result = parser.parse(
        sender: 'SERENDIB',
        message:
            'Serendib Trust: Bill payment of Rs 900.00 to Starlight Telecom '
            'completed on 31/02/2026 08:30.',
      );

      expect(result.isSuccess, isTrue);
      expect(result.transaction!.occurredAt, isNull);
    });

    test('fails cleanly on empty or whitespace-only messages', () {
      final SmsParseResult empty = parser.parse(
        sender: 'LANKACREST',
        message: '',
      );
      expect(empty.isFailure, isTrue);
      expect(empty.failureReason, SmsParseFailureReason.emptyInput);

      final SmsParseResult spaces = parser.parse(message: '   \n\t ');
      expect(spaces.isFailure, isTrue);
      expect(spaces.failureReason, SmsParseFailureReason.emptyInput);
    });

    test('produces deterministic IDs and supports custom idGenerator', () {
      final MockSmsSample sample = _sampleById('sms_debit_lkr');
      final SmsParseResult first = parser.parseSample(sample);
      final SmsParseResult second = parser.parseSample(sample);

      expect(first.transaction!.id, second.transaction!.id);
      expect(first.transaction!.id, startsWith('sms_tx_'));

      final SmsTransactionParser customParser = SmsTransactionParser(
        idGenerator: (String sender, String rawSms) => 'custom_id_001',
      );
      final SmsParseResult custom = customParser.parseSample(sample);
      expect(custom.transaction!.id, 'custom_id_001');
    });
  });
}
