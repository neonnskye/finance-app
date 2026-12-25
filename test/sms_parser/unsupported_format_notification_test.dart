import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:finance_app/data/repositories/account_repository.dart';
import 'package:finance_app/data/repositories/pending_sms_repository.dart';
import 'package:finance_app/data/repositories/sms_account_mapping_repository.dart';
import 'package:finance_app/data/repositories/sms_sync_settings_repository.dart';
import 'package:finance_app/data/repositories/transaction_repository.dart';
import 'package:finance_app/domain/models/account.dart';
import 'package:finance_app/domain/models/currency.dart';
import 'package:finance_app/domain/models/sms_account_mapping.dart';
import 'package:finance_app/domain/models/sms_sync_settings.dart';
import 'package:finance_app/sms_parser/data/mock_sms_samples.dart';
import 'package:finance_app/sms_parser/domain/models/incoming_sms_notification.dart';
import 'package:finance_app/sms_parser/domain/models/sms_bank_format.dart';
import 'package:finance_app/sms_parser/domain/services/sms_notification_source.dart';
import 'package:finance_app/sms_parser/domain/services/sms_sync_processor.dart';
import 'package:finance_app/sms_parser/domain/services/sms_transaction_parser.dart';
import 'package:finance_app/ui/core/theme/app_theme.dart';
import 'package:finance_app/ui/features/accounts/view_models/accounts_view_model.dart';
import 'package:finance_app/ui/features/dashboard/view_models/dashboard_view_model.dart';
import 'package:finance_app/ui/features/dashboard/views/dashboard_view.dart';
import 'package:finance_app/ui/features/sms_sync/view_models/sms_sync_coordinator.dart';
import 'package:finance_app/ui/features/sms_sync/views/pending_sms_review_view.dart';
import 'package:finance_app/ui/features/transactions/view_models/transactions_view_model.dart';

