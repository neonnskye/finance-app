import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:finance_app/data/repositories/account_repository.dart';
import 'package:finance_app/data/repositories/pending_sms_repository.dart';
import 'package:finance_app/data/repositories/sms_account_mapping_repository.dart';
import 'package:finance_app/data/repositories/sms_sync_settings_repository.dart';
import 'package:finance_app/data/repositories/transaction_repository.dart';
import 'package:finance_app/domain/models/account.dart';
import 'package:finance_app/domain/models/currency.dart';
import 'package:finance_app/domain/models/pending_sms_transaction.dart';
import 'package:finance_app/domain/models/sms_account_mapping.dart';
import 'package:finance_app/domain/models/sms_sync_settings.dart';
import 'package:finance_app/domain/models/transaction_record.dart';
import 'package:finance_app/sms_parser/data/mock_sms_samples.dart';
import 'package:finance_app/sms_parser/domain/models/incoming_sms_notification.dart';
import 'package:finance_app/sms_parser/domain/models/sms_bank_format.dart';
import 'package:finance_app/sms_parser/domain/services/bank_format_detector.dart';
import 'package:finance_app/sms_parser/domain/services/sms_notification_source.dart';
import 'package:finance_app/sms_parser/domain/services/sms_sync_processor.dart';
import 'package:finance_app/sms_parser/domain/services/sms_transaction_parser.dart';
import 'package:finance_app/sms_parser/domain/services/trusted_bank_sender_registry.dart';
import 'package:finance_app/ui/core/theme/app_theme.dart';
import 'package:finance_app/ui/features/accounts/view_models/accounts_view_model.dart';
import 'package:finance_app/ui/features/sms_sync/view_models/sms_sync_coordinator.dart';
import 'package:finance_app/ui/features/sms_sync/views/pending_sms_review_view.dart';

Widget _wrapWithApp(Widget home) {
  return MaterialApp(
    theme: buildAppTheme(
      colorScheme: fallbackColorScheme(brightness: Brightness.dark),
    ),
    home: home,
  );
}

