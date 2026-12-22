import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:finance_app/data/database/app_database.dart';
import 'package:finance_app/data/repositories/account_repository.dart';
import 'package:finance_app/data/repositories/pending_sms_repository.dart';
import 'package:finance_app/data/repositories/sms_account_mapping_repository.dart';
import 'package:finance_app/data/repositories/sms_sync_settings_repository.dart';
import 'package:finance_app/data/repositories/transaction_repository.dart';
import 'package:finance_app/domain/models/account.dart';
import 'package:finance_app/domain/models/currency.dart';
import 'package:finance_app/domain/models/dashboard_transaction.dart';
import 'package:finance_app/domain/models/pending_sms_transaction.dart';
import 'package:finance_app/domain/models/transaction_record.dart';
import 'package:finance_app/sms_parser/domain/models/sms_bank_format.dart';
import 'package:finance_app/sms_parser/domain/services/sms_notification_source.dart';
import 'package:finance_app/ui/features/accounts/view_models/accounts_view_model.dart';
import 'package:finance_app/ui/features/sms_sync/view_models/sms_sync_coordinator.dart';
import 'package:finance_app/ui/features/sms_sync/views/pending_sms_review_view.dart';
import 'package:finance_app/ui/features/transactions/view_models/transactions_view_model.dart';
import 'package:finance_app/ui/features/transactions/views/transactions_view.dart';
import 'package:finance_app/ui/features/transactions/views/widgets/transaction_form_sheet.dart';

