import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:finance_app/domain/models/account.dart';
import 'package:finance_app/domain/models/currency.dart';
import 'package:finance_app/domain/models/dashboard_transaction.dart';
import 'package:finance_app/domain/models/transaction_record.dart';
import 'package:finance_app/ui/core/theme/app_theme.dart';
import 'package:finance_app/ui/features/transactions/views/widgets/transaction_form_sheet.dart';

List<Account> _sampleAccounts() => const [
  Account(
    id: 'acc_sampath',
    name: 'Sampath Bank',
    subtitle: 'Vishwa Everyday •••• 9014',
    color: Color(0xFFF59E0B),
    balanceMinor: 240000,
    currency: Currency.lkr,
    isPrimary: true,
  ),
  Account(
    id: 'acc_paypal',
    name: 'PayPal',
    subtitle: 'Digital Wallet',
    color: Color(0xFF2563EB),
    balanceMinor: 125050,
    currency: Currency.usd,
  ),
];

Widget _sheetHost({
  required List<Account> accounts,
  TransactionRecord? initialTransaction,
  DateTime? initialOccurredAt,
  ValueChanged<TransactionFormResult?>? onResult,
}) {
  return MaterialApp(
    theme: buildAppTheme(
      colorScheme: fallbackColorScheme(brightness: Brightness.dark),
    ),
    home: Scaffold(
      body: Builder(
        builder: (BuildContext context) {
          return Center(
            child: FilledButton(
              onPressed: () async {
                final TransactionFormResult? result =
                    await showModalBottomSheet<TransactionFormResult>(
                      context: context,
                      isScrollControlled: true,
                      builder: (BuildContext sheetContext) {
                        return TransactionFormSheet(
                          accounts: accounts,
                          initialTransaction: initialTransaction,
                          initialOccurredAt: initialOccurredAt,
                        );
                      },
                    );
                onResult?.call(result);
              },
              child: const Text('Open Form'),
            ),
          );
        },
      ),
    ),
  );
}

Future<void> _scrollToAndSettle(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
}

