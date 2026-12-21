import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:finance_app/sms_parser/domain/models/incoming_sms_notification.dart';
import 'package:finance_app/sms_parser/domain/models/parsed_sms_transaction.dart';
import 'package:finance_app/sms_parser/domain/services/sms_notification_source.dart';
import 'package:finance_app/sms_parser/domain/services/sms_transaction_parser.dart';
import 'package:finance_app/sms_parser/domain/services/sms_transaction_validator.dart';
import 'package:finance_app/sms_parser/ui/view_models/sms_parser_demo_view_model.dart';
import 'package:finance_app/sms_parser/ui/views/sms_parser_demo_screen.dart';
import 'package:finance_app/ui/core/theme/app_theme.dart';

Widget _buildDemoApp(SmsParserDemoViewModel viewModel) {
  return MaterialApp(
    theme: buildAppTheme(
      colorScheme: fallbackColorScheme(brightness: Brightness.dark),
    ),
    home: SmsParserDemoScreen(viewModel: viewModel),
  );
}

Future<void> _scrollToAndSettle(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
}

void main() {
  final DateTime fixedNow = DateTime(2026, 12, 5, 10, 30);

  group('SmsTransactionParser open-sender live notifications', () {
    const SmsTransactionParser parser = SmsTransactionParser.development();

    test('parses debit and credit alerts from banks, shops, and numbers', () {
      final SmsParseResult merchantDebit = parser.parseIncomingNotification(
        IncomingSmsNotification(
          notificationKey: 'k_pickme',
          packageName: 'com.google.android.apps.messaging',
          sender: 'PickMe',
          body: 'PickMe: Paid LKR 890.00 for your ride via Visa ****4102.',
          receivedAt: fixedNow,
        ),
      );
      expect(merchantDebit.isSuccess, isTrue);
      expect(
        merchantDebit.transaction!.transactionType,
        SmsTransactionType.debit,
      );
      expect(merchantDebit.transaction!.amount, 890.0);
      expect(merchantDebit.transaction!.currency, 'LKR');
      expect(merchantDebit.transaction!.bankName, 'PickMe');
      expect(merchantDebit.transaction!.accountReference, '****4102');
      expect(merchantDebit.transaction!.occurredAt, fixedNow);

      final SmsParseResult phoneNumberCredit = parser.parseIncomingNotification(
        IncomingSmsNotification(
          notificationKey: 'k_phone',
          packageName: 'com.google.android.apps.messaging',
          sender: '+94771234567',
          body: 'Payment of 2,500.00 LKR received from Keells Loyalty.',
          receivedAt: fixedNow,
        ),
      );
      expect(phoneNumberCredit.isSuccess, isTrue);
      expect(
        phoneNumberCredit.transaction!.transactionType,
        SmsTransactionType.credit,
      );
      expect(phoneNumberCredit.transaction!.amount, 2500.0);
      expect(phoneNumberCredit.transaction!.currency, 'LKR');
      expect(phoneNumberCredit.transaction!.bankName, '+94771234567');
      expect(phoneNumberCredit.transaction!.description, 'Keells Loyalty');
    });

    test('ignores OTP, failed notices, and non-transactional messages', () {
      final SmsParseResult otp = parser.parseIncomingNotification(
        IncomingSmsNotification(
          notificationKey: 'k_otp',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body: 'Your OTP for payment of LKR 5,000.00 at Daraz is 482910.',
          receivedAt: fixedNow,
        ),
      );
      expect(otp.isFailure, isTrue);

      final SmsParseResult failed = parser.parseIncomingNotification(
        IncomingSmsNotification(
          notificationKey: 'k_fail',
          packageName: 'com.google.android.apps.messaging',
          sender: 'PayHere',
          body: 'Payment of Rs. 1,200.00 failed due to insufficient funds.',
          receivedAt: fixedNow,
        ),
      );
      expect(failed.isFailure, isTrue);

      final SmsParseResult parcel = parser.parseIncomingNotification(
        IncomingSmsNotification(
          notificationKey: 'k_parcel',
          packageName: 'com.google.android.apps.messaging',
          sender: 'COURIER',
          body: 'Your parcel #88412 will arrive tomorrow.',
          receivedAt: fixedNow,
        ),
      );
      expect(parcel.isFailure, isTrue);

      final SmsParseResult bocPromo = parser.parseIncomingNotification(
        IncomingSmsNotification(
          notificationKey: 'k_boc_promo',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body:
              'BOC: Get Rs 500.00 off your next purchase with promo code '
              'BOC500! Thank you for banking with BOC.',
          receivedAt: fixedNow,
        ),
      );
      expect(bocPromo.isFailure, isTrue);

      final SmsParseResult bocUnrelated = parser.parseIncomingNotification(
        IncomingSmsNotification(
          notificationKey: 'k_boc_info',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body: 'Thank you for banking with BOC. Your e-statement is ready.',
          receivedAt: fixedNow,
        ),
      );
      expect(bocUnrelated.isFailure, isTrue);
    });

    test('parses real BOC notification with SMS timestamp and balance', () {
      const String bocSms =
          'Online Transfer Debit Rs 2700.00 From A/C No XXXXXXXXXX906. '
          'Balance available Rs 5779.13 - Thank you for banking with BOC';

      final SmsParseResult result = parser.parseIncomingNotification(
        IncomingSmsNotification(
          notificationKey: 'k_boc_real',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body: bocSms,
          receivedAt: fixedNow,
        ),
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
      expect(tx.occurredAt, fixedNow);
    });
  });

  group('SmsParserDemoViewModel BOC live detection', () {
    test('detects BOC SMS, posts notification, and only records after '
        'explicit Review confirmation (Dismiss leaves unrecorded)', () async {
      final FakeSmsNotificationSource fakeSource = FakeSmsNotificationSource(
        initialAccessEnabled: true,
      );
      final SmsParserDemoViewModel viewModel = SmsParserDemoViewModel(
        validator: SmsTransactionValidator(clock: () => fixedNow),
        notificationSource: fakeSource,
      );
      addTearDown(() async {
        viewModel.dispose();
        await fakeSource.dispose();
      });

      const String bocSms =
          'Online Transfer Debit Rs 2700.00 From A/C No XXXXXXXXXX906. '
          'Balance available Rs 5779.13 - Thank you for banking with BOC';

      // First BOC notification -> Dismissed without saving.
      fakeSource.emitNotification(
        IncomingSmsNotification(
          notificationKey: 'boc_live_1',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body: bocSms,
          receivedAt: fixedNow,
        ),
      );
      await Future<void>.delayed(Duration.zero);

      expect(viewModel.pendingTransactionCount, 1);
      expect(viewModel.confirmedCount, 0);
      expect(fakeSource.shownConfirmationNotifications, hasLength(1));

      final ParsedSmsTransaction firstPending =
          viewModel.pendingTransactions.single.transaction;
      expect(firstPending.bankName, 'Bank of Ceylon (BOC)');
      expect(firstPending.amount, 2700.0);
      expect(firstPending.availableBalance, 5779.13);
      expect(firstPending.accountReference, 'XXXXXXXXXX906');
      expect(firstPending.description, 'Online Transfer');

      fakeSource.emitConfirmationAction(
        SmsConfirmationNotificationAction(
          action: SmsConfirmationActionType.dismiss,
          transactionId: firstPending.id,
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(viewModel.pendingTransactionCount, 0);
      expect(viewModel.confirmedCount, 0);

      // Second BOC notification -> Reviewed and explicitly confirmed.
      fakeSource.emitNotification(
        IncomingSmsNotification(
          notificationKey: 'boc_live_2',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body: bocSms,
          receivedAt: fixedNow.add(const Duration(minutes: 2)),
        ),
      );
      await Future<void>.delayed(Duration.zero);

      final ParsedSmsTransaction secondPending =
          viewModel.pendingTransactions.single.transaction;
      fakeSource.emitConfirmationAction(
        SmsConfirmationNotificationAction(
          action: SmsConfirmationActionType.review,
          transactionId: secondPending.id,
        ),
      );
      await Future<void>.delayed(Duration.zero);

      final PendingDetectedTransaction? reviewRequest = viewModel
          .consumePendingReviewRequest();
      expect(reviewRequest, isNotNull);
      expect(viewModel.confirmedCount, 0);

      expect(
        viewModel.confirmReviewedTransaction(reviewRequest!.transaction),
        SmsAddTransactionStatus.added,
      );
      expect(viewModel.confirmedCount, 1);
      expect(viewModel.confirmedTransactions.single.amount, 2700.0);
      expect(viewModel.confirmedTransactions.single.availableBalance, 5779.13);
    });
  });

  group('SmsParserDemoViewModel live notification flow', () {
    test(
      'detects valid transactions, posts confirmation notifications, and only '
      'saves after explicit review confirmation',
      () async {
        final FakeSmsNotificationSource fakeSource = FakeSmsNotificationSource(
          initialAccessEnabled: true,
        );
        final SmsParserDemoViewModel viewModel = SmsParserDemoViewModel(
          validator: SmsTransactionValidator(clock: () => fixedNow),
          notificationSource: fakeSource,
        );
        addTearDown(() async {
          viewModel.dispose();
          await fakeSource.dispose();
        });

        await viewModel.refreshNotificationStatus();
        expect(viewModel.isNotificationAccessEnabled, isTrue);

        // OTP should be ignored without creating a pending transaction.
        fakeSource.emitNotification(
          IncomingSmsNotification(
            notificationKey: 'otp_1',
            packageName: 'com.google.android.apps.messaging',
            sender: 'HNB',
            body: 'Your OTP is 771204 for LKR 3,000.00 card verification.',
            receivedAt: fixedNow,
          ),
        );
        await Future<void>.delayed(Duration.zero);
        expect(viewModel.pendingTransactionCount, 0);
        expect(viewModel.ignoredNotificationCount, 1);
        expect(fakeSource.shownConfirmationNotifications, isEmpty);

        // Valid merchant notification creates pending entry + Dhare alert.
        fakeSource.emitNotification(
          IncomingSmsNotification(
            notificationKey: 'live_1',
            packageName: 'com.google.android.apps.messaging',
            sender: 'Keells',
            body: 'Keells: Paid Rs. 3,450.00 at Keells Union Place.',
            receivedAt: fixedNow,
          ),
        );
        await Future<void>.delayed(Duration.zero);

        expect(viewModel.pendingTransactionCount, 1);
        expect(viewModel.confirmedCount, 0);
        expect(fakeSource.shownConfirmationNotifications, hasLength(1));

        final ParsedSmsTransaction pendingTx =
            viewModel.pendingTransactions.single.transaction;

        // Notification Review action queues review request without saving.
        fakeSource.emitConfirmationAction(
          SmsConfirmationNotificationAction(
            action: SmsConfirmationActionType.review,
            transactionId: pendingTx.id,
          ),
        );
        await Future<void>.delayed(Duration.zero);
        expect(viewModel.pendingReviewRequest?.transaction.id, pendingTx.id);
        expect(viewModel.confirmedCount, 0);

        final PendingDetectedTransaction? consumed = viewModel
            .consumePendingReviewRequest();
        expect(consumed?.transaction.id, pendingTx.id);
        expect(viewModel.pendingReviewRequest, isNull);

        // Explicit confirmation saves to Phase 8 temporary storage.
        expect(
          viewModel.confirmReviewedTransaction(consumed!.transaction),
          SmsAddTransactionStatus.added,
        );
        expect(viewModel.confirmedCount, 1);
        expect(viewModel.pendingTransactionCount, 0);
        expect(
          fakeSource.dismissedConfirmationNotificationIds,
          contains(pendingTx.id),
        );

        // Repeated confirmation of the same transaction is blocked.
        expect(
          viewModel.confirmReviewedTransaction(consumed.transaction),
          SmsAddTransactionStatus.duplicate,
        );
      },
    );

    test('dismisses pending transaction without saving and allows two separate '
        'legitimate notifications with identical text', () async {
      final FakeSmsNotificationSource fakeSource = FakeSmsNotificationSource(
        initialAccessEnabled: true,
      );
      final SmsParserDemoViewModel viewModel = SmsParserDemoViewModel(
        validator: SmsTransactionValidator(clock: () => fixedNow),
        notificationSource: fakeSource,
      );
      addTearDown(() async {
        viewModel.dispose();
        await fakeSource.dispose();
      });

      final IncomingSmsNotification first = IncomingSmsNotification(
        notificationKey: 'bus_1',
        packageName: 'com.google.android.apps.messaging',
        sender: 'PickMe',
        body: 'PickMe: Paid LKR 500.00 for your ride.',
        receivedAt: fixedNow,
      );
      // Exact same notification redelivery is deduplicated.
      fakeSource.emitNotification(first);
      fakeSource.emitNotification(first);
      await Future<void>.delayed(Duration.zero);
      expect(viewModel.pendingTransactionCount, 1);

      // Dismiss via Android notification action removes without saving.
      final String firstId =
          viewModel.pendingTransactions.single.transaction.id;
      fakeSource.emitConfirmationAction(
        SmsConfirmationNotificationAction(
          action: SmsConfirmationActionType.dismiss,
          transactionId: firstId,
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(viewModel.pendingTransactionCount, 0);
      expect(viewModel.confirmedCount, 0);

      // Two separate legitimate notifications with identical text.
      fakeSource.emitNotification(
        IncomingSmsNotification(
          notificationKey: 'coffee_1',
          packageName: 'com.google.android.apps.messaging',
          sender: 'Cafe',
          body: 'Cafe: Paid LKR 650.00 at Metro Roast.',
          receivedAt: fixedNow,
        ),
      );
      fakeSource.emitNotification(
        IncomingSmsNotification(
          notificationKey: 'coffee_2',
          packageName: 'com.google.android.apps.messaging',
          sender: 'Cafe',
          body: 'Cafe: Paid LKR 650.00 at Metro Roast.',
          receivedAt: fixedNow.add(const Duration(minutes: 5)),
        ),
      );
      await Future<void>.delayed(Duration.zero);

      expect(viewModel.pendingTransactionCount, 2);
      final List<ParsedSmsTransaction> both = viewModel.pendingTransactions
          .map((PendingDetectedTransaction p) => p.transaction)
          .toList(growable: false);
      expect(both[0].id, isNot(both[1].id));

      expect(
        viewModel.confirmReviewedTransaction(both[0]),
        SmsAddTransactionStatus.added,
      );
      expect(
        viewModel.confirmReviewedTransaction(both[1]),
        SmsAddTransactionStatus.added,
      );
      expect(viewModel.confirmedCount, 2);
    });
  });

  group('SmsParserDemoScreen live notification UI', () {
    testWidgets(
      'refreshes notification access on resume, handles notification Review '
      'to SmsTransactionReviewScreen, and saves only on Confirm',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(390, 844));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final FakeSmsNotificationSource fakeSource = FakeSmsNotificationSource(
          initialAccessEnabled: false,
        );
        final SmsParserDemoViewModel viewModel = SmsParserDemoViewModel(
          validator: SmsTransactionValidator(clock: () => fixedNow),
          notificationSource: fakeSource,
        );
        addTearDown(() async {
          viewModel.dispose();
          await fakeSource.dispose();
        });

        await tester.pumpWidget(_buildDemoApp(viewModel));
        await tester.pumpAndSettle();

        expect(find.text('Live SMS Listener'), findsOneWidget);
        expect(find.text('Off'), findsOneWidget);

        await tester.tap(find.text('Enable'));
        await tester.pump();
        expect(fakeSource.openSettingsCallCount, 1);

        // User enables access in Android settings and returns to the app.
        fakeSource.setAccessEnabled(true);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpAndSettle();
        expect(find.text('Active'), findsOneWidget);

        // Incoming payment notification from any sender.
        fakeSource.emitNotification(
          IncomingSmsNotification(
            notificationKey: 'ui_live_1',
            packageName: 'com.google.android.apps.messaging',
            sender: 'FriMi',
            body: 'FriMi: LKR 1,450.00 debited at Keells Super.',
            receivedAt: fixedNow,
          ),
        );
        await tester.pumpAndSettle();

        await _scrollToAndSettle(
          tester,
          find.text('Live Detected Transactions (1)', skipOffstage: false),
        );
        expect(find.text('Live Detected Transactions (1)'), findsOneWidget);
        expect(fakeSource.shownConfirmationNotifications, hasLength(1));

        // Tapping Review from the Dhare notification opens Review screen.
        final String liveTxId =
            fakeSource.shownConfirmationNotifications.single.id;
        fakeSource.emitConfirmationAction(
          SmsConfirmationNotificationAction(
            action: SmsConfirmationActionType.review,
            transactionId: liveTxId,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Review & Edit Transaction'), findsOneWidget);
        expect(find.text('FriMi'), findsOneWidget);
        expect(find.text('Keells Super'), findsOneWidget);

        final Finder confirmButton = find.widgetWithText(
          FilledButton,
          'Confirm Transaction',
          skipOffstage: false,
        );
        await _scrollToAndSettle(tester, confirmButton);
        await tester.tap(
          find.widgetWithText(FilledButton, 'Confirm Transaction'),
        );
        await tester.pumpAndSettle();

        expect(viewModel.confirmedCount, 1);
        expect(viewModel.pendingTransactionCount, 0);
        await _scrollToAndSettle(
          tester,
          find.text('Total confirmed transactions: 1', skipOffstage: false),
        );
        expect(find.text('Total confirmed transactions: 1'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'in-card Dismiss button removes pending transaction without saving',
      (WidgetTester tester) async {
        final FakeSmsNotificationSource fakeSource = FakeSmsNotificationSource(
          initialAccessEnabled: true,
        );
        final SmsParserDemoViewModel viewModel = SmsParserDemoViewModel(
          validator: SmsTransactionValidator(clock: () => fixedNow),
          notificationSource: fakeSource,
        );
        addTearDown(() async {
          viewModel.dispose();
          await fakeSource.dispose();
        });

        await tester.pumpWidget(_buildDemoApp(viewModel));
        await tester.pumpAndSettle();

        fakeSource.emitNotification(
          IncomingSmsNotification(
            notificationKey: 'ui_dismiss_1',
            packageName: 'com.google.android.apps.messaging',
            sender: 'Uber',
            body: r'Uber: You were charged $14.25 for your trip.',
            receivedAt: fixedNow,
          ),
        );
        await tester.pumpAndSettle();

        await _scrollToAndSettle(
          tester,
          find.text('Live Detected Transactions (1)', skipOffstage: false),
        );
        expect(find.text('Live Detected Transactions (1)'), findsOneWidget);

        await _scrollToAndSettle(
          tester,
          find.text('Dismiss', skipOffstage: false),
        );
        await tester.tap(find.text('Dismiss'));
        await tester.pumpAndSettle();

        expect(find.text('Live Detected Transactions (0)'), findsOneWidget);
        expect(viewModel.confirmedCount, 0);
        expect(fakeSource.dismissedConfirmationNotificationIds, hasLength(1));
      },
    );

    testWidgets(
      'live BOC notification opens Review screen with populated fields and '
      'only saves after user confirmation',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(390, 844));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final FakeSmsNotificationSource fakeSource = FakeSmsNotificationSource(
          initialAccessEnabled: true,
        );
        final SmsParserDemoViewModel viewModel = SmsParserDemoViewModel(
          validator: SmsTransactionValidator(clock: () => fixedNow),
          notificationSource: fakeSource,
        );
        addTearDown(() async {
          viewModel.dispose();
          await fakeSource.dispose();
        });

        await tester.pumpWidget(_buildDemoApp(viewModel));
        await tester.pumpAndSettle();

        fakeSource.emitNotification(
          IncomingSmsNotification(
            notificationKey: 'ui_boc_1',
            packageName: 'com.google.android.apps.messaging',
            sender: 'BOC',
            body:
                'Online Transfer Debit Rs 2700.00 From A/C No XXXXXXXXXX906. '
                'Balance available Rs 5779.13 - Thank you for banking with BOC',
            receivedAt: fixedNow,
          ),
        );
        await tester.pumpAndSettle();

        await _scrollToAndSettle(
          tester,
          find.text('Available balance: LKR 5,779.13', skipOffstage: false),
        );
        expect(find.text('LKR 2,700.00'), findsOneWidget);
        expect(find.text('Available balance: LKR 5,779.13'), findsOneWidget);
        expect(viewModel.confirmedCount, 0);

        final String bocTxId =
            fakeSource.shownConfirmationNotifications.single.id;
        fakeSource.emitConfirmationAction(
          SmsConfirmationNotificationAction(
            action: SmsConfirmationActionType.review,
            transactionId: bocTxId,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Review & Edit Transaction'), findsOneWidget);
        expect(find.text('2700.00'), findsOneWidget);
        expect(find.text('LKR'), findsWidgets);
        expect(find.text('Bank of Ceylon (BOC)'), findsWidgets);
        expect(find.text('XXXXXXXXXX906'), findsOneWidget);
        expect(find.text('Online Transfer'), findsOneWidget);

        // Cancelling review must not save the transaction.
        final Finder cancelButton = find.widgetWithText(
          OutlinedButton,
          'Cancel',
          skipOffstage: false,
        );
        await _scrollToAndSettle(tester, cancelButton);
        await tester.tap(find.widgetWithText(OutlinedButton, 'Cancel'));
        await tester.pumpAndSettle();
        expect(viewModel.confirmedCount, 0);

        // Re-open via Review button on the pending card and confirm.
        await _scrollToAndSettle(
          tester,
          find.text('Review', skipOffstage: false),
        );
        await tester.tap(find.text('Review'));
        await tester.pumpAndSettle();

        final Finder confirmButton = find.widgetWithText(
          FilledButton,
          'Confirm Transaction',
          skipOffstage: false,
        );
        await _scrollToAndSettle(tester, confirmButton);
        await tester.tap(
          find.widgetWithText(FilledButton, 'Confirm Transaction'),
        );
        await tester.pumpAndSettle();

        expect(viewModel.confirmedCount, 1);
        expect(viewModel.confirmedTransactions.single.amount, 2700.0);
        expect(
          viewModel.confirmedTransactions.single.availableBalance,
          5779.13,
        );
        expect(tester.takeException(), isNull);
      },
    );
  });
}
