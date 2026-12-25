import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:finance_app/data/database/app_database.dart';
import 'package:finance_app/data/repositories/account_repository.dart';
import 'package:finance_app/data/repositories/pending_sms_repository.dart';
import 'package:finance_app/data/repositories/sms_account_mapping_repository.dart';
import 'package:finance_app/data/repositories/sms_sync_settings_repository.dart';
import 'package:finance_app/data/repositories/transaction_repository.dart';
import 'package:finance_app/domain/models/account.dart';
import 'package:finance_app/domain/models/sms_sync_settings.dart';
import 'package:finance_app/domain/models/transaction_record.dart';
import 'package:finance_app/sms_parser/data/mock_sms_samples.dart';
import 'package:finance_app/sms_parser/domain/models/incoming_sms_notification.dart';
import 'package:finance_app/sms_parser/domain/models/sms_bank_format.dart';
import 'package:finance_app/sms_parser/domain/services/sms_notification_source.dart';
import 'package:finance_app/sms_parser/domain/services/sms_sync_processor.dart';
import 'package:finance_app/sms_parser/domain/services/sms_transaction_parser.dart';
import 'package:finance_app/sms_parser/domain/services/trusted_bank_sender_registry.dart';
import 'package:finance_app/ui/features/sms_sync/view_models/sms_sync_coordinator.dart';

