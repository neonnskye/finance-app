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
import 'package:finance_app/domain/models/pending_sms_transaction.dart';
import 'package:finance_app/domain/models/sms_account_mapping.dart';
import 'package:finance_app/domain/models/sms_sync_settings.dart';
import 'package:finance_app/domain/models/transaction_record.dart';
import 'package:finance_app/sms_parser/data/mock_sms_samples.dart';
import 'package:finance_app/sms_parser/domain/models/incoming_sms_notification.dart';
import 'package:finance_app/sms_parser/domain/models/sms_bank_format.dart';
import 'package:finance_app/sms_parser/domain/services/bank_format_detector.dart';
import 'package:finance_app/sms_parser/domain/services/sms_account_matcher.dart';
import 'package:finance_app/sms_parser/domain/services/sms_notification_source.dart';
import 'package:finance_app/sms_parser/domain/services/sms_sync_processor.dart';
import 'package:finance_app/sms_parser/domain/services/sms_transaction_parser.dart';
import 'package:finance_app/sms_parser/domain/services/trusted_bank_sender_registry.dart';
import 'package:finance_app/ui/features/accounts/view_models/accounts_view_model.dart';
import 'package:finance_app/ui/features/sms_sync/view_models/sms_sync_coordinator.dart';
import 'package:finance_app/ui/features/sms_sync/views/pending_sms_review_view.dart';
import 'package:finance_app/ui/features/sms_sync/views/widgets/pending_sms_edit_sheet.dart';

class _DriftHarness {
  _DriftHarness({
    required this.db,
    required this.accountRepo,
    required this.pendingRepo,
    required this.txRepo,
    required this.settingsRepo,
    required this.mappingRepo,
    required this.source,
    required this.coordinator,
    required this.accountsVm,
  });

  final AppDatabase db;
  final DriftAccountRepository accountRepo;
  final DriftPendingSmsRepository pendingRepo;
  final DriftTransactionRepository txRepo;
  final DriftSmsSyncSettingsRepository settingsRepo;
  final DriftSmsAccountMappingRepository mappingRepo;
  final FakeSmsNotificationSource source;
  final SmsSyncCoordinator coordinator;
  final AccountsViewModel accountsVm;

  Future<void> dispose() async {
    coordinator.dispose();
    accountsVm.dispose();
    source.dispose();
    await db.close();
  }
}

