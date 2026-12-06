import 'package:flutter_test/flutter_test.dart';

import 'package:finance_app/sms_parser/data/mock_sms_samples.dart';
import 'package:finance_app/sms_parser/domain/models/incoming_sms_notification.dart';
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

  group('SmsTransactionParser Bank of Ceylon (BOC) format', () {
    const String bocPrimarySms =
        'Online Transfer Debit Rs 2700.00 From A/C No XXXXXXXXXX906. '
        'Balance available Rs 5779.13 - Thank you for banking with BOC';

    test('extracts amount, available balance, debit type, account ref, '
        'description, and bank from primary BOC SMS', () {
      final SmsParseResult result = parser.parse(
        sender: 'BOC',
        message: bocPrimarySms,
      );

      expect(result.isSuccess, isTrue);
      final ParsedSmsTransaction tx = result.transaction!;
      expect(tx.bankName, 'Bank of Ceylon (BOC)');
      expect(tx.transactionType, SmsTransactionType.debit);
      expect(tx.amount, 2700.0);
      expect(tx.currency, 'LKR');
      expect(tx.description, 'Online Transfer');
      expect(tx.accountReference, 'XXXXXXXXXX906');
      expect(tx.availableBalance, 5779.13);
      expect(tx.rawSms, bocPrimarySms);
    });

    test('does not mistake available balance for transaction amount', () {
      final SmsParseResult missingTxnAmount = parser.parse(
        sender: 'BOC',
        message:
            'Online Transfer Debit Rs --- From A/C No XXXXXXXXXX906. '
            'Balance available Rs 5779.13 - Thank you for banking with BOC',
      );

      expect(missingTxnAmount.isFailure, isTrue);
      expect(missingTxnAmount.transaction, isNull);
      expect(
        missingTxnAmount.failureReason,
        SmsParseFailureReason.missingAmount,
      );
    });

    test('handles BOC SMS with missing account reference', () {
      final SmsParseResult result = parser.parse(
        sender: 'BOC',
        message:
            'Online Transfer Debit Rs 2700.00. '
            'Balance available Rs 5779.13 - Thank you for banking with BOC',
      );

      expect(result.isSuccess, isTrue);
      final ParsedSmsTransaction tx = result.transaction!;
      expect(tx.bankName, 'Bank of Ceylon (BOC)');
      expect(tx.transactionType, SmsTransactionType.debit);
      expect(tx.amount, 2700.0);
      expect(tx.availableBalance, 5779.13);
      expect(tx.accountReference, isNull);
      expect(tx.description, 'Online Transfer');
    });

    test('rejects malformed amounts in BOC SMS', () {
      final SmsParseResult zeroAmount = parser.parse(
        sender: 'BOC',
        message:
            'Online Transfer Debit Rs 0.00 From A/C No XXXXXXXXXX906. '
            'Balance available Rs 5779.13 - Thank you for banking with BOC',
      );
      expect(zeroAmount.isFailure, isTrue);
      expect(zeroAmount.failureReason, SmsParseFailureReason.missingAmount);

      final SmsParseResult alphaAmount = parser.parse(
        sender: 'BOC',
        message:
            'Online Transfer Debit Rs abc From A/C No XXXXXXXXXX906. '
            'Balance available Rs 5779.13 - Thank you for banking with BOC',
      );
      expect(alphaAmount.isFailure, isTrue);
      expect(alphaAmount.failureReason, SmsParseFailureReason.missingAmount);
    });
  });

  group('SmsTransactionParser account reference extraction', () {
    final DateTime receivedAt = DateTime(2026, 12, 5, 10, 30);

    test('extracts masked card network references and existing formats', () {
      final List<({String sender, String body, String expectedRef})> cases = [
        (
          sender: 'PickMe',
          body: 'PickMe: Paid LKR 890.00 for your ride via Visa ****4102.',
          expectedRef: '****4102',
        ),
        (
          sender: 'ShopPay',
          body: 'ShopPay: Paid LKR 1,250.00 via Mastercard ****1234.',
          expectedRef: '****1234',
        ),
        (
          sender: 'FoodHub',
          body: 'FoodHub: Charged USD 18.50 on Master Card ****5678.',
          expectedRef: '****5678',
        ),
        (
          sender: 'AirBook',
          body: 'AirBook: Paid USD 120.00 using Amex ****9012.',
          expectedRef: '****9012',
        ),
        (
          sender: 'LANKACREST',
          body: 'Lanka Crest Bank: A/C ****4102 debited by LKR 500.00 at Tea Stop.',
          expectedRef: '****4102',
        ),
        (
          sender: 'SERENDIB',
          body: 'Serendib Trust: Your Acct XX-7890 credited Rs. 1,000.00 - Bonus.',
          expectedRef: 'XX-7890',
        ),
        (
          sender: 'BOC',
          body:
              'Online Transfer Debit Rs 2700.00 From Account No XXXXXXXXXX906.',
          expectedRef: 'XXXXXXXXXX906',
        ),
        (
          sender: 'LANKACREST',
          body: 'Lanka Crest Bank: Purchase of USD 15.00 on Card •••• 6541 at Cafe.',
          expectedRef: '•••• 6541',
        ),
      ];

      for (final item in cases) {
        final SmsParseResult result = parser.parseIncomingNotification(
          IncomingSmsNotification(
            notificationKey: 'k_${item.expectedRef}',
            packageName: 'com.google.android.apps.messaging',
            sender: item.sender,
            body: item.body,
            receivedAt: receivedAt,
          ),
        );
        expect(result.isSuccess, isTrue, reason: item.body);
        expect(
          result.transaction!.accountReference,
          item.expectedRef,
          reason: item.body,
        );
      }
    });

    test('excludes ordinary reference numbers, unmasked tokens, and OTPs', () {
      final SmsParseResult refResult = parser.parseIncomingNotification(
        IncomingSmsNotification(
          notificationKey: 'k_ref_only',
          packageName: 'com.google.android.apps.messaging',
          sender: 'PickMe',
          body: 'PickMe: Paid LKR 890.00 for your ride Ref #LC90421.',
          receivedAt: receivedAt,
        ),
      );
      expect(refResult.isSuccess, isTrue);
      expect(refResult.transaction!.accountReference, isNull);

      final SmsParseResult unmaskedCard = parser.parseIncomingNotification(
        IncomingSmsNotification(
          notificationKey: 'k_unmasked',
          packageName: 'com.google.android.apps.messaging',
          sender: 'ShopPay',
          body: 'ShopPay: Paid LKR 500.00 via Visa 4102 at City Store.',
          receivedAt: receivedAt,
        ),
      );
      expect(unmaskedCard.isSuccess, isTrue);
      expect(unmaskedCard.transaction!.accountReference, isNull);

      final SmsParseResult otpNotice = parser.parseIncomingNotification(
        IncomingSmsNotification(
          notificationKey: 'k_otp_excluded',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body: 'Your OTP for Visa ****4102 payment of LKR 5,000.00 is 482910.',
          receivedAt: receivedAt,
        ),
      );
      expect(otpNotice.isFailure, isTrue);
      expect(otpNotice.transaction, isNull);
    });
  });
}
