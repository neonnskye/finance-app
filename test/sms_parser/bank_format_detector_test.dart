import 'package:flutter_test/flutter_test.dart';

import 'package:finance_app/sms_parser/data/mock_sms_samples.dart';
import 'package:finance_app/sms_parser/domain/models/sms_bank_format.dart';
import 'package:finance_app/sms_parser/domain/services/bank_format_detector.dart';
import 'package:finance_app/sms_parser/domain/services/trusted_bank_sender_registry.dart';

import 'test_trusted_sender_registry.dart';

MockSmsSample _sampleById(String id) {
  return MockSmsSamples.all.firstWhere(
    (MockSmsSample sample) => sample.id == id,
  );
}

void main() {
  // Explicitly opt into development content-based detection when testing the
  // seven bank body templates without verified production sender IDs.
  const BankFormatDetector detector = BankFormatDetector.development();

  group('BankFormatDetector', () {
    test('detects all supported bank mock samples and unknown sample', () {
      final Map<String, SmsBankFormat> expectedFormats = {
        'sms_hnb_purchase': SmsBankFormat.hattonNationalBank,
        'sms_pb_cdm_credit': SmsBankFormat.peoplesBank,
        'sms_sampath_atm_debit': SmsBankFormat.sampathBank,
        'sms_sampath_credit': SmsBankFormat.sampathBank,
        'sms_boc_debit': SmsBankFormat.bankOfCeylon,
        'sms_comb_card_purchase': SmsBankFormat.commercialBankOfCeylon,
        'sms_pabc_ceft_debit': SmsBankFormat.panAsiaBank,
        'sms_seylan_debit': SmsBankFormat.seylanBank,
        'sms_malformed': SmsBankFormat.bankOfCeylon,
        'sms_unknown_format': SmsBankFormat.unknown,
      };

      for (final MockSmsSample sample in MockSmsSamples.all) {
        final BankFormatDetectionResult result = detector.detectSample(sample);
        final SmsBankFormat expected = expectedFormats[sample.id]!;
        expect(result.format, expected, reason: sample.id);
        expect(result.isRecognized, expected.isKnown, reason: sample.id);
      }
    });

    test('detects bank using sender information when body omits bank name', () {
      final BankFormatDetectionResult result = detector.detect(
        sender: 'boc-sms',
        message: 'A/C ****4102 debited by LKR 1,200.00 at City Cafe.',
      );

      expect(result.format, SmsBankFormat.bankOfCeylon);
      expect(result.isRecognized, isTrue);
      expect(result.matchSource, BankFormatMatchSource.senderOnly);
      expect(result.matchedClues, contains('sender:BOCSMS'));
    });

    test('detects bank using message content when sender is missing', () {
      final BankFormatDetectionResult result = detector.detect(
        message:
            'HNB SMS ALERT: PURCHASE, Debit account:1980***9498,'
            'Location:SUPER MART, LK,Amount(Approx.):4530.00 LKR,'
            'Av.Bal:7792.66 LKR,Date:16.11.26,Time:20:33, Hot Line:0112462462',
      );

      expect(result.format, SmsBankFormat.hattonNationalBank);
      expect(result.isRecognized, isTrue);
      expect(result.matchSource, BankFormatMatchSource.contentOnly);
      expect(
        result.matchedClues,
        contains('content:Hatton National Bank (HNB)'),
      );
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

      for (final String removedFictional in const [
        'Lanka Crest Bank: A/C ****4102 debited by LKR 4,850.00 on 2026-11-18 14:22 at Green Valley Mart.',
        'Serendib Trust: Your Acct XX-7890 has been credited with Rs. 85,000.00.',
        'Ceylon Horizon Bank: ATM Cash Withdrawal of LKR 10,000.00 on 2026-11-23.',
      ]) {
        expect(
          detector.detect(message: removedFictional).format,
          SmsBankFormat.unknown,
          reason: removedFictional,
        );
      }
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

    test(
      'returns unknown for empty, whitespace, incomplete, or conflicting input',
      () {
        expect(detector.detect(message: '').format, SmsBankFormat.unknown);
        expect(
          detector.detect(sender: 'BOC', message: '   \n\t ').format,
          SmsBankFormat.unknown,
        );
        expect(
          detector.detect(sender: '', message: 'Txn alert').format,
          SmsBankFormat.unknown,
        );
        expect(
          detector
              .detect(
                sender: 'BOC',
                message: 'Your Account 036012815850120 was debited by LKR 9,500.00 DEBIT - IB CEFTS on 31/01/2024 01:37:45 PM. Thank you. SEYLAN SMS ALERT',
              )
              .format,
          SmsBankFormat.unknown,
        );
      },
    );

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

      for (final String bocBody in const [
        'Online Transfer Credit Rs 600.00 To A/C No XXXXXXXXXX906. Balance available Rs 6074.13 - Thank you for banking with BOC',
        'ATM Withdrawal Rs 500.00 From A/C No XXXXXXXXXX906. Balance available Rs 6069.13 - Thank you for banking with BOC',
      ]) {
        final BankFormatDetectionResult result = detector.detect(
          message: bocBody,
        );
        expect(result.format, SmsBankFormat.bankOfCeylon);
        expect(result.isRecognized, isTrue);
      }
    });

    test('detects Commercial Bank of Ceylon (COMB) from verified examples', () {
      for (final String combBody in const [
        'SMS Alert Annual Fee Debit for Rs. 1,000.00 to 8016215074 at 16:01 at HEAD OFFICE',
        'ComBank Digital-Transfer to Other Banks LKR 10,552.00 attempted. Please use code ** to approve. Do NOT share this number with anyone. ***',
        'Dear Cardholder, Purchase at My Fees lk Visa Master COLOMBO 01 LK for LKR 22,500.00 on 15/07/26 08:09 PM has been authorised on your debit card ending #**.',
        'Credit for Rs. 4,414.32 to 8016215074 at 01:03 at HEAD OFFICE',
      ]) {
        final BankFormatDetectionResult result = detector.detect(
          message: combBody,
        );
        expect(result.format, SmsBankFormat.commercialBankOfCeylon);
        expect(result.bankName, 'Commercial Bank of Ceylon (COMB)');
        expect(result.isRecognized, isTrue);
      }
    });

    test('detects Hatton National Bank (HNB) from verified alert examples', () {
      for (final String hnbBody in const [
        'HNB SMS ALERT:INTERNET, Account:1980***9498,Location:GOOGLE *Google One, US,Amount(Approx.):1600.00 LKR,Av.Bal:16774.57 LKR,Date:02.12.26,Time:16:10, Hot Line:0112462462',
        'HNB SMS ALERT:INTERNET, Account:1980***9498,Location:University of Moratuwa, LK,Amount(Approx.):100.00 LKR,Av.Bal:7592.66 LKR,Date:22.11.26,Time:11:28, Hot Line:0112462462',
        'TRANSACTION REVERSAL, Credit account:1980**9498,Location:CANVA PAAAAHBED3FYRG4, US,Amount:300.00 LKR,Av.Bal:4744.58 LKR,Date:24.02.26,Time:22:33, Hot Line:0112462462',
        'HNB SMS ALERT: PURCHASE, Debit account:1980***9498,Location:SUPER MART               , LK,Amount(Approx.):4530.00 LKR,Av.Bal:7792.66 LKR,Date:16.11.26,Time:20:33, Hot Line:0112462462',
      ]) {
        final BankFormatDetectionResult result = detector.detect(
          message: hnbBody,
        );
        expect(result.format, SmsBankFormat.hattonNationalBank);
        expect(result.bankName, 'Hatton National Bank (HNB)');
        expect(result.isRecognized, isTrue);
      }

      // Without a verified sender ID or HNB-specific signature, generic P2P
      // wording stays unknown rather than risking false positives.
      final BankFormatDetectionResult genericTransfer = detector.detect(
        message: 'You received LKR 10,850 from DHARINI T',
      );
      expect(genericTransfer.format, SmsBankFormat.unknown);
    });

    test(
      "detects People's Bank (PB) across CDM, ATM, OTP, and LankaPay alerts",
      () {
        for (final String pbBody in const [
          'Dear Sir/Madam, Your A/C 053-2001****18 has been Credited by Rs. 1000.00 (CDM @09:20 04/09/2026 at Nawalapitiya).[Av_Bal: Rs. 91593.63 as of SMS]',
          'Dear Sir/Madam, Your A/C 053-2001****18 has been debited by Rs. 530.00 (ATM @13:55 04/09/2026 at KATUBEDDA).[Av_Bal: Rs. 91063.63 as of SMS]',
          "Please don't share this with anyone. මෙය කිසිවෙකු වෙත ලබා නොදෙන්න. இதை யாருடனும் பகிர வேண்டாம். use *** as OTP. [for People's Wave] Didn’t request? Call 1961.",
          'LANKAPAY - ONLINE Transfer of LKR 7000.00 to A/C 8**095 on 2026-09-22 09:07 Ref 2609221687633134 is successful. CallCentre 1961.',
        ]) {
          final BankFormatDetectionResult result = detector.detect(
            message: pbBody,
          );
          expect(result.format, SmsBankFormat.peoplesBank);
          expect(result.bankName, "People's Bank (PB)");
          expect(result.isRecognized, isTrue);
        }
      },
    );

    test('detects Sampath Bank (SAMP) from Sampath Vishwa OTP messages', () {
      for (final String sampathBody in const [
        'Sampath Vishwa OTP [REDACTED] to transfer LKR 500.00',
        'Sampath Vishwa OTP [REDACTED] to transfer LKR 5500.00',
        'Sampath Vishwa OTP [REDACTED] to transfer LKR 1500.00',
        'Sampath Vishwa OTP [REDACTED] to transfer LKR 3000.00',
        'Sampath Vishwa OTP [REDACTED] to transfer LKR LKR 900.00',
      ]) {
        final BankFormatDetectionResult result = detector.detect(
          message: sampathBody,
        );
        expect(result.format, SmsBankFormat.sampathBank);
        expect(result.bankName, 'Sampath Bank (SAMP)');
        expect(result.isRecognized, isTrue);
      }
    });

    test('detects Sampath Bank (SAMP) from confirmed completed transaction templates '
        'and does not detect hotline number alone', () {
      for (final String sampathCompleted in const [
        'LKR 1,430.00 debited from AC 8122 via ATM at ICBS CASH SET 03/11/2026 07:52:49 To Inq Call 0112303050 Get protected -Do not Share OTP',
        'LKR 1,975.00 credited to AC 8122 for paari 04/11/2026 12:12:41 To Inq Call 0112303050 Get protected -Do not Share OTP',
        'LKR 3,000.00 credited to AC 8122 for paari kandy 09/11/2026 11:52:49 To Inq Call 0112303050 Get protected -Do not Share OTP',
      ]) {
        final BankFormatDetectionResult result = detector.detect(
          message: sampathCompleted,
        );
        expect(result.format, SmsBankFormat.sampathBank);
        expect(result.bankName, 'Sampath Bank (SAMP)');
        expect(result.isRecognized, isTrue);
        expect(result.matchSource, BankFormatMatchSource.contentOnly);
      }

      for (final String nonSpecific in const [
        'Please call 0112303050 for assistance.',
        'To Inq Call 0112303050 Get protected -Do not Share OTP',
        'LKR 1,430.00 debited from AC 8122 via ATM at ICBS CASH SET 03/11/2026 07:52:49',
      ]) {
        expect(
          detector.detect(message: nonSpecific).format,
          SmsBankFormat.unknown,
          reason: 'Should remain unknown: $nonSpecific',
        );
      }
    });

    test(
      'detects Pan Asia Banking Corporation (PABC) from verified templates',
      () {
        for (final String pabcBody in const [
          'Yr A/C **1000 Debited  Rs. 3,935.00:[CEFTOUT/6010/0004681906/shoe rack and ba/CFT] on 23-11 20:56:40\nAs of available bal :Rs. 21,394.56 -0114667222',
          'Yr A/C **1000 Credited  Rs. 411.92:[203011001000:Int.Pd:06-11-2026 to 20-11-2026] on 21-11 01:48:36\n-0114667222',
          'Yr A/C **1000 Credited  Rs. 6,000.00:[CRTR/000000184785/24-11-2026 11:20:56/ATM] on 24-11 11:24:04\nAs of available bal :Rs. 27,394.56 -0114667222',
        ]) {
          final BankFormatDetectionResult result = detector.detect(
            message: pabcBody,
          );
          expect(result.format, SmsBankFormat.panAsiaBank);
          expect(result.bankName, 'Pan Asia Banking Corporation (PABC)');
          expect(result.isRecognized, isTrue);
        }
      },
    );

    test('detects Seylan Bank across debit, app update, and login alerts', () {
      for (final String seylanBody in const [
        'Your Account 036012815850120 was debited by LKR 9,500.00 DEBIT - IB CEFTS on 31/01/2024 01:37:45 PM. Thank you. SEYLAN SMS ALERT',
        'Dear Valued Customer, We kindly request you to update your Seylan Mobile Banking Android app today to guarantee uninterrupted service. Your cooperation is greatly appreciated. Please visit the Google Play Store to complete the update. Thank you!',
        'Dear MASTER SILVA, You have logged in to Seylan Online Banking/Mobile Banking at 18:44 Hrs. (+5.30 GMT) on 2024-05-28 Not you? Call us on +94112008888',
      ]) {
        final BankFormatDetectionResult result = detector.detect(
          message: seylanBody,
        );
        expect(result.format, SmsBankFormat.seylanBank);
        expect(result.bankName, 'Seylan Bank');
        expect(result.isRecognized, isTrue);
      }
    });

    test('rejects generic financial wording and conflicting sender or content across banks', () {
      for (final String genericBody in const [
        'Online Transfer Debit Rs 1,000.00 from your bank account.',
        'Credit for Rs. 4,414.32 to your bank account.',
        'Dear Cardholder, Purchase at SuperMart for LKR 2,000.00.',
        'ATM Withdrawal Rs 5,000.00 processed. Bank SMS Alert.',
        'Use 123456 as OTP for your bank transfer.',
      ]) {
        expect(
          detector.detect(message: genericBody).format,
          SmsBankFormat.unknown,
          reason: 'Should remain unknown: $genericBody',
        );
      }

      // Sender BOC contradicts other verified bank contents -> unknown.
      expect(
        detector
            .detect(
              sender: 'BOC',
              message: 'Your Account 036012815850120 was debited by LKR 9,500.00 DEBIT - IB CEFTS on 31/01/2024 01:37:45 PM. Thank you. SEYLAN SMS ALERT',
            )
            .format,
        SmsBankFormat.unknown,
      );
      expect(
        detector
            .detect(
              sender: 'BOC',
              message: 'Sampath Vishwa OTP [REDACTED] to transfer LKR 500.00',
            )
            .format,
        SmsBankFormat.unknown,
      );
      expect(
        detector
            .detect(
              sender: 'BOC',
              message: 'LKR 1,430.00 debited from AC 8122 via ATM at ICBS CASH SET 03/11/2026 07:52:49 To Inq Call 0112303050 Get protected -Do not Share OTP',
            )
            .format,
        SmsBankFormat.unknown,
      );
      expect(
        detector
            .detect(
              message:
                  'Transfer between Bank of Ceylon and Seylan Bank completed.',
            )
            .format,
        SmsBankFormat.unknown,
      );
    });
  });

  group('BankFormatDetector strict production mode', () {
    const BankFormatDetector strictDetector = BankFormatDetector();
    final TrustedBankSenderRegistry legacyRegistry =
        buildLegacyUnverifiedBocRegistry();
    final BankFormatDetector strictLegacyRegistryDetector = BankFormatDetector(
      senderRegistry: legacyRegistry,
    );
    final BankFormatDetector explicitLegacyDetector = BankFormatDetector(
      senderRegistry: legacyRegistry,
      allowLegacyUnverifiedSenders: true,
    );

    test('rejects legacyUnverified aliases by default in strict production mode when registry marks them legacyUnverified', () {
      for (final String alias in const [
        'BOC',
        'BANKOFCEYLON',
        'BOCLANKA',
        'BOCSMS',
      ]) {
        final BankFormatDetectionResult result = strictLegacyRegistryDetector
            .detect(
              sender: alias,
              message: 'Your A/C 1234567890 Debited LKR 500.00 on 15/02/2026 at 10:30:00 Bal LKR 1,000.00',
            );
        expect(result.format, SmsBankFormat.unknown, reason: alias);
        expect(result.isRecognized, isFalse, reason: alias);
      }
    });

    test('identifies BOC via configured sender aliases only when legacy opt-in is explicitly enabled in non-release mode', () {
      final BankFormatDetectionResult result = explicitLegacyDetector.detect(
        sender: 'BOC',
        message: 'Your A/C 1234567890 Debited LKR 500.00 on 15/02/2026 at 10:30:00 Bal LKR 1,000.00',
      );
      expect(result.format, SmsBankFormat.bankOfCeylon);
      expect(result.isRecognized, isTrue);
      expect(result.hasConflict, isFalse);
    });

    test('rejects arbitrary phone numbers and unknown senders even with familiar bank bodies', () {
      final BankFormatDetectionResult phoneSender = strictDetector.detect(
        sender: '+94771234567',
        message: 'Your A/C 1234567890 Debited LKR 500.00 on 15/02/2026 at 10:30:00 Bal LKR 1,000.00',
      );
      expect(phoneSender.format, SmsBankFormat.unknown);
      expect(phoneSender.isRecognized, isFalse);

      final BankFormatDetectionResult familiarComb = strictDetector.detect(
        sender: 'UNKNOWN_SENDER',
        message: 'Dear Customer, a purchase transaction of LKR 1,500.00 at KEELLS on 15/02/2026 10:30:00 has been made on your Commercial Bank Card ending 1234.',
      );
      expect(familiarComb.format, SmsBankFormat.unknown);

      final BankFormatDetectionResult noSender = strictDetector.detect(
        message: 'LKR 1,430.00 debited from AC 8122 via ATM at ICBS CASH SET 03/11/2026 07:52:49 To Inq Call 0112303050',
      );
      expect(noSender.format, SmsBankFormat.unknown);
    });

    test(
      'rejects conflicting sender and body identification in strict mode',
      () {
        final BankFormatDetectionResult conflict = explicitLegacyDetector
            .detect(
              sender: 'BOC',
              message: 'Your Account 036012815850120 was debited by LKR 9,500.00 DEBIT - IB CEFTS on 31/01/2024 01:37:45 PM. Thank you. SEYLAN SMS ALERT',
            );
        expect(conflict.format, SmsBankFormat.unknown);
        expect(conflict.hasConflict, isTrue);
      },
    );

    test('release build guard forces strict mode and blocks legacy aliases even when explicitly requested', () {
      const BankFormatDetector releaseGuardedDetector =
          BankFormatDetector.development(isReleaseBuild: true);
      expect(
        releaseGuardedDetector.effectiveMode,
        BankFormatDetectionMode.strictProduction,
      );
      expect(
        releaseGuardedDetector.effectiveAllowLegacyUnverifiedSenders,
        isFalse,
      );
      final BankFormatDetectionResult result = releaseGuardedDetector.detect(
        sender: '+94771234567',
        message: 'Your Account 036012815850120 was debited by LKR 9,500.00 DEBIT - IB CEFTS on 31/01/2024 01:37:45 PM. Thank you. SEYLAN SMS ALERT',
      );
      expect(result.format, SmsBankFormat.unknown);

      final BankFormatDetector releaseLegacyAttempt = BankFormatDetector(
        senderRegistry: legacyRegistry,
        allowLegacyUnverifiedSenders: true,
        isReleaseBuild: true,
      );
      expect(
        releaseLegacyAttempt.effectiveAllowLegacyUnverifiedSenders,
        isFalse,
      );
      final BankFormatDetectionResult blockedBoc = releaseLegacyAttempt.detect(
        sender: 'BOC',
        message:
            'Online Transfer Debit Rs 2700.00 From A/C No XXXXXXXXXX906. '
            'Balance available Rs 5779.13 - Thank you for banking with BOC',
      );
      expect(blockedBoc.format, SmsBankFormat.unknown);
      expect(blockedBoc.isRecognized, isFalse);
    });

    test('fails closed across all six unconfigured banks when registry leaves them unconfigured', () {
      const List<({String sender, String body})> unconfiguredSamples = [
        (
          sender: 'COMB',
          body: 'Dear Cardholder, Purchase at My Fees lk COLOMBO 01 LK for LKR 22,500.00 on 15/07/26 08:09 PM has been authorised on your debit card ending #**.',
        ),
        (
          sender: 'HNB',
          body: 'HNB SMS ALERT: PURCHASE, Debit account : 1980***9498, Location : SUPER MART, LK, Amount : 4530.00 LKR, Av.Bal : 7792.66 LKR, Date : 16.11.26, Time : 20:33',
        ),
        (
          sender: 'PEOPLESBANK',
          body: 'Dear Sir/Madam, Your A/C 053-2001****18 has been Credited by Rs. 1,000.00 (CDM @09:20 04/09/2026 at Nawalapitiya). [Av_Bal: Rs. 91,593.63 as of SMS]',
        ),
        (
          sender: 'PABC',
          body: 'Yr A/C **1000 Debited LKR 3,935.00:[CEFTOUT/6010/0004681906/shoe rack/CFT] on 10-08 14:20:00 As of available bal : 21,394.56 - 0114667222',
        ),
        (
          sender: 'SEYLAN',
          body: 'Your Account 036012815850120 was debited by LKR 9,500.00 DEBIT - IB CEFTS on 31/01/2024 01:37:45 PM. Thank you. SEYLAN SMS ALERT',
        ),
        (
          sender: 'SAMPATH',
          body: 'LKR 1,430.00 debited from AC 8122 via ATM at ICBS CASH SET 03/11/2026 07:52:49 To Inq Call 0112303050 Get protected -Do not Share OTP',
        ),
      ];

      for (final sample in unconfiguredSamples) {
        final BankFormatDetectionResult result = strictLegacyRegistryDetector
            .detect(sender: sample.sender, message: sample.body);
        expect(result.format, SmsBankFormat.unknown, reason: sample.sender);
        expect(result.isRecognized, isFalse, reason: sample.sender);
      }
    });

    test('enforces explicit legacyUnverified policy and records verification provenance', () {
      final BankFormatDetectionResult defaultBlocked =
          strictLegacyRegistryDetector.detect(
            sender: 'BOC',
            message:
                'Online Transfer Debit Rs 2700.00 From A/C No XXXXXXXXXX906. '
                'Balance available Rs 5779.13 - Thank you for banking with BOC',
          );
      expect(defaultBlocked.format, SmsBankFormat.unknown);
      expect(defaultBlocked.isRecognized, isFalse);

      final BankFormatDetectionResult optedInLegacy = explicitLegacyDetector
          .detect(
            sender: 'BOC',
            message:
                'Online Transfer Debit Rs 2700.00 From A/C No XXXXXXXXXX906. '
                'Balance available Rs 5779.13 - Thank you for banking with BOC',
          );
      expect(optedInLegacy.format, SmsBankFormat.bankOfCeylon);
      expect(
        optedInLegacy.matchedClues,
        contains('verification:legacyUnverified'),
      );
    });

    test(
      'keeps content candidate detection independent from sender verification',
      () {
        const String spoofedSampathBody =
            'LKR 1,430.00 debited from AC 8122 via ATM at ICBS CASH SET '
            '03/11/2026 07:52:49 To Inq Call 0112303050 Get protected '
            '-Do not Share OTP';

        // Content format identifies Sampath as possible bank...
        expect(
          strictDetector.detectPossibleBankFormatByContent(spoofedSampathBody),
          SmsBankFormat.sampathBank,
        );

        // ...but strict production fails closed when sender is unverified/spoofed.
        final BankFormatDetectionResult spoofedRes = strictDetector.detect(
          sender: 'SAMPATH-BANK-SPOOF',
          packageName: 'com.google.android.apps.messaging',
          message: spoofedSampathBody,
        );
        expect(spoofedRes.format, SmsBankFormat.unknown);
        expect(spoofedRes.isRecognized, isFalse);
        expect(spoofedRes.contentCandidateFormat, SmsBankFormat.sampathBank);
      },
    );
  });
}
