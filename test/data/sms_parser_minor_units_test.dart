import 'package:flutter_test/flutter_test.dart';

import 'package:finance_app/domain/models/currency.dart';
import 'package:finance_app/sms_parser/domain/models/incoming_sms_notification.dart';
import 'package:finance_app/sms_parser/domain/models/parsed_sms_transaction.dart';
import 'package:finance_app/sms_parser/domain/models/sms_bank_format.dart';
import 'package:finance_app/sms_parser/domain/services/bank_format_detector.dart';
import 'package:finance_app/sms_parser/domain/services/sms_notification_source.dart';
import 'package:finance_app/sms_parser/domain/services/sms_transaction_parser.dart';
import 'package:finance_app/sms_parser/ui/view_models/sms_parser_demo_view_model.dart';

void main() {
  group('Currency minor-unit parsing helpers', () {
    test('parses valid LKR and USD values without floating-point drift', () {
      expect(Currency.lkr.tryParseMinorUnits('2700'), 270000);
      expect(Currency.lkr.tryParseMinorUnits('2700.00'), 270000);
      expect(Currency.lkr.tryParseMinorUnits('5,779.13'), 577913);
      expect(Currency.lkr.tryParseMinorUnits('1,00,000.5'), 10000050);
      expect(Currency.usd.tryParseMinorUnits('0.10'), 10);
      expect(Currency.usd.tryParseMinorUnits('.75'), 75);
      expect(Currency.usd.tryParseMinorUnits('-42.25'), -4225);
      expect(Currency.usd.tryParseMinorUnits('+42.25'), 4225);
      expect(Currency.lkr.tryParsePositiveMinorUnits('0.00'), isNull);
      expect(Currency.lkr.tryParsePositiveMinorUnits('-10.00'), isNull);
      expect(Currency.lkr.tryParsePositiveMinorUnits('2,700.00'), 270000);
    });

    test('handles rounding boundaries half-up when opted in and rejects in strict mode', () {
      expect(Currency.lkr.tryParseMinorUnits('10.123'), isNull);
      expect(
        Currency.lkr.tryParseMinorUnits('10.124', roundHalfUp: true),
        1012,
      );
      expect(
        Currency.lkr.tryParseMinorUnits('10.125', roundHalfUp: true),
        1013,
      );
      expect(
        Currency.lkr.tryParseMinorUnits('10.995', roundHalfUp: true),
        1100,
      );
      expect(
        Currency.usd.tryParseMinorUnits('-10.125', roundHalfUp: true),
        -1013,
      );
      expect(Currency.usd.tryParseMinorUnits('0.005', roundHalfUp: true), 1);
    });

    test('rejects malformed separators and invalid numeric inputs safely', () {
      const List<String> invalidInputs = [
        '',
        '   ',
        '.',
        '-.',
        'abc',
        '2,,700.00',
        ',2700.00',
        '2700,.00',
        '10.1,2',
        '1,2345.00',
        '1,2.00',
        '1,00.00',
        '1,00,00.00',
        '1,000,00.00',
        '1,00,000,000.00',
        '100,00,000.00',
        '10.1.2',
        '---',
        '999999999999999999999999.00',
      ];
      for (final String raw in invalidInputs) {
        expect(
          Currency.lkr.tryParseMinorUnits(raw),
          isNull,
          reason: 'Expected null for "$raw"',
        );
      }
    });

    test('handles exact signed 64-bit upper boundary and rejects overflow', () {
      expect(
        Currency.lkr.tryParseMinorUnits('92233720368547758.07'),
        0x7fffffffffffffff,
      );
      expect(
        Currency.lkr.tryParseMinorUnits('-92233720368547758.07'),
        -0x7fffffffffffffff,
      );
      expect(
        Currency.lkr.tryParseMinorUnits(
          '92233720368547758.074',
          roundHalfUp: true,
        ),
        0x7fffffffffffffff,
      );

      // Fractional part overflowing past max signed 64-bit int must be rejected.
      expect(Currency.lkr.tryParseMinorUnits('92233720368547758.08'), isNull);
      expect(Currency.lkr.tryParseMinorUnits('92233720368547758.99'), isNull);
      expect(Currency.lkr.tryParseMinorUnits('-92233720368547758.08'), isNull);
      expect(
        Currency.lkr.tryParseMinorUnits(
          '92233720368547758.075',
          roundHalfUp: true,
        ),
        isNull,
      );
      expect(
        Currency.lkr.tryParseMinorUnits(
          '92233720368547758.995',
          roundHalfUp: true,
        ),
        isNull,
      );
      expect(Currency.lkr.tryParseMinorUnits('92233720368547759.00'), isNull);
    });

    test('tryFromToken maps ISO codes and SMS currency symbols', () {
      expect(Currency.tryFromToken('Rs'), Currency.lkr);
      expect(Currency.tryFromToken('Rs.'), Currency.lkr);
      expect(Currency.tryFromToken(' lkr '), Currency.lkr);
      expect(Currency.tryFromToken(r'$'), Currency.usd);
      expect(Currency.tryFromToken('USD'), Currency.usd);
      expect(Currency.tryFromToken('XYZ'), isNull);
    });
  });

  group('SmsTransactionParser minor-unit extraction compatibility', () {
    test('extracts exact integer minor units for Bank of Ceylon SMS', () {
      const SmsTransactionParser parser = SmsTransactionParser(
        formatDetector: BankFormatDetector(allowLegacyUnverifiedSenders: true),
      );
      final DateTime smsTimestamp = DateTime(2026, 12, 5, 10, 15);

      final SmsParseResult result = parser.parseIncomingNotification(
        IncomingSmsNotification(
          notificationKey: 'boc_key_1',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body:
              'Online Transfer Debit Rs 2700.00 From A/C No XXXXXXXXXX906. '
              'Balance available Rs 5779.13 - Thank you for banking with BOC',
          receivedAt: smsTimestamp,
        ),
      );

      expect(result.isSuccess, isTrue);
      final ParsedSmsTransaction tx = result.transaction!;
      expect(tx.bankFormat, SmsBankFormat.bankOfCeylon);
      expect(tx.transactionType, SmsTransactionType.debit);
      expect(tx.currency, 'LKR');
      expect(tx.amountMinor, 270000);
      expect(tx.resolvedAmountMinor, 270000);
      expect(tx.amount, 2700.0);
      expect(tx.availableBalanceMinor, 577913);
      expect(tx.resolvedAvailableBalanceMinor, 577913);
      expect(tx.availableBalance, 5779.13);
      expect(tx.accountReference, 'XXXXXXXXXX906');
      expect(tx.description, 'Online Transfer');
      expect(tx.occurredAt, smsTimestamp);

      // Map round-trip preserves minor units and bankFormat.
      final ParsedSmsTransaction? roundTripped =
          ParsedSmsTransaction.tryFromMap(tx.toMap());
      expect(roundTripped, isNotNull);
      expect(roundTripped!.amountMinor, 270000);
      expect(roundTripped.availableBalanceMinor, 577913);
      expect(roundTripped.bankFormat, SmsBankFormat.bankOfCeylon);

      // Editing legacy double amount clears stale amountMinor and resolves newly.
      final ParsedSmsTransaction edited = tx.copyWith(amount: 123.45);
      expect(edited.amountMinor, isNull);
      expect(edited.resolvedAmountMinor, 12345);
    });

    test(
      'parses international and Sri Lankan comma-grouped amounts in SMS',
      () {
        const SmsTransactionParser strictParser = SmsTransactionParser(
          formatDetector: BankFormatDetector(
            allowLegacyUnverifiedSenders: true,
          ),
        );
        const SmsTransactionParser demoParser =
            SmsTransactionParser.development();
        final List<({String rawAmount, int expectedMinor})> cases = [
          (rawAmount: '1,000.00', expectedMinor: 100000),
          (rawAmount: '10,000.00', expectedMinor: 1000000),
          (rawAmount: '1,00,000.00', expectedMinor: 10000000),
          (rawAmount: '10,00,000.00', expectedMinor: 100000000),
          (rawAmount: '1,00,00,000.50', expectedMinor: 1000000050),
        ];

        for (final ({String rawAmount, int expectedMinor}) testCase in cases) {
          final SmsParseResult bankResult = strictParser.parse(
            sender: 'BOC',
            message:
                'Online Transfer Debit Rs ${testCase.rawAmount} From A/C No '
                'XXXXXXXXXX906. Balance available Rs 25,00,000.75 - Thank you '
                'for banking with BOC',
          );
          expect(
            bankResult.isSuccess,
            isTrue,
            reason: 'Failed parse() for ${testCase.rawAmount}',
          );
          expect(bankResult.transaction!.amountMinor, testCase.expectedMinor);
          expect(bankResult.transaction!.availableBalanceMinor, 250000075);

          final SmsParseResult suffixLiveResult = demoParser
              .parseIncomingNotification(
                IncomingSmsNotification(
                  notificationKey: 'lakh_${testCase.rawAmount}',
                  packageName: 'com.google.android.apps.messaging',
                  sender: 'Keells',
                  body:
                      'Payment of ${testCase.rawAmount} LKR received from '
                      'Keells Loyalty. Avl Bal: LKR 1,00,000.25.',
                  receivedAt: DateTime(2026, 12, 5, 11, 0),
                ),
              );
          expect(
            suffixLiveResult.isSuccess,
            isTrue,
            reason:
                'Failed suffix parseIncomingNotification() for '
                '${testCase.rawAmount}',
          );
          expect(
            suffixLiveResult.transaction!.amountMinor,
            testCase.expectedMinor,
          );
          expect(suffixLiveResult.transaction!.availableBalanceMinor, 10000025);
        }
      },
    );

    test('handles trailing punctuation and rejects malformed comma/decimal SMS amounts', () {
      const SmsTransactionParser strictParser = SmsTransactionParser(
        formatDetector: BankFormatDetector(allowLegacyUnverifiedSenders: true),
      );
      const SmsTransactionParser demoParser =
          SmsTransactionParser.development();

      final SmsParseResult trailingPeriod = demoParser
          .parseIncomingNotification(
            IncomingSmsNotification(
              notificationKey: 'trail_period',
              packageName: 'com.android.mms',
              sender: 'PayAlert',
              body: 'PayAlert: Your Acct XX-7890 credited Rs. 1,00,000.',
              receivedAt: DateTime(2026, 12, 5, 12, 0),
            ),
          );
      expect(trailingPeriod.isSuccess, isTrue);
      expect(trailingPeriod.transaction!.amountMinor, 10000000);

      final SmsParseResult trailingComma = demoParser.parseIncomingNotification(
        IncomingSmsNotification(
          notificationKey: 'trail_comma',
          packageName: 'com.android.mms',
          sender: 'Keells',
          body: 'Paid Rs 500, at Keells Super.',
          receivedAt: DateTime(2026, 12, 5, 12, 1),
        ),
      );
      expect(trailingComma.isSuccess, isTrue);
      expect(trailingComma.transaction!.amountMinor, 50000);

      const List<String> malformedBodies = [
        'Online Transfer Debit Rs 1,00.00 From A/C No XXXXXXXXXX906. '
            'Thank you for banking with BOC',
        'Online Transfer Debit Rs 1,00,00.00 From A/C No XXXXXXXXXX906. '
            'Thank you for banking with BOC',
        'Online Transfer Debit Rs 1,000,00.00 From A/C No XXXXXXXXXX906. '
            'Thank you for banking with BOC',
        'Online Transfer Debit Rs 1,00,000,000.00 From A/C No XXXXXXXXXX906. '
            'Thank you for banking with BOC',
        'Online Transfer Debit Rs 1,2345.00 From A/C No XXXXXXXXXX906. '
            'Thank you for banking with BOC',
        'Online Transfer Debit Rs 2,,700.00 From A/C No XXXXXXXXXX906. '
            'Thank you for banking with BOC',
        'Online Transfer Debit Rs 10.123 From A/C No XXXXXXXXXX906. '
            'Thank you for banking with BOC',
        'Online Transfer Debit Rs 10.1.2 From A/C No XXXXXXXXXX906. '
            'Thank you for banking with BOC',
      ];
      for (final String body in malformedBodies) {
        final SmsParseResult rejected = strictParser.parse(
          sender: 'BOC',
          message: body,
        );
        expect(rejected.isFailure, isTrue, reason: 'Should reject: $body');
        expect(rejected.failureReason, SmsParseFailureReason.missingAmount);
      }

      const List<String> malformedSuffixBodies = [
        'Payment of 1,00.00 LKR received from Keells Loyalty.',
        'Payment of 1,00,00.00 LKR received from Keells Loyalty.',
        'Payment of 1,00,25.00 LKR received from Keells Loyalty.',
        'Payment of 1,2345.00 LKR received from Keells Loyalty.',
      ];
      for (final String body in malformedSuffixBodies) {
        final SmsParseResult rejected = demoParser.parseIncomingNotification(
          IncomingSmsNotification(
            notificationKey: 'malformed_suffix_${body.hashCode}',
            packageName: 'com.android.mms',
            sender: 'Keells',
            body: body,
            receivedAt: DateTime(2026, 12, 5, 12, 5),
          ),
        );
        expect(rejected.isFailure, isTrue, reason: 'Should reject: $body');
        expect(rejected.failureReason, SmsParseFailureReason.missingAmount);
      }

      final SmsParseResult malformedBalance = strictParser.parse(
        sender: 'BOC',
        message:
            'Online Transfer Debit Rs 100000.00 From A/C No XXXXXXXXXX906. '
            'Balance available Rs 1,00,00.00 - Thank you for banking with BOC',
      );
      expect(malformedBalance.isSuccess, isTrue);
      expect(malformedBalance.transaction!.amountMinor, 10000000);
      expect(malformedBalance.transaction!.availableBalanceMinor, isNull);
    });

    test('uses messageTimestamp -> postTime -> receivedAt precedence for fallback occurredAt and deduplication', () async {
      const SmsTransactionParser parser = SmsTransactionParser(
        formatDetector: BankFormatDetector(allowLegacyUnverifiedSenders: true),
      );
      final DateTime msgTime = DateTime(2026, 12, 5, 9, 0, 0);
      final DateTime postTime = DateTime(2026, 12, 5, 9, 5, 0);
      final DateTime receivedTime = DateTime(2026, 12, 5, 9, 10, 0);

      final SmsParseResult withMsgTime = parser.parseIncomingNotification(
        IncomingSmsNotification(
          notificationKey: 'ts_1',
          packageName: 'com.android.mms',
          sender: 'BOC',
          body: 'Online Transfer Debit Rs 1,000.00 - Thank you for banking with BOC',
          messageTimestamp: msgTime,
          postTime: postTime,
          receivedAt: receivedTime,
        ),
      );
      expect(withMsgTime.isSuccess, isTrue);
      expect(withMsgTime.transaction!.occurredAt, msgTime);

      final SmsParseResult withPostTime = parser.parseIncomingNotification(
        IncomingSmsNotification(
          notificationKey: 'ts_2',
          packageName: 'com.android.mms',
          sender: 'BOC',
          body: 'Online Transfer Debit Rs 1,000.00 - Thank you for banking with BOC',
          postTime: postTime,
          receivedAt: receivedTime,
        ),
      );
      expect(withPostTime.isSuccess, isTrue);
      expect(withPostTime.transaction!.occurredAt, postTime);

      final SmsParseResult withReceivedOnly = parser.parseIncomingNotification(
        IncomingSmsNotification(
          notificationKey: 'ts_3',
          packageName: 'com.android.mms',
          sender: 'BOC',
          body: 'Online Transfer Debit Rs 1,000.00 - Thank you for banking with BOC',
          receivedAt: receivedTime,
        ),
      );
      expect(withReceivedOnly.isSuccess, isTrue);
      expect(withReceivedOnly.transaction!.occurredAt, receivedTime);

      // ViewModel deduplication prefers effectiveTimestamp over stale receivedAt.
      final FakeSmsNotificationSource fakeSource = FakeSmsNotificationSource(
        initialAccessEnabled: true,
      );
      final SmsParserDemoViewModel viewModel = SmsParserDemoViewModel(
        notificationSource: fakeSource,
      );
      addTearDown(() async {
        viewModel.dispose();
        await fakeSource.dispose();
      });

      fakeSource.emitNotification(
        IncomingSmsNotification(
          notificationKey: 'dup_key',
          packageName: 'com.android.mms',
          sender: 'BOC',
          body: 'Online Transfer Debit Rs 1,000.00 - Thank you for banking with BOC',
          messageTimestamp: msgTime,
          postTime: postTime,
          receivedAt: postTime,
        ),
      );
      fakeSource.emitNotification(
        IncomingSmsNotification(
          notificationKey: 'dup_key',
          packageName: 'com.android.mms',
          sender: 'BOC',
          body: 'Online Transfer Debit Rs 1,000.00 - Thank you for banking with BOC',
          messageTimestamp: msgTime,
          postTime: receivedTime,
          receivedAt: receivedTime,
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(viewModel.pendingTransactionCount, 1);
      expect(
        viewModel.pendingTransactions.single.transaction.occurredAt,
        msgTime,
      );
    });

    test('SmsParserDemoViewModel reuses, trims, and normalizes notification fingerprints', () async {
      final FakeSmsNotificationSource fakeSource = FakeSmsNotificationSource(
        initialAccessEnabled: true,
      );
      final SmsParserDemoViewModel viewModel = SmsParserDemoViewModel(
        notificationSource: fakeSource,
      );
      addTearDown(() async {
        viewModel.dispose();
        await fakeSource.dispose();
      });

      final DateTime msgTime = DateTime(2026, 12, 5, 10, 0);

      // Reuses exactFingerprint and trims surrounding whitespace.
      fakeSource.emitNotification(
        IncomingSmsNotification(
          notificationKey: 'key_a',
          packageName: 'com.android.mms',
          sender: 'BOC',
          body: 'Online Transfer Debit Rs 1,000.00 - Thank you for banking with BOC',
          exactFingerprint: '  sha256_fp_1  ',
          receivedAt: msgTime,
        ),
      );
      fakeSource.emitNotification(
        IncomingSmsNotification(
          notificationKey: 'key_b',
          packageName: 'com.android.mms',
          sender: 'BOC',
          body: 'Online Transfer Debit Rs 2,000.00 - Thank you for banking with BOC',
          exactFingerprint: 'sha256_fp_1',
          receivedAt: msgTime.add(const Duration(minutes: 1)),
        ),
      );

      // Blank exactFingerprint falls back to trimmed (notificationKey, effectiveTimestamp, body).
      fakeSource.emitNotification(
        IncomingSmsNotification(
          notificationKey: '  key_norm  ',
          packageName: 'com.android.mms',
          sender: 'BOC',
          body: '  Online Transfer Debit Rs 3,000.00 - Thank you for banking with BOC  ',
          exactFingerprint: '   ',
          receivedAt: msgTime,
        ),
      );
      fakeSource.emitNotification(
        IncomingSmsNotification(
          notificationKey: 'key_norm',
          packageName: 'com.android.mms',
          sender: 'BOC',
          body: 'Online Transfer Debit Rs 3,000.00 - Thank you for banking with BOC',
          receivedAt: msgTime,
        ),
      );

      await Future<void>.delayed(Duration.zero);
      expect(viewModel.pendingTransactionCount, 2);
      expect(
        viewModel.pendingTransactions.map((t) => t.transaction.amountMinor),
        [300000, 100000],
      );
    });
  });

  group('ParsedSmsTransaction.tryFromMap defensive numeric validation', () {
    Map<String, Object?> basePayload(Object? amount) => <String, Object?>{
      'id': 'tx_nan_check',
      'transactionType': 'debit',
      'amount': amount,
      'amountMinor': 270000,
      'currency': 'LKR',
      'bankName': 'Bank of Ceylon (BOC)',
      'description': 'Online Transfer',
      'rawSms': 'Online Transfer Debit Rs 2700.00',
      'confidence': 0.95,
    };

    test('rejects NaN and Infinity transaction amounts', () {
      const List<Object?> nonFiniteAmounts = [
        double.nan,
        double.infinity,
        double.negativeInfinity,
        'NaN',
        'Infinity',
        '-Infinity',
      ];

      for (final Object? invalidAmount in nonFiniteAmounts) {
        expect(
          ParsedSmsTransaction.tryFromMap(basePayload(invalidAmount)),
          isNull,
          reason: 'Expected null for amount=$invalidAmount',
        );
      }

      expect(ParsedSmsTransaction.tryFromMap(basePayload(2700.0)), isNotNull);
    });
  });
}
