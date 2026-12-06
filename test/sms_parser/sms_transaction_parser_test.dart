import 'package:flutter_test/flutter_test.dart';

import 'package:finance_app/sms_parser/data/mock_sms_samples.dart';
import 'package:finance_app/sms_parser/domain/models/incoming_sms_notification.dart';
import 'package:finance_app/sms_parser/domain/models/parsed_sms_transaction.dart';
import 'package:finance_app/sms_parser/domain/models/sms_bank_format.dart';
import 'package:finance_app/sms_parser/domain/services/sms_transaction_parser.dart';
import 'package:finance_app/sms_parser/domain/services/sms_transaction_validator.dart';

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

  group('SmsTransactionParser Phase 2C BOC and Commercial Bank parsing', () {
    final DateTime receivedAt = DateTime(2026, 7, 16, 14, 45);
    const SmsTransactionValidator validator = SmsTransactionValidator();

    test('parses BOC Online Transfer Credit and ATM Withdrawal templates', () {
      const String creditSms =
          'Online Transfer Credit Rs 600.00 To A/C No XXXXXXXXXX906. '
          'Balance available Rs 6074.13 - Thank you for banking with BOC';
      final SmsParseResult creditResult = parser.parse(
        sender: '+94771234567',
        message: creditSms,
      );

      expect(creditResult.isSuccess, isTrue);
      expect(creditResult.detection.format, SmsBankFormat.bankOfCeylon);
      final ParsedSmsTransaction creditTx = creditResult.transaction!;
      expect(creditTx.transactionType, SmsTransactionType.credit);
      expect(creditTx.amountMinor, 60000);
      expect(creditTx.currency, 'LKR');
      expect(creditTx.accountReference, 'XXXXXXXXXX906');
      expect(creditTx.availableBalanceMinor, 607413);
      expect(creditTx.description, 'Online Transfer');
      expect(validator.validate(creditTx).isValid, isTrue);

      const String atmSms =
          'ATM Withdrawal Rs 500.00 From A/C No XXXXXXXXXX906. '
          'Balance available Rs 6069.13 - Thank you for banking with BOC';
      final SmsParseResult atmResult = parser.parse(message: atmSms);

      expect(atmResult.isSuccess, isTrue);
      expect(atmResult.detection.format, SmsBankFormat.bankOfCeylon);
      final ParsedSmsTransaction atmTx = atmResult.transaction!;
      expect(atmTx.transactionType, SmsTransactionType.debit);
      expect(atmTx.amountMinor, 50000);
      expect(atmTx.currency, 'LKR');
      expect(atmTx.accountReference, 'XXXXXXXXXX906');
      expect(atmTx.availableBalanceMinor, 606913);
      expect(atmTx.description, 'ATM Withdrawal');
      expect(atmTx.occurredAt, isNull);
      expect(validator.validate(atmTx).isValid, isTrue);

      final SmsParseResult atmLiveResult = parser.parseIncomingNotification(
        IncomingSmsNotification(
          notificationKey: 'boc_atm_live',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body: atmSms,
          receivedAt: receivedAt,
        ),
      );
      expect(atmLiveResult.isSuccess, isTrue);
      expect(atmLiveResult.transaction!.description, 'ATM Withdrawal');
      expect(atmLiveResult.transaction!.occurredAt, receivedAt);
    });

    test('parses Commercial Bank Annual Fee Debit and Incoming Credit', () {
      const String annualFeeSms =
          'SMS Alert Annual Fee Debit for Rs. 1,000.00 to 8016215074 at '
          '16:01 at HEAD OFFICE';
      final SmsParseResult feeParsed = parser.parse(message: annualFeeSms);

      expect(feeParsed.isSuccess, isTrue);
      expect(feeParsed.detection.format, SmsBankFormat.commercialBankOfCeylon);
      final ParsedSmsTransaction feeTx = feeParsed.transaction!;
      expect(feeTx.transactionType, SmsTransactionType.debit);
      expect(feeTx.amountMinor, 100000);
      expect(feeTx.currency, 'LKR');
      expect(feeTx.accountReference, '8016215074');
      expect(feeTx.description, 'Annual Fee · HEAD OFFICE');
      expect(feeTx.occurredAt, isNull);
      expect(validator.validate(feeTx).isValid, isTrue);

      final SmsParseResult feeLive = parser.parseIncomingNotification(
        IncomingSmsNotification(
          notificationKey: 'comb_fee_live',
          packageName: 'com.google.android.apps.messaging',
          sender: '+94770000000',
          body: annualFeeSms,
          receivedAt: receivedAt,
        ),
      );
      expect(feeLive.isSuccess, isTrue);
      expect(feeLive.transaction!.occurredAt, DateTime(2026, 7, 16, 16, 1));

      const String incomingCreditSms =
          'Credit for Rs. 4,414.32 to 8016215074 at 01:03 at HEAD OFFICE';
      final SmsParseResult creditParsed = parser.parse(
        message: incomingCreditSms,
      );
      expect(creditParsed.isSuccess, isTrue);
      expect(
        creditParsed.transaction!.transactionType,
        SmsTransactionType.credit,
      );
      expect(creditParsed.transaction!.amountMinor, 441432);
      expect(creditParsed.transaction!.accountReference, '8016215074');
      expect(creditParsed.transaction!.description, contains('HEAD OFFICE'));
      expect(creditParsed.transaction!.occurredAt, isNull);

      final SmsParseResult creditLive = parser.parseIncomingNotification(
        IncomingSmsNotification(
          notificationKey: 'comb_credit_live',
          packageName: 'com.google.android.apps.messaging',
          sender: 'TEST',
          body: incomingCreditSms,
          receivedAt: receivedAt,
        ),
      );
      expect(creditLive.isSuccess, isTrue);
      expect(creditLive.transaction!.occurredAt, DateTime(2026, 7, 16, 1, 3));
      expect(validator.validate(creditLive.transaction!).isValid, isTrue);
    });

    test('parses Commercial Bank Visa debit purchase with PM timestamp', () {
      const String cardPurchaseSms =
          'Dear Cardholder, Purchase at My Fees lk Visa Master COLOMBO 01 LK '
          'for LKR 22,500.00 on 15/07/26 08:09 PM has been authorised on '
          'your debit card ending #**.';

      final SmsParseResult result = parser.parse(message: cardPurchaseSms);
      expect(result.isSuccess, isTrue);
      expect(result.detection.format, SmsBankFormat.commercialBankOfCeylon);
      final ParsedSmsTransaction tx = result.transaction!;
      expect(tx.transactionType, SmsTransactionType.debit);
      expect(tx.amountMinor, 2250000);
      expect(tx.currency, 'LKR');
      expect(tx.accountReference, '#**');
      expect(tx.occurredAt, DateTime(2026, 7, 15, 20, 9));
      expect(tx.description, 'My Fees lk · COLOMBO 01 LK');
      expect(tx.description.toLowerCase(), isNot(contains('visa')));
      expect(tx.description.toLowerCase(), isNot(contains('master')));
      expect(validator.validate(tx).isValid, isTrue);
    });

    test('rejects Commercial Bank OTP and attempted transfer approval', () {
      const String otpAttemptSms =
          'ComBank Digital-Transfer to Other Banks LKR 10,552.00 attempted. '
          'Please use code ** to approve. Do NOT share this number with '
          'anyone. ***';

      final SmsParseResult direct = parser.parse(message: otpAttemptSms);
      expect(direct.isFailure, isTrue);
      expect(direct.detection.format, SmsBankFormat.commercialBankOfCeylon);
      expect(direct.failureReason, SmsParseFailureReason.nonTransactionMessage);

      final SmsParseResult live = parser.parseIncomingNotification(
        IncomingSmsNotification(
          notificationKey: 'comb_otp_live',
          packageName: 'com.google.android.apps.messaging',
          sender: 'COMBANK',
          body: otpAttemptSms,
          receivedAt: receivedAt,
        ),
      );
      expect(live.isFailure, isTrue);
      expect(live.transaction, isNull);
    });

    test('rejects unfamiliar templates, conflicting sender/body, and '
        'unimplemented Phase 2D banks without generic fallback', () {
      final SmsParseResult unfamiliarBoc = parser.parseIncomingNotification(
        IncomingSmsNotification(
          notificationKey: 'boc_unfamiliar',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body:
              'BOC: Payment of 1,000.00 LKR received from Keells Loyalty. '
              'Avl Bal: LKR 5,000.00.',
          receivedAt: receivedAt,
        ),
      );
      expect(unfamiliarBoc.isFailure, isTrue);
      expect(unfamiliarBoc.detection.format, SmsBankFormat.bankOfCeylon);
      expect(
        unfamiliarBoc.failureReason,
        SmsParseFailureReason.unsupportedBankFormat,
      );

      final SmsParseResult conflictResult = parser.parseIncomingNotification(
        IncomingSmsNotification(
          notificationKey: 'conflict_boc_comb',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body:
              'SMS Alert Annual Fee Debit for Rs. 1,000.00 to 8016215074 at '
              '16:01 at HEAD OFFICE',
          receivedAt: receivedAt,
        ),
      );
      expect(conflictResult.isFailure, isTrue);
      expect(conflictResult.detection.hasConflict, isTrue);
      expect(
        conflictResult.failureReason,
        SmsParseFailureReason.unsupportedBankFormat,
      );

      final SmsParseResult hnbAlert = parser.parseIncomingNotification(
        IncomingSmsNotification(
          notificationKey: 'hnb_deferred',
          packageName: 'com.google.android.apps.messaging',
          sender: 'HNB',
          body:
              'HNB SMS ALERT: PURCHASE, Debit account:1980***9498,'
              'Location:SUPER MART, LK,Amount(Approx.):4530.00 LKR,'
              'Av.Bal:7792.66 LKR,Date:16.11.26,Time:20:33, Hot Line:0112462462',
          receivedAt: receivedAt,
        ),
      );
      expect(hnbAlert.isFailure, isTrue);
      expect(hnbAlert.detection.format, SmsBankFormat.hattonNationalBank);
      expect(
        hnbAlert.failureReason,
        SmsParseFailureReason.unsupportedBankFormat,
      );
    });

    test(
      'rejects Sampath Vishwa OTP without producing a transaction and defers '
      "People's Bank, PABC, and Seylan alerts without generic fallback",
      () {
        const String sampathOtp =
            'Sampath Vishwa OTP [REDACTED] to transfer LKR 500.00';
        final SmsParseResult sampathDirect = parser.parse(message: sampathOtp);
        expect(sampathDirect.isFailure, isTrue);
        expect(sampathDirect.detection.format, SmsBankFormat.sampathBank);
        expect(
          sampathDirect.failureReason,
          SmsParseFailureReason.nonTransactionMessage,
        );
        expect(sampathDirect.transaction, isNull);

        final SmsParseResult sampathLive = parser.parseIncomingNotification(
          IncomingSmsNotification(
            notificationKey: 'sampath_otp_live',
            packageName: 'com.google.android.apps.messaging',
            sender: '+94770000001',
            body: sampathOtp,
            receivedAt: receivedAt,
          ),
        );
        expect(sampathLive.isFailure, isTrue);
        expect(sampathLive.detection.format, SmsBankFormat.sampathBank);
        expect(
          sampathLive.failureReason,
          SmsParseFailureReason.nonTransactionMessage,
        );
        expect(sampathLive.transaction, isNull);

        final List<({String id, SmsBankFormat expectedFormat, String body})>
        deferredCases = [
          (
            id: 'pb_deferred',
            expectedFormat: SmsBankFormat.peoplesBank,
            body:
                'Dear Sir/Madam, Your A/C 053-2001****18 has been debited by '
                'Rs. 530.00 (ATM @13:55 04/09/2026 at KATUBEDDA).'
                '[Av_Bal: Rs. 91063.63 as of SMS]',
          ),
          (
            id: 'pabc_deferred',
            expectedFormat: SmsBankFormat.panAsiaBank,
            body:
                'Yr A/C **1000 Debited  Rs. 3,935.00:'
                '[CEFTOUT/6010/0004681906/shoe rack and ba/CFT] on 23-11 '
                '20:56:40\nAs of available bal :Rs. 21,394.56 -0114667222',
          ),
          (
            id: 'seylan_deferred',
            expectedFormat: SmsBankFormat.seylanBank,
            body:
                'Your Account 036012815850120 was debited by LKR 9,500.00 '
                'DEBIT - IB CEFTS on 31/01/2024 01:37:45 PM. Thank you. '
                'SEYLAN SMS ALERT',
          ),
        ];

        for (final item in deferredCases) {
          final SmsParseResult direct = parser.parse(message: item.body);
          expect(direct.isFailure, isTrue, reason: item.id);
          expect(direct.detection.format, item.expectedFormat, reason: item.id);
          expect(
            direct.failureReason,
            SmsParseFailureReason.unsupportedBankFormat,
            reason: item.id,
          );
          expect(direct.transaction, isNull, reason: item.id);

          final SmsParseResult live = parser.parseIncomingNotification(
            IncomingSmsNotification(
              notificationKey: item.id,
              packageName: 'com.google.android.apps.messaging',
              sender: '+94770000002',
              body: item.body,
              receivedAt: receivedAt,
            ),
          );
          expect(live.isFailure, isTrue, reason: item.id);
          expect(live.detection.format, item.expectedFormat, reason: item.id);
          expect(
            live.failureReason,
            SmsParseFailureReason.unsupportedBankFormat,
            reason: item.id,
          );
          expect(live.transaction, isNull, reason: item.id);
        }
      },
    );

    test(
      'rejects Commercial Bank card purchase with invalid calendar date',
      () {
        const String invalidDatePurchase =
            'Dear Cardholder, Purchase at My Fees lk Visa Master COLOMBO 01 LK '
            'for LKR 22,500.00 on 31/02/26 08:09 PM has been authorised on '
            'your debit card ending #**.';

        final SmsParseResult direct = parser.parse(
          message: invalidDatePurchase,
        );
        expect(direct.isFailure, isTrue);
        expect(direct.detection.format, SmsBankFormat.commercialBankOfCeylon);
        expect(
          direct.failureReason,
          SmsParseFailureReason.unsupportedBankFormat,
        );
        expect(direct.transaction, isNull);

        final SmsParseResult live = parser.parseIncomingNotification(
          IncomingSmsNotification(
            notificationKey: 'comb_invalid_date',
            packageName: 'com.google.android.apps.messaging',
            sender: '+94770000003',
            body: invalidDatePurchase,
            receivedAt: receivedAt,
          ),
        );
        expect(live.isFailure, isTrue);
        expect(live.detection.format, SmsBankFormat.commercialBankOfCeylon);
        expect(live.failureReason, SmsParseFailureReason.unsupportedBankFormat);
        expect(live.transaction, isNull);
      },
    );
  });
}