void main() {
  final DateTime baseTime = DateTime(2026, 12, 23, 10, 0);

  String sampleBody(String id) =>
      MockSmsSamples.all.firstWhere((MockSmsSample s) => s.id == id).message;

  final List<
    ({
      SmsBankFormat format,
      String validSender,
      String sampleId,
      String mismatchedBodySampleId,
      TransactionDirection expectedDirection,
      int expectedAmountMinor,
    })
  >
  allSevenBanks = [
    (
      format: SmsBankFormat.bankOfCeylon,
      validSender: 'BOC',
      sampleId: 'sms_boc_debit',
      mismatchedBodySampleId: 'sms_hnb_purchase',
      expectedDirection: TransactionDirection.debit,
      expectedAmountMinor: 270000,
    ),
    (
      format: SmsBankFormat.commercialBankOfCeylon,
      validSender: 'COMBANK',
      sampleId: 'sms_comb_card_purchase',
      mismatchedBodySampleId: 'sms_boc_debit',
      expectedDirection: TransactionDirection.debit,
      expectedAmountMinor: 2250000,
    ),
    (
      format: SmsBankFormat.hattonNationalBank,
      validSender: 'HNB',
      sampleId: 'sms_hnb_purchase',
      mismatchedBodySampleId: 'sms_seylan_debit',
      expectedDirection: TransactionDirection.debit,
      expectedAmountMinor: 453000,
    ),
    (
      format: SmsBankFormat.peoplesBank,
      validSender: 'PeoplesBank',
      sampleId: 'sms_pb_cdm_credit',
      mismatchedBodySampleId: 'sms_sampath_credit',
      expectedDirection: TransactionDirection.credit,
      expectedAmountMinor: 100000,
    ),
    (
      format: SmsBankFormat.sampathBank,
      validSender: 'SAMPATHTXN',
      sampleId: 'sms_sampath_credit',
      mismatchedBodySampleId: 'sms_pb_cdm_credit',
      expectedDirection: TransactionDirection.credit,
      expectedAmountMinor: 300000,
    ),
    (
      format: SmsBankFormat.seylanBank,
      validSender: 'SEYLAN',
      sampleId: 'sms_seylan_debit',
      mismatchedBodySampleId: 'sms_pabc_ceft_debit',
      expectedDirection: TransactionDirection.debit,
      expectedAmountMinor: 950000,
    ),
    (
      format: SmsBankFormat.panAsiaBank,
      validSender: 'PABC ALERTS',
      sampleId: 'sms_pabc_ceft_debit',
      mismatchedBodySampleId: 'sms_comb_card_purchase',
      expectedDirection: TransactionDirection.debit,
      expectedAmountMinor: 393500,
    ),
  ];

  group('Simplified Seven-Bank Verification & Auto-Sync (Default Registry)', () {
    const TrustedBankSenderRegistry registry = TrustedBankSenderRegistry();
    const SmsTransactionParser parser = SmsTransactionParser(
      isReleaseBuild: true,
    );

    for (final bank in allSevenBanks) {
      test(
        '${bank.format.bankName}: valid alias + matching structure verifies; wrong alias or mismatched/non-bank structure fails',
        () {
          // 1. Registered alias resolves as verified.
          final TrustedBankSenderMatchResult senderMatch = registry
              .resolveSender(bank.validSender);
          expect(senderMatch.isMatched, isTrue);
          expect(senderMatch.format, bank.format);
          expect(
            senderMatch.verificationStatus,
            SenderAliasVerificationStatus.verified,
          );

          // 2. Correct sender alias + matching bank message structure -> verified parse.
          final SmsParseResult validParse = parser.parseIncomingNotification(
            IncomingSmsNotification(
              notificationKey: 'nk_ok_${bank.format.name}',
              packageName: 'com.google.android.apps.messaging',
              sender: bank.validSender,
              body: sampleBody(bank.sampleId),
              receivedAt: baseTime,
            ),
          );
          expect(validParse.isSuccess, isTrue);
          expect(validParse.detection.format, bank.format);
          expect(
            validParse.transaction!.resolvedAmountMinor,
            bank.expectedAmountMinor,
          );

          // 3. Incorrect / unregistered sender alias -> NOT verified.
          final SmsParseResult wrongSender = parser.parseIncomingNotification(
            IncomingSmsNotification(
              notificationKey: 'nk_wrong_sender_${bank.format.name}',
              packageName: 'com.google.android.apps.messaging',
              sender: 'FAKE_${bank.validSender}',
              body: sampleBody(bank.sampleId),
              receivedAt: baseTime,
            ),
          );
          expect(wrongSender.isFailure, isTrue);
          expect(wrongSender.detection.isRecognized, isFalse);

          // 4. Mismatched bank message structure -> NOT verified (conflict/failure).
          final SmsParseResult mismatchedBody = parser
              .parseIncomingNotification(
                IncomingSmsNotification(
                  notificationKey: 'nk_mismatch_${bank.format.name}',
                  packageName: 'com.google.android.apps.messaging',
                  sender: bank.validSender,
                  body: sampleBody(bank.mismatchedBodySampleId),
                  receivedAt: baseTime,
                ),
              );
          expect(mismatchedBody.isFailure, isTrue);

          // 5. Generic non-bank message structure with valid sender alias -> NOT verified.
          final SmsParseResult genericBody = parser.parseIncomingNotification(
            IncomingSmsNotification(
              notificationKey: 'nk_generic_${bank.format.name}',
              packageName: 'com.google.android.apps.messaging',
              sender: bank.validSender,
              body: 'Payment notice: You paid LKR 5,000.00 today.',
              receivedAt: baseTime,
            ),
          );
          expect(genericBody.isFailure, isTrue);
        },
      );

      test(
        '${bank.format.bankName}: Auto-Sync records automatically with default production parser (Alert ON notifies after commit; Alert OFF records silently)',
        () async {
          for (final bool alertOn in [true, false]) {
            final AppDatabase db = AppDatabase(NativeDatabase.memory(), false);
            final DriftAccountRepository accounts = DriftAccountRepository(
              database: db,
            );
            final DriftPendingSmsRepository pending = DriftPendingSmsRepository(
              database: db,
            );
            final DriftTransactionRepository txRepo =
                DriftTransactionRepository(database: db);
            final DriftSmsSyncSettingsRepository settings =
                DriftSmsSyncSettingsRepository(database: db);
            final DriftSmsAccountMappingRepository mappings =
                DriftSmsAccountMappingRepository(database: db);
            final FakeSmsNotificationSource source = FakeSmsNotificationSource(
              deduplicateProcessedFingerprints: true,
              clock: () => baseTime,
            );
            final SmsSyncCoordinator coordinator = SmsSyncCoordinator(
              notificationSource: source,
              settingsRepository: settings,
              mappingRepository: mappings,
              pendingSmsRepository: pending,
              transactionRepository: txRepo,
              accountRepository: accounts,
              processor: SmsSyncProcessor(
                notificationSource: source,
                settingsRepository: settings,
                mappingRepository: mappings,
                pendingSmsRepository: pending,
                transactionRepository: txRepo,
                accountRepository: accounts,
                parser: const SmsTransactionParser(isReleaseBuild: true),
                clock: () => baseTime,
              ),
              clock: () => baseTime,
            );
            addTearDown(() async {
              coordinator.dispose();
              source.dispose();
              await db.close();
            });

            await coordinator.initialize();
            await coordinator.setSyncEnabled(true);
            await coordinator.upsertAccountMapping(
              bankFormat: bank.format.name,
              targetAccountType: 'savings',
            );
            await coordinator.setSyncMode(SmsSyncMode.autoSync);
            await coordinator.setShowPostRecordAlerts(alertOn);

            source.enqueueIncomingForSync(
              IncomingSmsNotification(
                notificationKey: 'nk_auto_${bank.format.name}_$alertOn',
                packageName: 'com.google.android.apps.messaging',
                sender: bank.validSender,
                body: sampleBody(bank.sampleId),
                receivedAt: baseTime,
                exactFingerprint: 'fp_auto_${bank.format.name}_$alertOn',
              ),
            );
            await coordinator.syncPendingQueue();

            // Automatically persisted with ZERO pending review items and ZERO Review First alerts.
            expect(coordinator.pendingCount, 0);
            expect(source.shownConfirmationNotifications, isEmpty);

            final List<TransactionRecord> txs = await txRepo.getTransactions();
            expect(txs, hasLength(1));
            expect(txs.single.bankName, bank.format.bankName);
            expect(txs.single.transactionType, bank.expectedDirection);
            expect(txs.single.amountMinor, bank.expectedAmountMinor);

            final List<Account> allAccounts = await accounts.getAccounts();
            expect(allAccounts, hasLength(1));
            final int expectedBalance =
                bank.expectedDirection == TransactionDirection.credit
                ? bank.expectedAmountMinor
                : -bank.expectedAmountMinor;
            expect(allAccounts.single.balanceMinor, expectedBalance);

            if (alertOn) {
              expect(source.shownAddedNotifications, hasLength(1));
              expect(
                source.shownAddedNotifications.single.body,
                contains(bank.format.bankName),
              );
            } else {
              expect(source.shownAddedNotifications, isEmpty);
            }
          }
        },
      );
    }
  });
}