void main() {
  final DateTime baseTime = DateTime(2026, 12, 23, 14, 0);

  String sampleBody(String id) =>
      MockSmsSamples.all.firstWhere((MockSmsSample s) => s.id == id).message;

  final List<
    ({
      SmsBankFormat format,
      String validSender,
      String sampleId,
      TransactionDirection expectedDirection,
      int expectedAmountMinor,
    })
  >
  allSevenBanks = [
    (
      format: SmsBankFormat.bankOfCeylon,
      validSender: 'BOC',
      sampleId: 'sms_boc_debit',
      expectedDirection: TransactionDirection.debit,
      expectedAmountMinor: 270000,
    ),
    (
      format: SmsBankFormat.commercialBankOfCeylon,
      validSender: 'COMBANK',
      sampleId: 'sms_comb_card_purchase',
      expectedDirection: TransactionDirection.debit,
      expectedAmountMinor: 2250000,
    ),
    (
      format: SmsBankFormat.hattonNationalBank,
      validSender: 'HNB',
      sampleId: 'sms_hnb_purchase',
      expectedDirection: TransactionDirection.debit,
      expectedAmountMinor: 453000,
    ),
    (
      format: SmsBankFormat.peoplesBank,
      validSender: 'PeoplesBank',
      sampleId: 'sms_pb_cdm_credit',
      expectedDirection: TransactionDirection.credit,
      expectedAmountMinor: 100000,
    ),
    (
      format: SmsBankFormat.sampathBank,
      validSender: 'SAMPATHTXN',
      sampleId: 'sms_sampath_credit',
      expectedDirection: TransactionDirection.credit,
      expectedAmountMinor: 300000,
    ),
    (
      format: SmsBankFormat.seylanBank,
      validSender: 'SEYLAN',
      sampleId: 'sms_seylan_debit',
      expectedDirection: TransactionDirection.debit,
      expectedAmountMinor: 950000,
    ),
    (
      format: SmsBankFormat.panAsiaBank,
      validSender: 'PABC ALERTS',
      sampleId: 'sms_pabc_ceft_debit',
      expectedDirection: TransactionDirection.debit,
      expectedAmountMinor: 393500,
    ),
  ];

  ({
    InMemoryAccountRepository accounts,
    InMemoryPendingSmsRepository pending,
    InMemoryTransactionRepository transactions,
    InMemorySmsSyncSettingsRepository settings,
    InMemorySmsAccountMappingRepository mappings,
    FakeSmsNotificationSource source,
    SmsSyncCoordinator coordinator,
  })
  createCoordinatorHarness({
    List<Account> initialAccounts = const [],
    List<SmsAccountMapping> initialMappings = const [],
    SmsSyncSettings? initialSettings,
    SmsTransactionParser parser = const SmsTransactionParser(
      isReleaseBuild: true,
    ),
  }) {
    final InMemoryAccountRepository accounts = InMemoryAccountRepository(
      initialAccounts: initialAccounts,
    );
    final InMemoryPendingSmsRepository pending = InMemoryPendingSmsRepository();
    final InMemoryTransactionRepository transactions =
        InMemoryTransactionRepository(
          accountRepository: accounts,
          pendingSmsRepository: pending,
        );
    final InMemorySmsSyncSettingsRepository settings =
        InMemorySmsSyncSettingsRepository(
          initialSettings:
              initialSettings ??
              SmsSyncSettings(
                isEnabled: true,
                syncMode: SmsSyncMode.review,
                bocEnabled: true,
                showPostRecordAlerts: true,
                updatedAt: baseTime,
              ),
        );
    final InMemorySmsAccountMappingRepository mappings =
        InMemorySmsAccountMappingRepository(initial: initialMappings);
    final FakeSmsNotificationSource source = FakeSmsNotificationSource(
      deduplicateProcessedFingerprints: true,
      clock: () => baseTime,
    );
    final SmsSyncProcessor processor = SmsSyncProcessor(
      notificationSource: source,
      settingsRepository: settings,
      mappingRepository: mappings,
      pendingSmsRepository: pending,
      transactionRepository: transactions,
      accountRepository: accounts,
      parser: parser,
      clock: () => baseTime,
    );
    final SmsSyncCoordinator coordinator = SmsSyncCoordinator(
      notificationSource: source,
      settingsRepository: settings,
      mappingRepository: mappings,
      pendingSmsRepository: pending,
      transactionRepository: transactions,
      accountRepository: accounts,
      processor: processor,
      clock: () => baseTime,
    );
    return (
      accounts: accounts,
      pending: pending,
      transactions: transactions,
      settings: settings,
      mappings: mappings,
      source: source,
      coordinator: coordinator,
    );
  }

  group('Issue 1 — Restore Auto-Sync across all 7 banks & Alert ON/OFF', () {
    for (final bank in allSevenBanks) {
      test(
        '${bank.format.bankName}: Auto-Sync persists with Alerts ON and OFF; Alerts OFF only suppresses notifications',
        () async {
          for (final bool alertsOn in [true, false]) {
            final h = createCoordinatorHarness(
              initialSettings: SmsSyncSettings(
                isEnabled: true,
                syncMode: SmsSyncMode.autoSync,
                bocEnabled: true,
                showPostRecordAlerts: alertsOn,
                updatedAt: baseTime,
              ),
            );
            addTearDown(() async {
              h.coordinator.dispose();
              await h.source.dispose();
            });

            await h.coordinator.initialize();
            // Adding a monitored bank while Auto-Sync is already active must
            // automatically inherit allowAutoSync = true.
            expect(
              await h.coordinator.upsertAccountMapping(
                bankFormat: bank.format.name,
                targetAccountType: 'savings',
              ),
              isTrue,
            );
            expect(h.coordinator.mappings.single.allowAutoSync, isTrue);

            h.source.enqueueIncomingForSync(
              IncomingSmsNotification(
                notificationKey: 'nk_reg_${bank.format.name}_$alertsOn',
                packageName: 'com.google.android.apps.messaging',
                sender: bank.validSender,
                body: sampleBody(bank.sampleId),
                receivedAt: baseTime,
                exactFingerprint: 'fp_reg_${bank.format.name}_$alertsOn',
              ),
              emitLiveEvent: false,
            );

            await h.coordinator.syncPendingQueue();

            expect(h.coordinator.pendingCount, 0);
            expect(h.source.shownConfirmationNotifications, isEmpty);

            final List<TransactionRecord> txs = await h.transactions
                .getTransactions();
            expect(txs, hasLength(1));
            expect(txs.single.bankName, bank.format.bankName);
            expect(txs.single.transactionType, bank.expectedDirection);
            expect(txs.single.amountMinor, bank.expectedAmountMinor);

            final List<Account> allAccounts = await h.accounts.getAccounts();
            expect(allAccounts, hasLength(1));
            final int expectedBalance =
                bank.expectedDirection == TransactionDirection.credit
                ? bank.expectedAmountMinor
                : -bank.expectedAmountMinor;
            expect(allAccounts.single.balanceMinor, expectedBalance);

            if (alertsOn) {
              expect(h.source.shownAddedNotifications, hasLength(1));
            } else {
              expect(h.source.shownAddedNotifications, isEmpty);
            }
          }
        },
      );
    }

    test('reconciles stale allowAutoSync=false mappings on initialize when global Auto-Sync is already enabled', () async {
      const Account bocAccount = Account(
        id: 'acc_boc_existing',
        name: 'Bank of Ceylon',
        subtitle: 'Savings',
        color: Color(0xFFD97706),
        balanceMinor: 1000000,
        currency: Currency.lkr,
      );
      final h = createCoordinatorHarness(
        initialAccounts: const [bocAccount],
        initialMappings: [
          SmsAccountMapping(
            id: 'map_stale_boc',
            bankFormat: SmsBankFormat.bankOfCeylon.name,
            targetAccountType: 'savings',
            // Legacy stale state saved before global mode propagation.
            allowAutoSync: false,
            createdAt: baseTime,
          ),
        ],
        initialSettings: SmsSyncSettings(
          isEnabled: true,
          syncMode: SmsSyncMode.autoSync,
          bocEnabled: true,
          showPostRecordAlerts: false,
          updatedAt: baseTime,
        ),
      );
      addTearDown(() async {
        h.coordinator.dispose();
        await h.source.dispose();
      });

      h.source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_stale_reconcile',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body: sampleBody('sms_boc_debit'),
          receivedAt: baseTime,
          exactFingerprint: 'fp_stale_reconcile',
        ),
        emitLiveEvent: false,
      );

      await h.coordinator.initialize();

      expect(h.coordinator.mappings.single.allowAutoSync, isTrue);
      expect(h.coordinator.pendingCount, 0);
      expect(await h.transactions.getTransactions(), hasLength(1));
      expect(
        (await h.accounts.getAccountById(bocAccount.id))!.balanceMinor,
        1000000 - 270000,
      );
      expect(h.source.shownAddedNotifications, isEmpty);
    });

    test(
      'Review First behaviour remains unchanged with Alerts ON and OFF',
      () async {
        for (final bool alertsOn in [true, false]) {
          final h = createCoordinatorHarness(
            initialSettings: SmsSyncSettings(
              isEnabled: true,
              syncMode: SmsSyncMode.review,
              bocEnabled: true,
              showPostRecordAlerts: alertsOn,
              updatedAt: baseTime,
            ),
          );
          addTearDown(() async {
            h.coordinator.dispose();
            await h.source.dispose();
          });

          await h.coordinator.initialize();
          await h.coordinator.upsertAccountMapping(
            bankFormat: SmsBankFormat.bankOfCeylon.name,
            targetAccountType: 'savings',
          );
          expect(h.coordinator.mappings.single.allowAutoSync, isFalse);

          h.source.enqueueIncomingForSync(
            IncomingSmsNotification(
              notificationKey: 'nk_rev_unchanged_$alertsOn',
              packageName: 'com.google.android.apps.messaging',
              sender: 'BOC',
              body: sampleBody('sms_boc_debit'),
              receivedAt: baseTime,
              exactFingerprint: 'fp_rev_unchanged_$alertsOn',
            ),
            emitLiveEvent: false,
          );
          await h.coordinator.syncPendingQueue();

          expect(h.coordinator.pendingCount, 1);
          expect(await h.transactions.getTransactions(), isEmpty);
          expect(h.source.shownAddedNotifications, isEmpty);
          expect(h.source.shownConfirmationNotifications, hasLength(1));
        }
      },
    );
  });

  group('Issue 2 — Confirm Held Bank Messages (Format Mismatch)', () {
    testWidgets(
      'format-mismatch held bank SMS offers Confirm instead of Retry, moves safely to Pending SMS Review, preserves duplicate & balance integrity, and commits cleanly',
      (WidgetTester tester) async {
        const Account bocAccount = Account(
          id: 'acc_boc_sav',
          name: 'Bank of Ceylon',
          subtitle: 'Savings',
          color: Color(0xFFD97706),
          balanceMinor: 500000,
          currency: Currency.lkr,
        );
        final h = createCoordinatorHarness(
          initialAccounts: const [bocAccount],
          initialMappings: [
            SmsAccountMapping(
              id: 'map_boc_sav',
              bankFormat: SmsBankFormat.bankOfCeylon.name,
              targetAccountType: 'savings',
              allowAutoSync: true,
              createdAt: baseTime,
            ),
          ],
          initialSettings: SmsSyncSettings(
            isEnabled: true,
            syncMode: SmsSyncMode.autoSync,
            bocEnabled: true,
            showPostRecordAlerts: true,
            updatedAt: baseTime,
          ),
        );
        final AccountsViewModel accountsVm = AccountsViewModel(
          accountRepository: h.accounts,
        );
        addTearDown(() async {
          h.coordinator.dispose();
          accountsVm.dispose();
          await h.source.dispose();
        });
        await accountsVm.loadAccounts();

        // Non-standard BOC format (recognized sender 'BOC', financial text,
        // does not match strict BOC template).
        h.source.enqueueIncomingForSync(
          IncomingSmsNotification(
            notificationKey: 'nk_boc_mismatch',
            packageName: 'com.google.android.apps.messaging',
            sender: 'BOC',
            body:
                'BOC Alert: Your account was debited LKR 1,500.00 at Keells '
                'Super on 23/12/2026. Avl Bal LKR 3,500.00.',
            receivedAt: baseTime,
            exactFingerprint: 'fp_boc_mismatch',
          ),
          emitLiveEvent: false,
        );

        await h.coordinator.initialize();

        expect(h.coordinator.pendingCount, 0);
        expect(h.coordinator.queueDiagnostics.rejectedIncomingCount, 1);
        final RejectedIncomingQueueItem held =
            h.coordinator.queueDiagnostics.rejectedIncomingItems.single;
        expect(
          held.rejectionReason,
          NativeIncomingRejectionReason.unsupportedBankFormat,
        );
        expect(held.detectedBankFormat, SmsBankFormat.bankOfCeylon.name);
        expect(held.canConfirmFormatMismatch, isTrue);

        await tester.pumpWidget(
          _wrapWithApp(
            PendingSmsReviewView(
              coordinator: h.coordinator,
              accountsViewModel: accountsVm,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Format-mismatch held card must show Confirm, NOT Retry.
        expect(find.text('1 Held Notification'), findsOneWidget);
        expect(find.widgetWithText(FilledButton, 'Confirm'), findsOneWidget);
        expect(find.widgetWithText(FilledButton, 'Retry'), findsNothing);

        // Tap Confirm -> moves safely into Pending SMS Review (NOT auto-committed).
        await tester.tap(find.widgetWithText(FilledButton, 'Confirm'));
        await tester.pumpAndSettle();

        expect(h.coordinator.queueDiagnostics.rejectedIncomingCount, 0);
        expect(h.coordinator.pendingCount, 1);
        expect(await h.transactions.getTransactions(), isEmpty);

        final PendingSmsTransaction pendingItem =
            h.coordinator.pendingTransactions.single;
        expect(pendingItem.amountMinor, 150000);
        expect(pendingItem.transactionType, 'debit');
        expect(pendingItem.currency, 'LKR');
        expect(pendingItem.bankFormat, SmsBankFormat.bankOfCeylon.name);
        expect(
          pendingItem.validationWarnings,
          contains(SmsSyncProcessor.formatMismatchReviewWarning),
        );

        // Now user explicitly confirms the Pending SMS Review card -> commits to ledger
        // and updates balance accurately.
        await tester.tap(find.widgetWithText(FilledButton, 'Confirm'));
        await tester.pumpAndSettle();

        expect(h.coordinator.pendingCount, 0);
        final List<TransactionRecord> committed = await h.transactions
            .getTransactions();
        expect(committed, hasLength(1));
        expect(committed.single.amountMinor, 150000);
        expect(
          (await h.accounts.getAccountById(bocAccount.id))!.balanceMinor,
          500000 - 150000,
        );

        // Duplicate detection preserved: confirming another mismatched SMS with
        // identical amount & unchanged resulting balance flags Possible Duplicate.
        h.source.enqueueIncomingForSync(
          IncomingSmsNotification(
            notificationKey: 'nk_boc_mismatch_dup',
            packageName: 'com.google.android.apps.messaging',
            sender: 'BOC',
            body:
                'BOC Alert: Your account was debited LKR 1,500.00 at Keells '
                'Super on 23/12/2026. Avl Bal LKR 3,500.00.',
            receivedAt: baseTime.add(const Duration(minutes: 2)),
            exactFingerprint: 'fp_boc_mismatch_dup',
          ),
          emitLiveEvent: false,
        );
        await h.coordinator.syncPendingQueue();
        expect(h.coordinator.queueDiagnostics.rejectedIncomingCount, 1);
        final RejectedIncomingQueueItem dupHeld =
            h.coordinator.queueDiagnostics.rejectedIncomingItems.single;
        expect(
          await h.coordinator.confirmHeldFormatMismatchItem(dupHeld),
          isTrue,
        );
        expect(h.coordinator.pendingCount, 1);
        expect(
          h.coordinator.pendingTransactions.single.isPossibleDuplicate,
          isTrue,
        );
      },
    );

    testWidgets(
      'security failures (unverifiedSender / senderBodyConflict) keep Retry and cannot be bypassed via Confirm',
      (WidgetTester tester) async {
        final h = createCoordinatorHarness(
          parser: const SmsTransactionParser(
            isReleaseBuild: true,
            formatDetector: BankFormatDetector(
              senderRegistry: TrustedBankSenderRegistry.fromEntries(
                entries: [
                  TrustedSenderAliasEntry(
                    bankFormat: SmsBankFormat.bankOfCeylon,
                    alias: 'BOC',
                    verificationStatus:
                        SenderAliasVerificationStatus.legacyUnverified,
                  ),
                  TrustedSenderAliasEntry(
                    bankFormat: SmsBankFormat.hattonNationalBank,
                    alias: 'HNB',
                    verificationStatus: SenderAliasVerificationStatus.verified,
                  ),
                ],
              ),
            ),
          ),
        );
        final AccountsViewModel accountsVm = AccountsViewModel(
          accountRepository: h.accounts,
        );
        addTearDown(() async {
          h.coordinator.dispose();
          accountsVm.dispose();
          await h.source.dispose();
        });
        await accountsVm.loadAccounts();

        // 1. Unverified sender security failure.
        h.source.enqueueIncomingForSync(
          IncomingSmsNotification(
            notificationKey: 'nk_sec_unver',
            packageName: 'com.google.android.apps.messaging',
            sender: 'BOC',
            body: sampleBody('sms_boc_debit'),
            receivedAt: baseTime,
            exactFingerprint: 'fp_sec_unver',
          ),
          emitLiveEvent: false,
        );
        // 2. Cross-bank sender/body conflict security failure (HNB sender with BOC body).
        h.source.enqueueIncomingForSync(
          IncomingSmsNotification(
            notificationKey: 'nk_sec_conflict',
            packageName: 'com.google.android.apps.messaging',
            sender: 'HNB',
            body: sampleBody('sms_boc_debit'),
            receivedAt: baseTime,
            exactFingerprint: 'fp_sec_conflict',
          ),
          emitLiveEvent: false,
        );

        await h.coordinator.initialize();
        expect(h.coordinator.queueDiagnostics.rejectedIncomingCount, 2);

        for (final RejectedIncomingQueueItem item
            in h.coordinator.queueDiagnostics.rejectedIncomingItems) {
          expect(item.canConfirmFormatMismatch, isFalse);
          expect(
            await h.coordinator.confirmHeldFormatMismatchItem(item),
            isFalse,
          );
        }
        expect(h.coordinator.pendingCount, 0);

        await tester.pumpWidget(
          _wrapWithApp(
            PendingSmsReviewView(
              coordinator: h.coordinator,
              accountsViewModel: accountsVm,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.widgetWithText(FilledButton, 'Confirm'), findsNothing);
        expect(find.widgetWithText(FilledButton, 'Retry'), findsNWidgets(2));
      },
    );
  });

  group(
    'Issue 3 — Ignore Non-Bank SMS (Airtel and other non-bank senders)',
    () {
      test('Airtel and other non-bank financial-looking SMS are completely ignored and never appear in Pending SMS Review', () async {
        final h = createCoordinatorHarness(
          initialSettings: SmsSyncSettings(
            isEnabled: true,
            syncMode: SmsSyncMode.review,
            bocEnabled: true,
            showPostRecordAlerts: true,
            updatedAt: baseTime,
          ),
        );
        addTearDown(() async {
          h.coordinator.dispose();
          await h.source.dispose();
        });

        await h.coordinator.initialize();

        final List<({String sender, String body})> nonBankMessages = [
          (
            sender: 'Airtel',
            body:
                'Your Airtel account has been credited with Rs 250.00. '
                'Available Balance Rs 500.00.',
          ),
          (
            sender: 'AIRTEL',
            body:
                'Payment of LKR 1,250.00 received for your Airtel postpaid '
                'account 0751234567. Balance LKR 0.00.',
          ),
          (
            sender: 'Dialog',
            body:
                'Your Dialog account was debited Rs 599.00 for data package. '
                'Balance Rs 101.00.',
          ),
          (
            sender: 'Mobitel',
            body: 'Payment of Rs 800.00 credited to your Mobitel account.',
          ),
          (sender: '+94771234567', body: sampleBody('sms_boc_debit')),
          (
            sender: 'UNKNOWNBANK',
            body: 'Your account was debited LKR 5,000.00 at Shop.',
          ),
        ];

        for (int i = 0; i < nonBankMessages.length; i++) {
          h.source.enqueueIncomingForSync(
            IncomingSmsNotification(
              notificationKey: 'nk_nonbank_$i',
              packageName: 'com.google.android.apps.messaging',
              sender: nonBankMessages[i].sender,
              body: nonBankMessages[i].body,
              receivedAt: baseTime.add(Duration(minutes: i)),
              exactFingerprint: 'fp_nonbank_$i',
            ),
            emitLiveEvent: false,
          );
        }

        final SmsSyncCycleResult? result = await h.coordinator
            .syncPendingQueue();
        expect(result, isNotNull);
        expect(result!.incomingSkipped, nonBankMessages.length);
        expect(result.incomingRejected, 0);
        expect(result.pendingSaved, 0);
        expect(result.autoRecorded, 0);

        expect(h.coordinator.pendingTransactions, isEmpty);
        expect(h.coordinator.queueDiagnostics.rejectedIncomingCount, 0);
        expect(h.coordinator.queueDiagnostics.rejectedIncomingItems, isEmpty);
        expect(await h.transactions.getTransactions(), isEmpty);
        expect(h.source.shownConfirmationNotifications, isEmpty);
        expect(h.source.shownAddedNotifications, isEmpty);
      });
    },
  );

  group('Issue 4 — Simplify Pending SMS Review UI', () {
    testWidgets(
      'removes Sync Now and top-right Refresh buttons while preserving review, edit, confirm, and dismiss',
      (WidgetTester tester) async {
        const Account bocAccount = Account(
          id: 'acc_boc_ui',
          name: 'Bank of Ceylon',
          subtitle: 'Savings',
          color: Color(0xFFD97706),
          balanceMinor: 500000,
          currency: Currency.lkr,
        );
        final h = createCoordinatorHarness(
          initialAccounts: const [bocAccount],
          initialMappings: [
            SmsAccountMapping(
              id: 'map_boc_ui',
              bankFormat: SmsBankFormat.bankOfCeylon.name,
              targetAccountType: 'savings',
              allowAutoSync: false,
              createdAt: baseTime,
            ),
          ],
        );
        final AccountsViewModel accountsVm = AccountsViewModel(
          accountRepository: h.accounts,
        );
        addTearDown(() async {
          h.coordinator.dispose();
          accountsVm.dispose();
          await h.source.dispose();
        });
        await accountsVm.loadAccounts();
        await h.coordinator.initialize();

        bool openedSettings = false;
        await tester.pumpWidget(
          _wrapWithApp(
            PendingSmsReviewView(
              coordinator: h.coordinator,
              accountsViewModel: accountsVm,
              onOpenSettings: () => openedSettings = true,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Empty state: NO Sync Now, NO Refresh button; Settings button preserved.
        expect(find.text('Sync Now'), findsNothing);
        expect(find.byIcon(Icons.refresh_rounded), findsNothing);
        expect(find.byTooltip('Sync Pending Queue'), findsNothing);
        expect(find.text('SMS Sync Settings'), findsOneWidget);

        await tester.tap(find.text('SMS Sync Settings'));
        expect(openedSettings, isTrue);

        // Enqueue a valid BOC transaction in Review First mode.
        h.source.enqueueIncomingForSync(
          IncomingSmsNotification(
            notificationKey: 'nk_ui_review_card',
            packageName: 'com.google.android.apps.messaging',
            sender: 'BOC',
            body: sampleBody('sms_boc_debit'),
            receivedAt: baseTime,
            exactFingerprint: 'fp_ui_review_card',
          ),
          emitLiveEvent: false,
        );
        await h.coordinator.syncPendingQueue();
        await tester.pumpAndSettle();

        // Populated state: still NO Refresh or Sync Now; Edit, Confirm, Dismiss preserved.
        expect(find.text('Sync Now'), findsNothing);
        expect(find.byIcon(Icons.refresh_rounded), findsNothing);
        expect(find.widgetWithText(TextButton, 'Dismiss'), findsOneWidget);
        expect(find.widgetWithText(OutlinedButton, 'Edit'), findsOneWidget);
        expect(find.widgetWithText(FilledButton, 'Confirm'), findsOneWidget);

        // Confirm works cleanly and updates balance.
        await tester.tap(find.widgetWithText(FilledButton, 'Confirm'));
        await tester.pumpAndSettle();
        expect(h.coordinator.pendingCount, 0);
        expect(
          (await h.accounts.getAccountById(bocAccount.id))!.balanceMinor,
          500000 - 270000,
        );
      },
    );
  });
}
