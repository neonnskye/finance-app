import 'package:flutter_test/flutter_test.dart';

import 'package:finance_app/sms_parser/domain/services/sms_preprocessor.dart';

void main() {
  const SmsPreprocessor preprocessor = SmsPreprocessor();

  group('SmsPreprocessor', () {
    test(
      'normalizes ordinary SMS whitespace while leaving rawBody untouched',
      () {
        const String raw =
            '  Online   Transfer   Debit   Rs  2,700.00   From  A/C  No  '
            'XXXXXXXXXX906.   Balance   available  Rs 5,779.13  ';
        final PreprocessedSms result = preprocessor.preprocess(
          sender: '  boc-sms ',
          body: raw,
        );

        expect(result.rawBody, raw);
        expect(result.normalizedSender, 'BOCSMS');
        expect(
          result.normalizedBody,
          'Online Transfer Debit Rs 2,700.00 From A/C No XXXXXXXXXX906. '
          'Balance available Rs 5,779.13',
        );
      },
    );

    test(
      'normalizes multiline SMS messages safely and preserves line breaks',
      () {
        const String raw =
            '  Yr A/C **1000 Debited  Rs. 3,935.00:[CEFTOUT/6010/0004681906/shoe rack and ba/CFT] on 23-11 20:56:40\r\n\r\n\r\n'
            '  As of available bal :Rs. 21,394.56 -0114667222  \r';
        final PreprocessedSms result = preprocessor.preprocess(body: raw);

        expect(result.rawBody, raw);
        expect(
          result.normalizedBody,
          'Yr A/C **1000 Debited Rs. 3,935.00:[CEFTOUT/6010/0004681906/shoe rack and ba/CFT] on 23-11 20:56:40\n\n'
          'As of available bal :Rs. 21,394.56 -0114667222',
        );
        expect(
          result.normalizedSingleLine,
          'Yr A/C **1000 Debited Rs. 3,935.00:[CEFTOUT/6010/0004681906/shoe rack and ba/CFT] on 23-11 20:56:40 '
          'As of available bal :Rs. 21,394.56 -0114667222',
        );
      },
    );

    test(
      'handles zero-width, invisible whitespace, and fullwidth Unicode safely',
      () {
        const String raw =
            '\uFEFFOnline\u200B Transfer\u200C Debit\u00AD Rs\u00A0'
            '\uFF12,\uFF17\uFF10\uFF10.\uFF10\uFF10\u200D '
            'From A/C\u202FNo XXXXXXXXXX906\u3000on 2026-12-05\u200E '
            'Ref\u2060 2609221687633134';
        final PreprocessedSms result = preprocessor.preprocess(
          sender: '\uFEFF\uFF22\uFF2F\uFF23\u200B',
          body: raw,
        );

        expect(result.rawBody, raw);
        expect(result.normalizedSender, 'BOC');
        expect(
          result.normalizedBody,
          'Online Transfer Debit Rs 2,700.00 From A/C No XXXXXXXXXX906 '
          'on 2026-12-05 Ref 2609221687633134',
        );
      },
    );

    test('preserves Sinhala/Tamil characters and Indic ZWJ conjuncts', () {
      const String sinhalaConjunct = 'ශ්‍රී ලංකා';
      const String raw =
          "Please don't share this: $sinhalaConjunct මෙය කිසිවෙකු වෙත ලබා නොදෙන්න. "
          'இதை யாருடனும் பகிர வேண்டாம்.';
      final PreprocessedSms result = preprocessor.preprocess(body: raw);

      expect(result.normalizedBody, contains(sinhalaConjunct));
      expect(result.normalizedBody, contains('இதை யாருடனும் பகிர வேண்டாம்.'));
    });

    test('preserves exact amounts, dates, and transaction reference numbers', () {
      const String raw =
          'LANKAPAY - ONLINE Transfer of LKR 1,25,000.75 to A/C 8**095 on '
          '2026-09-22 09:07:15 Ref 2609221687633134 is successful. CallCentre 1961.';
      final PreprocessedSms result = preprocessor.preprocess(body: raw);

      expect(result.normalizedBody, contains('LKR 1,25,000.75'));
      expect(result.normalizedBody, contains('2026-09-22 09:07:15'));
      expect(result.normalizedBody, contains('Ref 2609221687633134'));
      expect(result.rawBody, raw);
    });

    test('sanitizeForCloud masks PII without altering raw or normalized local text', () {
      const String raw =
          'Your Account 036012815850120 was debited by LKR 9,500.00 '
          'DEBIT - IB CEFTS on 31/01/2024 01:37:45 PM. Call +94112008888.';
      final PreprocessedSms preprocessed = preprocessor.preprocess(body: raw);
      final String sanitized = preprocessor.sanitizeForCloud(raw);

      expect(preprocessed.rawBody, raw);
      expect(preprocessed.normalizedBody, raw);
      expect(sanitized, isNot(contains('036012815850120')));
      expect(sanitized, isNot(contains('+94112008888')));
      expect(sanitized, contains('LKR 9,500.00'));
      expect(sanitized, contains('31/01/2024 01:37:45 PM'));
      expect(sanitized, contains('<ACCOUNT_REF>'));
      expect(sanitized, contains('<PHONE_REDACTED>'));
    });

    test('sanitizeForCloud redacts card/account ending prepositions without erasing verbs', () {
      const String cardEndingIn =
          'Paid LKR 2,500.00 using your Card ending in 4321 at Kandy Mart on 10/12/2026.';
      const String accountEndingWith =
          'Credited Rs. 5,000.00 to Account ending with 8901 at Branch on 10/12/2026.';
      const String verbFollowingAccount =
          'BOC Notice: Your Account debited LKR 2,500.00 on 10/12/2026. '
          'Credit account credited LKR 1,000.00 on 10/12/2026.';

      final String redactedCard = preprocessor.sanitizeForCloud(cardEndingIn);
      final String redactedAcct = preprocessor.sanitizeForCloud(
        accountEndingWith,
      );
      final String preservedVerbs = preprocessor.sanitizeForCloud(
        verbFollowingAccount,
      );

      expect(redactedCard, isNot(contains('4321')));
      expect(redactedCard, contains('Card ending in <ACCOUNT_REF>'));
      expect(redactedAcct, isNot(contains('8901')));
      expect(redactedAcct, contains('Account ending with <ACCOUNT_REF>'));
      expect(preservedVerbs, contains('Account debited'));
      expect(preservedVerbs, contains('Credit account credited'));
    });
  });
}
