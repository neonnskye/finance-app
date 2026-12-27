import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:finance_app/sms_parser/data/mock_sms_samples.dart';
import 'package:finance_app/sms_parser/domain/models/parsed_sms_transaction.dart';
import 'package:finance_app/sms_parser/domain/services/sms_transaction_validator.dart';
import 'package:finance_app/sms_parser/ui/view_models/sms_parser_demo_view_model.dart';
import 'package:finance_app/sms_parser/ui/view_models/sms_transaction_review_view_model.dart';
import 'package:finance_app/sms_parser/ui/views/sms_parser_demo_screen.dart';
import 'package:finance_app/sms_parser/ui/views/sms_transaction_review_screen.dart';
import 'package:finance_app/sms_parser/ui/views/widgets/confirmed_transaction_card.dart';
import 'package:finance_app/ui/core/theme/app_theme.dart';

Widget _buildApp(SmsParserDemoViewModel viewModel) {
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
  final DateTime fixedNow = DateTime(2026, 11, 25, 12, 0);

  testWidgets('reviews, validates edits, and confirms transaction in memory', (
    WidgetTester tester,
  ) async {
    final SmsParserDemoViewModel viewModel = SmsParserDemoViewModel(
      validator: SmsTransactionValidator(clock: () => fixedNow),
    );
    addTearDown(viewModel.dispose);

    await tester.pumpWidget(_buildApp(viewModel));

    await tester.tap(find.text('Parse SMS'));
    await tester.pumpAndSettle();

    await _scrollToAndSettle(
      tester,
      find.text('Review & Edit', skipOffstage: false),
    );
    await tester.tap(find.text('Review & Edit'));
    await tester.pumpAndSettle();

    expect(find.text('Review & Edit Transaction'), findsOneWidget);
    expect(find.text('Original Raw SMS'), findsOneWidget);
    expect(
      find.text(
        'Required fields passed validation. Review any warnings before '
        'confirming.',
      ),
      findsOneWidget,
    );
    expect(find.text('Reset'), findsNothing);

    await tester.enterText(find.widgetWithText(TextField, 'Amount'), '0');
    await tester.pump();

    expect(find.text('Reset'), findsOneWidget);
    await _scrollToAndSettle(
      tester,
      find.text(
        'Resolve all validation errors before confirming this transaction.',
        skipOffstage: false,
      ),
    );
    expect(
      find.text(
        'Resolve all validation errors before confirming this transaction.',
      ),
      findsOneWidget,
    );

    final Finder confirmButton = find.widgetWithText(
      FilledButton,
      'Confirm Transaction',
      skipOffstage: false,
    );
    await _scrollToAndSettle(tester, confirmButton);
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Confirm Transaction'),
          )
          .onPressed,
      isNull,
    );

    await _scrollToAndSettle(
      tester,
      find.widgetWithText(TextField, 'Amount', skipOffstage: false),
    );
    await tester.enterText(find.widgetWithText(TextField, 'Amount'), '5200.00');
    await tester.pump();

    await _scrollToAndSettle(tester, confirmButton);
    final Finder visibleConfirmButton = find.widgetWithText(
      FilledButton,
      'Confirm Transaction',
    );
    expect(
      tester.widget<FilledButton>(visibleConfirmButton).onPressed,
      isNotNull,
    );

    await tester.tap(visibleConfirmButton);
    await tester.pumpAndSettle();

    expect(find.text('Transaction Confirmed'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(ConfirmedTransactionCard),
        matching: find.text('LKR 5,200.00'),
      ),
      findsOneWidget,
    );
    expect(viewModel.confirmedTransaction?.amount, 5200.0);
  });

  testWidgets(
    'AppBar Reset appears after editing, restores values, and hides',
    (WidgetTester tester) async {
      final SmsTransactionReviewViewModel reviewViewModel =
          SmsTransactionReviewViewModel(
            originalTransaction: ParsedSmsTransaction(
              id: 'tx_reset_1',
              transactionType: SmsTransactionType.debit,
              amount: 4850.0,
              currency: 'LKR',
              bankName: 'Hatton National Bank (HNB)',
              accountReference: '1980***9498',
              description: 'SUPER MART, LK',
              occurredAt: DateTime(2026, 11, 18, 14, 22),
              rawSms: MockSmsSamples.all.first.message,
              confidence: 1.0,
            ),
            validator: SmsTransactionValidator(clock: () => fixedNow),
          );
      addTearDown(reviewViewModel.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(
            colorScheme: fallbackColorScheme(brightness: Brightness.dark),
          ),
          home: SmsTransactionReviewScreen(viewModel: reviewViewModel),
        ),
      );

      expect(find.text('Reset'), findsNothing);

      await tester.enterText(
        find.widgetWithText(TextField, 'Description / Merchant'),
        'Edited Merchant',
      );
      await tester.pump();

      expect(find.text('Reset'), findsOneWidget);
      expect(reviewViewModel.draftTransaction.description, 'Edited Merchant');

      await tester.tap(find.text('Reset'));
      await tester.pump();

      expect(find.text('Reset'), findsNothing);
      expect(reviewViewModel.draftTransaction.description, 'SUPER MART, LK');
      expect(find.text('SUPER MART, LK'), findsOneWidget);
    },
  );

  testWidgets('missing-date picker defaults time to midnight', (
    WidgetTester tester,
  ) async {
    final SmsTransactionReviewViewModel reviewViewModel =
        SmsTransactionReviewViewModel(
          originalTransaction: ParsedSmsTransaction(
            id: 'tx_missing_date_1',
            transactionType: SmsTransactionType.debit,
            amount: 1750.0,
            currency: 'LKR',
            bankName: 'Bank of Ceylon (BOC)',
            accountReference: 'XXXXXXXXXX906',
            description: 'Online Transfer',
            rawSms:
                'Online Transfer Debit Rs 1750.00 From A/C No XXXXXXXXXX906. '
                'Balance available Rs 5779.13 - Thank you for banking with BOC',
            confidence: 0.95,
          ),
          validator: SmsTransactionValidator(clock: () => fixedNow),
        );
    addTearDown(reviewViewModel.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(
          colorScheme: fallbackColorScheme(brightness: Brightness.dark),
        ),
        home: SmsTransactionReviewScreen(viewModel: reviewViewModel),
      ),
    );

    expect(find.text('Not set (missing)'), findsOneWidget);

    await _scrollToAndSettle(
      tester,
      find.text('Pick Date', skipOffstage: false),
    );
    await tester.tap(find.text('Pick Date'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    final DateTime? picked = reviewViewModel.draftTransaction.occurredAt;
    expect(picked, isNotNull);
    expect(picked!.hour, 0);
    expect(picked.minute, 0);
  });

  testWidgets('cancelling review keeps demo unconfirmed', (
    WidgetTester tester,
  ) async {
    final SmsParserDemoViewModel viewModel = SmsParserDemoViewModel(
      validator: SmsTransactionValidator(clock: () => fixedNow),
    );
    addTearDown(viewModel.dispose);

    await tester.pumpWidget(_buildApp(viewModel));

    await tester.tap(find.text('Parse SMS'));
    await tester.pumpAndSettle();

    await _scrollToAndSettle(
      tester,
      find.text('Review & Edit', skipOffstage: false),
    );
    await tester.tap(find.text('Review & Edit'));
    await tester.pumpAndSettle();

    await _scrollToAndSettle(tester, find.text('Cancel', skipOffstage: false));
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(find.text('Transaction Confirmed'), findsNothing);
    expect(viewModel.confirmedTransaction, isNull);
  });

  testWidgets('review screen fits a phone-sized viewport without overflow', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final SmsParserDemoViewModel viewModel = SmsParserDemoViewModel(
      validator: SmsTransactionValidator(clock: () => fixedNow),
    );
    addTearDown(viewModel.dispose);

    await tester.pumpWidget(_buildApp(viewModel));

    await tester.tap(find.text('Parse SMS'));
    await tester.pumpAndSettle();

    await _scrollToAndSettle(
      tester,
      find.text('Review & Edit', skipOffstage: false),
    );
    await tester.tap(find.text('Review & Edit'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Review & Edit Transaction'), findsOneWidget);
  });
}