void main() {
  final DateTime fixedInitialTime = DateTime(2026, 12, 6, 14, 30);

  testWidgets('handles empty accounts state gracefully', (
    WidgetTester tester,
  ) async {
    TransactionFormResult? captured = TransactionFormResult(
      account: _sampleAccounts().first,
      transactionType: TransactionDirection.debit,
      amountMinor: 100,
      category: TransactionCategory.bills,
      description: 'placeholder',
      occurredAt: fixedInitialTime,
    );

    await tester.pumpWidget(
      _sheetHost(
        accounts: const [],
        onResult: (TransactionFormResult? r) => captured = r,
      ),
    );

    await tester.tap(find.text('Open Form'));
    await tester.pumpAndSettle();

    expect(find.text('Add Transaction'), findsOneWidget);
    expect(find.text('No accounts available'), findsOneWidget);
    expect(
      find.text(
        'Add a bank account or cash wallet before recording a transaction.',
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();

    expect(find.text('No accounts available'), findsNothing);
    expect(captured, isNull);
  });

  testWidgets(
    'validates amount minor units and description, and derives currency/bank from selected account',
    (WidgetTester tester) async {
      TransactionFormResult? captured;

      await tester.pumpWidget(
        _sheetHost(
          accounts: _sampleAccounts(),
          initialOccurredAt: fixedInitialTime,
          onResult: (TransactionFormResult? r) => captured = r,
        ),
      );

      await tester.tap(find.text('Open Form'));
      await tester.pumpAndSettle();

      // Primary account selected by default -> LKR & Sampath Bank derived.
      expect(find.text('Currency: LKR · Bank: Sampath Bank'), findsOneWidget);

      // Submit empty form -> shows validation messages and keeps sheet open.
      await _scrollToAndSettle(tester, find.text('Save Transaction'));
      await tester.tap(find.text('Save Transaction'));
      await tester.pumpAndSettle();

      expect(find.text('Enter an amount'), findsOneWidget);
      expect(find.text('Enter a description'), findsOneWidget);
      expect(captured, isNull);

      // Excess decimals (>2) rejected.
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Amount'),
        '10.123',
      );
      await _scrollToAndSettle(tester, find.text('Save Transaction'));
      await tester.tap(find.text('Save Transaction'));
      await tester.pumpAndSettle();
      expect(
        find.text('Enter a valid amount (max 2 decimals)'),
        findsOneWidget,
      );

      // Zero amount rejected.
      await tester.enterText(find.widgetWithText(TextFormField, 'Amount'), '0');
      await _scrollToAndSettle(tester, find.text('Save Transaction'));
      await tester.tap(find.text('Save Transaction'));
      await tester.pumpAndSettle();
      expect(find.text('Amount must be greater than zero'), findsOneWidget);

      // Switch account to PayPal (USD) -> derived currency & bank update.
      await _scrollToAndSettle(
        tester,
        find.byType(DropdownButtonFormField<String>),
      );
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('PayPal (USD)').last);
      await tester.pumpAndSettle();

      expect(find.text('Currency: USD · Bank: PayPal'), findsOneWidget);
      expect(captured, isNull);
    },
  );

  testWidgets(
    'submits new transaction with integer minor units, category, direction, and date/time',
    (WidgetTester tester) async {
      TransactionFormResult? captured;

      await tester.pumpWidget(
        _sheetHost(
          accounts: _sampleAccounts(),
          initialOccurredAt: fixedInitialTime,
          onResult: (TransactionFormResult? r) => captured = r,
        ),
      );

      await tester.tap(find.text('Open Form'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Credit'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Amount'),
        '2,450.75',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Description'),
        '  Dinner Refund  ',
      );

      await _scrollToAndSettle(tester, find.text('Dining'));
      await tester.tap(find.text('Dining'));
      await tester.pumpAndSettle();

      // Update date via showDatePicker (from Dec 6 -> Dec 15).
      await _scrollToAndSettle(tester, find.text('06 Dec 2026'));
      await tester.tap(find.text('06 Dec 2026'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('15'));
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(find.text('15 Dec 2026'), findsOneWidget);

      // Verify time picker opens and updates/keeps time cleanly.
      await _scrollToAndSettle(tester, find.text('02:30 PM'));
      await tester.tap(find.text('02:30 PM'));
      await tester.pumpAndSettle();
      expect(find.text('OK'), findsOneWidget);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      await _scrollToAndSettle(tester, find.text('Save Transaction'));
      await tester.tap(find.text('Save Transaction'));
      await tester.pumpAndSettle();

      expect(captured, isNotNull);
      expect(captured!.account.id, 'acc_sampath');
      expect(captured!.transactionType, TransactionDirection.credit);
      expect(captured!.amountMinor, 245075);
      expect(captured!.category, TransactionCategory.dining);
      expect(captured!.description, 'Dinner Refund');
      expect(captured!.occurredAt, DateTime(2026, 12, 15, 14, 30));
      expect(captured!.originalTransaction, isNull);
    },
  );

  testWidgets(
    'edits existing SMS transaction and preserves provenance metadata',
    (WidgetTester tester) async {
      final DateTime created = DateTime(2026, 12, 5, 9, 15);
      final DateTime editedAt = DateTime(2026, 12, 6, 16, 45);
      final TransactionRecord smsTransaction = TransactionRecord(
        id: 'txn_sms_boc_1',
        accountId: 'acc_sampath',
        transactionType: TransactionDirection.debit,
        amountMinor: 270000,
        currency: 'LKR',
        bankName: 'Bank of Ceylon (BOC)',
        accountReference: 'XXXXXXXXXX906',
        availableBalanceMinor: 577913,
        description: 'Online Transfer',
        category: TransactionCategory.bills,
        occurredAt: created,
        source: TransactionSource.smsReview,
        pendingSmsId: 'pend_boc_1',
        smsDedupKey: 'fp_boc_1',
        createdAt: created,
        updatedAt: created,
      );

      TransactionFormResult? captured;

      await tester.pumpWidget(
        _sheetHost(
          accounts: _sampleAccounts(),
          initialTransaction: smsTransaction,
          onResult: (TransactionFormResult? r) => captured = r,
        ),
      );

      await tester.tap(find.text('Open Form'));
      await tester.pumpAndSettle();

      expect(find.text('Edit Transaction'), findsOneWidget);
      expect(find.text('Bank of Ceylon (BOC)'), findsOneWidget);
      expect(find.text('Debit'), findsOneWidget);
      expect(find.byType(DropdownButtonFormField<String>), findsNothing);
      expect(find.text('Category'), findsNothing);
      expect(find.text('Shopping'), findsNothing);
      expect(find.text('2700.00'), findsOneWidget);
      expect(find.text('Online Transfer'), findsOneWidget);
      expect(find.text('05 Dec 2026'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Amount'),
        '3100.50',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Description'),
        'Edited BOC Transfer',
      );

      await _scrollToAndSettle(tester, find.text('Update Transaction'));
      await tester.tap(find.text('Update Transaction'));
      await tester.pumpAndSettle();

      expect(captured, isNotNull);
      final TransactionRecord? updated = captured!.toUpdatedRecord(
        updatedAt: editedAt,
      );
      expect(updated, isNotNull);
      expect(updated!.id, 'txn_sms_boc_1');
      expect(updated.accountId, 'acc_sampath');
      expect(updated.amountMinor, 310050);
      expect(updated.currency, 'LKR');
      expect(updated.bankName, 'Bank of Ceylon (BOC)');
      expect(updated.description, 'Edited BOC Transfer');
      expect(updated.category, TransactionCategory.bills);
      expect(updated.source, TransactionSource.smsReview);
      expect(updated.pendingSmsId, 'pend_boc_1');
      expect(updated.smsDedupKey, 'fp_boc_1');
      expect(updated.accountReference, 'XXXXXXXXXX906');
      expect(updated.availableBalanceMinor, 577913);
      expect(updated.createdAt, created);
      expect(updated.updatedAt, editedAt);
    },
  );

  testWidgets('fits a phone-sized 390x844 viewport without overflow', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      _sheetHost(
        accounts: _sampleAccounts(),
        initialOccurredAt: fixedInitialTime,
      ),
    );

    await tester.tap(find.text('Open Form'));
    await tester.pumpAndSettle();
    await _scrollToAndSettle(tester, find.text('Save Transaction'));

    expect(tester.takeException(), isNull);
    expect(find.text('Save Transaction'), findsOneWidget);
  });
}