void main() {
  final DateTime baseTime = DateTime(2026, 12, 25, 23, 35);

  String sampleBody(String id) =>
      MockSmsSamples.all.firstWhere((MockSmsSample s) => s.id == id).message;

  const String unsupportedBocSms1 =
      'BOC Alert: Your account XXXX906 was debited LKR 350.00. '
      'Available balance: LKR 11603.40. Transaction ID: BOC987654. Thank you.';
  const String unsupportedBocSms2 =
      'BOC Alert: Your account XXXX906 was debited LKR 480.00. '
      'Available balance: LKR 11123.40. Transaction ID: BOC987655. Thank you.';

  ({
    InMemoryAccountRepository accounts,
    InMemoryPendingSmsRepository pending,
    InMemoryTransactionRepository transactions,
    InMemorySmsSyncSettingsRepository settings,
    InMemorySmsAccountMappingRepository mappings,
    FakeSmsNotificationSource source,
    SmsSyncCoordinator coordinator,
  })
  createHarness({
    bool showPostRecordAlerts = true,
    bool appNotificationsEnabled = true,
    SmsSyncMode syncMode = SmsSyncMode.autoSync,
  }) {
    const Account bocAccount = Account(
      id: 'acc_boc_906',
      name: 'Bank of Ceylon (BOC)',
      subtitle: 'Savings •••• 0906',
      color: Color(0xFFD97706),
      balanceMinor: 1000000,
      currency: Currency.lkr,
    );
    final InMemoryAccountRepository accounts = InMemoryAccountRepository(
      initialAccounts: const [bocAccount],
    );
    final InMemoryPendingSmsRepository pending = InMemoryPendingSmsRepository();
    final InMemoryTransactionRepository transactions =
        InMemoryTransactionRepository(
          accountRepository: accounts,
          pendingSmsRepository: pending,
        );
    final InMemorySmsSyncSettingsRepository settings =
        InMemorySmsSyncSettingsRepository(
          initialSettings: SmsSyncSettings(
            isEnabled: true,
            syncMode: syncMode,
            bocEnabled: true,
            showPostRecordAlerts: showPostRecordAlerts,
            updatedAt: baseTime,
          ),
        );
    final InMemorySmsAccountMappingRepository mappings =
        InMemorySmsAccountMappingRepository(
          initial: [
            SmsAccountMapping(
              id: 'map_boc',
              bankFormat: SmsBankFormat.bankOfCeylon.name,
              targetAccountType: 'savings',
              allowAutoSync: syncMode == SmsSyncMode.autoSync,
              createdAt: baseTime,
            ),
          ],
        );
    final FakeSmsNotificationSource source = FakeSmsNotificationSource(
      deduplicateProcessedFingerprints: true,
      clock: () => baseTime,
    )..setAppNotificationsEnabled(appNotificationsEnabled);
    final SmsSyncProcessor processor = SmsSyncProcessor(
      notificationSource: source,
      settingsRepository: settings,
      mappingRepository: mappings,
      pendingSmsRepository: pending,
      transactionRepository: transactions,
      accountRepository: accounts,
      parser: const SmsTransactionParser(isReleaseBuild: true),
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

  group('Dart-Triggered Unsupported Bank Format Notification', () {
    test('triggers exact notification with unique queue-based ID for newly received unsupported_bank_format, suppresses retries/reprocessing, and never fires for parsed transactions, duplicates, or security conflicts', () async {
      final h = createHarness(showPostRecordAlerts: true);
      addTearDown(() async {
        h.coordinator.dispose();
        await h.source.dispose();
      });
      await h.coordinator.initialize();

      // 1. Trusted parsed transaction + duplicate + cross-bank conflict ->
      //    ZERO unsupported-format notifications.
      h.source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_parsed_1',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body: sampleBody('sms_boc_debit'),
          receivedAt: baseTime,
          exactFingerprint: 'fp_parsed_1',
        ),
        emitLiveEvent: false,
      );
      h.source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_parsed_dup',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body: sampleBody('sms_boc_debit'),
          receivedAt: baseTime.add(const Duration(minutes: 1)),
          exactFingerprint: 'fp_parsed_dup',
        ),
        emitLiveEvent: false,
      );
      h.source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_conflict',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body: sampleBody('sms_seylan_debit'),
          receivedAt: baseTime.add(const Duration(minutes: 2)),
          exactFingerprint: 'fp_conflict',
        ),
        emitLiveEvent: false,
      );
      await h.coordinator.syncPendingQueue();
      expect(h.source.shownUnsupportedFormatNotifications, isEmpty);

      // 2. Two newly received unsupported-format BOC SMS messages ->
      //    each produces one notification with exact title/body and unique queue-based ID.
      final IncomingSmsNotification stored1 = h.source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_unsup_1',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body: unsupportedBocSms1,
          receivedAt: baseTime.add(const Duration(minutes: 5)),
          exactFingerprint: 'fp_unsup_1',
        ),
        emitLiveEvent: false,
      );
      final IncomingSmsNotification stored2 = h.source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_unsup_2',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body: unsupportedBocSms2,
          receivedAt: baseTime.add(const Duration(minutes: 6)),
          exactFingerprint: 'fp_unsup_2',
        ),
        emitLiveEvent: false,
      );
      await h.coordinator.syncPendingQueue();

      expect(h.source.shownUnsupportedFormatNotifications, hasLength(2));
      final FakeShownAddedNotification notif1 =
          h.source.shownUnsupportedFormatNotifications[0];
      final FakeShownAddedNotification notif2 =
          h.source.shownUnsupportedFormatNotifications[1];

      expect(notif1.title, 'New SMS Format Needs Review');
      expect(
        notif1.body,
        "We received a bank SMS in a format Dhare doesn't recognize yet. "
        'Please review and confirm the format before proceeding.',
      );
      expect(notif1.transactionId, 'unsupported_format_${stored1.queueId}');
      expect(notif2.transactionId, 'unsupported_format_${stored2.queueId}');
      expect(notif1.transactionId, isNot(notif2.transactionId));

      // 3. Retrying or reprocessing the same rejected SMS must NOT show
      //    repeated notifications.
      await h.coordinator.retryRejectedQueueItems(queueId: stored1.queueId);
      expect(h.source.shownUnsupportedFormatNotifications, hasLength(2));

      // 4. Confirming held item moves it to Pending Review (no transaction
      //    committed yet) and dismisses its unsupported-format notification.
      final RejectedIncomingQueueItem held1 = h
          .coordinator
          .queueDiagnostics
          .rejectedIncomingItems
          .firstWhere(
            (RejectedIncomingQueueItem i) => i.queueId == stored1.queueId,
          );
      expect(await h.coordinator.confirmHeldFormatMismatchItem(held1), isTrue);
      expect(
        h.source.dismissedConfirmationNotificationIds,
        contains('unsupported_format_${stored1.queueId}'),
      );
      // Only the earlier parsed transaction exists; confirming the format did
      // not auto-create a transaction for the unsupported SMS.
      expect(await h.transactions.getTransactions(), hasLength(1));
    });

    test('respects notification preferences: no alert shown when user alerts OFF or Android notifications disabled', () async {
      // Case A: User disabled Dhare alert notifications in settings.
      final hOff = createHarness(showPostRecordAlerts: false);
      addTearDown(() async {
        hOff.coordinator.dispose();
        await hOff.source.dispose();
      });
      await hOff.coordinator.initialize();

      hOff.source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_pref_off',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body: unsupportedBocSms1,
          receivedAt: baseTime,
          exactFingerprint: 'fp_pref_off',
        ),
        emitLiveEvent: false,
      );
      await hOff.coordinator.syncPendingQueue();

      expect(hOff.coordinator.queueDiagnostics.rejectedIncomingCount, 1);
      expect(hOff.source.shownUnsupportedFormatNotifications, isEmpty);

      // Case B: Android OS app notification permission disabled.
      final hOsOff = createHarness(
        showPostRecordAlerts: true,
        appNotificationsEnabled: false,
      );
      addTearDown(() async {
        hOsOff.coordinator.dispose();
        await hOsOff.source.dispose();
      });
      await hOsOff.coordinator.initialize();

      hOsOff.source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_os_off',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body: unsupportedBocSms1,
          receivedAt: baseTime,
          exactFingerprint: 'fp_os_off',
        ),
        emitLiveEvent: false,
      );
      await hOsOff.coordinator.syncPendingQueue();

      expect(hOsOff.coordinator.queueDiagnostics.rejectedIncomingCount, 1);
      expect(hOsOff.source.shownUnsupportedFormatNotifications, isEmpty);
    });

    testWidgets(
      'tapping the unsupported-format notification opens Pending SMS Review with Extracted (Unverified) details, Dismiss, and Confirm',
      (WidgetTester tester) async {
        final h = createHarness(showPostRecordAlerts: true);
        final DashboardViewModel dashboardVm = DashboardViewModel(
          transactionRepository: h.transactions,
          accountRepository: h.accounts,
        );
        final TransactionsViewModel txVm = TransactionsViewModel(
          transactionRepository: h.transactions,
        );
        final AccountsViewModel accountsVm = AccountsViewModel(
          accountRepository: h.accounts,
        );
        addTearDown(() async {
          h.coordinator.dispose();
          dashboardVm.dispose();
          txVm.dispose();
          accountsVm.dispose();
          await h.source.dispose();
        });

        await Future.wait([
          dashboardVm.loadTransactions(),
          accountsVm.loadAccounts(),
          txVm.loadTransactions(),
          h.coordinator.initialize(),
        ]);

        final IncomingSmsNotification stored = h.source.enqueueIncomingForSync(
          IncomingSmsNotification(
            notificationKey: 'nk_nav_unsup',
            packageName: 'com.google.android.apps.messaging',
            sender: 'BOC',
            body: unsupportedBocSms1,
            receivedAt: baseTime,
            exactFingerprint: 'fp_nav_unsup',
          ),
          emitLiveEvent: false,
        );
        await h.coordinator.syncPendingQueue();
        expect(h.source.shownUnsupportedFormatNotifications, hasLength(1));

        await tester.pumpWidget(
          MaterialApp(
            theme: buildAppTheme(
              colorScheme: fallbackColorScheme(brightness: Brightness.dark),
            ),
            home: DashboardView(
              dashboardViewModel: dashboardVm,
              accountsViewModel: accountsVm,
              transactionsViewModel: txVm,
              smsSyncCoordinator: h.coordinator,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Simulate tapping the notification (review action intent with unique ID).
        h.source.emitConfirmationAction(
          SmsConfirmationNotificationAction(
            action: SmsConfirmationActionType.review,
            transactionId: 'unsupported_format_${stored.queueId}',
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(PendingSmsReviewView), findsOneWidget);
        expect(find.text('Extracted (Unverified)'), findsOneWidget);
        expect(find.text('LKR 350.00'), findsOneWidget);
        expect(find.text('•••• 906'), findsOneWidget);
        expect(find.widgetWithText(TextButton, 'Dismiss'), findsOneWidget);
        expect(find.widgetWithText(FilledButton, 'Confirm'), findsOneWidget);
      },
    );
  });
}