void main() {
  final DateTime baseTime = DateTime(2026, 12, 22, 16, 0);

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
  const Account bocExistingSavings = Account(
    id: 'acc_boc_sav_existing',
    name: 'Bank of Ceylon',
    subtitle: 'Savings •••• 0906',
    color: Color(0xFFF59E0B),
    balanceMinor: 1000000,
    currency: Currency.lkr,
  );
  const Account bocExistingCurrent = Account(
    id: 'acc_boc_cur_existing',
    name: 'BOC Current',
    subtitle: 'Current •••• 2222',
    color: Color(0xFFF59E0B),
    balanceMinor: 800000,
    currency: Currency.lkr,
  );

  Future<_DriftHarness> createDriftHarness({
    List<Account> initialAccounts = const [ndbAccount, cashWallet],
    SmsTransactionParser? parser,
  }) async {
    final AppDatabase db = AppDatabase(NativeDatabase.memory(), false);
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

    for (final Account acc in initialAccounts) {
      await accountRepo.addAccount(acc);
    }
    await settingsRepo.saveSettings(
      SmsSyncSettings(
        isEnabled: true,
        syncMode: SmsSyncMode.review,
        bocEnabled: true,
        showPostRecordAlerts: true,
        updatedAt: baseTime,
      ),
    );

    final FakeSmsNotificationSource source = FakeSmsNotificationSource(
      deduplicateProcessedFingerprints: true,
      clock: () => baseTime,
    );
    final AccountsViewModel accountsVm = AccountsViewModel(
      accountRepository: accountRepo,
    );
    final SmsTransactionParser effectiveParser =
        parser ?? const SmsTransactionParser(isReleaseBuild: true);
    final SmsSyncProcessor processor = SmsSyncProcessor(
      notificationSource: source,
      settingsRepository: settingsRepo,
      mappingRepository: mappingRepo,
      pendingSmsRepository: pendingRepo,
      transactionRepository: txRepo,
      accountRepository: accountRepo,
      parser: effectiveParser,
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
      onLedgerChanged: accountsVm.loadAccounts,
      clock: () => baseTime,
    );

    await accountsVm.loadAccounts();
    await coordinator.initialize();

    return _DriftHarness(
      db: db,
      accountRepo: accountRepo,
      pendingRepo: pendingRepo,
      txRepo: txRepo,
      settingsRepo: settingsRepo,
      mappingRepo: mappingRepo,
      source: source,
      coordinator: coordinator,
      accountsVm: accountsVm,
    );
  }

  group('B6 Fix — Monitored Bank Account Mapping & Confirmation (BOC)', () {
    testWidgets(
      'monitored BOC Savings accepts valid BOC SMS in Review First without false error, enables Confirm, persists once, and reuses backing account on subsequent SMS',
      (WidgetTester tester) async {
        final _DriftHarness harness = await createDriftHarness();
        addTearDown(harness.dispose);

        // User adds Bank of Ceylon (BOC) Savings under Monitored Banks only.
        expect(
          await harness.coordinator.upsertAccountMapping(
            bankFormat: SmsBankFormat.bankOfCeylon.name,
            targetAccountType: 'savings',
          ),
          isTrue,
        );

        harness.source.enqueueIncomingForSync(
          IncomingSmsNotification(
            notificationKey: 'nk_boc_sav_1',
            packageName: 'com.google.android.apps.messaging',
            sender: 'BOC',
            body: sampleBody('sms_boc_debit'),
            receivedAt: baseTime,
            exactFingerprint: 'fp_boc_sav_1',
          ),
        );
        await harness.coordinator.syncPendingQueue();

        expect(harness.coordinator.pendingTransactions, hasLength(1));
        expect(harness.source.shownConfirmationNotifications, hasLength(1));

        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData.dark(),
            home: PendingSmsReviewView(
              coordinator: harness.coordinator,
              accountsViewModel: harness.accountsVm,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Must NOT show false error or unnecessary dropdown.
        expect(
          find.text('No Matching Bank of Ceylon (BOC) Account'),
          findsNothing,
        );
        expect(find.byType(DropdownButtonFormField<String>), findsNothing);
        expect(find.text('Bank of Ceylon (BOC)'), findsOneWidget);
        expect(find.text('Debit'), findsOneWidget);
        expect(
          find.textContaining('Bank of Ceylon (BOC) · Savings (LKR)'),
          findsOneWidget,
        );
        expect(find.text('Dismiss'), findsOneWidget);
        expect(find.text('Edit'), findsOneWidget);

        final FilledButton confirmBtn = tester.widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Confirm'),
        );
        expect(confirmBtn.onPressed, isNotNull);

        final PendingSmsTransaction firstPending =
            harness.coordinator.pendingTransactions.single;

        await tester.tap(find.widgetWithText(FilledButton, 'Confirm'));
        await tester.pumpAndSettle();

        final List<TransactionRecord> txAfterFirst = await harness.txRepo
            .getTransactions();
        expect(txAfterFirst, hasLength(1));
        expect(txAfterFirst.single.bankName, 'Bank of Ceylon (BOC)');
        expect(txAfterFirst.single.transactionType, TransactionDirection.debit);
        expect(txAfterFirst.single.currency, 'LKR');
        expect(txAfterFirst.single.amountMinor, 270000);

        final Account? bocAccount = await harness.accountRepo.getAccountById(
          txAfterFirst.single.accountId,
        );
        expect(bocAccount, isNotNull);
        expect(bocAccount!.balanceMinor, -270000);
        expect(bocAccount.transactionCount, 1);

        // Unrelated accounts must never be touched.
        expect(
          (await harness.accountRepo.getAccountById('acc_ndb'))!.balanceMinor,
          500000,
        );
        expect(
          (await harness.accountRepo.getAccountById('acc_cash'))!.balanceMinor,
          50000,
        );

        // Re-confirming the same pending item cannot duplicate transaction or balance delta.
        final bool duplicateConfirm = await harness.coordinator
            .confirmPendingTransaction(
              pending: firstPending,
              account: bocAccount,
              transactionType: TransactionDirection.debit,
              amountMinor: firstPending.amountMinor,
              description: firstPending.description,
              category: txAfterFirst.single.category,
              occurredAt: firstPending.occurredAt,
            );
        expect(duplicateConfirm, isFalse);
        expect(await harness.txRepo.getTransactions(), hasLength(1));
        expect(
          (await harness.accountRepo.getAccountById(bocAccount.id))!
              .balanceMinor,
          -270000,
        );

        // Second BOC SMS reuses the same BOC Savings account (no duplicate account created).
        harness.source.enqueueIncomingForSync(
          IncomingSmsNotification(
            notificationKey: 'nk_boc_sav_2',
            packageName: 'com.google.android.apps.messaging',
            sender: 'BOC',
            body: sampleBody('sms_boc_debit'),
            receivedAt: baseTime.add(const Duration(hours: 1)),
            exactFingerprint: 'fp_boc_sav_2',
          ),
        );
        await harness.coordinator.syncPendingQueue();
        await tester.pumpAndSettle();

        expect(harness.coordinator.pendingTransactions, hasLength(1));
        expect(
          harness.coordinator.pendingTransactions.single.matchedAccountId,
          bocAccount.id,
        );
        await tester.tap(find.widgetWithText(FilledButton, 'Confirm'));
        await tester.pumpAndSettle();

        final List<Account> allAccounts = await harness.accountRepo
            .getAccounts();
        final List<Account> bocAccounts = allAccounts
            .where(
              (Account a) => SmsAccountMatcher.accountMatchesBank(
                a,
                SmsBankFormat.bankOfCeylon,
              ),
            )
            .toList();
        expect(bocAccounts, hasLength(1));
        expect(bocAccounts.single.balanceMinor, -540000);
        expect(bocAccounts.single.transactionCount, 2);
      },
    );

    testWidgets(
      'monitored BOC Current routes to Current destination without touching existing BOC Savings or unrelated accounts',
      (WidgetTester tester) async {
        final _DriftHarness harness = await createDriftHarness(
          initialAccounts: const [ndbAccount, cashWallet, bocExistingSavings],
        );
        addTearDown(harness.dispose);

        expect(
          await harness.coordinator.upsertAccountMapping(
            bankFormat: SmsBankFormat.bankOfCeylon.name,
            targetAccountType: 'current',
          ),
          isTrue,
        );

        harness.source.enqueueIncomingForSync(
          IncomingSmsNotification(
            notificationKey: 'nk_boc_cur_1',
            packageName: 'com.google.android.apps.messaging',
            sender: 'BOC',
            body: sampleBody('sms_boc_debit'),
            receivedAt: baseTime,
            exactFingerprint: 'fp_boc_cur_1',
          ),
        );
        await harness.coordinator.syncPendingQueue();

        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData.dark(),
            home: PendingSmsReviewView(
              coordinator: harness.coordinator,
              accountsViewModel: harness.accountsVm,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.text('No Matching Bank of Ceylon (BOC) Account'),
          findsNothing,
        );
        expect(
          find.textContaining('Bank of Ceylon (BOC) · Current (LKR)'),
          findsOneWidget,
        );

        await tester.tap(find.widgetWithText(FilledButton, 'Confirm'));
        await tester.pumpAndSettle();

        final List<TransactionRecord> txs = await harness.txRepo
            .getTransactions();
        expect(txs, hasLength(1));
        expect(txs.single.accountId, 'acc_sms_bankOfCeylon_current_lkr');
        expect(
          (await harness.accountRepo.getAccountById(
            'acc_sms_bankOfCeylon_current_lkr',
          ))!.balanceMinor,
          -270000,
        );
        // Existing BOC Savings, NDB, and Cash remain untouched.
        expect(
          (await harness.accountRepo.getAccountById(bocExistingSavings.id))!
              .balanceMinor,
          1000000,
        );
        expect(
          (await harness.accountRepo.getAccountById('acc_ndb'))!.balanceMinor,
          500000,
        );
        expect(
          (await harness.accountRepo.getAccountById('acc_cash'))!.balanceMinor,
          50000,
        );
      },
    );

    testWidgets(
      'Dismiss removes pending item without importing transaction or creating backing account',
      (WidgetTester tester) async {
        final _DriftHarness harness = await createDriftHarness();
        addTearDown(harness.dispose);

        await harness.coordinator.upsertAccountMapping(
          bankFormat: SmsBankFormat.bankOfCeylon.name,
          targetAccountType: 'savings',
        );
        harness.source.enqueueIncomingForSync(
          IncomingSmsNotification(
            notificationKey: 'nk_boc_dismiss',
            packageName: 'com.google.android.apps.messaging',
            sender: 'BOC',
            body: sampleBody('sms_boc_debit'),
            receivedAt: baseTime,
            exactFingerprint: 'fp_boc_dismiss',
          ),
        );
        await harness.coordinator.syncPendingQueue();

        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData.dark(),
            home: PendingSmsReviewView(
              coordinator: harness.coordinator,
              accountsViewModel: harness.accountsVm,
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.widgetWithText(TextButton, 'Dismiss'));
        await tester.pumpAndSettle();

        expect(harness.coordinator.pendingTransactions, isEmpty);
        expect(await harness.txRepo.getTransactions(), isEmpty);
        expect((await harness.accountRepo.getAccounts()).length, 2);
      },
    );

    testWidgets(
      'Edit preserves monitored-bank account association and immutable bank/direction/currency while saving edited amount and description',
      (WidgetTester tester) async {
        final _DriftHarness harness = await createDriftHarness();
        addTearDown(harness.dispose);

        await harness.coordinator.upsertAccountMapping(
          bankFormat: SmsBankFormat.bankOfCeylon.name,
          targetAccountType: 'savings',
        );
        harness.source.enqueueIncomingForSync(
          IncomingSmsNotification(
            notificationKey: 'nk_boc_edit',
            packageName: 'com.google.android.apps.messaging',
            sender: 'BOC',
            body: sampleBody('sms_boc_debit'),
            receivedAt: baseTime,
            exactFingerprint: 'fp_boc_edit',
          ),
        );
        await harness.coordinator.syncPendingQueue();

        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData.dark(),
            home: PendingSmsReviewView(
              coordinator: harness.coordinator,
              accountsViewModel: harness.accountsVm,
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.widgetWithText(OutlinedButton, 'Edit'));
        await tester.pumpAndSettle();

        expect(find.byType(PendingSmsEditSheet), findsOneWidget);
        expect(
          find.text('No Matching Bank of Ceylon (BOC) Account'),
          findsNothing,
        );
        expect(find.byType(DropdownButtonFormField<String>), findsNothing);
        expect(
          find.text('Bank of Ceylon (BOC) · Savings (LKR)'),
          findsOneWidget,
        );

        final Finder textFields = find.descendant(
          of: find.byType(PendingSmsEditSheet),
          matching: find.byType(TextFormField),
        );
        await tester.enterText(textFields.at(0), '3500.50');
        await tester.enterText(textFields.at(1), 'Grocery Transfer');
        await tester.pumpAndSettle();

        final FilledButton confirmEditBtn = tester.widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Confirm Transaction'),
        );
        expect(confirmEditBtn.onPressed, isNotNull);

        await tester.ensureVisible(
          find.widgetWithText(FilledButton, 'Confirm Transaction'),
        );
        await tester.tap(
          find.widgetWithText(FilledButton, 'Confirm Transaction'),
        );
        await tester.pumpAndSettle();

        final List<TransactionRecord> txs = await harness.txRepo
            .getTransactions();
        expect(txs, hasLength(1));
        expect(txs.single.bankName, 'Bank of Ceylon (BOC)');
        expect(txs.single.transactionType, TransactionDirection.debit);
        expect(txs.single.currency, 'LKR');
        expect(txs.single.amountMinor, 350050);
        expect(txs.single.description, 'Grocery Transfer');
        expect(txs.single.accountId, 'acc_sms_bankOfCeylon_savings_lkr');
        expect(
          (await harness.accountRepo.getAccountById(
            'acc_sms_bankOfCeylon_savings_lkr',
          ))!.balanceMinor,
          -350050,
        );
      },
    );

    test('multiple accounts use monitored-bank configuration safely and never arbitrarily pick the first ambiguous account', () {
      final PendingSmsTransaction bocPending = PendingSmsTransaction(
        id: 'psms_boc_multi',
        exactFingerprint: 'fp_boc_multi',
        notificationKey: 'nk_boc_multi',
        sender: 'BOC',
        bankFormat: SmsBankFormat.bankOfCeylon.name,
        bankName: SmsBankFormat.bankOfCeylon.bankName,
        transactionType: 'debit',
        amountMinor: 270000,
        currency: 'LKR',
        description: 'Online Transfer',
        occurredAt: baseTime,
        confidence: 0.9,
        createdAt: baseTime,
      );

      // 1. Savings + Current exist, monitored bank = Savings -> resolves Savings.
      final SmsReviewAccountResolution savRes =
          SmsAccountMatcher.resolveReviewAccountDestination(
            pending: bocPending,
            accounts: const [
              ndbAccount,
              cashWallet,
              bocExistingSavings,
              bocExistingCurrent,
            ],
            mappings: [
              SmsAccountMapping(
                id: 'map_sav',
                bankFormat: SmsBankFormat.bankOfCeylon.name,
                targetAccountType: 'savings',
                createdAt: baseTime,
              ),
            ],
          );
      expect(savRes.canConfirm, isTrue);
      expect(savRes.account?.id, bocExistingSavings.id);

      // 2. Savings + Current exist, monitored bank = Current -> resolves Current.
      final SmsReviewAccountResolution curRes =
          SmsAccountMatcher.resolveReviewAccountDestination(
            pending: bocPending,
            accounts: const [
              ndbAccount,
              cashWallet,
              bocExistingSavings,
              bocExistingCurrent,
            ],
            mappings: [
              SmsAccountMapping(
                id: 'map_cur',
                bankFormat: SmsBankFormat.bankOfCeylon.name,
                targetAccountType: 'current',
                createdAt: baseTime,
              ),
            ],
          );
      expect(curRes.canConfirm, isTrue);
      expect(curRes.account?.id, bocExistingCurrent.id);

      // 3. TWO BOC Savings LKR accounts -> ambiguous, never picks first arbitrarily.
      const Account secondBocSavings = Account(
        id: 'acc_boc_sav_2',
        name: 'BOC Personal',
        subtitle: 'Savings •••• 7777',
        color: Color(0xFFF59E0B),
        balanceMinor: 300000,
        currency: Currency.lkr,
      );
      final SmsReviewAccountResolution ambiguousRes =
          SmsAccountMatcher.resolveReviewAccountDestination(
            pending: bocPending,
            accounts: const [
              ndbAccount,
              cashWallet,
              bocExistingSavings,
              secondBocSavings,
            ],
            mappings: [
              SmsAccountMapping(
                id: 'map_sav',
                bankFormat: SmsBankFormat.bankOfCeylon.name,
                targetAccountType: 'savings',
                createdAt: baseTime,
              ),
            ],
          );
      expect(ambiguousRes.canConfirm, isFalse);
      expect(
        ambiguousRes.status,
        SmsReviewAccountStatus.ambiguousMultipleAccounts,
      );
      expect(ambiguousRes.account, isNull);

      // 4. Currency mismatch (USD SMS when only BOC Savings LKR exists) -> blocked.
      final SmsReviewAccountResolution mismatchRes =
          SmsAccountMatcher.resolveReviewAccountDestination(
            pending: bocPending.copyWith(currency: 'USD'),
            accounts: const [ndbAccount, cashWallet, bocExistingSavings],
            mappings: [
              SmsAccountMapping(
                id: 'map_sav',
                bankFormat: SmsBankFormat.bankOfCeylon.name,
                targetAccountType: 'savings',
                createdAt: baseTime,
              ),
            ],
          );
      expect(mismatchRes.canConfirm, isFalse);
      expect(mismatchRes.status, SmsReviewAccountStatus.currencyMismatch);
    });
  });

  group('B6 Fix — Global All-Seven-Banks Monitored Bank Confirmation', () {
    // Verified registry override only to include Seylan Bank alongside the six
    // built-in observed candidate banks so all 7 banks are tested end-to-end.
    final TrustedBankSenderRegistry sevenBankRegistry =
        TrustedBankSenderRegistry.fromEntries(
          entries: const [
            TrustedSenderAliasEntry(
              bankFormat: SmsBankFormat.seylanBank,
              alias: 'SEYLANBANK',
              verificationStatus: SenderAliasVerificationStatus.verified,
              verificationEvidence: 'b6-regression-test',
              verificationNote: 'Test alias for Seylan Bank verification.',
              allowedPackageNames: {'com.google.android.apps.messaging'},
            ),
          ],
        );

    final List<
      ({
        SmsBankFormat format,
        String sender,
        String sampleId,
        String targetType,
        TransactionDirection expectedDirection,
        int expectedAmountMinor,
      })
    >
    sevenBankCases = [
      (
        format: SmsBankFormat.bankOfCeylon,
        sender: 'BOC',
        sampleId: 'sms_boc_debit',
        targetType: 'savings',
        expectedDirection: TransactionDirection.debit,
        expectedAmountMinor: 270000,
      ),
      (
        format: SmsBankFormat.commercialBankOfCeylon,
        sender: 'COMBANK',
        sampleId: 'sms_comb_card_purchase',
        targetType: 'current',
        expectedDirection: TransactionDirection.debit,
        expectedAmountMinor: 2250000,
      ),
      (
        format: SmsBankFormat.hattonNationalBank,
        sender: 'HNB',
        sampleId: 'sms_hnb_purchase',
        targetType: 'savings',
        expectedDirection: TransactionDirection.debit,
        expectedAmountMinor: 453000,
      ),
      (
        format: SmsBankFormat.peoplesBank,
        sender: 'PeoplesBank',
        sampleId: 'sms_pb_cdm_credit',
        targetType: 'savings',
        expectedDirection: TransactionDirection.credit,
        expectedAmountMinor: 100000,
      ),
      (
        format: SmsBankFormat.sampathBank,
        sender: 'SAMPATHTXN',
        sampleId: 'sms_sampath_credit',
        targetType: 'current',
        expectedDirection: TransactionDirection.credit,
        expectedAmountMinor: 300000,
      ),
      (
        format: SmsBankFormat.seylanBank,
        sender: 'SEYLANBANK',
        sampleId: 'sms_seylan_debit',
        targetType: 'savings',
        expectedDirection: TransactionDirection.debit,
        expectedAmountMinor: 950000,
      ),
      (
        format: SmsBankFormat.panAsiaBank,
        sender: 'PABC ALERTS',
        sampleId: 'sms_pabc_ceft_debit',
        targetType: 'current',
        expectedDirection: TransactionDirection.debit,
        expectedAmountMinor: 393500,
      ),
    ];

    for (final c in sevenBankCases) {
      testWidgets(
        '${c.format.bankName} (${c.targetType}) confirms cleanly in Review First with Drift v6 persistence and no false account error',
        (WidgetTester tester) async {
          final _DriftHarness harness = await createDriftHarness(
            parser: SmsTransactionParser(
              isReleaseBuild: true,
              formatDetector: BankFormatDetector(
                senderRegistry: sevenBankRegistry,
              ),
            ),
          );
          addTearDown(harness.dispose);

          expect(
            await harness.coordinator.upsertAccountMapping(
              bankFormat: c.format.name,
              targetAccountType: c.targetType,
            ),
            isTrue,
          );

          harness.source.enqueueIncomingForSync(
            IncomingSmsNotification(
              notificationKey: 'nk_${c.format.name}',
              packageName: 'com.google.android.apps.messaging',
              sender: c.sender,
              body: sampleBody(c.sampleId),
              receivedAt: baseTime,
              exactFingerprint: 'fp_${c.format.name}',
            ),
          );
          await harness.coordinator.syncPendingQueue();

          expect(harness.coordinator.pendingTransactions, hasLength(1));

          await tester.pumpWidget(
            MaterialApp(
              theme: ThemeData.dark(),
              home: PendingSmsReviewView(
                coordinator: harness.coordinator,
                accountsViewModel: harness.accountsVm,
              ),
            ),
          );
          await tester.pumpAndSettle();

          final String typeLabel = c.targetType == 'current'
              ? 'Current'
              : 'Savings';
          expect(
            find.text('No Matching ${c.format.bankName} Account'),
            findsNothing,
          );
          expect(
            find.textContaining('${c.format.bankName} · $typeLabel (LKR)'),
            findsOneWidget,
          );

          final FilledButton confirmBtn = tester.widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Confirm'),
          );
          expect(confirmBtn.onPressed, isNotNull);

          await tester.tap(find.widgetWithText(FilledButton, 'Confirm'));
          await tester.pumpAndSettle();

          final List<TransactionRecord> txs = await harness.txRepo
              .getTransactions();
          expect(txs, hasLength(1));
          expect(txs.single.bankName, c.format.bankName);
          expect(txs.single.transactionType, c.expectedDirection);
          expect(txs.single.currency, 'LKR');
          expect(txs.single.amountMinor, c.expectedAmountMinor);

          final String expectedAccountId =
              'acc_sms_${c.format.name}_${c.targetType}_lkr';
          expect(txs.single.accountId, expectedAccountId);
          final Account? backing = await harness.accountRepo.getAccountById(
            expectedAccountId,
          );
          expect(backing, isNotNull);
          final int expectedBalance =
              c.expectedDirection == TransactionDirection.credit
              ? c.expectedAmountMinor
              : -c.expectedAmountMinor;
          expect(backing!.balanceMinor, expectedBalance);
          expect(backing.transactionCount, 1);

          // Unrelated accounts remain untouched.
          expect(
            (await harness.accountRepo.getAccountById('acc_ndb'))!.balanceMinor,
            500000,
          );
          expect(
            (await harness.accountRepo.getAccountById('acc_cash'))!
                .balanceMinor,
            50000,
          );
        },
      );
    }
  });
}
