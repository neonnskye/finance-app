import 'package:flutter_test/flutter_test.dart';

import 'package:finance_app/domain/models/sms_sync_settings.dart';
import 'package:finance_app/sms_parser/domain/models/incoming_sms_notification.dart';
import 'package:finance_app/sms_parser/domain/models/parsed_sms_transaction.dart';
import 'package:finance_app/sms_parser/domain/services/bank_format_detector.dart';
import 'package:finance_app/sms_parser/domain/services/sms_parsing_confidence_evaluator.dart';
import 'package:finance_app/sms_parser/domain/services/sms_transaction_parser.dart';
import 'package:finance_app/sms_parser/domain/services/sms_transaction_validator.dart';

void main() {
  const SmsParsingConfidenceEvaluator evaluator =
      SmsParsingConfidenceEvaluator();
  const SmsTransactionParser strictParser = SmsTransactionParser(
    formatDetector: BankFormatDetector(allowLegacyUnverifiedSenders: true),
  );
  const SmsTransactionParser devParser = SmsTransactionParser.development(
    allowOpenSenderFallback: false,
  );
  final DateTime receivedAt = DateTime(2026, 12, 6, 10, 0);

  group('SmsParsingConfidenceEvaluator deterministic regression', () {
    test('preserves exact default thresholds', () {
      expect(SmsParsingConfidenceEvaluator.defaultMinAutoSyncConfidence, 0.85);
      expect(
        SmsParsingConfidenceEvaluator.defaultLowConfidenceWarningThreshold,
        0.75,
      );
      expect(
        SmsSyncSettings.defaults(now: receivedAt).minAutoSyncConfidence,
        0.85,
      );
      expect(const SmsTransactionValidator().lowConfidenceThreshold, 0.75);
      expect(
        evaluator.evaluateDeterministic(
          detectionConfidence: 1.0,
          transactionType: SmsTransactionType.unknown,
          accountReference: '1980***9498',
          occurredAt: receivedAt,
        ),
        0.45,
      );
    });

    test(
      'preserves Bank of Ceylon (BOC) confidence in direct and live parsing',
      () {
        const String bocBody =
            'Online Transfer Debit Rs 2700.00 From A/C No XXXXXXXXXX906. '
            'Balance available Rs 5779.13 - Thank you for banking with BOC';

        final SmsParseResult directNoDate = strictParser.parse(
          sender: 'BOC',
          message: bocBody,
        );
        // 1.0*0.50 + 0.30 + 0.10 (type) + 0.0 (no date) + 0.05 (acct) = 0.95
        expect(directNoDate.transaction!.confidence, closeTo(0.95, 1e-9));

        final SmsParseResult liveWithFallbackDate = strictParser
            .parseIncomingNotification(
              IncomingSmsNotification(
                notificationKey: 'boc_conf',
                packageName: 'com.google.android.apps.messaging',
                sender: 'BOC',
                body: bocBody,
                receivedAt: receivedAt,
              ),
            );
        // 1.0*0.50 + 0.30 + 0.10 (type) + 0.05 (fallback date) + 0.05 (acct) = 1.0
        expect(
          liveWithFallbackDate.transaction!.confidence,
          closeTo(1.0, 1e-9),
        );
      },
    );

    test('preserves Commercial Bank (COMB) confidence', () {
      const String combCard =
          'Dear Cardholder, Purchase at My Fees lk Visa Master COLOMBO 01 LK '
          'for LKR 22,500.00 on 15/07/26 08:09 PM has been authorised on '
          'your debit card ending #**.';
      final SmsParseResult cardResult = devParser.parse(message: combCard);
      // 0.85*0.50 + 0.30 + 0.10 + 0.05 + 0.05 = 0.925
      expect(cardResult.transaction!.confidence, closeTo(0.925, 1e-9));

      const String combFee =
          'SMS Alert Annual Fee Debit for Rs. 1,000.00 to 8016215074 at '
          '16:01 at HEAD OFFICE';
      final SmsParseResult feeDirect = devParser.parse(message: combFee);
      // 0.85*0.50 + 0.30 + 0.10 + 0.0 + 0.05 = 0.875
      expect(feeDirect.transaction!.confidence, closeTo(0.875, 1e-9));
    });

    test('preserves Hatton National Bank (HNB) confidence including 0.45 unknown internet alert', () {
      const String hnbPurchase =
          'HNB SMS ALERT: PURCHASE, Debit account:1980***9498,'
          'Location:SUPER MART, LK,Amount(Approx.):4530.00 LKR,'
          'Av.Bal:7792.66 LKR,Date:16.11.26,Time:20:33, Hot Line:0112462462';
      expect(
        devParser.parse(message: hnbPurchase).transaction!.confidence,
        closeTo(0.925, 1e-9),
      );

      const String hnbInternetAmbiguous =
          'HNB SMS ALERT:INTERNET, Account:1980***9498,'
          'Location:GOOGLE *Google One, US,Amount(Approx.):1600.00 LKR,'
          'Av.Bal:16774.57 LKR,Date:02.12.26,Time:16:10, Hot Line:0112462462';
      expect(
        devParser.parse(message: hnbInternetAmbiguous).transaction!.confidence,
        0.45,
      );
    });

    test("preserves People's Bank (PB) confidence for CDM and LankaPay alerts", () {
      const String pbCdm =
          'Dear Sir/Madam, Your A/C 053-2001****18 has been Credited by '
          'Rs. 1000.00 (CDM @09:20 04/09/2026 at Nawalapitiya).'
          '[Av_Bal: Rs. 91593.63 as of SMS]';
      expect(
        devParser.parse(message: pbCdm).transaction!.confidence,
        closeTo(0.925, 1e-9),
      );

      const String pbLankaPay =
          'LANKAPAY - ONLINE Transfer of LKR 7000.00 to A/C 8**095 on '
          '2026-09-22 09:07 Ref 2609221687633134 is successful. CallCentre 1961.';
      // accountReference intentionally null -> 0.85*0.50 + 0.30 + 0.10 + 0.05 + 0.0 = 0.875
      expect(
        devParser.parse(message: pbLankaPay).transaction!.confidence,
        closeTo(0.875, 1e-9),
      );
    });

    test(
      'preserves Pan Asia Bank (PABC) confidence with and without inner date',
      () {
        const String pabcNoInnerDate =
            'Yr A/C **1000 Debited Rs. 3,935.00:[CEFTOUT/6010/0004681906/shoe rack and ba/CFT] '
            'on 23-11 20:56:40\nAs of available bal :Rs. 21,394.56 -0114667222';
        // direct parse -> occurredAt null -> 0.875
        expect(
          devParser.parse(message: pabcNoInnerDate).transaction!.confidence,
          closeTo(0.875, 1e-9),
        );

        const String pabcInnerDate =
            'Yr A/C **1000 Credited Rs. 6,000.00:[CRTR/000000184785/24-11-2026 11:20:56/ATM] '
            'on 24-11 11:24:04\nAs of available bal :Rs. 27,394.56 -0114667222';
        expect(
          devParser.parse(message: pabcInnerDate).transaction!.confidence,
          closeTo(0.925, 1e-9),
        );
      },
    );

    test('preserves Seylan Bank and Sampath Bank confidence', () {
      const String seylanDebit =
          'Your Account 036012815850120 was debited by LKR 9,500.00 '
          'DEBIT - IB CEFTS on 31/01/2024 01:37:45 PM. Thank you. SEYLAN SMS ALERT';
      expect(
        devParser.parse(message: seylanDebit).transaction!.confidence,
        closeTo(0.925, 1e-9),
      );

      const String sampathDebit =
          'LKR 1,430.00 debited from AC 8122 via ATM at ICBS CASH SET '
          '03/11/2026 07:52:49 To Inq Call 0112303050 Get protected '
          '-Do not Share OTP';
      expect(
        devParser.parse(message: sampathDebit).transaction!.confidence,
        closeTo(0.925, 1e-9),
      );
    });
  });
}
