import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:finance_app/sms_parser/domain/models/parsed_sms_transaction.dart';
import 'package:finance_app/sms_parser/domain/services/sms_transaction_validator.dart';
import 'package:finance_app/sms_parser/ui/view_models/sms_parser_demo_view_model.dart';
import 'package:finance_app/sms_parser/ui/views/sms_parser_demo_screen.dart';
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

  testWidgets('parses selected sample and resets back to selection state', (
    WidgetTester tester,
  ) async {
    final SmsParserDemoViewModel viewModel = SmsParserDemoViewModel(
      validator: SmsTransactionValidator(clock: () => fixedNow),
    );
    addTearDown(viewModel.dispose);

    await tester.pumpWidget(_buildApp(viewModel));

    expect(find.text('SMS Parser Demo'), findsOneWidget);
    expect(find.text('Parse SMS'), findsOneWidget);

    await tester.tap(find.text('Parse SMS'));
    await tester.pumpAndSettle();

    expect(find.text('Extracted Transaction'), findsOneWidget);
    expect(find.text('LKR 4,530.00'), findsOneWidget);
    await _scrollToAndSettle(
      tester,
      find.text('Ready for Review Stage', skipOffstage: false),
    );
    expect(find.text('Ready for Review Stage'), findsOneWidget);

    await _scrollToAndSettle(tester, find.text('Reset', skipOffstage: false));
    await tester.tap(find.text('Reset'));
    await tester.pumpAndSettle();

    expect(find.text('Extracted Transaction'), findsNothing);
    expect(find.text('Ready for Review Stage'), findsNothing);
  });

  testWidgets('fits a phone-sized viewport without overflow', (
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

    expect(tester.takeException(), isNull);
    expect(find.text('Extracted Transaction'), findsOneWidget);
  });

  testWidgets(
    'displays empty state, multi-currency summaries, remove, and clear all',
    (WidgetTester tester) async {
      final SmsParserDemoViewModel viewModel = SmsParserDemoViewModel(
        validator: SmsTransactionValidator(clock: () => fixedNow),
      );
      addTearDown(viewModel.dispose);

      await tester.pumpWidget(_buildApp(viewModel));

      await tester.scrollUntilVisible(
        find.text('No confirmed transactions yet'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('Total confirmed transactions: 0'), findsOneWidget);
      expect(find.text('0 Transactions'), findsOneWidget);
      expect(find.text('No confirmed transactions yet'), findsOneWidget);
      expect(find.text('Clear All'), findsNothing);

      viewModel.confirmReviewedTransaction(
        ParsedSmsTransaction(
          id: 'ui_tx_1',
          transactionType: SmsTransactionType.debit,
          amount: 4530.0,
          currency: 'LKR',
          bankName: 'Hatton National Bank (HNB)',
          accountReference: '1980***9498',
          description: 'Green Valley Mart',
          occurredAt: DateTime(2026, 11, 16, 20, 33),
          rawSms: 'raw_ui_1',
          confidence: 1.0,
        ),
      );
      viewModel.confirmReviewedTransaction(
        ParsedSmsTransaction(
          id: 'ui_tx_2',
          transactionType: SmsTransactionType.credit,
          amount: 240.5,
          currency: 'USD',
          bankName: 'Bank of Ceylon (BOC)',
          description: 'Northwind Design Co',
          occurredAt: DateTime(2026, 11, 22, 16, 5),
          rawSms: 'raw_ui_2',
          confidence: 0.95,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Total confirmed transactions: 2'), findsOneWidget);
      expect(find.text('2 Transactions'), findsOneWidget);
      expect(find.text('LKR Totals'), findsOneWidget);
      expect(find.text('USD Totals'), findsOneWidget);
      await _scrollToAndSettle(
        tester,
        find.textContaining(
          'Hatton National Bank (HNB) (1980***9498)',
          skipOffstage: false,
        ),
      );
      expect(find.text('Confirmed Transactions (2)'), findsOneWidget);
      expect(
        find.textContaining('Hatton National Bank (HNB) (1980***9498)'),
        findsOneWidget,
      );
      expect(find.text('No confirmed transactions yet'), findsNothing);

      await _scrollToAndSettle(
        tester,
        find.byTooltip('Remove Green Valley Mart', skipOffstage: false),
      );
      await tester.tap(find.byTooltip('Remove Green Valley Mart'));
      await tester.pumpAndSettle();

      expect(find.text('Total confirmed transactions: 1'), findsOneWidget);
      expect(find.text('1 Transaction'), findsOneWidget);
      expect(find.text('Confirmed Transactions (1)'), findsOneWidget);
      expect(find.text('LKR Totals'), findsNothing);
      expect(find.text('USD Totals'), findsOneWidget);

      await _scrollToAndSettle(
        tester,
        find.text('Clear All', skipOffstage: false),
      );
      await tester.tap(find.text('Clear All'));
      await tester.pumpAndSettle();

      expect(find.text('Clear all transactions?'), findsOneWidget);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(find.text('Total confirmed transactions: 1'), findsOneWidget);
      expect(find.text('Confirmed Transactions (1)'), findsOneWidget);

      await _scrollToAndSettle(
        tester,
        find.text('Clear All', skipOffstage: false),
      );
      await tester.tap(find.text('Clear All'));
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(FilledButton, 'Clear All'));
      await tester.pumpAndSettle();

      expect(find.text('Total confirmed transactions: 0'), findsOneWidget);
      expect(find.text('0 Transactions'), findsOneWidget);
      expect(find.text('No confirmed transactions yet'), findsOneWidget);
    },
  );

  testWidgets(
    'stores two separate identical SMS parse-and-confirm cycles in UI',
    (WidgetTester tester) async {
      final SmsParserDemoViewModel viewModel = SmsParserDemoViewModel(
        validator: SmsTransactionValidator(clock: () => fixedNow),
      );
      addTearDown(viewModel.dispose);

      await tester.pumpWidget(_buildApp(viewModel));

      for (int attempt = 0; attempt < 2; attempt++) {
        await _scrollToAndSettle(
          tester,
          find.text('Parse SMS', skipOffstage: false),
        );
        await tester.tap(find.text('Parse SMS'));
        await tester.pumpAndSettle();

        await _scrollToAndSettle(
          tester,
          find.text('Review & Edit', skipOffstage: false),
        );
        await tester.tap(find.text('Review & Edit'));
        await tester.pumpAndSettle();

        await _scrollToAndSettle(
          tester,
          find.text('Confirm Transaction', skipOffstage: false),
        );
        await tester.tap(find.text('Confirm Transaction'));
        await tester.pumpAndSettle();
        if (find.byType(SnackBar).evaluate().isNotEmpty) {
          await tester.drag(find.byType(SnackBar), const Offset(0, 100));
          await tester.pumpAndSettle();
        }
      }

      expect(viewModel.confirmedCount, 2);
      await _scrollToAndSettle(
        tester,
        find.text('Total confirmed transactions: 2', skipOffstage: false),
      );
      expect(find.text('Total confirmed transactions: 2'), findsOneWidget);
      await _scrollToAndSettle(
        tester,
        find.text('Confirmed Transactions (2)', skipOffstage: false),
      );
      expect(find.text('Confirmed Transactions (2)'), findsOneWidget);
    },
  );

  testWidgets('blocks confirming the exact same reviewed transaction twice', (
    WidgetTester tester,
  ) async {
    final SmsParserDemoViewModel viewModel = SmsParserDemoViewModel(
      validator: SmsTransactionValidator(clock: () => fixedNow),
    );
    addTearDown(viewModel.dispose);

    await tester.pumpWidget(_buildApp(viewModel));

    await tester.tap(find.text('Parse SMS'));
    await tester.pumpAndSettle();

    final ParsedSmsTransaction firstParsed = viewModel.parsedTransaction!;

    await _scrollToAndSettle(
      tester,
      find.text('Review & Edit', skipOffstage: false),
    );
    await tester.tap(find.text('Review & Edit'));
    await tester.pumpAndSettle();

    await _scrollToAndSettle(
      tester,
      find.text('Confirm Transaction', skipOffstage: false),
    );
    await tester.tap(find.text('Confirm Transaction'));
    await tester.pumpAndSettle();

    expect(viewModel.confirmedCount, 1);
    expect(
      viewModel.confirmReviewedTransaction(firstParsed),
      SmsAddTransactionStatus.duplicate,
    );
    expect(viewModel.confirmedCount, 1);
  });

  testWidgets(
    'populated summary and history fit 390x844 viewport without overflow',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final SmsParserDemoViewModel viewModel = SmsParserDemoViewModel(
        validator: SmsTransactionValidator(clock: () => fixedNow),
      );
      addTearDown(viewModel.dispose);

      viewModel.confirmReviewedTransaction(
        ParsedSmsTransaction(
          id: 'ov_1',
          transactionType: SmsTransactionType.debit,
          amount: 4530.0,
          currency: 'LKR',
          bankName: 'Hatton National Bank (HNB)',
          accountReference: '1980***9498',
          description: 'Green Valley Mart Long Merchant Name',
          occurredAt: DateTime(2026, 11, 16, 20, 33),
          rawSms: 'raw_ov_1',
          confidence: 1.0,
        ),
      );
      viewModel.confirmReviewedTransaction(
        ParsedSmsTransaction(
          id: 'ov_2',
          transactionType: SmsTransactionType.credit,
          amount: 240.5,
          currency: 'USD',
          bankName: 'Bank of Ceylon (BOC)',
          description: 'Northwind Design Co',
          occurredAt: DateTime(2026, 11, 22, 16, 5),
          rawSms: 'raw_ov_2',
          confidence: 0.95,
        ),
      );

      await tester.pumpWidget(_buildApp(viewModel));
      await tester.scrollUntilVisible(
        find.text('Confirmed Transactions (2)'),
        200,
        scrollable: find.byType(Scrollable).first,
      );

      expect(tester.takeException(), isNull);
      expect(find.text('Temporary Storage Summary'), findsOneWidget);
      expect(find.text('Confirmed Transactions (2)'), findsOneWidget);
    },
  );
}
