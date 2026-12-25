import 'package:flutter_test/flutter_test.dart';

import 'package:finance_app/sms_parser/data/mock_sms_samples.dart';
import 'package:finance_app/sms_parser/domain/models/incoming_sms_notification.dart';
import 'package:finance_app/sms_parser/domain/models/parsed_sms_transaction.dart';
import 'package:finance_app/sms_parser/domain/models/sms_bank_format.dart';
import 'package:finance_app/sms_parser/domain/services/bank_format_detector.dart';
import 'package:finance_app/sms_parser/domain/services/sms_transaction_parser.dart';
import 'package:finance_app/sms_parser/domain/services/sms_transaction_validator.dart';

MockSmsSample _sampleById(String id) {
  return MockSmsSamples.all.firstWhere(
    (MockSmsSample sample) => sample.id == id,
  );
}

void main() {
  // Explicitly opt into development content-based detection (with open-sender
  // fallback disabled) for existing 7-bank template & sample regression tests.
  const SmsTransactionParser parser = SmsTransactionParser.development(
    allowOpenSenderFallback: false,
  );
  const SmsTransactionParser openSenderParser =
      SmsTransactionParser.development();

  group('SmsTransactionParser mock samples', () {
    test('parses all supported bank mock samples cleanly', () {
      final List<
        ({
          String id,
          SmsBankFormat bankFormat,
          String bankName,
          SmsTransactionType transactionType,
          int amountMinor,
          String currency,
          String accountReference,
          String description,
          int? availableBalanceMinor,
          DateTime? occurredAt,
        })
      >
      cases = [
        (
          id: 'sms_hnb_purchase',
          bankFormat: SmsBankFormat.hattonNationalBank,
          bankName: 'Hatton National Bank (HNB)',
          transactionType: SmsTransactionType.debit,
          amountMinor: 453000,
          currency: 'LKR',
          accountReference: '1980***9498',
          description: 'SUPER MART, LK',
          availableBalanceMinor: 779266,
          occurredAt: DateTime(2026, 11, 16, 20, 33),
        ),
        (
          id: 'sms_pb_cdm_credit',
          bankFormat: SmsBankFormat.peoplesBank,
          bankName: "People's Bank (PB)",
          transactionType: SmsTransactionType.credit,
          amountMinor: 100000,
          currency: 'LKR',
          accountReference: '053-2001****18',
          description: 'CDM · Nawalapitiya',
          availableBalanceMinor: 9159363,
          occurredAt: DateTime(2026, 9, 4, 9, 20),
        ),
        (
          id: 'sms_sampath_atm_debit',
          bankFormat: SmsBankFormat.sampathBank,
          bankName: 'Sampath Bank (SAMP)',
          transactionType: SmsTransactionType.debit,
          amountMinor: 143000,
          currency: 'LKR',
          accountReference: '8122',
          description: 'ATM · ICBS CASH SET',
          availableBalanceMinor: null,
          occurredAt: DateTime(2026, 11, 3, 7, 52, 49),
        ),
        (
          id: 'sms_sampath_credit',
          bankFormat: SmsBankFormat.sampathBank,
          bankName: 'Sampath Bank (SAMP)',
          transactionType: SmsTransactionType.credit,
          amountMinor: 300000,
          currency: 'LKR',
          accountReference: '8122',
          description: 'paari kandy',
          availableBalanceMinor: null,
          occurredAt: DateTime(2026, 11, 9, 11, 52, 49),
        ),
        (
          id: 'sms_boc_debit',
          bankFormat: SmsBankFormat.bankOfCeylon,
          bankName: 'Bank of Ceylon (BOC)',
          transactionType: SmsTransactionType.debit,
          amountMinor: 270000,
          currency: 'LKR',
          accountReference: 'XXXXXXXXXX906',
          description: 'Online Transfer',
          availableBalanceMinor: 577913,
          occurredAt: null,
        ),
        (
          id: 'sms_comb_card_purchase',
          bankFormat: SmsBankFormat.commercialBankOfCeylon,
          bankName: 'Commercial Bank of Ceylon (COMB)',
          transactionType: SmsTransactionType.debit,
          amountMinor: 2250000,
          currency: 'LKR',
          accountReference: '#**',
          description: 'My Fees lk · COLOMBO 01 LK',
          availableBalanceMinor: null,
          occurredAt: DateTime(2026, 7, 15, 20, 9),
        ),
        (
          id: 'sms_pabc_ceft_debit',
          bankFormat: SmsBankFormat.panAsiaBank,
          bankName: 'Pan Asia Banking Corporation (PABC)',
          transactionType: SmsTransactionType.debit,
          amountMinor: 393500,
          currency: 'LKR',
          accountReference: '**1000',
          description: 'CEFTOUT/6010/0004681906/shoe rack and ba/CFT',
          availableBalanceMinor: 2139456,
          occurredAt: null,
        ),
        (
          id: 'sms_seylan_debit',
          bankFormat: SmsBankFormat.seylanBank,
          bankName: 'Seylan Bank',
          transactionType: SmsTransactionType.debit,
          amountMinor: 950000,
          currency: 'LKR',
          accountReference: '036012815850120',
          description: 'IB CEFTS',
          availableBalanceMinor: null,
          occurredAt: DateTime(2024, 1, 31, 13, 37, 45),
        ),
      ];

      for (final testCase in cases) {
        final MockSmsSample sample = _sampleById(testCase.id);
        final SmsParseResult result = parser.parseSample(sample);

        expect(result.isSuccess, isTrue, reason: testCase.id);
        expect(
          result.detection.format,
          testCase.bankFormat,
          reason: testCase.id,
        );
        final ParsedSmsTransaction tx = result.transaction!;
        expect(tx.bankFormat, testCase.bankFormat, reason: testCase.id);
        expect(tx.bankName, testCase.bankName, reason: testCase.id);
        expect(
          tx.transactionType,
          testCase.transactionType,
          reason: testCase.id,
        );
        expect(tx.amountMinor, testCase.amountMinor, reason: testCase.id);
        expect(
          tx.resolvedAmountMinor,
          testCase.amountMinor,
          reason: testCase.id,
        );
        expect(tx.currency, testCase.currency, reason: testCase.id);
        expect(
          tx.accountReference,
          testCase.accountReference,
          reason: testCase.id,
        );
        expect(tx.description, testCase.description, reason: testCase.id);
        expect(
          tx.availableBalanceMinor,
          testCase.availableBalanceMinor,
          reason: testCase.id,
        );
        if (testCase.availableBalanceMinor == null) {
          expect(tx.availableBalance, isNull, reason: testCase.id);
        }
        expect(tx.occurredAt, testCase.occurredAt, reason: testCase.id);
        expect(tx.rawSms, sample.message, reason: testCase.id);
      }
    });

    test('fails cleanly on incomplete/malformed SMS', () {
      final MockSmsSample sample = _sampleById('sms_malformed');
      final SmsParseResult result = parser.parseSample(sample);

      expect(result.isFailure, isTrue);
      expect(result.transaction, isNull);
      expect(result.detection.format, SmsBankFormat.bankOfCeylon);
      expect(result.failureReason, SmsParseFailureReason.missingAmount);
    });

    test('fails cleanly on unknown bank format and removed fictional SMS', () {
      final MockSmsSample sample = _sampleById('sms_unknown_format');
      final SmsParseResult result = parser.parseSample(sample);

      expect(result.isFailure, isTrue);
      expect(result.transaction, isNull);
      expect(result.detection.format, SmsBankFormat.unknown);
      expect(result.failureReason, SmsParseFailureReason.unsupportedBankFormat);

      for (final String removedFictional in const [
        'Lanka Crest Bank: A/C ****4102 debited by LKR 4,850.00 on 2026-11-18 14:22 at Green Valley Mart.',
        'Serendib Trust: Your Acct XX-7890 has been credited with Rs. 85,000.00 on 18/11/2026 09:05 - Salary.',
        'Ceylon Horizon Bank: ATM Cash Withdrawal of LKR 10,000.00 on 19-Nov-2026 17:40.',
      ]) {
        final SmsParseResult fictionalResult = parser.parse(
          message: removedFictional,
        );
        expect(fictionalResult.isFailure, isTrue, reason: removedFictional);
        expect(fictionalResult.detection.format, SmsBankFormat.unknown);
        expect(
          fictionalResult.failureReason,
          SmsParseFailureReason.unsupportedBankFormat,
        );
      }
    });
  });

  group('SmsTransactionParser edge cases', () {
    final DateTime edgeNow = DateTime(2026, 11, 25, 10, 0);

    test('excludes available balance when transaction amount is missing', () {
      final SmsParseResult result = openSenderParser.parseIncomingNotification(
        IncomingSmsNotification(
          notificationKey: 'edge_missing_amt',
          packageName: 'com.google.android.apps.messaging',
          sender: 'ShopPay',
          body:
              'ShopPay: A/C ****4102 debited at Green Valley Mart. '
              'Avl Bal: LKR 52,150.00.',
          receivedAt: edgeNow,
        ),
      );

      expect(result.isFailure, isTrue);
      expect(result.transaction, isNull);
      expect(result.failureReason, SmsParseFailureReason.missingAmount);
    });

    test(
      'does not mistake numeric reference numbers for account ref or amount',
      () {
        final SmsParseResult result = openSenderParser
            .parseIncomingNotification(
              IncomingSmsNotification(
                notificationKey: 'edge_ref_num',
                packageName: 'com.google.android.apps.messaging',
                sender: 'Brightline',
                body:
                    'Brightline: Incoming transfer of USD 125.00 received '
                    'from Brightline Labs on 2026-11-24 10:15. Ref: 445566.',
                receivedAt: edgeNow,
              ),
            );

        expect(result.isSuccess, isTrue);
        final ParsedSmsTransaction tx = result.transaction!;
        expect(tx.amount, 125.0);
        expect(tx.accountReference, isNull);
      },
    );

    test('falls back to notification timestamp for invalid calendar dates in open-sender alerts', () {
      final SmsParseResult result = openSenderParser.parseIncomingNotification(
        IncomingSmsNotification(
          notificationKey: 'edge_invalid_date',
          packageName: 'com.google.android.apps.messaging',
          sender: 'Starlight',
          body:
              'Starlight: Bill payment of Rs 900.00 to Starlight Telecom '
              'completed on 31/02/2026 08:30.',
          receivedAt: edgeNow,
        ),
      );

      expect(result.isSuccess, isTrue);
      expect(result.transaction!.occurredAt, edgeNow);
    });

    test('fails cleanly on empty or whitespace-only messages', () {
      final SmsParseResult empty = parser.parse(sender: 'BOC', message: '');
      expect(empty.isFailure, isTrue);
      expect(empty.failureReason, SmsParseFailureReason.emptyInput);

      final SmsParseResult spaces = parser.parse(message: '   \n\t ');
      expect(spaces.isFailure, isTrue);
      expect(spaces.failureReason, SmsParseFailureReason.emptyInput);
    });

    test('produces deterministic IDs and supports custom idGenerator', () {
      final MockSmsSample sample = _sampleById('sms_hnb_purchase');
      final SmsParseResult first = parser.parseSample(sample);
      final SmsParseResult second = parser.parseSample(sample);

      expect(first.transaction!.id, second.transaction!.id);
      expect(first.transaction!.id, startsWith('sms_tx_'));

      final SmsTransactionParser customParser =
          SmsTransactionParser.development(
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

    test('SYNTHETIC unsupported BOC card/POS, foreign-currency, fee, and reversal alerts fail closed without misclassifying or assuming LKR', () {
      const List<String> syntheticUnsupportedCases = [
        // SYNTHETIC Card/POS purchase format (no real BOC capture available yet).
        'BOC Card Alert: Purchase at SuperMart for LKR 3,500.00 on Card ****1234.',
        // SYNTHETIC USD foreign-currency transfer.
        'Online Transfer Debit USD 25.00 From A/C No XXXXXXXXXX906. Balance available USD 100.00 - Thank you for banking with BOC',
        // SYNTHETIC EUR foreign-currency transfer.
        'Online Transfer Debit EUR 50.00 From A/C No XXXXXXXXXX906. Balance available EUR 200.00 - Thank you for banking with BOC',
        // SYNTHETIC fee debit alert.
        'Annual Fee Debit Rs 1,500.00 From A/C No XXXXXXXXXX906. Balance available Rs 4279.13 - Thank you for banking with BOC',
        // SYNTHETIC reversal / refund alert.
        'Transaction Reversal Credit Rs 2,700.00 To A/C No XXXXXXXXXX906. Balance available Rs 8479.13 - Thank you for banking with BOC',
      ];

      for (final String syntheticSms in syntheticUnsupportedCases) {
        final SmsParseResult res = parser.parse(
          sender: 'BOC',
          message: syntheticSms,
        );
        expect(res.isFailure, isTrue, reason: syntheticSms);
        expect(res.transaction, isNull, reason: syntheticSms);
        expect(
          res.failureReason,
          SmsParseFailureReason.unsupportedBankFormat,
          reason: syntheticSms,
        );
      }

      // Declined BOC notice -> nonTransactionMessage.
      final SmsParseResult declined = parser.parse(
        sender: 'BOC',
        message: 'Online Transfer Debit Rs 2700.00 From A/C No XXXXXXXXXX906 - Declined.',
      );
      expect(declined.isFailure, isTrue);
      expect(
        declined.failureReason,
        SmsParseFailureReason.nonTransactionMessage,
      );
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
          sender: 'CardAlert',
          body: 'CardAlert: A/C ****4102 debited by LKR 500.00 at Tea Stop.',
          expectedRef: '****4102',
        ),
        (
          sender: 'PayAlert',
          body: 'PayAlert: Your Acct XX-7890 credited Rs. 1,000.00 - Bonus.',
          expectedRef: 'XX-7890',
        ),
        (
          sender: 'BOC',
          body:
              'Online Transfer Debit Rs 2700.00 From Account No XXXXXXXXXX906.',
          expectedRef: 'XXXXXXXXXX906',
        ),
        (
          sender: 'CardAlert',
          body: 'CardAlert: Purchase of USD 15.00 on Card •••• 6541 at Cafe.',
          expectedRef: '•••• 6541',
        ),
      ];

      for (final item in cases) {
        final SmsParseResult result = openSenderParser
            .parseIncomingNotification(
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
      final SmsParseResult refResult = openSenderParser
          .parseIncomingNotification(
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

      final SmsParseResult unmaskedCard = openSenderParser
          .parseIncomingNotification(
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

      final SmsParseResult unfamiliarHnb = parser.parseIncomingNotification(
        IncomingSmsNotification(
          notificationKey: 'hnb_unfamiliar',
          packageName: 'com.google.android.apps.messaging',
          sender: '+94770000000',
          body:
              'Hatton National Bank: Your statement for Rs. 4,530.00 is ready. '
              'Hot Line:0112462462',
          receivedAt: receivedAt,
        ),
      );
      expect(unfamiliarHnb.isFailure, isTrue);
      expect(unfamiliarHnb.detection.format, SmsBankFormat.hattonNationalBank);
      expect(
        unfamiliarHnb.failureReason,
        SmsParseFailureReason.unsupportedBankFormat,
      );
    });

    test('rejects Sampath Vishwa OTP and defers Sampath alerts without '
        'generic fallback', () {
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

      const String sampathTransferBody =
          'Sampath Bank: Your A/C ****1122 debited Rs. 2,500.00.';
      final SmsParseResult sampathMissingAmount = parser.parse(
        message: sampathTransferBody,
      );
      expect(sampathMissingAmount.isFailure, isTrue);
      expect(sampathMissingAmount.detection.format, SmsBankFormat.sampathBank);
      expect(
        sampathMissingAmount.failureReason,
        SmsParseFailureReason.unsupportedBankFormat,
      );
      expect(sampathMissingAmount.transaction, isNull);
    });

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

  group("SmsTransactionParser Phase 2D HNB and People's Bank parsing", () {
    final DateTime receivedAt = DateTime(2026, 12, 6, 10, 0);
    const SmsTransactionValidator validator = SmsTransactionValidator();

    test('classifies HNB Internet alerts as low-confidence unknown direction '
        'requiring review', () {
      const String googleOneSms =
          'HNB SMS ALERT:INTERNET, Account:1980***9498,'
          'Location:GOOGLE *Google One, US,Amount(Approx.):1600.00 LKR,'
          'Av.Bal:16774.57 LKR,Date:02.12.26,Time:16:10, Hot Line:0112462462';

      final SmsParseResult first = parser.parse(message: googleOneSms);
      expect(first.isSuccess, isTrue);
      expect(first.detection.format, SmsBankFormat.hattonNationalBank);
      final ParsedSmsTransaction tx1 = first.transaction!;
      expect(tx1.transactionType, SmsTransactionType.unknown);
      expect(tx1.amountMinor, 160000);
      expect(tx1.currency, 'LKR');
      expect(tx1.accountReference, '1980***9498');
      expect(tx1.availableBalanceMinor, 1677457);
      expect(tx1.occurredAt, DateTime(2026, 12, 2, 16, 10));
      expect(tx1.description, 'Internet · GOOGLE *Google One, US');
      expect(tx1.confidence, lessThan(validator.lowConfidenceThreshold));

      final SmsValidationResult validation1 = validator.validate(tx1);
      expect(validation1.isValid, isFalse);
      expect(validation1.hasWarnings, isTrue);

      const String uomSms =
          'HNB SMS ALERT:INTERNET, Account:1980***9498,'
          'Location:University of Moratuwa, LK,Amount(Approx.):100.00 LKR,'
          'Av.Bal:7592.66 LKR,Date:22.11.26,Time:11:28, Hot Line:0112462462';
      final SmsParseResult liveSecond = parser.parseIncomingNotification(
        IncomingSmsNotification(
          notificationKey: 'hnb_uom_live',
          packageName: 'com.google.android.apps.messaging',
          sender: '+94770000020',
          body: uomSms,
          receivedAt: receivedAt,
        ),
      );
      expect(liveSecond.isSuccess, isTrue);
      expect(liveSecond.detection.format, SmsBankFormat.hattonNationalBank);
      final ParsedSmsTransaction tx2 = liveSecond.transaction!;
      expect(tx2.transactionType, SmsTransactionType.unknown);
      expect(tx2.amountMinor, 10000);
      expect(tx2.availableBalanceMinor, 759266);
      expect(tx2.occurredAt, DateTime(2026, 11, 22, 11, 28));
      expect(tx2.description, 'Internet · University of Moratuwa, LK');
      expect(tx2.confidence, lessThan(validator.lowConfidenceThreshold));
      expect(validator.validate(tx2).isValid, isFalse);
    });

    test(
      'parses HNB reversal credit and purchase debit with exact minor units',
      () {
        const String reversalSms =
            'TRANSACTION REVERSAL, Credit account:1980**9498,'
            'Location:CANVA PAAAAHBED3FYRG4, US,Amount:300.00 LKR,'
            'Av.Bal:4744.58 LKR,Date:24.02.26,Time:22:33, Hot Line:0112462462';
        final SmsParseResult reversal = parser.parse(message: reversalSms);
        expect(reversal.isSuccess, isTrue);
        expect(reversal.detection.format, SmsBankFormat.hattonNationalBank);
        final ParsedSmsTransaction revTx = reversal.transaction!;
        expect(revTx.transactionType, SmsTransactionType.credit);
        expect(revTx.amountMinor, 30000);
        expect(revTx.currency, 'LKR');
        expect(revTx.accountReference, '1980**9498');
        expect(revTx.availableBalanceMinor, 474458);
        expect(revTx.occurredAt, DateTime(2026, 2, 24, 22, 33));
        expect(revTx.description, 'Reversal · CANVA PAAAAHBED3FYRG4, US');
        expect(validator.validate(revTx).isValid, isTrue);

        const String purchaseSms =
            'HNB SMS ALERT: PURCHASE, Debit account:1980***9498,'
            'Location:SUPER MART               , LK,'
            'Amount(Approx.):4530.00 LKR,Av.Bal:7792.66 LKR,'
            'Date:16.11.26,Time:20:33, Hot Line:0112462462';
        final SmsParseResult purchase = parser.parseIncomingNotification(
          IncomingSmsNotification(
            notificationKey: 'hnb_purchase_live',
            packageName: 'com.google.android.apps.messaging',
            sender: 'TEST',
            body: purchaseSms,
            receivedAt: receivedAt,
          ),
        );
        expect(purchase.isSuccess, isTrue);
        expect(purchase.detection.format, SmsBankFormat.hattonNationalBank);
        final ParsedSmsTransaction purTx = purchase.transaction!;
        expect(purTx.transactionType, SmsTransactionType.debit);
        expect(purTx.amountMinor, 453000);
        expect(purTx.accountReference, '1980***9498');
        expect(purTx.availableBalanceMinor, 779266);
        expect(purTx.occurredAt, DateTime(2026, 11, 16, 20, 33));
        expect(purTx.description, 'SUPER MART, LK');
        expect(validator.validate(purTx).isValid, isTrue);
      },
    );

    test('leaves generic received-money alert unsupported and rejects invalid HNB dates '
        'or sender/body conflicts', () {
      final SmsParseResult receivedMoney = parser.parse(
        message: 'You received LKR 10,850 from DHARINI T',
      );
      expect(receivedMoney.isFailure, isTrue);
      expect(receivedMoney.detection.format, SmsBankFormat.unknown);
      expect(
        receivedMoney.failureReason,
        SmsParseFailureReason.unsupportedBankFormat,
      );

      const String invalidDateHnb =
          'HNB SMS ALERT: PURCHASE, Debit account:1980***9498,'
          'Location:SUPER MART, LK,Amount(Approx.):4530.00 LKR,'
          'Av.Bal:7792.66 LKR,Date:31.02.26,Time:20:33, Hot Line:0112462462';
      final SmsParseResult invalidDate = parser.parse(message: invalidDateHnb);
      expect(invalidDate.isFailure, isTrue);
      expect(invalidDate.detection.format, SmsBankFormat.hattonNationalBank);
      expect(
        invalidDate.failureReason,
        SmsParseFailureReason.unsupportedBankFormat,
      );

      final SmsParseResult conflict = parser.parseIncomingNotification(
        IncomingSmsNotification(
          notificationKey: 'hnb_conflict',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body:
              'HNB SMS ALERT: PURCHASE, Debit account:1980***9498,'
              'Location:SUPER MART, LK,Amount(Approx.):4530.00 LKR,'
              'Av.Bal:7792.66 LKR,Date:16.11.26,Time:20:33, Hot Line:0112462462',
          receivedAt: receivedAt,
        ),
      );
      expect(conflict.isFailure, isTrue);
      expect(conflict.detection.hasConflict, isTrue);
      expect(
        conflict.failureReason,
        SmsParseFailureReason.unsupportedBankFormat,
      );
    });

    test("parses People's Bank CDM credit and ATM debit alerts with exact minor units", () {
      const String cdmSms =
          'Dear Sir/Madam, Your A/C 053-2001****18 has been Credited by '
          'Rs. 1000.00 (CDM @09:20 04/09/2026 at Nawalapitiya).'
          '[Av_Bal: Rs. 91593.63 as of SMS]';
      final SmsParseResult cdm = parser.parse(message: cdmSms);
      expect(cdm.isSuccess, isTrue);
      expect(cdm.detection.format, SmsBankFormat.peoplesBank);
      final ParsedSmsTransaction cdmTx = cdm.transaction!;
      expect(cdmTx.transactionType, SmsTransactionType.credit);
      expect(cdmTx.amountMinor, 100000);
      expect(cdmTx.currency, 'LKR');
      expect(cdmTx.accountReference, '053-2001****18');
      expect(cdmTx.availableBalanceMinor, 9159363);
      expect(cdmTx.occurredAt, DateTime(2026, 9, 4, 9, 20));
      expect(cdmTx.description, 'CDM · Nawalapitiya');
      expect(validator.validate(cdmTx).isValid, isTrue);

      const String atmSms =
          'Dear Sir/Madam, Your A/C 053-2001****18 has been debited by '
          'Rs. 530.00 (ATM @13:55 04/09/2026 at KATUBEDDA).'
          '[Av_Bal: Rs. 91063.63 as of SMS]';
      final SmsParseResult atm = parser.parseIncomingNotification(
        IncomingSmsNotification(
          notificationKey: 'pb_atm_live',
          packageName: 'com.google.android.apps.messaging',
          sender: '+94770000021',
          body: atmSms,
          receivedAt: receivedAt,
        ),
      );
      expect(atm.isSuccess, isTrue);
      expect(atm.detection.format, SmsBankFormat.peoplesBank);
      final ParsedSmsTransaction atmTx = atm.transaction!;
      expect(atmTx.transactionType, SmsTransactionType.debit);
      expect(atmTx.amountMinor, 53000);
      expect(atmTx.accountReference, '053-2001****18');
      expect(atmTx.availableBalanceMinor, 9106363);
      expect(atmTx.occurredAt, DateTime(2026, 9, 4, 13, 55));
      expect(atmTx.description, 'ATM · KATUBEDDA');
      expect(validator.validate(atmTx).isValid, isTrue);
    });

    test("rejects People's Bank OTP notifications and unfamiliar PB templates", () {
      const String pbOtp =
          "Please don't share this with anyone. මෙය කිසිවෙකු වෙත ලබා නොදෙන්න. "
          "இதை யாருடனும் பகிர வேண்டாம். use *** as OTP. [for People's Wave] "
          'Didn’t request? Call 1961.';
      final SmsParseResult directOtp = parser.parse(message: pbOtp);
      expect(directOtp.isFailure, isTrue);
      expect(directOtp.detection.format, SmsBankFormat.peoplesBank);
      expect(
        directOtp.failureReason,
        SmsParseFailureReason.nonTransactionMessage,
      );
      expect(directOtp.transaction, isNull);

      final SmsParseResult liveOtp = parser.parseIncomingNotification(
        IncomingSmsNotification(
          notificationKey: 'pb_otp_live',
          packageName: 'com.google.android.apps.messaging',
          sender: '+94770000022',
          body: pbOtp,
          receivedAt: receivedAt,
        ),
      );
      expect(liveOtp.isFailure, isTrue);
      expect(liveOtp.detection.format, SmsBankFormat.peoplesBank);
      expect(liveOtp.transaction, isNull);

      final SmsParseResult unfamiliarPb = parser.parse(
        message:
            "People's Bank: Scheduled maintenance for Rs. 500.00 fee waiver. "
            'Call 1961.',
      );
      expect(unfamiliarPb.isFailure, isTrue);
      expect(unfamiliarPb.detection.format, SmsBankFormat.peoplesBank);
      expect(
        unfamiliarPb.failureReason,
        SmsParseFailureReason.unsupportedBankFormat,
      );
    });

    test(
      "parses People's Bank LankaPay transfer without treating destination A/C "
      'as source accountReference',
      () {
        const String lankaPaySms =
            'LANKAPAY - ONLINE Transfer of LKR 7000.00 to A/C 8**095 on '
            '2026-09-22 09:07 Ref 2609221687633134 is successful. '
            'CallCentre 1961.';

        final SmsParseResult direct = parser.parse(message: lankaPaySms);
        expect(direct.isSuccess, isTrue);
        expect(direct.detection.format, SmsBankFormat.peoplesBank);
        final ParsedSmsTransaction tx = direct.transaction!;
        expect(tx.transactionType, SmsTransactionType.debit);
        expect(tx.amountMinor, 700000);
        expect(tx.currency, 'LKR');
        expect(tx.occurredAt, DateTime(2026, 9, 22, 9, 7));
        expect(tx.accountReference, isNull);
        expect(tx.availableBalanceMinor, isNull);
        expect(tx.description, contains('8**095'));
        expect(tx.description, contains('2609221687633134'));
        expect(validator.validate(tx).isValid, isTrue);
      },
    );
  });

  group('SmsTransactionParser Phase 2E PABC and Seylan Bank parsing', () {
    const SmsTransactionValidator validator = SmsTransactionValidator();

    test('parses PABC CEFTOUT debit and interest credit with optional balance '
        'and notification-year resolution', () {
      const String ceftDebitSms =
          'Yr A/C **1000 Debited  Rs. 3,935.00:'
          '[CEFTOUT/6010/0004681906/shoe rack and ba/CFT] on 23-11 '
          '20:56:40\nAs of available bal :Rs. 21,394.56 -0114667222';

      final SmsParseResult ceftDirect = parser.parse(message: ceftDebitSms);
      expect(ceftDirect.isSuccess, isTrue);
      expect(ceftDirect.detection.format, SmsBankFormat.panAsiaBank);
      final ParsedSmsTransaction ceftTx = ceftDirect.transaction!;
      expect(ceftTx.transactionType, SmsTransactionType.debit);
      expect(ceftTx.amountMinor, 393500);
      expect(ceftTx.currency, 'LKR');
      expect(ceftTx.accountReference, '**1000');
      expect(ceftTx.availableBalanceMinor, 2139456);
      expect(
        ceftTx.description,
        'CEFTOUT/6010/0004681906/shoe rack and ba/CFT',
      );
      expect(ceftTx.occurredAt, isNull);
      expect(validator.validate(ceftTx).isValid, isTrue);

      final SmsParseResult ceftLive = parser.parseIncomingNotification(
        IncomingSmsNotification(
          notificationKey: 'pabc_ceft_live',
          packageName: 'com.google.android.apps.messaging',
          sender: '+94770000030',
          body: ceftDebitSms,
          receivedAt: DateTime(2026, 11, 23, 20, 56, 45),
        ),
      );
      expect(ceftLive.isSuccess, isTrue);
      expect(
        ceftLive.transaction!.occurredAt,
        DateTime(2026, 11, 23, 20, 56, 40),
      );

      const String interestCreditSms =
          'Yr A/C **1000 Credited  Rs. 411.92:'
          '[203011001000:Int.Pd:06-11-2026 to 20-11-2026] on 21-11 01:48:36\n'
          '-0114667222';

      final SmsParseResult interestDirect = parser.parse(
        message: interestCreditSms,
      );
      expect(interestDirect.isSuccess, isTrue);
      expect(interestDirect.detection.format, SmsBankFormat.panAsiaBank);
      final ParsedSmsTransaction intTx = interestDirect.transaction!;
      expect(intTx.transactionType, SmsTransactionType.credit);
      expect(intTx.amountMinor, 41192);
      expect(intTx.accountReference, '**1000');
      expect(intTx.availableBalanceMinor, isNull);
      expect(intTx.description, '203011001000:Int.Pd:06-11-2026 to 20-11-2026');
      expect(intTx.occurredAt, isNull);

      final SmsParseResult interestLive = parser.parseIncomingNotification(
        IncomingSmsNotification(
          notificationKey: 'pabc_int_live',
          packageName: 'com.google.android.apps.messaging',
          sender: '+94770000031',
          body: interestCreditSms,
          receivedAt: DateTime(2026, 11, 21, 1, 49),
        ),
      );
      expect(interestLive.isSuccess, isTrue);
      expect(
        interestLive.transaction!.occurredAt,
        DateTime(2026, 11, 21, 1, 48, 36),
      );
    });

    test('prefers PABC inner transaction timestamp over notification timestamp and '
        'resolves year-boundary alerts accurately', () {
      const String crtrAtmCreditSms =
          'Yr A/C **1000 Credited  Rs. 6,000.00:'
          '[CRTR/000000184785/24-11-2026 11:20:56/ATM] on 24-11 11:24:04\n'
          'As of available bal :Rs. 27,394.56 -0114667222';

      final SmsParseResult direct = parser.parse(message: crtrAtmCreditSms);
      expect(direct.isSuccess, isTrue);
      expect(direct.detection.format, SmsBankFormat.panAsiaBank);
      final ParsedSmsTransaction tx = direct.transaction!;
      expect(tx.transactionType, SmsTransactionType.credit);
      expect(tx.amountMinor, 600000);
      expect(tx.availableBalanceMinor, 2739456);
      expect(tx.accountReference, '**1000');
      expect(tx.description, 'CRTR/000000184785/24-11-2026 11:20:56/ATM');
      expect(tx.occurredAt, DateTime(2026, 11, 24, 11, 20, 56));
      expect(validator.validate(tx).isValid, isTrue);

      // Dec 31 transaction delivered on Jan 1 must resolve to previous year.
      const String dec31Sms =
          'Yr A/C **1000 Debited  Rs. 1,250.00:[POS/YEAREND] on 31-12 '
          '23:59:50\nAs of available bal :Rs. 10,000.00 -0114667222';
      final SmsParseResult dec31Result = parser.parseIncomingNotification(
        IncomingSmsNotification(
          notificationKey: 'pabc_year_back',
          packageName: 'com.google.android.apps.messaging',
          sender: '+94770000032',
          body: dec31Sms,
          receivedAt: DateTime(2027, 1, 1, 0, 0, 15),
        ),
      );
      expect(dec31Result.isSuccess, isTrue);
      expect(
        dec31Result.transaction!.occurredAt,
        DateTime(2026, 12, 31, 23, 59, 50),
      );

      // Jan 1 transaction with device clock still on Dec 31 resolves forward.
      const String jan1Sms =
          'Yr A/C **1000 Debited  Rs. 250.00:[POS/NEWYEAR] on 01-01 '
          '00:00:10\n-0114667222';
      final SmsParseResult jan1Result = parser.parseIncomingNotification(
        IncomingSmsNotification(
          notificationKey: 'pabc_year_forward',
          packageName: 'com.google.android.apps.messaging',
          sender: '+94770000033',
          body: jan1Sms,
          receivedAt: DateTime(2026, 12, 31, 23, 59, 55),
        ),
      );
      expect(jan1Result.isSuccess, isTrue);
      expect(
        jan1Result.transaction!.occurredAt,
        DateTime(2027, 1, 1, 0, 0, 10),
      );
    });

    test(
      'parses Seylan Bank debit with full account number and AM/PM timestamp',
      () {
        const String seylanDebitSms =
            'Your Account 036012815850120 was debited by LKR 9,500.00 '
            'DEBIT - IB CEFTS on 31/01/2024 01:37:45 PM. Thank you. '
            'SEYLAN SMS ALERT';

        final SmsParseResult direct = parser.parse(message: seylanDebitSms);
        expect(direct.isSuccess, isTrue);
        expect(direct.detection.format, SmsBankFormat.seylanBank);
        final ParsedSmsTransaction tx = direct.transaction!;
        expect(tx.transactionType, SmsTransactionType.debit);
        expect(tx.amountMinor, 950000);
        expect(tx.currency, 'LKR');
        expect(tx.accountReference, '036012815850120');
        expect(tx.availableBalanceMinor, isNull);
        expect(tx.description, 'IB CEFTS');
        expect(tx.occurredAt, DateTime(2024, 1, 31, 13, 37, 45));
        expect(validator.validate(tx).isValid, isTrue);

        final SmsParseResult live = parser.parseIncomingNotification(
          IncomingSmsNotification(
            notificationKey: 'seylan_debit_live',
            packageName: 'com.google.android.apps.messaging',
            sender: 'TEST',
            body: seylanDebitSms,
            receivedAt: DateTime(2024, 1, 31, 13, 38),
          ),
        );
        expect(live.isSuccess, isTrue);
        expect(live.transaction!.occurredAt, DateTime(2024, 1, 31, 13, 37, 45));
        expect(live.transaction!.accountReference, '036012815850120');

        const String seylanCreditSms =
            'Your Account 036012815850120 was credited by LKR 12,500.00 '
            'CREDIT - SLIPS TRANSFER on 02/02/2024 09:15:30 AM. Thank you. '
            'SEYLAN SMS ALERT';
        final SmsParseResult creditResult = parser.parse(
          message: seylanCreditSms,
        );
        expect(creditResult.isSuccess, isTrue);
        expect(creditResult.detection.format, SmsBankFormat.seylanBank);
        expect(
          creditResult.transaction!.transactionType,
          SmsTransactionType.credit,
        );
        expect(creditResult.transaction!.amountMinor, 1250000);
        expect(creditResult.transaction!.description, 'SLIPS TRANSFER');
        expect(
          creditResult.transaction!.occurredAt,
          DateTime(2024, 2, 2, 9, 15, 30),
        );
        expect(validator.validate(creditResult.transaction!).isValid, isTrue);

        const String contradictingCredit =
            'Your Account 036012815850120 was credited by LKR 9,500.00 '
            'DEBIT - IB CEFTS on 31/01/2024 01:37:45 PM. Thank you. '
            'SEYLAN SMS ALERT';
        final SmsParseResult contradicted = parser.parse(
          message: contradictingCredit,
        );
        expect(contradicted.isFailure, isTrue);
        expect(
          contradicted.failureReason,
          SmsParseFailureReason.unsupportedBankFormat,
        );
      },
    );

    test(
      'rejects Seylan Bank app update, login notifications, invalid dates, '
      'malformed amounts, unfamiliar templates, and sender/body conflicts',
      () {
        const String seylanUpdateSms =
            'Dear Valued Customer, We kindly request you to update your Seylan '
            'Mobile Banking Android app today to guarantee uninterrupted '
            'service. Your cooperation is greatly appreciated. Please visit '
            'the Google Play Store to complete the update. Thank you!';
        final SmsParseResult updateResult = parser.parseIncomingNotification(
          IncomingSmsNotification(
            notificationKey: 'seylan_update',
            packageName: 'com.google.android.apps.messaging',
            sender: '+94770000034',
            body: seylanUpdateSms,
            receivedAt: DateTime(2024, 5, 28, 12, 0),
          ),
        );
        expect(updateResult.isFailure, isTrue);
        expect(updateResult.detection.format, SmsBankFormat.seylanBank);
        expect(
          updateResult.failureReason,
          SmsParseFailureReason.nonTransactionMessage,
        );
        expect(updateResult.transaction, isNull);

        const String seylanLoginSms =
            'Dear MASTER SILVA, You have logged in to Seylan Online '
            'Banking/Mobile Banking at 18:44 Hrs. (+5.30 GMT) on 2024-05-28 '
            'Not you? Call us on +94112008888';
        final SmsParseResult loginResult = parser.parse(
          message: seylanLoginSms,
        );
        expect(loginResult.isFailure, isTrue);
        expect(loginResult.detection.format, SmsBankFormat.seylanBank);
        expect(
          loginResult.failureReason,
          SmsParseFailureReason.nonTransactionMessage,
        );
        expect(loginResult.transaction, isNull);

        final SmsParseResult invalidSeylanDate = parser.parse(
          message:
              'Your Account 036012815850120 was debited by LKR 9,500.00 '
              'DEBIT - IB CEFTS on 31/02/2024 01:37:45 PM. Thank you. '
              'SEYLAN SMS ALERT',
        );
        expect(invalidSeylanDate.isFailure, isTrue);
        expect(
          invalidSeylanDate.failureReason,
          SmsParseFailureReason.unsupportedBankFormat,
        );

        final SmsParseResult malformedPabcAmount = parser.parse(
          message:
              'Yr A/C **1000 Debited  Rs. 1,00.00:[CEFTOUT/1] on 23-11 '
              '20:56:40\nAs of available bal :Rs. 21,394.56 -0114667222',
        );
        expect(malformedPabcAmount.isFailure, isTrue);
        expect(malformedPabcAmount.detection.format, SmsBankFormat.panAsiaBank);
        expect(
          malformedPabcAmount.failureReason,
          SmsParseFailureReason.missingAmount,
        );

        final SmsParseResult invalidPabcDate = parser.parse(
          message:
              'Yr A/C **1000 Credited  Rs. 6,000.00:'
              '[CRTR/000000184785/31-02-2026 11:20:56/ATM] on 24-11 11:24:04\n'
              'As of available bal :Rs. 27,394.56 -0114667222',
        );
        expect(invalidPabcDate.isFailure, isTrue);
        expect(
          invalidPabcDate.failureReason,
          SmsParseFailureReason.unsupportedBankFormat,
        );

        final SmsParseResult unfamiliarPabc = parser.parse(
          message:
              'Pan Asia Bank: Your fee notice of Rs. 500.00 is ready. '
              '-0114667222',
        );
        expect(unfamiliarPabc.isFailure, isTrue);
        expect(unfamiliarPabc.detection.format, SmsBankFormat.panAsiaBank);
        expect(
          unfamiliarPabc.failureReason,
          SmsParseFailureReason.unsupportedBankFormat,
        );

        final SmsParseResult pabcConflict = parser.parseIncomingNotification(
          IncomingSmsNotification(
            notificationKey: 'pabc_conflict',
            packageName: 'com.google.android.apps.messaging',
            sender: 'BOC',
            body:
                'Yr A/C **1000 Debited  Rs. 3,935.00:[CEFTOUT/6010] on 23-11 '
                '20:56:40\n-0114667222',
            receivedAt: DateTime(2026, 11, 23, 21, 0),
          ),
        );
        expect(pabcConflict.isFailure, isTrue);
        expect(pabcConflict.detection.hasConflict, isTrue);
        expect(
          pabcConflict.failureReason,
          SmsParseFailureReason.unsupportedBankFormat,
        );
      },
    );
  });

  group('SmsTransactionParser Phase 2F Sampath Bank parsing', () {
    final SmsTransactionValidator validator = SmsTransactionValidator(
      clock: () => DateTime(2026, 12, 9, 12, 0),
    );
    final DateTime fallbackReceivedAt = DateTime(2026, 11, 10, 15, 0);

    test('parses Sampath ATM debit and single/multi-word credits via parse and '
        'parseIncomingNotification with exact minor units and validation', () {
      const String atmDebitSms =
          'LKR 1,430.00 debited from AC 8122 via ATM at ICBS CASH SET '
          '03/11/2026 07:52:49 To Inq Call 0112303050 Get protected '
          '-Do not Share OTP';
      const String singleWordCreditSms =
          'LKR 1,975.00 credited to AC 8122 for paari '
          '04/11/2026 12:12:41 To Inq Call 0112303050 Get protected '
          '-Do not Share OTP';
      const String multiWordCreditSms =
          'LKR 3,000.00 credited to AC 8122 for paari kandy '
          '09/11/2026 11:52:49 To Inq Call 0112303050 Get protected '
          '-Do not Share OTP';

      final List<
        ({
          String key,
          String sms,
          SmsTransactionType expectedType,
          int expectedMinor,
          String expectedDescription,
          DateTime expectedOccurredAt,
        })
      >
      cases = [
        (
          key: 'sampath_atm_debit',
          sms: atmDebitSms,
          expectedType: SmsTransactionType.debit,
          expectedMinor: 143000,
          expectedDescription: 'ATM · ICBS CASH SET',
          expectedOccurredAt: DateTime(2026, 11, 3, 7, 52, 49),
        ),
        (
          key: 'sampath_credit_single',
          sms: singleWordCreditSms,
          expectedType: SmsTransactionType.credit,
          expectedMinor: 197500,
          expectedDescription: 'paari',
          expectedOccurredAt: DateTime(2026, 11, 4, 12, 12, 41),
        ),
        (
          key: 'sampath_credit_multi',
          sms: multiWordCreditSms,
          expectedType: SmsTransactionType.credit,
          expectedMinor: 300000,
          expectedDescription: 'paari kandy',
          expectedOccurredAt: DateTime(2026, 11, 9, 11, 52, 49),
        ),
      ];

      for (final testCase in cases) {
        final SmsParseResult direct = parser.parse(message: testCase.sms);
        expect(direct.isSuccess, isTrue, reason: testCase.key);
        expect(direct.detection.format, SmsBankFormat.sampathBank);
        final ParsedSmsTransaction tx = direct.transaction!;
        expect(tx.bankName, 'Sampath Bank (SAMP)');
        expect(tx.bankFormat, SmsBankFormat.sampathBank);
        expect(tx.transactionType, testCase.expectedType);
        expect(tx.currency, 'LKR');
        expect(tx.amountMinor, testCase.expectedMinor);
        expect(tx.resolvedAmountMinor, testCase.expectedMinor);
        expect(tx.accountReference, '8122');
        expect(tx.description, testCase.expectedDescription);
        expect(tx.occurredAt, testCase.expectedOccurredAt);
        expect(tx.availableBalance, isNull);
        expect(tx.availableBalanceMinor, isNull);
        expect(tx.rawSms, testCase.sms);

        final SmsValidationResult validation = validator.validate(tx);
        expect(validation.isValid, isTrue, reason: testCase.key);
        expect(validation.errors, isEmpty, reason: testCase.key);
        expect(validation.warnings, isEmpty, reason: testCase.key);

        final SmsParseResult live = parser.parseIncomingNotification(
          IncomingSmsNotification(
            notificationKey: testCase.key,
            packageName: 'com.google.android.apps.messaging',
            sender: '+94770000040',
            body: testCase.sms,
            receivedAt: fallbackReceivedAt,
          ),
        );
        expect(live.isSuccess, isTrue, reason: '${testCase.key} live');
        expect(live.detection.format, SmsBankFormat.sampathBank);
        final ParsedSmsTransaction liveTx = live.transaction!;
        expect(liveTx.amountMinor, testCase.expectedMinor);
        expect(liveTx.accountReference, '8122');
        expect(liveTx.description, testCase.expectedDescription);
        expect(liveTx.occurredAt, testCase.expectedOccurredAt);
        expect(liveTx.availableBalance, isNull);
        expect(liveTx.availableBalanceMinor, isNull);
        expect(liveTx.rawSms, testCase.sms);
        expect(validator.validate(liveTx).isValid, isTrue);
      }
    });

    test('rejects Sampath OTPs (with or without security footer), invalid amounts, '
        'invalid dates/times, missing account refs, footer-only alerts, and '
        'unfamiliar templates without generic fallback', () {
      // OTP carrying the same security footer must still be rejected as OTP.
      const String otpWithFooter =
          'Sampath Vishwa OTP 482910 to transfer LKR 500.00 To Inq Call '
          '0112303050 Get protected -Do not Share OTP';
      final SmsParseResult otpDirect = parser.parse(message: otpWithFooter);
      expect(otpDirect.isFailure, isTrue);
      expect(otpDirect.detection.format, SmsBankFormat.sampathBank);
      expect(
        otpDirect.failureReason,
        SmsParseFailureReason.nonTransactionMessage,
      );
      expect(otpDirect.transaction, isNull);

      final SmsParseResult otpLive = parser.parseIncomingNotification(
        IncomingSmsNotification(
          notificationKey: 'sampath_otp_with_footer',
          packageName: 'com.google.android.apps.messaging',
          sender: '+94770000041',
          body: otpWithFooter,
          receivedAt: fallbackReceivedAt,
        ),
      );
      expect(otpLive.isFailure, isTrue);
      expect(otpLive.detection.format, SmsBankFormat.sampathBank);
      expect(
        otpLive.failureReason,
        SmsParseFailureReason.nonTransactionMessage,
      );
      expect(otpLive.transaction, isNull);

      // Missing, malformed, zero, and negative amounts.
      const List<String> invalidAmountBodies = [
        'LKR debited from AC 8122 via ATM at ICBS CASH SET 03/11/2026 '
            '07:52:49 To Inq Call 0112303050 Get protected -Do not Share OTP',
        'LKR --- debited from AC 8122 via ATM at ICBS CASH SET 03/11/2026 '
            '07:52:49 To Inq Call 0112303050 Get protected -Do not Share OTP',
        'LKR 1,00.00 debited from AC 8122 via ATM at ICBS CASH SET 03/11/2026 '
            '07:52:49 To Inq Call 0112303050 Get protected -Do not Share OTP',
        'LKR 0.00 credited to AC 8122 for paari 04/11/2026 12:12:41 To Inq '
            'Call 0112303050 Get protected -Do not Share OTP',
        'LKR -500.00 credited to AC 8122 for paari 04/11/2026 12:12:41 To Inq '
            'Call 0112303050 Get protected -Do not Share OTP',
        'LKR abc debited from AC 8122 via ATM at ICBS CASH SET 03/11/2026 '
            '07:52:49 To Inq Call 0112303050 Get protected -Do not Share OTP',
      ];
      for (final String body in invalidAmountBodies) {
        final SmsParseResult rejected = parser.parse(message: body);
        expect(rejected.isFailure, isTrue, reason: body);
        expect(rejected.detection.format, SmsBankFormat.sampathBank);
        expect(rejected.failureReason, SmsParseFailureReason.missingAmount);
        expect(rejected.transaction, isNull);
      }

      // Invalid calendar dates and invalid 24h times.
      const List<String> invalidDateTimeBodies = [
        'LKR 1,430.00 debited from AC 8122 via ATM at ICBS CASH SET '
            '31/02/2026 07:52:49 To Inq Call 0112303050 Get protected '
            '-Do not Share OTP',
        'LKR 1,975.00 credited to AC 8122 for paari 32/11/2026 12:12:41 '
            'To Inq Call 0112303050 Get protected -Do not Share OTP',
        'LKR 1,430.00 debited from AC 8122 via ATM at ICBS CASH SET '
            '03/11/2026 25:52:49 To Inq Call 0112303050 Get protected '
            '-Do not Share OTP',
        'LKR 3,000.00 credited to AC 8122 for paari kandy 09/11/2026 '
            '11:60:49 To Inq Call 0112303050 Get protected -Do not Share OTP',
        'LKR 3,000.00 credited to AC 8122 for paari kandy 09/11/2026 '
            '11:52:60 To Inq Call 0112303050 Get protected -Do not Share OTP',
      ];
      for (final String body in invalidDateTimeBodies) {
        final SmsParseResult rejected = parser.parse(message: body);
        expect(rejected.isFailure, isTrue, reason: body);
        expect(rejected.detection.format, SmsBankFormat.sampathBank);
        expect(
          rejected.failureReason,
          SmsParseFailureReason.unsupportedBankFormat,
        );
        expect(rejected.transaction, isNull);
      }

      // Missing account reference.
      const List<String> missingAccountBodies = [
        'LKR 1,430.00 debited from AC  via ATM at ICBS CASH SET 03/11/2026 '
            '07:52:49 To Inq Call 0112303050 Get protected -Do not Share OTP',
        'LKR 1,975.00 credited to AC  for paari 04/11/2026 12:12:41 To Inq '
            'Call 0112303050 Get protected -Do not Share OTP',
      ];
      for (final String body in missingAccountBodies) {
        final SmsParseResult rejected = parser.parse(message: body);
        expect(rejected.isFailure, isTrue, reason: body);
        expect(rejected.detection.format, SmsBankFormat.sampathBank);
        expect(
          rejected.failureReason,
          SmsParseFailureReason.unsupportedBankFormat,
        );
        expect(rejected.transaction, isNull);
      }

      // Security footer alone without a valid completed transaction.
      const String footerOnly =
          'To Inq Call 0112303050 Get protected -Do not Share OTP';
      final SmsParseResult footerDirect = parser.parse(message: footerOnly);
      expect(footerDirect.isFailure, isTrue);
      expect(footerDirect.transaction, isNull);

      final SmsParseResult footerLive = parser.parseIncomingNotification(
        IncomingSmsNotification(
          notificationKey: 'sampath_footer_only',
          packageName: 'com.google.android.apps.messaging',
          sender: '+94770000042',
          body: footerOnly,
          receivedAt: fallbackReceivedAt,
        ),
      );
      expect(footerLive.isFailure, isTrue);
      expect(footerLive.transaction, isNull);

      // Unfamiliar Sampath template and non-LKR / unconfirmed variations.
      const List<String> unfamiliarSampathBodies = [
        'Sampath Bank: Your A/C ****1122 debited Rs. 2,500.00.',
        'Sampath Bank: Balance enquiry. To Inq Call 0112303050 Get protected '
            '-Do not Share OTP',
        'Sampath Bank: USD 100.00 debited from AC 8122 via POS at Shop '
            '03/11/2026 07:52:49 To Inq Call 0112303050 Get protected '
            '-Do not Share OTP',
      ];
      for (final String body in unfamiliarSampathBodies) {
        final SmsParseResult rejected = parser.parse(message: body);
        expect(rejected.isFailure, isTrue, reason: body);
        expect(rejected.detection.format, SmsBankFormat.sampathBank);
        expect(
          rejected.failureReason,
          SmsParseFailureReason.unsupportedBankFormat,
        );
        expect(rejected.transaction, isNull);
      }

      // Confirmed-looking wording without the Sampath footer must not fall
      // back to generic parsing.
      final SmsParseResult noFooter = parser.parse(
        message:
            'LKR 1,430.00 debited from AC 8122 via ATM at ICBS CASH SET '
            '03/11/2026 07:52:49',
      );
      expect(noFooter.isFailure, isTrue);
      expect(noFooter.detection.format, SmsBankFormat.unknown);
      expect(
        noFooter.failureReason,
        SmsParseFailureReason.unsupportedBankFormat,
      );
      expect(noFooter.transaction, isNull);

      // Sender/body conflict with another bank is rejected without fallback.
      final SmsParseResult conflict = parser.parseIncomingNotification(
        IncomingSmsNotification(
          notificationKey: 'sampath_conflict',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body:
              'LKR 1,430.00 debited from AC 8122 via ATM at ICBS CASH SET '
              '03/11/2026 07:52:49 To Inq Call 0112303050 Get protected '
              '-Do not Share OTP',
          receivedAt: fallbackReceivedAt,
        ),
      );
      expect(conflict.isFailure, isTrue);
      expect(conflict.detection.hasConflict, isTrue);
      expect(
        conflict.failureReason,
        SmsParseFailureReason.unsupportedBankFormat,
      );
      expect(conflict.transaction, isNull);
    });
  });

  group('SmsTransactionParser strict production and preprocessing', () {
    const SmsTransactionParser strictParser = SmsTransactionParser();
    final DateTime receivedAt = DateTime(2026, 3, 15, 14, 30);

    test('rejects unknown sender and phone number even with familiar body', () {
      final SmsParseResult phoneResult = strictParser.parseIncomingNotification(
        IncomingSmsNotification(
          notificationKey: 'strict_phone_1',
          packageName: 'com.google.android.apps.messaging',
          sender: '+94771234567',
          body: 'Your A/C 1234567890 Debited LKR 2,500.00 on 15/03/2026 at 14:25:00 Bal LKR 10,000.00',
          receivedAt: receivedAt,
        ),
      );
      expect(phoneResult.isFailure, isTrue);
      expect(phoneResult.detection.format, SmsBankFormat.unknown);
      expect(
        phoneResult.failureReason,
        SmsParseFailureReason.unsupportedBankFormat,
      );
      expect(phoneResult.transaction, isNull);
    });

    test(
      'blocks open-sender demo fallback in strict mode and release builds',
      () {
        final IncomingSmsNotification demoNotification =
            IncomingSmsNotification(
              notificationKey: 'strict_open_1',
              packageName: 'com.google.android.apps.messaging',
              sender: 'Keells',
              body: 'Spent LKR 1,250.00 at KEELLS on 15/03/2026',
              receivedAt: receivedAt,
            );

        final SmsParseResult strictOpen = strictParser
            .parseIncomingNotification(demoNotification);
        expect(strictOpen.isFailure, isTrue);
        expect(strictOpen.transaction, isNull);

        const SmsTransactionParser releaseGuarded =
            SmsTransactionParser.development(
              allowOpenSenderFallback: true,
              isReleaseBuild: true,
            );
        final SmsParseResult releaseOpen = releaseGuarded
            .parseIncomingNotification(demoNotification);
        expect(releaseOpen.isFailure, isTrue);
        expect(releaseOpen.transaction, isNull);
      },
    );

    test('preprocesses zero-width and multiline BOC SMS while preserving rawSms and reference numbers', () {
      const SmsTransactionParser legacyOptInParser = SmsTransactionParser(
        formatDetector: BankFormatDetector(allowLegacyUnverifiedSenders: true),
      );
      const String rawBody =
          'Online\u200B Transfer  Debit\u00A0 Rs 2,500.50\r\n'
          'From A/C No XXXXXXXXXX906.\uFEFF\n'
          'Balance available Rs 10,000.00 - Thank you for banking with BOC';
      final SmsParseResult result = legacyOptInParser.parseIncomingNotification(
        IncomingSmsNotification(
          notificationKey: 'strict_boc_preproc',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body: rawBody,
          receivedAt: receivedAt,
        ),
      );
      expect(result.isSuccess, isTrue);
      expect(result.transaction, isNotNull);
      expect(result.transaction!.resolvedAmountMinor, 250050);
      expect(result.transaction!.resolvedAvailableBalanceMinor, 1000000);
      expect(result.transaction!.accountReference, 'XXXXXXXXXX906');
      expect(result.transaction!.rawSms, rawBody);
    });

    test('detects Commercial Bank authorized card variant with single-digit date and fails closed on insufficient info', () {
      const String combVariant =
          'Dear Cardholder, Purchase at Kandy Roasters COLOMBO 03 LK for '
          'LKR 1,850.00 on 1/7/2026 8:09 PM has been authorized on your '
          'debit card ending #**1234.';
      final SmsParseResult devResult = parser.parse(message: combVariant);
      expect(devResult.isSuccess, isTrue);
      expect(devResult.detection.format, SmsBankFormat.commercialBankOfCeylon);
      expect(devResult.transaction!.resolvedAmountMinor, 185000);
      expect(devResult.transaction!.accountReference, '#**1234');
      expect(devResult.transaction!.occurredAt, DateTime(2026, 7, 1, 20, 9));

      const SmsTransactionParser strictProd = SmsTransactionParser(
        isReleaseBuild: true,
      );
      final SmsParseResult strictUnknownSender = strictProd
          .parseIncomingNotification(
            IncomingSmsNotification(
              notificationKey: 'comb_unverified_sender',
              packageName: 'com.google.android.apps.messaging',
              sender: 'UNKNOWN_BANK',
              body: combVariant,
              receivedAt: receivedAt,
            ),
          );
      expect(strictUnknownSender.isFailure, isTrue);
      expect(
        strictUnknownSender.failureReason,
        SmsParseFailureReason.unsupportedBankFormat,
      );

      final SmsParseResult insufficientFunds = parser.parse(
        message:
            'Dear Cardholder, your transaction for LKR 2,000.00 was declined '
            'due to insufficient funds on 10/12/2026.',
      );
      expect(insufficientFunds.isFailure, isTrue);
    });

    test('SYNTHETIC cross-currency available balance omits mismatched LKR balance from USD transaction without mislabeling currency', () {
      const String mixedCurrencyHnb =
          'HNB SMS ALERT: PURCHASE, Debit account:1980***9498,'
          'Location:CLOUD HOSTING, US,'
          'Amount(Approx.):25.00 USD,Av.Bal:7792.66 LKR,'
          'Date:16.11.26,Time:20:33, Hot Line:0112462462';
      final SmsParseResult parsed = parser.parse(message: mixedCurrencyHnb);
      expect(parsed.isSuccess, isTrue);
      expect(parsed.transaction!.currency, 'USD');
      expect(parsed.transaction!.amountMinor, 2500);
      expect(parsed.transaction!.availableBalanceMinor, isNull);
    });
  });
}
