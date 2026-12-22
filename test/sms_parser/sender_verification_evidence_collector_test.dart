import 'package:finance_app/sms_parser/domain/models/incoming_sms_notification.dart';
import 'package:finance_app/sms_parser/domain/models/native_sms_queue_models.dart';
import 'package:finance_app/sms_parser/domain/models/sms_bank_format.dart';
import 'package:finance_app/sms_parser/domain/services/bank_format_detector.dart';
import 'package:finance_app/sms_parser/domain/services/sender_verification_evidence_collector.dart';
import 'package:finance_app/sms_parser/domain/services/trusted_bank_sender_registry.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('SenderVerificationEvidenceCollector & Seven-Bank Readiness', () {
    test(
      'fails closed in release mode (collects and exposes zero evidence)',
      () {
        const SenderVerificationEvidenceCollector releaseCollector =
            SenderVerificationEvidenceCollector(isDebugMode: false);

        final IncomingSmsNotification notification = IncomingSmsNotification(
          notificationKey: 'nk_rel_1',
          packageName: 'com.google.android.apps.messaging',
          sender: 'TEST-BOC-OBS',
          senderSource: 'messaging_person',
          body:
              'Online Transfer Credit Rs 5000.00 To A/C No XXXXXXXXXX906 - BOC',
          receivedAt: DateTime(2026, 12, 22, 10, 0),
        );

        expect(
          releaseCollector.captureHeaderFromDebugNotification(notification),
          isNull,
        );
        expect(
          releaseCollector.aggregateHeaders(<ObservedNotificationSenderHeader>[
            ObservedNotificationSenderHeader(
              rawSender: 'TEST-BOC-OBS',
              normalizedSender: 'TESTBOCOBS',
              packageName: 'com.google.android.apps.messaging',
              senderSource: 'messaging_person',
              capturedAt: DateTime(2026, 12, 22, 10, 0),
            ),
          ]),
          isEmpty,
        );
      },
    );

    test('captures sanitized non-authoritative evidence without retaining SMS bodies or PII', () {
      const SenderVerificationEvidenceCollector collector =
          SenderVerificationEvidenceCollector(isDebugMode: true);

      final IncomingSmsNotification notification = IncomingSmsNotification(
        notificationKey: 'nk_dbg_1',
        packageName: 'com.google.android.apps.messaging',
        sender: '+94 77 123 4567',
        senderSource: 'messaging_person',
        body:
            'Online Transfer Credit Rs 25000.00 To A/C No XXXXXXXXXX906. '
            'Balance available Rs 95000.00 - Thank you for banking with BOC',
        receivedAt: DateTime(2026, 12, 22, 10, 15),
      );

      final ObservedNotificationSenderHeader? header = collector
          .captureHeaderFromDebugNotification(
            notification,
            notificationChannelId: 'sms_alerts_channel',
            notificationCategory: 'msg',
            deviceModel: 'Samsung SM-A346E',
            androidVersion: '14',
            androidSdkInt: 34,
          );

      expect(header, isNotNull);
      expect(header!.rawSender, '<PHONE:****4567>');
      expect(header.normalizedSender, '<PHONE:****4567>');
      expect(header.notificationChannelId, 'sms_alerts_channel');
      expect(header.notificationCategory, 'msg');
      expect(header.deviceModel, 'Samsung SM-A346E');
      expect(header.androidVersion, '14');
      expect(header.androidSdkInt, 34);
      expect(header.contentCandidateFormat, SmsBankFormat.bankOfCeylon);

      // Content candidate never causes strict production detector to trust
      // the unknown or phone sender.
      const BankFormatDetector strictDetector = BankFormatDetector(
        mode: BankFormatDetectionMode.strictProduction,
        isReleaseBuild: true,
      );
      final BankFormatDetectionResult strictResult = strictDetector.detect(
        sender: notification.sender,
        packageName: notification.packageName,
        senderSource: notification.senderSource,
        message: notification.body,
      );
      expect(strictResult.format, SmsBankFormat.unknown);
      expect(strictResult.isRecognized, isFalse);
      expect(strictResult.matchSource, BankFormatMatchSource.none);
      expect(strictResult.contentCandidateFormat, SmsBankFormat.bankOfCeylon);
    });

    test('aggregates observation history and enforces diversity + anti-spoofing rules before verification readiness', () {
      const SenderVerificationEvidenceCollector collector =
          SenderVerificationEvidenceCollector(isDebugMode: true);

      final List<ObservedNotificationSenderHeader> headers = [
        ObservedNotificationSenderHeader(
          rawSender: 'TEST-HNB-SYNTH',
          normalizedSender: 'TESTHNBSYNTH',
          packageName: 'com.google.android.apps.messaging',
          senderSource: 'messaging_person',
          notificationChannelId: 'incoming_sms',
          notificationCategory: 'msg',
          deviceModel: 'Samsung SM-A346E',
          androidVersion: '14',
          androidSdkInt: 34,
          observationCount: 1,
          capturedAt: DateTime(2026, 12, 20, 9, 0),
        ),
        ObservedNotificationSenderHeader(
          rawSender: 'TEST-HNB-SYNTH',
          normalizedSender: 'TESTHNBSYNTH',
          packageName: 'com.google.android.apps.messaging',
          senderSource: 'messaging_person',
          notificationChannelId: 'incoming_sms',
          notificationCategory: 'msg',
          deviceModel: 'Samsung SM-A346E',
          androidVersion: '14',
          androidSdkInt: 34,
          observationCount: 2,
          capturedAt: DateTime(2026, 12, 21, 11, 30),
        ),
        ObservedNotificationSenderHeader(
          rawSender: 'TEST-HNB-SYNTH',
          normalizedSender: 'TESTHNBSYNTH',
          packageName: 'com.google.android.apps.messaging',
          senderSource: 'messaging_person',
          notificationChannelId: 'incoming_sms',
          notificationCategory: 'msg',
          deviceModel: 'Google Pixel 8',
          androidVersion: '15',
          androidSdkInt: 35,
          observationCount: 3,
          capturedAt: DateTime(2026, 12, 22, 14, 45),
        ),
      ];

      final List<RejectedIncomingQueueItem> rejected = [
        RejectedIncomingQueueItem(
          queueId: 42,
          sender: 'TEST-HNB-SYNTH',
          rejectionReason: NativeIncomingRejectionReason.unknownSender,
          rawRejectionReason: 'unknown_sender',
          detectedBankFormat: SmsBankFormat.hattonNationalBank.name,
          createdAt: DateTime(2026, 12, 22, 14, 45),
        ),
      ];

      final List<SenderVerificationEvidenceRecord> records = collector
          .aggregateHeaders(headers, rejectedItems: rejected);
      expect(records, hasLength(1));

      final SenderVerificationEvidenceRecord record = records.single;
      expect(record.normalizedSender, 'TESTHNBSYNTH');
      expect(record.bankCandidate, SmsBankFormat.hattonNationalBank);
      expect(record.observationCount, 3);
      expect(record.distinctTimestampCount, 3);
      expect(record.deviceModels, {'Samsung SM-A346E', 'Google Pixel 8'});
      expect(record.androidVersions, {'14', '15'});
      expect(record.androidSdkInts, {34, 35});
      expect(
        record.currentRegistryStatus,
        SenderAliasVerificationStatus.unconfigured,
      );

      final SenderAliasPromotionReadiness readiness = collector
          .assessPromotionReadiness(
            record: record,
            targetBankFormat: SmsBankFormat.hattonNationalBank,
          );
      expect(readiness.isReady, isTrue);
      expect(readiness.missingRequirements, isEmpty);
      expect(readiness.suggestedAllowedPackageNames, {
        'com.google.android.apps.messaging',
      });
      expect(readiness.suggestedSupportedSenderSources, {'messaging_person'});

      final TrustedSenderAliasEntry verifiedEntry = readiness
          .buildVerifiedAliasEntry(
            alertChannel: 'core_account',
            verificationNote:
                'Synthetic test proof across 3 captures and 2 devices.',
          );
      expect(verifiedEntry.hasDocumentedVerificationMetadata, isTrue);
      expect(
        verifiedEntry.verificationStatus,
        SenderAliasVerificationStatus.verified,
      );

      final TrustedBankSenderRegistry updatedRegistry =
          const TrustedBankSenderRegistry().withVerifiedAlias(
            bankFormat: verifiedEntry.bankFormat,
            alias: verifiedEntry.alias,
            verificationEvidence: verifiedEntry.verificationEvidence!,
            allowedPackageNames: verifiedEntry.allowedPackageNames,
            supportedSenderSources: verifiedEntry.supportedSenderSources,
            verificationNote: verifiedEntry.verificationNote!,
            alertChannel: verifiedEntry.alertChannel,
          );

      expect(
        updatedRegistry
            .resolveSender(
              'TEST-HNB-SYNTH',
              packageName: 'com.google.android.apps.messaging',
              senderSource: 'messaging_person',
            )
            .isCarrierVerified,
        isTrue,
      );
      // Existing BOC entry must still remain legacyUnverified.
      expect(
        updatedRegistry
            .resolveSender(
              'BOC',
              packageName: 'com.google.android.apps.messaging',
              senderSource: 'messaging_person',
            )
            .verificationStatus,
        SenderAliasVerificationStatus.legacyUnverified,
      );
    });

    test('rejects single duplicated callbacks, phone numbers, generic headers, and missing provenance documentation', () {
      const SenderVerificationEvidenceCollector collector =
          SenderVerificationEvidenceCollector(isDebugMode: true);

      // Repeated identical timestamp even with count >= 3 fails distinct-timestamp check.
      final List<SenderVerificationEvidenceRecord> dupRecords = collector
          .aggregateHeaders([
            ObservedNotificationSenderHeader(
              rawSender: 'TEST-SAMPATH',
              normalizedSender: 'TESTSAMP',
              packageName: 'com.google.android.apps.messaging',
              senderSource: 'messaging_title',
              observationCount: 3,
              capturedAt: DateTime(2026, 12, 22, 12, 0),
            ),
          ]);
      final SenderAliasPromotionReadiness dupReadiness = collector
          .assessPromotionReadiness(
            record: dupRecords.single,
            targetBankFormat: SmsBankFormat.sampathBank,
          );
      expect(dupReadiness.isReady, isFalse);
      expect(
        dupReadiness.missingRequirements.any(
          (String r) => r.contains('distinct notification timestamps'),
        ),
        isTrue,
      );
      expect(
        () => dupReadiness.buildVerifiedAliasEntry(
          verificationNote: 'Should not allow unready promotion.',
        ),
        throwsStateError,
      );

      // Generic header rejected even with many captures.
      final SenderAliasPromotionReadiness genericReadiness = collector
          .assessPromotionReadiness(
            record: SenderVerificationEvidenceRecord(
              rawSender: 'BANK ALERT',
              normalizedSender: 'BANKALERT',
              packageName: 'com.google.android.apps.messaging',
              senderSource: 'notification_title',
              firstObservedAt: DateTime(2026, 12, 20),
              lastObservedAt: DateTime(2026, 12, 22),
              observationCount: 5,
              recentTimestamps: [
                DateTime(2026, 12, 20),
                DateTime(2026, 12, 21),
                DateTime(2026, 12, 22),
              ],
              currentRegistryStatus: SenderAliasVerificationStatus.unconfigured,
            ),
            targetBankFormat: SmsBankFormat.sampathBank,
          );
      expect(genericReadiness.isReady, isFalse);

      // Missing package restriction or verificationNote fails closed in createVerifiedEntry.
      expect(
        () => TrustedBankSenderRegistry.createVerifiedEntry(
          bankFormat: SmsBankFormat.bankOfCeylon,
          alias: 'TEST-BOC-VER',
          verificationEvidence: 'ev_1',
          allowedPackageNames: const <String>{},
          verificationNote: 'Valid note',
        ),
        throwsArgumentError,
      );
      expect(
        () => TrustedBankSenderRegistry.createVerifiedEntry(
          bankFormat: SmsBankFormat.bankOfCeylon,
          alias: 'TEST-BOC-VER',
          verificationEvidence: 'ev_1',
          allowedPackageNames: const <String>{
            'com.google.android.apps.messaging',
          },
          verificationNote: '   ',
        ),
        throwsArgumentError,
      );
    });

    test('default seven-bank verification matrix keeps BOC legacyUnverified and other six banks unconfigured', () {
      const SenderVerificationEvidenceCollector collector =
          SenderVerificationEvidenceCollector(isDebugMode: true);
      final List<BankVerificationMatrixEntry> matrix = collector
          .buildSevenBankMatrix();

      expect(matrix, hasLength(7));

      final BankVerificationMatrixEntry boc = matrix.firstWhere(
        (BankVerificationMatrixEntry e) =>
            e.bankFormat == SmsBankFormat.bankOfCeylon,
      );
      expect(boc.bankStatus, SenderAliasVerificationStatus.legacyUnverified);
      expect(boc.genuineObservationCount, 1);
      expect(boc.isReadyForManualVerification, isFalse);
      expect(boc.missingEvidence, isNotEmpty);

      for (final BankVerificationMatrixEntry other in matrix.where(
        (BankVerificationMatrixEntry e) =>
            e.bankFormat != SmsBankFormat.bankOfCeylon,
      )) {
        expect(other.bankStatus, SenderAliasVerificationStatus.unconfigured);
        expect(other.knownAliases, isEmpty);
        expect(other.genuineObservationCount, 0);
        expect(other.isReadyForManualVerification, isFalse);
        expect(other.missingEvidence, isNotEmpty);
      }
    });
  });
}