void main() {
  final DateTime baseTime = DateTime(2026, 12, 6, 14, 30);

  const Account ndbAccount = Account(
    id: 'acc_ndb',
    name: 'NDB Bank',
    subtitle: 'Savings •••• 1111',
    color: Color(0xFFDC2626),
    balanceMinor: 500000,
    currency: Currency.lkr,
  );
  const Account cashWallet = Account(
    id: 'acc_cash',
    name: 'Cash on Hand',
    subtitle: 'Physical Wallet',
    color: Color(0xFF16A34A),
    balanceMinor: 50000,
    currency: Currency.lkr,
    type: AccountType.cash,
  );
  const Account bocAccount = Account(
    id: 'acc_boc',
    name: 'Bank of Ceylon',
    subtitle: 'Savings •••• 0906',
    color: Color(0xFFF59E0B),
    balanceMinor: 1000000,
    currency: Currency.lkr,
    isPrimary: true,
  );

  group('B6 Task 5 — Both SMS Transaction Editing Screens', () {
    testWidgets(
      'Pending SMS Review Edit screen removes account dropdown & category, keeps bank/direction read-only, edits amount/description/date/time via pickers, and commits exact balance',
      (WidgetTester tester) async {
        final AppDatabase db = AppDatabase(NativeDatabase.memory(), false);
        addTearDown(db.close);

        final DriftAccountRepository accountRepo = DriftAccountRepository(
          database: db,
        );
        final DriftPendingSmsRepository pendingRepo = DriftPendingSmsRepository(
          database: db,
        );
        final DriftTransactionRepository txRepo = DriftTransactionRepository(
          database: db,
        );
        final DriftSmsSyncSettingsRepository settingsRepo =
            DriftSmsSyncSettingsRepository(database: db);
        final DriftSmsAccountMappingRepository mappingRepo =
            DriftSmsAccountMappingRepository(database: db);

        for (final Account acc in const [ndbAccount, cashWallet, bocAccount]) {
          await accountRepo.addAccount(acc);
        }
        await pendingRepo.insertIfAbsent(
          PendingSmsTransaction(
            id: 'psms_b65_1',
            exactFingerprint: 'fp_b65_1',
            notificationKey: 'nk_b65_1',
            sender: 'BOC',
            bankFormat: SmsBankFormat.bankOfCeylon.name,
            bankName: SmsBankFormat.bankOfCeylon.bankName,
            transactionType: 'debit',
            amountMinor: 270000,
            currency: 'LKR',
            description: 'Online Transfer',
            occurredAt: baseTime,
            confidence: 0.9,
            matchedAccountId: 'acc_boc',
            matchConfidence: AccountMatchConfidence.bankDefaultUntrusted,
            createdAt: baseTime,
          ),
        );

        final FakeSmsNotificationSource source = FakeSmsNotificationSource();
        addTearDown(source.dispose);
        final SmsSyncCoordinator coordinator = SmsSyncCoordinator(
          notificationSource: source,
          settingsRepository: settingsRepo,
          mappingRepository: mappingRepo,
          pendingSmsRepository: pendingRepo,
          transactionRepository: txRepo,
          accountRepository: accountRepo,
          clock: () => baseTime,
        );
        final AccountsViewModel accountsVm = AccountsViewModel(
          accountRepository: accountRepo,
        );
        addTearDown(() {
          coordinator.dispose();
          accountsVm.dispose();
        });

        await accountsVm.loadAccounts();
        await coordinator.initialize();

        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData.dark(),
            home: PendingSmsReviewView(
              coordinator: coordinator,
              accountsViewModel: accountsVm,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Open PendingSmsEditSheet from PendingSmsReviewView.
        await tester.tap(find.text('Edit'));
        await tester.pumpAndSettle();

        // Bank & direction read-only; no account dropdown; no category selector.
        expect(find.text('Review Pending SMS'), findsOneWidget);
        expect(find.text('Bank of Ceylon (BOC)'), findsWidgets);
        expect(find.text('Debit'), findsWidgets);
        expect(find.byType(DropdownButtonFormField<String>), findsNothing);
        expect(find.byType(ChoiceChip), findsNothing);
        expect(find.text('Category'), findsNothing);
        expect(find.text('NDB Bank (LKR)'), findsNothing);
        expect(find.text('Cash on Hand (LKR)'), findsNothing);

        // Edit Amount & Description.
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Amount'),
          '3200.50',
        );
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Description'),
          'Grocery Transfer',
        );

        // Edit Date via calendar picker (Dec 6 -> Dec 15).
        await tester.ensureVisible(find.text('06 Dec 2026'));
        await tester.tap(find.text('06 Dec 2026'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('15'));
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();
        expect(find.text('15 Dec 2026'), findsOneWidget);

        // Open Time picker and confirm.
        await tester.ensureVisible(find.text('02:30 PM'));
        await tester.tap(find.text('02:30 PM'));
        await tester.pumpAndSettle();
        expect(find.text('OK'), findsOneWidget);
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('Confirm Transaction'));
        await tester.tap(find.text('Confirm Transaction'));
        await tester.pumpAndSettle();

        final List<TransactionRecord> savedList = await txRepo
            .getTransactions();
        expect(savedList, hasLength(1));
        final TransactionRecord saved = savedList.single;
        expect(saved.accountId, 'acc_boc');
        expect(saved.bankName, 'Bank of Ceylon (BOC)');
        expect(saved.transactionType, TransactionDirection.debit);
        expect(saved.amountMinor, 320050);
        expect(saved.description, 'Grocery Transfer');
        expect(saved.occurredAt, DateTime(2026, 12, 15, 14, 30));
        expect(
          (await accountRepo.getAccountById('acc_boc'))!.balanceMinor,
          1000000 - 320050,
        );
        expect(
          (await accountRepo.getAccountById('acc_ndb'))!.balanceMinor,
          500000,
        );
      },
    );

    testWidgets(
      'Main Dashboard / Transactions Edit screen applies identical SMS restrictions, updates balances once on amount edit, keeps balance unchanged on date/description edits, and preserves full manual transaction editing',
      (WidgetTester tester) async {
        final AppDatabase db = AppDatabase(NativeDatabase.memory(), false);
        addTearDown(db.close);

        final DriftAccountRepository accountRepo = DriftAccountRepository(
          database: db,
        );
        final DriftTransactionRepository txRepo = DriftTransactionRepository(
          database: db,
        );

        for (final Account acc in const [ndbAccount, cashWallet, bocAccount]) {
          await accountRepo.addAccount(acc);
        }

        // Seed 1 SMS-imported BOC transaction and 1 manual transaction.
        final TransactionRecord smsTx = TransactionRecord(
          id: 'txn_sms_1',
          accountId: 'acc_boc',
          transactionType: TransactionDirection.debit,
          amountMinor: 200000,
          currency: 'LKR',
          bankName: 'Bank of Ceylon (BOC)',
          description: 'BOC Online Transfer',
          category: TransactionCategory.bills,
          occurredAt: baseTime,
          source: TransactionSource.smsReview,
          smsDedupKey: 'fp_1',
          createdAt: baseTime,
          updatedAt: baseTime,
        );
        final TransactionRecord manualTx = TransactionRecord(
          id: 'txn_manual_1',
          accountId: 'acc_ndb',
          transactionType: TransactionDirection.debit,
          amountMinor: 10000,
          currency: 'LKR',
          bankName: 'NDB Bank',
          description: 'Manual Coffee',
          category: TransactionCategory.dining,
          occurredAt: baseTime.subtract(const Duration(hours: 1)),
          source: TransactionSource.manual,
          createdAt: baseTime,
          updatedAt: baseTime,
        );
        await txRepo.recordTransaction(smsTx);
        await txRepo.recordTransaction(manualTx);

        final AccountsViewModel accountsVm = AccountsViewModel(
          accountRepository: accountRepo,
        );
        final TransactionsViewModel txVm = TransactionsViewModel(
          transactionRepository: txRepo,
          onLedgerChanged: accountsVm.loadAccounts,
          clock: () => baseTime,
        );
        addTearDown(() {
          accountsVm.dispose();
          txVm.dispose();
        });
        await accountsVm.loadAccounts();
        await txVm.loadTransactions();

        expect(
          (await accountRepo.getAccountById('acc_boc'))!.balanceMinor,
          800000,
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData.dark(),
            home: TransactionsView(
              transactionsViewModel: txVm,
              accountsViewModel: accountsVm,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Tap SMS-imported transaction -> opens TransactionFormSheet with SMS restrictions.
        await tester.tap(find.text('BOC Online Transfer'));
        await tester.pumpAndSettle();

        final Finder sheetFinder = find.byType(TransactionFormSheet);
        expect(sheetFinder, findsOneWidget);
        expect(
          find.descendant(
            of: sheetFinder,
            matching: find.text('Edit Transaction'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: sheetFinder,
            matching: find.text('Bank of Ceylon (BOC)'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(of: sheetFinder, matching: find.text('Debit')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: sheetFinder, matching: find.text('Credit')),
          findsNothing,
        );
        expect(
          find.descendant(
            of: sheetFinder,
            matching: find.byType(DropdownButtonFormField<String>),
          ),
          findsNothing,
        );
        expect(
          find.descendant(of: sheetFinder, matching: find.text('Category')),
          findsNothing,
        );
        expect(
          find.descendant(of: sheetFinder, matching: find.text('Groceries')),
          findsNothing,
        );
        expect(
          find.descendant(
            of: sheetFinder,
            matching: find.text('NDB Bank (LKR)'),
          ),
          findsNothing,
        );
        expect(
          find.descendant(
            of: sheetFinder,
            matching: find.text('Cash on Hand (LKR)'),
          ),
          findsNothing,
        );

        // Edit ONLY description & date (Dec 6 -> Dec 18): balance MUST NOT change!
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Description'),
          'BOC Rent Payment',
        );
        await tester.ensureVisible(find.text('06 Dec 2026'));
        await tester.tap(find.text('06 Dec 2026'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('18'));
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('Update Transaction'));
        await tester.tap(find.text('Update Transaction'));
        await tester.pumpAndSettle();

        expect(
          (await accountRepo.getAccountById('acc_boc'))!.balanceMinor,
          800000,
        );
        expect(
          (await txRepo.getTransactions())
              .firstWhere((TransactionRecord t) => t.id == 'txn_sms_1')
              .occurredAt,
          DateTime(2026, 12, 18, 14, 30),
        );

        // 2. Re-open same SMS transaction and edit Amount (2000 -> 2500):
        //    balance adjusts by exact delta (-500.00 -> 7500.00), no duplication!
        await tester.tap(find.text('BOC Rent Payment'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Amount'),
          '2500.00',
        );
        await tester.ensureVisible(find.text('Update Transaction'));
        await tester.tap(find.text('Update Transaction'));
        await tester.pumpAndSettle();

        expect(
          (await accountRepo.getAccountById('acc_boc'))!.balanceMinor,
          750000,
        );
        expect(await txRepo.getTransactions(), hasLength(2));

        // 3. Programmatic tampering attempt to redirect SMS tx to NDB or flip direction fails closed.
        final TransactionRecord latestSms = (await txRepo.getTransactions())
            .firstWhere((TransactionRecord t) => t.id == 'txn_sms_1');
        expect(
          await txVm.editTransaction(
            original: latestSms,
            account: ndbAccount,
            transactionType: TransactionDirection.debit,
            amountMinor: 250000,
            description: 'Redirect attempt',
            category: TransactionCategory.bills,
            occurredAt: latestSms.occurredAt,
          ),
          isFalse,
        );
        expect(
          await txVm.editTransaction(
            original: latestSms,
            account: bocAccount,
            transactionType: TransactionDirection.credit,
            amountMinor: 250000,
            description: 'Direction flip attempt',
            category: TransactionCategory.bills,
            occurredAt: latestSms.occurredAt,
          ),
          isFalse,
        );
        expect(
          (await accountRepo.getAccountById('acc_boc'))!.balanceMinor,
          750000,
        );

        // 4. Tap manual transaction -> full manual editing (Account dropdown, Debit/Credit, Category) remains intact!
        await tester.tap(find.text('Manual Coffee'));
        await tester.pumpAndSettle();

        final Finder manualSheet = find.byType(TransactionFormSheet);
        expect(
          find.descendant(
            of: manualSheet,
            matching: find.byType(DropdownButtonFormField<String>),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(of: manualSheet, matching: find.text('Debit')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: manualSheet, matching: find.text('Credit')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: manualSheet, matching: find.text('Category')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: manualSheet, matching: find.text('Groceries')),
          findsOneWidget,
        );
      },
    );
  });
}
