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
import 'package:finance_app/domain/models/sms_sync_settings.dart';
import 'package:finance_app/domain/models/transaction_record.dart';
import 'package:finance_app/sms_parser/data/mock_sms_samples.dart';
import 'package:finance_app/sms_parser/domain/models/incoming_sms_notification.dart';
import 'package:finance_app/sms_parser/domain/models/sms_bank_format.dart';
import 'package:finance_app/sms_parser/domain/services/sms_account_matcher.dart';
import 'package:finance_app/sms_parser/domain/services/sms_notification_source.dart';
import 'package:finance_app/sms_parser/domain/services/sms_sync_processor.dart';
import 'package:finance_app/sms_parser/domain/services/sms_transaction_parser.dart';
import 'package:finance_app/ui/features/accounts/view_models/accounts_view_model.dart';
import 'package:finance_app/ui/features/sms_sync/view_models/sms_sync_coordinator.dart';
import 'package:finance_app/ui/features/sms_sync/views/pending_sms_review_view.dart';
import 'package:finance_app/ui/features/sms_sync/views/widgets/pending_sms_edit_sheet.dart';

void main() {
  final DateTime baseTime = DateTime(2026, 12, 22, 15, 30);

  String sampleBody(String id) =>
      MockSmsSamples.all.firstWhere((MockSmsSample s) => s.id == id).message;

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
  const Account bocLkrSavings = Account(
    id: 'acc_boc_sav',
    name: 'Bank of Ceylon',
    subtitle: 'Savings •••• 0906',
    color: Color(0xFFF59E0B),
    balanceMinor: 1000000,
    currency: Currency.lkr,
  );
  const Account bocLkrCurrent = Account(
    id: 'acc_boc_cur',
    name: 'BOC Current',
    subtitle: 'Current •••• 2222',
    color: Color(0xFFF59E0B),
    balanceMinor: 800000,
    currency: Currency.lkr,
  );
  const Account bocUsdSavings = Account(
    id: 'acc_boc_usd',
    name: 'BOC Foreign',
    subtitle: 'Savings •••• 3333',
    color: Color(0xFFF59E0B),
    balanceMinor: 20000,
    currency: Currency.usd,
  );
  const Account hnbSavings = Account(
    id: 'acc_hnb_sav',
    name: 'Hatton National Bank',
    subtitle: 'Savings •••• 9498',
    color: Color(0xFF0057B8),
    balanceMinor: 1500000,
    currency: Currency.lkr,
  );
  const Account sampathSavings = Account(
    id: 'acc_sampath_sav',
    name: 'Sampath Bank',
    subtitle: 'Savings •••• 8122',
    color: Color(0xFFD97706),
    balanceMinor: 1800000,
    currency: Currency.lkr,
  );
  const Account combSavings = Account(
    id: 'acc_comb_sav',
    name: 'Commercial Bank',
    subtitle: 'Savings •••• 5074',
    color: Color(0xFF0077C8),
    balanceMinor: 2000000,
    currency: Currency.lkr,
  );
  const Account pbSavings = Account(
    id: 'acc_pb_sav',
    name: "People's Bank",
    subtitle: 'Savings •••• 0018',
    color: Color(0xFF991B1B),
    balanceMinor: 1200000,
    currency: Currency.lkr,
  );
  const Account pabcSavings = Account(
    id: 'acc_pabc_sav',
    name: 'Pan Asia Bank',
    subtitle: 'Savings •••• 1000',
    color: Color(0xFF0F766E),
    balanceMinor: 900000,
    currency: Currency.lkr,
  );

  final List<Account> allAccounts = const [
    ndbAccount,
    cashWallet,
    bocLkrSavings,
    bocLkrCurrent,
    bocUsdSavings,
    hnbSavings,
    sampathSavings,
    combSavings,
    pbSavings,
    pabcSavings,
  ];

  group(
    'B6 Task 2 — Strict Bank-Account Filtering & Coordinator Validation',
    () {
      test('filters strictly by detected bank and currency, excluding NDB, Cash on Hand, and other banks', () {
        final List<Account> bocEligible =
            SmsAccountMatcher.filterEligibleAccountsForPending(
              bankFormatName: SmsBankFormat.bankOfCeylon.name,
              transactionCurrency: 'LKR',
              accounts: allAccounts,
            );
        expect(
          bocEligible.map((Account a) => a.id),
          equals(const ['acc_boc_sav', 'acc_boc_cur']),
        );
        expect(bocEligible.any((Account a) => a.id == 'acc_ndb'), isFalse);
        expect(bocEligible.any((Account a) => a.id == 'acc_cash'), isFalse);
        expect(bocEligible.any((Account a) => a.id == 'acc_boc_usd'), isFalse);

        expect(
          SmsAccountMatcher.filterEligibleAccountsForPending(
            bankFormatName: SmsBankFormat.hattonNationalBank.name,
            transactionCurrency: 'LKR',
            accounts: allAccounts,
          ).map((Account a) => a.id),
          equals(const ['acc_hnb_sav']),
        );
        expect(
          SmsAccountMatcher.filterEligibleAccountsForPending(
            bankFormatName: SmsBankFormat.sampathBank.name,
            transactionCurrency: 'LKR',
            accounts: allAccounts,
          ).map((Account a) => a.id),
          equals(const ['acc_sampath_sav']),
        );
        expect(
          SmsAccountMatcher.filterEligibleAccountsForPending(
            bankFormatName: SmsBankFormat.commercialBankOfCeylon.name,
            transactionCurrency: 'LKR',
            accounts: allAccounts,
          ).map((Account a) => a.id),
          equals(const ['acc_comb_sav']),
        );
        expect(
          SmsAccountMatcher.filterEligibleAccountsForPending(
            bankFormatName: SmsBankFormat.peoplesBank.name,
            transactionCurrency: 'LKR',
            accounts: allAccounts,
          ).map((Account a) => a.id),
          equals(const ['acc_pb_sav']),
        );
        expect(
          SmsAccountMatcher.filterEligibleAccountsForPending(
            bankFormatName: SmsBankFormat.panAsiaBank.name,
            transactionCurrency: 'LKR',
            accounts: allAccounts,
          ).map((Account a) => a.id),
          equals(const ['acc_pabc_sav']),
        );
      });

      test('blocks NDB, Cash on Hand, and direction tampering in confirmPendingTransaction while preserving immutable bank identity, direction, and date across all six observed banks in Drift v6', () async {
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

        for (final Account acc in allAccounts) {
          await accountRepo.addAccount(acc);
        }
        await settingsRepo.saveSettings(
          SmsSyncSettings(
            isEnabled: true,
            syncMode: SmsSyncMode.autoSync,
            bocEnabled: true,
            showPostRecordAlerts: false,
            updatedAt: baseTime,
          ),
        );

        final FakeSmsNotificationSource source = FakeSmsNotificationSource(
          deduplicateProcessedFingerprints: true,
          clock: () => baseTime,
        );
        addTearDown(source.dispose);

        final SmsSyncProcessor processor = SmsSyncProcessor(
          notificationSource: source,
          settingsRepository: settingsRepo,
          mappingRepository: mappingRepo,
          pendingSmsRepository: pendingRepo,
          transactionRepository: txRepo,
          accountRepository: accountRepo,
          parser: const SmsTransactionParser(isReleaseBuild: true),
          clock: () => baseTime,
        );
        final SmsSyncCoordinator coordinator = SmsSyncCoordinator(
          notificationSource: source,
          settingsRepository: settingsRepo,
          mappingRepository: mappingRepo,
          pendingSmsRepository: pendingRepo,
          transactionRepository: txRepo,
          accountRepository: accountRepo,
          processor: processor,
          clock: () => baseTime,
        );
        addTearDown(coordinator.dispose);

        final List<
          ({
            String key,
            String sender,
            String body,
            Account targetAccount,
            String expectedBankName,
            TransactionDirection expectedDir,
            int editedAmountMinor,
            int initialBalance,
          })
        >
        cases = [
          (
            key: 't2_boc',
            sender: 'BOC',
            body: sampleBody('sms_boc_debit'),
            targetAccount: bocLkrSavings,
            expectedBankName: SmsBankFormat.bankOfCeylon.bankName,
            expectedDir: TransactionDirection.debit,
            editedAmountMinor: 275000,
            initialBalance: 1000000,
          ),
          (
            key: 't2_hnb',
            sender: 'HNB',
            body: sampleBody('sms_hnb_purchase'),
            targetAccount: hnbSavings,
            expectedBankName: SmsBankFormat.hattonNationalBank.bankName,
            expectedDir: TransactionDirection.debit,
            editedAmountMinor: 453000,
            initialBalance: 1500000,
          ),
          (
            key: 't2_sampath',
            sender: 'SAMPATHTXN',
            body: sampleBody('sms_sampath_credit'),
            targetAccount: sampathSavings,
            expectedBankName: SmsBankFormat.sampathBank.bankName,
            expectedDir: TransactionDirection.credit,
            editedAmountMinor: 300000,
            initialBalance: 1800000,
          ),
          (
            key: 't2_comb',
            sender: 'COMBANK',
            body: sampleBody('sms_comb_card_purchase'),
            targetAccount: combSavings,
            expectedBankName: SmsBankFormat.commercialBankOfCeylon.bankName,
            expectedDir: TransactionDirection.debit,
            editedAmountMinor: 2250000,
            initialBalance: 2000000,
          ),
          (
            key: 't2_pb',
            sender: 'PeoplesBank',
            body: sampleBody('sms_pb_cdm_credit'),
            targetAccount: pbSavings,
            expectedBankName: SmsBankFormat.peoplesBank.bankName,
            expectedDir: TransactionDirection.credit,
            editedAmountMinor: 100000,
            initialBalance: 1200000,
          ),
          (
            key: 't2_pabc',
            sender: 'PABC ALERTS',
            body: sampleBody('sms_pabc_ceft_debit'),
            targetAccount: pabcSavings,
            expectedBankName: SmsBankFormat.panAsiaBank.bankName,
            expectedDir: TransactionDirection.debit,
            editedAmountMinor: 393500,
            initialBalance: 900000,
          ),
        ];

        for (final c in cases) {
          source.enqueueIncomingForSync(
            IncomingSmsNotification(
              notificationKey: c.key,
              packageName: 'com.google.android.apps.messaging',
              sender: c.sender,
              body: c.body,
              receivedAt: baseTime,
              exactFingerprint: 'fp_${c.key}',
            ),
          );
        }

        await coordinator.initialize();
        // Auto-Sync MUST stay disabled for all 6 unverified candidates.
        expect(await txRepo.getTransactions(), isEmpty);
        expect(coordinator.pendingTransactions, hasLength(6));

        final PendingSmsTransaction bocPending = coordinator.pendingTransactions
            .firstWhere(
              (PendingSmsTransaction p) => p.notificationKey == 't2_boc',
            );

        // Manipulated NDB account submission MUST fail closed.
        expect(
          await coordinator.confirmPendingTransaction(
            pending: bocPending,
            account: ndbAccount,
            transactionType: TransactionDirection.debit,
            amountMinor: bocPending.amountMinor,
            description: 'Attempt to assign BOC to NDB',
            category: TransactionCategory.bills,
            occurredAt: bocPending.occurredAt,
          ),
          isFalse,
        );
        // Manipulated Cash on Hand submission MUST fail closed.
        expect(
          await coordinator.confirmPendingTransaction(
            pending: bocPending,
            account: cashWallet,
            transactionType: TransactionDirection.debit,
            amountMinor: bocPending.amountMinor,
            description: 'Attempt to assign BOC to Cash',
            category: TransactionCategory.bills,
            occurredAt: bocPending.occurredAt,
          ),
          isFalse,
        );
        // Manipulated debit->credit flip MUST fail closed.
        expect(
          await coordinator.confirmPendingTransaction(
            pending: bocPending,
            account: bocLkrSavings,
            transactionType: TransactionDirection.credit,
            amountMinor: bocPending.amountMinor,
            description: 'Attempt to flip direction',
            category: TransactionCategory.bills,
            occurredAt: bocPending.occurredAt,
          ),
          isFalse,
        );
        // NDB and Cash balances remain untouched.
        expect(
          (await accountRepo.getAccountById('acc_ndb'))!.balanceMinor,
          500000,
        );
        expect(
          (await accountRepo.getAccountById('acc_cash'))!.balanceMinor,
          50000,
        );

        // Explicit manual confirmation of all 6 banks preserves immutable bank identity,
        // direction, and occurredAt while updating each target account balance exactly once.
        for (final c in cases) {
          final PendingSmsTransaction pending = coordinator.pendingTransactions
              .firstWhere(
                (PendingSmsTransaction p) => p.notificationKey == c.key,
              );
          final DateTime editedTime = baseTime.add(const Duration(days: 5));
          final bool ok = await coordinator.confirmPendingTransaction(
            pending: pending,
            account: c.targetAccount,
            transactionType: c.expectedDir,
            amountMinor: c.editedAmountMinor,
            description: 'Edited ${c.key}',
            category: TransactionCategory.bills,
            occurredAt: editedTime,
          );
          expect(ok, isTrue, reason: c.key);

          final TransactionRecord saved = (await txRepo.getTransactions())
              .firstWhere(
                (TransactionRecord t) => t.pendingSmsId == pending.id,
              );
          expect(saved.bankName, c.expectedBankName, reason: c.key);
          expect(saved.transactionType, c.expectedDir, reason: c.key);
          expect(saved.occurredAt, editedTime, reason: c.key);
          expect(saved.amountMinor, c.editedAmountMinor, reason: c.key);
          expect(saved.description, 'Edited ${c.key}', reason: c.key);

          final int expectedBalance =
              c.expectedDir == TransactionDirection.credit
              ? c.initialBalance + c.editedAmountMinor
              : c.initialBalance - c.editedAmountMinor;
          expect(
            (await accountRepo.getAccountById(c.targetAccount.id))!
                .balanceMinor,
            expectedBalance,
            reason: c.key,
          );
        }

        // Duplicate notification redelivery cannot create another transaction.
        source.enqueueIncomingForSync(
          IncomingSmsNotification(
            notificationKey: 't2_boc_dup',
            packageName: 'com.google.android.apps.messaging',
            sender: 'BOC',
            body: sampleBody('sms_boc_debit'),
            receivedAt: baseTime,
            exactFingerprint: 'fp_t2_boc',
          ),
        );
        await coordinator.syncPendingQueue();
        expect(await txRepo.getTransactions(), hasLength(6));
      });
    },
  );

  group('B6 Task 2 — Simplified Edit Sheet & Manual Review Confirmation UI', () {
    testWidgets(
      'enables manual Confirm on Review First card for an unverified BOC candidate when a single eligible BOC account exists (even without matchedAccountId) and keeps warning visible',
      (WidgetTester tester) async {
        final InMemoryAccountRepository accountRepo = InMemoryAccountRepository(
          initialAccounts: const [ndbAccount, cashWallet, bocLkrSavings],
        );
        final InMemoryPendingSmsRepository pendingRepo =
            InMemoryPendingSmsRepository(
              initial: [
                PendingSmsTransaction(
                  id: 'psms_unver_boc',
                  exactFingerprint: 'fp_unver_boc',
                  notificationKey: 'nk_unver_boc',
                  sender: 'BOC',
                  bankFormat: SmsBankFormat.bankOfCeylon.name,
                  bankName: SmsBankFormat.bankOfCeylon.bankName,
                  transactionType: 'debit',
                  amountMinor: 270000,
                  currency: 'LKR',
                  description: 'Online Transfer',
                  occurredAt: baseTime,
                  rawSms: 'RAW_BOC_SECRET',
                  confidence: 0.9,
                  validationWarnings: const [
                    SmsSyncProcessor.unverifiedSenderReviewWarning,
                  ],
                  matchedAccountId: null,
                  matchConfidence: AccountMatchConfidence.none,
                  createdAt: baseTime,
                ),
              ],
            );
        final InMemoryTransactionRepository txRepo =
            InMemoryTransactionRepository(
              accountRepository: accountRepo,
              pendingSmsRepository: pendingRepo,
            );
        final FakeSmsNotificationSource source = FakeSmsNotificationSource();
        addTearDown(source.dispose);

        final SmsSyncCoordinator coordinator = SmsSyncCoordinator(
          notificationSource: source,
          settingsRepository: InMemorySmsSyncSettingsRepository(),
          mappingRepository: InMemorySmsAccountMappingRepository(),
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

        // Recognised BOC candidate appears normally without "Unverified Sender"
        // warning, resolves to BOC (never NDB), and enables manual Confirm.
        expect(find.text('Unverified Sender'), findsNothing);
        expect(find.textContaining('Bank of Ceylon (LKR)'), findsOneWidget);
        expect(find.textContaining('NDB'), findsNothing);
        final FilledButton confirmBtn = tester.widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Confirm'),
        );
        expect(confirmBtn.onPressed, isNotNull);

        await tester.tap(find.widgetWithText(FilledButton, 'Confirm'));
        await tester.pumpAndSettle();

        expect(await txRepo.getTransactions(), hasLength(1));
        expect(
          (await accountRepo.getAccountById('acc_boc_sav'))!.balanceMinor,
          1000000 - 270000,
        );
        expect(
          (await accountRepo.getAccountById('acc_ndb'))!.balanceMinor,
          500000,
        );
      },
    );

    testWidgets(
      'PendingSmsEditSheet removes category/direction/date editors, shows only detected bank accounts, excludes NDB & Cash, and explains when no matching bank account exists',
      (WidgetTester tester) async {
        final PendingSmsTransaction bocPending = PendingSmsTransaction(
          id: 'psms_edit_boc',
          exactFingerprint: 'fp_edit_boc',
          notificationKey: 'nk_edit_boc',
          sender: 'BOC',
          bankFormat: SmsBankFormat.bankOfCeylon.name,
          bankName: SmsBankFormat.bankOfCeylon.bankName,
          transactionType: 'debit',
          amountMinor: 270000,
          currency: 'LKR',
          description: 'Online Transfer',
          occurredAt: baseTime,
          rawSms: 'SECRET_SMS_SHOULD_NOT_APPEAR',
          confidence: 0.9,
          validationWarnings: const [
            SmsSyncProcessor.unverifiedSenderReviewWarning,
          ],
          matchedAccountId: null,
          matchConfidence: AccountMatchConfidence.none,
          createdAt: baseTime,
        );

        // 1. Multiple BOC accounts + NDB + Cash + BOC USD:
        //    Only BOC LKR Savings and BOC Current appear; NDB, Cash, and USD are excluded.
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData.dark(),
            home: Scaffold(
              body: PendingSmsEditSheet(
                pending: bocPending,
                accounts: allAccounts,
              ),
            ),
          ),
        );

        // Category, direction buttons, account dropdown, and raw SMS are absent.
        expect(find.byType(ChoiceChip), findsNothing);
        expect(find.byType(DropdownButtonFormField<String>), findsNothing);
        expect(find.text('Category'), findsNothing);
        expect(
          find.textContaining('SECRET_SMS_SHOULD_NOT_APPEAR'),
          findsNothing,
        );
        expect(find.text('Bank of Ceylon (BOC)'), findsOneWidget);
        expect(find.text('Debit'), findsOneWidget);
        expect(find.text('Unverified Sender'), findsNothing);
        expect(find.text('Date'), findsOneWidget);
        expect(find.text('Time'), findsOneWidget);
        expect(find.text('NDB Bank (LKR)'), findsNothing);
        expect(find.text('Cash on Hand (LKR)'), findsNothing);
        expect(find.text('BOC Foreign (USD)'), findsNothing);
        expect(find.text('Hatton National Bank (LKR)'), findsNothing);

        // With 2 BOC LKR accounts and matchedAccountId == null, no account is
        // silently substituted and Confirm stays disabled.
        final FilledButton confirmBeforePick = tester.widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Confirm Transaction'),
        );
        expect(confirmBeforePick.onPressed, isNull);

        // With an eligible BOC account internally assigned, it is shown read-only
        // and Confirm Transaction is enabled (still with no account dropdown).
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData.dark(),
            home: Scaffold(
              body: PendingSmsEditSheet(
                pending: bocPending.copyWith(matchedAccountId: 'acc_boc_cur'),
                accounts: allAccounts,
              ),
            ),
          ),
        );
        expect(find.byType(DropdownButtonFormField<String>), findsNothing);
        expect(find.text('BOC Current (LKR)'), findsOneWidget);
        final FilledButton confirmAfterPick = tester.widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Confirm Transaction'),
        );
        expect(confirmAfterPick.onPressed, isNotNull);

        // 2. When NO BOC LKR account exists (only NDB and Cash exist):
        //    Displays clear explanation and disables Confirm Transaction.
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData.dark(),
            home: Scaffold(
              body: PendingSmsEditSheet(
                pending: bocPending,
                accounts: const [ndbAccount, cashWallet, bocUsdSavings],
              ),
            ),
          ),
        );
        expect(
          find.text('No Matching Bank of Ceylon (BOC) Account'),
          findsOneWidget,
        );
        expect(find.text('NDB Bank (LKR)'), findsNothing);
        expect(find.text('Cash on Hand (LKR)'), findsNothing);
        final FilledButton confirmNoAccount = tester.widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Confirm Transaction'),
        );
        expect(confirmNoAccount.onPressed, isNull);
      },
    );
  });
}
