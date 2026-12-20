import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:finance_app/data/repositories/account_repository.dart';
import 'package:finance_app/data/repositories/pending_sms_repository.dart';
import 'package:finance_app/data/repositories/sms_account_mapping_repository.dart';
import 'package:finance_app/data/repositories/sms_sync_settings_repository.dart';
import 'package:finance_app/data/repositories/transaction_repository.dart';
import 'package:finance_app/domain/models/account.dart';
import 'package:finance_app/domain/models/currency.dart';
import 'package:finance_app/domain/models/dashboard_transaction.dart';
import 'package:finance_app/domain/models/pending_sms_transaction.dart';
import 'package:finance_app/domain/models/sms_account_mapping.dart';
import 'package:finance_app/domain/models/sms_sync_settings.dart';
import 'package:finance_app/sms_parser/domain/models/incoming_sms_notification.dart';
import 'package:finance_app/sms_parser/domain/models/sms_bank_format.dart';
import 'package:finance_app/sms_parser/domain/services/bank_format_detector.dart';
import 'package:finance_app/sms_parser/domain/services/sms_notification_source.dart';
import 'package:finance_app/sms_parser/domain/services/sms_sync_processor.dart';
import 'package:finance_app/sms_parser/domain/services/sms_transaction_parser.dart';
import 'package:finance_app/ui/core/theme/app_theme.dart';
import 'package:finance_app/ui/features/accounts/view_models/accounts_view_model.dart';
import 'package:finance_app/ui/features/dashboard/view_models/dashboard_view_model.dart';
import 'package:finance_app/ui/features/dashboard/views/dashboard_view.dart';
import 'package:finance_app/ui/features/profile/view_models/profile_view_model.dart';
import 'package:finance_app/ui/features/sms_sync/models/supported_sync_bank.dart';
import 'package:finance_app/ui/features/sms_sync/view_models/sms_sync_coordinator.dart';
import 'package:finance_app/ui/features/sms_sync/views/pending_sms_review_view.dart';
import 'package:finance_app/ui/features/sms_sync/views/sms_sync_settings_view.dart';
import 'package:finance_app/ui/features/sms_sync/views/widgets/pending_sms_edit_sheet.dart';
import 'package:finance_app/ui/features/sms_sync/views/widgets/sms_account_mapping_sheet.dart';
import 'package:finance_app/ui/features/transactions/view_models/transactions_view_model.dart';

class _TestHarness {
  _TestHarness({
    required this.baseTime,
    required this.accountRepo,
    required this.pendingRepo,
    required this.transactionRepo,
    required this.settingsRepo,
    required this.mappingRepo,
    required this.notificationSource,
    required this.accountsVm,
    required this.dashboardVm,
    required this.transactionsVm,
    required this.coordinator,
    required this.profileVm,
  });

  final DateTime baseTime;
  final InMemoryAccountRepository accountRepo;
  final _ToggleFailurePendingRepository pendingRepo;
  final InMemoryTransactionRepository transactionRepo;
  final InMemorySmsSyncSettingsRepository settingsRepo;
  final InMemorySmsAccountMappingRepository mappingRepo;
  final FakeSmsNotificationSource notificationSource;
  final AccountsViewModel accountsVm;
  final DashboardViewModel dashboardVm;
  final TransactionsViewModel transactionsVm;
  final SmsSyncCoordinator coordinator;
  final ProfileViewModel profileVm;

  Future<void> refreshLedger() async {
    await Future.wait([
      dashboardVm.loadTransactions(),
      accountsVm.loadAccounts(),
      transactionsVm.loadTransactions(),
    ]);
  }

  Future<void> dispose() async {
    profileVm.dispose();
    coordinator.dispose();
    transactionsVm.dispose();
    dashboardVm.dispose();
    accountsVm.dispose();
    await notificationSource.dispose();
  }
}

class _ToggleFailurePendingRepository implements PendingSmsRepository {
  _ToggleFailurePendingRepository(this._delegate);

  final InMemoryPendingSmsRepository _delegate;
  bool failInserts = false;

  @override
  Future<List<PendingSmsTransaction>> getPendingTransactions({
    PendingSmsStatus? status,
  }) => _delegate.getPendingTransactions(status: status);

  @override
  Future<PendingSmsTransaction?> getById(String id) => _delegate.getById(id);

  @override
  Future<bool> insertIfAbsent(PendingSmsTransaction pending) async {
    if (failInserts) {
      throw StateError('Simulated insert failure');
    }
    return _delegate.insertIfAbsent(pending);
  }

  @override
  Future<PendingSmsTransaction?> findRecentSimilar({
    required String bankName,
    required String transactionType,
    required int amountMinor,
    required String currency,
    String? accountReference,
    String? matchedAccountId,
    required DateTime occurredAt,
    required String excludeFingerprint,
    Duration window = const Duration(minutes: 5),
  }) => _delegate.findRecentSimilar(
    bankName: bankName,
    transactionType: transactionType,
    amountMinor: amountMinor,
    currency: currency,
    accountReference: accountReference,
    matchedAccountId: matchedAccountId,
    occurredAt: occurredAt,
    excludeFingerprint: excludeFingerprint,
    window: window,
  );

  @override
  Future<bool> markDismissed(String id, {DateTime? resolvedAt}) =>
      _delegate.markDismissed(id, resolvedAt: resolvedAt);

  @override
  Future<int> scrubExpiredRawSms(DateTime cutoff) =>
      _delegate.scrubExpiredRawSms(cutoff);
}

Future<_TestHarness> _createHarness({
  List<Account>? accounts,
  List<PendingSmsTransaction>? initialPending,
  List<SmsAccountMapping>? initialMappings,
  SmsSyncSettings? initialSettings,
  bool initializeCoordinator = true,
}) async {
  final DateTime baseTime = DateTime(2026, 12, 6, 16, 0);
  final InMemoryAccountRepository accountRepo = InMemoryAccountRepository(
    initialAccounts:
        accounts ??
        const [
          Account(
            id: 'acc_boc',
            name: 'Bank of Ceylon',
            subtitle: 'Savings •••• 0906',
            color: Color(0xFFF59E0B),
            balanceMinor: 1000000, // LKR 10,000.00
            currency: Currency.lkr,
            isPrimary: true,
          ),
          Account(
            id: 'acc_usd',
            name: 'Travel USD Card',
            subtitle: 'Card ****4102',
            color: Color(0xFF0077C8),
            balanceMinor: 50000, // USD 500.00
            currency: Currency.usd,
          ),
        ],
  );
  final InMemoryPendingSmsRepository inMemoryPending =
      InMemoryPendingSmsRepository(initial: initialPending);
  final _ToggleFailurePendingRepository pendingRepo =
      _ToggleFailurePendingRepository(inMemoryPending);
  final InMemoryTransactionRepository transactionRepo =
      InMemoryTransactionRepository(
        accountRepository: accountRepo,
        pendingSmsRepository: inMemoryPending,
      );
  final InMemorySmsSyncSettingsRepository settingsRepo =
      InMemorySmsSyncSettingsRepository(
        initialSettings:
            initialSettings ??
            SmsSyncSettings(
              isEnabled: true,
              syncMode: SmsSyncMode.review,
              bocEnabled: true,
              showPostRecordAlerts: true,
              rawSmsRetentionDays: 30,
              updatedAt: baseTime,
            ),
      );
  final InMemorySmsAccountMappingRepository mappingRepo =
      InMemorySmsAccountMappingRepository(
        initial:
            initialMappings ??
            [
              SmsAccountMapping(
                id: 'map_boc_906',
                bankFormat: SmsBankFormat.bankOfCeylon.name,
                accountReferenceNormalized: 'XXXXXXXXXX906',
                accountId: 'acc_boc',
                allowAutoSync: true,
                createdAt: baseTime,
              ),
            ],
      );
  final FakeSmsNotificationSource notificationSource =
      FakeSmsNotificationSource(clock: () => baseTime)
        ..setAccessEnabled(true)
        ..setAppNotificationsEnabled(true);

  final AccountsViewModel accountsVm = AccountsViewModel(
    accountRepository: accountRepo,
  );
  final DashboardViewModel dashboardVm = DashboardViewModel(
    transactionRepository: transactionRepo,
  );
  late SmsSyncCoordinator coordinator;
  late TransactionsViewModel transactionsVm;

  Future<void> onLedgerChanged() async {
    await Future.wait([
      dashboardVm.loadTransactions(),
      accountsVm.loadAccounts(),
      transactionsVm.loadTransactions(),
    ]);
  }

  transactionsVm = TransactionsViewModel(
    transactionRepository: transactionRepo,
    onLedgerChanged: onLedgerChanged,
  );
  coordinator = SmsSyncCoordinator(
    notificationSource: notificationSource,
    settingsRepository: settingsRepo,
    mappingRepository: mappingRepo,
    pendingSmsRepository: pendingRepo,
    transactionRepository: transactionRepo,
    accountRepository: accountRepo,
    processor: SmsSyncProcessor(
      notificationSource: notificationSource,
      settingsRepository: settingsRepo,
      mappingRepository: mappingRepo,
      pendingSmsRepository: pendingRepo,
      transactionRepository: transactionRepo,
      accountRepository: accountRepo,
      parser: const SmsTransactionParser(
        formatDetector: BankFormatDetector(allowLegacyUnverifiedSenders: true),
      ),
      clock: () => baseTime,
    ),
    onLedgerChanged: onLedgerChanged,
    clock: () => baseTime,
  );
  final ProfileViewModel profileVm = ProfileViewModel(
    smsSyncCoordinator: coordinator,
  );

  await onLedgerChanged();
  if (initializeCoordinator) {
    await coordinator.initialize();
  }

  return _TestHarness(
    baseTime: baseTime,
    accountRepo: accountRepo,
    pendingRepo: pendingRepo,
    transactionRepo: transactionRepo,
    settingsRepo: settingsRepo,
    mappingRepo: mappingRepo,
    notificationSource: notificationSource,
    accountsVm: accountsVm,
    dashboardVm: dashboardVm,
    transactionsVm: transactionsVm,
    coordinator: coordinator,
    profileVm: profileVm,
  );
}

Widget _wrapWithApp(Widget child) {
  return MaterialApp(
    theme: buildAppTheme(
      colorScheme: fallbackColorScheme(brightness: Brightness.dark),
    ),
    home: child,
  );
}

PendingSmsTransaction _pendingItem({
  required DateTime time,
  String id = 'psms_1',
  String fingerprint = 'fp_1',
  String bankName = 'Bank of Ceylon (BOC)',
  String bankFormat = 'bankOfCeylon',
  String transactionType = 'debit',
  int amountMinor = 270000,
  String currency = 'LKR',
  String? accountReference = 'XXXXXXXXXX906',
  int? availableBalanceMinor = 577913,
  String description = 'Online Transfer Debit',
  String? rawSms = 'Online Transfer Debit Rs 2700.00 From A/C No XXXXXXXXXX906. Balance available Rs 5779.13',
  String? matchedAccountId = 'acc_boc',
  AccountMatchConfidence matchConfidence = AccountMatchConfidence.exactMapping,
  bool isPossibleDuplicate = false,
  String? possibleDuplicateOfId,
  List<String> validationWarnings = const [],
}) {
  return PendingSmsTransaction(
    id: id,
    exactFingerprint: fingerprint,
    notificationKey: 'key_$id',
    sender: 'BOC',
    bankFormat: bankFormat,
    bankName: bankName,
    transactionType: transactionType,
    amountMinor: amountMinor,
    currency: currency,
    accountReference: accountReference,
    availableBalanceMinor: availableBalanceMinor,
    description: description,
    occurredAt: time,
    rawSms: rawSms,
    confidence: 0.94,
    validationWarnings: validationWarnings,
    matchedAccountId: matchedAccountId,
    matchConfidence: matchConfidence,
    isPossibleDuplicate: isPossibleDuplicate,
    possibleDuplicateOfId: possibleDuplicateOfId,
    createdAt: time,
  );
}

void main() {
  test('SmsSyncCoordinator helper checks account currency compatibility and refresh', () async {
    final DateTime time = DateTime(2026, 12, 6, 16, 0);
    final PendingSmsTransaction lkrItem = _pendingItem(time: time);
    final _TestHarness harness = await _createHarness(
      initialPending: [lkrItem],
    );
    addTearDown(harness.dispose);

    final Account lkrAccount = harness.accountsVm.accounts.firstWhere(
      (Account a) => a.id == 'acc_boc',
    );
    final Account usdAccount = harness.accountsVm.accounts.firstWhere(
      (Account a) => a.id == 'acc_usd',
    );

    expect(
      harness.coordinator.isAccountCompatible(lkrItem, lkrAccount),
      isTrue,
    );
    expect(
      harness.coordinator.isAccountCompatible(lkrItem, usdAccount),
      isFalse,
    );

    await harness.coordinator.refresh();
    expect(harness.coordinator.pendingCount, 1);
    expect(harness.coordinator.errorMessage, isNull);
  });

  testWidgets(
    'PendingSmsReviewView shows loading/empty states, parses details, edits category/details, and confirms atomically',
    (WidgetTester tester) async {
      final _TestHarness uninitHarness = await _createHarness(
        initializeCoordinator: false,
      );
      addTearDown(uninitHarness.dispose);

      await tester.pumpWidget(
        _wrapWithApp(
          PendingSmsReviewView(
            coordinator: uninitHarness.coordinator,
            accountsViewModel: uninitHarness.accountsVm,
          ),
        ),
      );
      expect(find.text('Loading pending SMS transactions...'), findsOneWidget);

      await uninitHarness.coordinator.initialize();
      await tester.pumpAndSettle();
      expect(find.text('No pending SMS transactions'), findsOneWidget);

      final PendingSmsTransaction item = _pendingItem(
        time: DateTime(2026, 12, 6, 16, 0),
        description: 'Keells Super',
      );
      final _TestHarness harness = await _createHarness(initialPending: [item]);
      addTearDown(harness.dispose);

      await tester.pumpWidget(
        _wrapWithApp(
          PendingSmsReviewView(
            coordinator: harness.coordinator,
            accountsViewModel: harness.accountsVm,
          ),
        ),
      );

      expect(find.text('Bank of Ceylon (BOC)'), findsOneWidget);
      expect(find.text('Keells Super'), findsOneWidget);
      expect(find.text('-LKR 2,700.00'), findsOneWidget);
      expect(
        find.textContaining('Informational SMS balance: LKR 5,779.13'),
        findsOneWidget,
      );

      // Edit transaction details and select Groceries category before confirming.
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();

      expect(find.text('Review Pending SMS'), findsOneWidget);
      expect(find.textContaining('Original SMS Message'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Description'),
        'Keells Weekly Groceries',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Amount'),
        '2500.50',
      );
      await tester.tap(find.widgetWithText(ChoiceChip, 'Groceries'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Confirm Transaction'));
      await tester.tap(find.text('Confirm Transaction'));
      await tester.pumpAndSettle();

      expect(find.text('No pending SMS transactions'), findsOneWidget);
      expect(harness.transactionsVm.transactions, hasLength(1));
      expect(
        harness.transactionsVm.transactions.single.description,
        'Keells Weekly Groceries',
      );
      expect(harness.transactionsVm.transactions.single.amountMinor, 250050);
      expect(
        harness.transactionsVm.transactions.single.category,
        TransactionCategory.groceries,
      );
      expect(
        harness.accountsVm.accounts
            .firstWhere((Account a) => a.id == 'acc_boc')
            .balanceMinor,
        1000000 - 250050,
      );
    },
  );

  testWidgets(
    'PendingSmsReviewView quick-confirm, dismiss, and retry failed queue items work cleanly',
    (WidgetTester tester) async {
      final DateTime now = DateTime(2026, 12, 6, 16, 0);
      final PendingSmsTransaction item1 = _pendingItem(
        time: now,
        id: 'psms_confirm',
        fingerprint: 'fp_confirm',
        description: 'Confirmable Debit',
      );
      final PendingSmsTransaction item2 = _pendingItem(
        time: now.subtract(const Duration(minutes: 10)),
        id: 'psms_dismiss',
        fingerprint: 'fp_dismiss',
        description: 'Dismissable Debit',
        amountMinor: 120000,
      );
      final _TestHarness harness = await _createHarness(
        initialPending: [item1, item2],
      );
      addTearDown(harness.dispose);

      // Simulate exhausted failed queue item in native staging DB.
      harness.pendingRepo.failInserts = true;
      harness.notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'k_retry_sms',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body:
              'Online Transfer Debit Rs 450.00 From A/C No XXXXXXXXXX906. '
              'Balance available Rs 5329.13',
          receivedAt: now.add(const Duration(minutes: 5)),
          exactFingerprint: 'fp_retry_sms',
        ),
        emitLiveEvent: false,
      );
      await harness.coordinator.syncPendingQueue();
      await harness.coordinator.syncPendingQueue();
      await harness.coordinator.syncPendingQueue();
      expect(harness.coordinator.queueDiagnostics.failedIncomingCount, 1);

      await tester.pumpWidget(
        _wrapWithApp(
          PendingSmsReviewView(
            coordinator: harness.coordinator,
            accountsViewModel: harness.accountsVm,
          ),
        ),
      );

      expect(
        find.text('1 SMS queue item(s) failed previously and can be retried.'),
        findsOneWidget,
      );

      // Quick confirm item1.
      await tester.tap(find.text('Confirm').first);
      await tester.pumpAndSettle();
      expect(harness.transactionsVm.transactions, hasLength(1));

      // Dismiss item2.
      await tester.tap(find.text('Dismiss').first);
      await tester.pumpAndSettle();
      expect(harness.transactionsVm.transactions, hasLength(1));
      expect(
        (await harness.pendingRepo.getById('psms_dismiss'))?.status,
        PendingSmsStatus.dismissed,
      );

      // Retry failed queue item after recovery.
      harness.pendingRepo.failInserts = false;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(harness.coordinator.pendingCount, 1);
      expect(harness.coordinator.pendingTransactions.single.amountMinor, 45000);
    },
  );

  testWidgets(
    'displays possible duplicate warning and currency mismatch warning blocking invalid confirmation',
    (WidgetTester tester) async {
      final DateTime now = DateTime(2026, 12, 6, 16, 0);
      final PendingSmsTransaction dupItem = _pendingItem(
        time: now,
        id: 'psms_dup',
        fingerprint: 'fp_dup',
        description: 'Possible Duplicate Coffee',
        isPossibleDuplicate: true,
        possibleDuplicateOfId: 'psms_prev',
      );
      final PendingSmsTransaction mismatchItem = _pendingItem(
        time: now.subtract(const Duration(minutes: 5)),
        id: 'psms_eur',
        fingerprint: 'fp_eur',
        currency: 'EUR',
        description: 'EUR Merchant Charge',
        matchedAccountId: null,
        matchConfidence: AccountMatchConfidence.none,
        validationWarnings: const [
          'Matched account "Bank of Ceylon" uses LKR, which does not match SMS currency EUR.',
        ],
      );

      final _TestHarness harness = await _createHarness(
        initialPending: [dupItem, mismatchItem],
      );
      addTearDown(harness.dispose);

      await tester.pumpWidget(
        _wrapWithApp(
          PendingSmsReviewView(
            coordinator: harness.coordinator,
            accountsViewModel: harness.accountsVm,
          ),
        ),
      );

      expect(find.text('Possible Duplicate'), findsOneWidget);
      expect(find.text('Currency Mismatch'), findsOneWidget);

      // Open Edit sheet on EUR currency-mismatched item (no EUR account exists).
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -300));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Edit').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit').last);
      await tester.pumpAndSettle();

      expect(
        find.text('Currency Mismatch — Confirmation Blocked'),
        findsOneWidget,
      );
      final FilledButton confirmBtn = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Confirm Transaction'),
      );
      expect(confirmBtn.onPressed, isNull);
      expect(harness.transactionsVm.transactions, isEmpty);
    },
  );

  testWidgets(
    'SmsSyncSettingsView persists sync controls and adds/deletes bank-to-account mappings',
    (WidgetTester tester) async {
      final _TestHarness harness = await _createHarness(
        initialMappings: const [],
      );
      addTearDown(harness.dispose);

      await tester.pumpWidget(
        _wrapWithApp(
          SmsSyncSettingsView(
            coordinator: harness.coordinator,
            accountsViewModel: harness.accountsVm,
          ),
        ),
      );

      // Minimum Auto-Sync Confidence and BOC toggle are removed from settings UI,
      // while BOC backend default remains enabled.
      expect(find.text('Minimum Auto-Sync Confidence'), findsNothing);
      expect(find.byType(Slider), findsNothing);
      expect(find.text('Bank of Ceylon (BOC)'), findsNothing);
      expect(
        find.text('Process debit and credit SMS alerts from BOC.'),
        findsNothing,
      );
      expect((await harness.settingsRepo.getSettings()).bocEnabled, isTrue);

      // Toggle mode to Auto-Sync.
      await tester.ensureVisible(find.text('Auto-Sync'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Auto-Sync'));
      await tester.pumpAndSettle();
      expect(
        (await harness.settingsRepo.getSettings()).syncMode,
        SmsSyncMode.autoSync,
      );

      // Change retention to 7 days (Raw SMS Retention controls remain visible and functional).
      expect(find.text('Raw SMS Retention'), findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, '30 days'), findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, '90 days'), findsOneWidget);
      final Finder sevenDaysFinder = find.widgetWithText(ChoiceChip, '7 days');
      await tester.ensureVisible(sevenDaysFinder);
      await tester.pumpAndSettle();
      await tester.tap(sevenDaysFinder);
      await tester.pumpAndSettle();
      expect((await harness.settingsRepo.getSettings()).rawSmsRetentionDays, 7);

      await tester.scrollUntilVisible(
        find.text('No bank accounts linked'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('Add Bank Accounts'), findsOneWidget);
      expect(find.text('No bank accounts linked'), findsOneWidget);

      // Add a bank account link via the renamed "Add" button.
      final Finder addButtonFinder = find.widgetWithText(TextButton, 'Add');
      await tester.ensureVisible(addButtonFinder);
      await tester.pumpAndSettle();
      await tester.tap(addButtonFinder);
      await tester.pumpAndSettle();

      expect(find.text('Add Bank Account'), findsOneWidget);

      // Verify all seven bank choices appear in the Bank dropdown.
      await tester.tap(find.byType(DropdownButtonFormField<String>).first);
      await tester.pumpAndSettle();
      for (final String label in const [
        'Bank of Ceylon (BOC)',
        'Commercial Bank of Ceylon (COMB)',
        'Hatton National Bank (HNB)',
        "People's Bank (PB)",
        'Sampath Bank (SAMP)',
        'Seylan Bank',
        'Pan Asia Banking Corporation (PABC)',
      ]) {
        expect(find.text(label), findsWidgets);
      }

      // Select Commercial Bank of Ceylon (COMB) -> does NOT auto-select an
      // unrelated BOC/USD account when no matching Commercial Bank account exists.
      await tester.tap(find.text('Commercial Bank of Ceylon (COMB)').last);
      await tester.pumpAndSettle();

      final FilledButton disabledSave = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Save'),
      );
      expect(disabledSave.onPressed, isNull);

      // Helper texts are absent while field label and hint remain.
      expect(
        find.text(
          'No matching bank account auto-selected. Pick an account above or create one first.',
        ),
        findsNothing,
      );
      expect(
        find.text(
          'Use distinct references when linking multiple Savings/Current accounts for the same bank.',
        ),
        findsNothing,
      );
      expect(find.text('Account / Card Reference (optional)'), findsOneWidget);
      expect(find.text('e.g. XXXXXXXXXX906 or ****4102'), findsOneWidget);

      // Explicitly pick Target Account type and Dhare account manually for custom mapping support.
      await tester.tap(
        find.byType(DropdownButtonFormField<SyncTargetAccountType>),
      );
      await tester.pumpAndSettle();
      expect(find.text('Savings Account'), findsWidgets);
      expect(find.text('Current Account'), findsWidgets);
      await tester.tap(find.text('Savings Account').last);
      await tester.pumpAndSettle();

      await tester.tap(find.byType(DropdownButtonFormField<String>).last);
      await tester.pumpAndSettle();
      await tester.tap(
        find.text('Bank of Ceylon · Savings •••• 0906 (LKR)').last,
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField).last, 'acct 4102');
      await tester.tap(find.text('Allow Auto-Sync'));
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(harness.coordinator.mappings, hasLength(1));
      expect(
        harness.coordinator.mappings.single.bankFormat,
        'commercialBankOfCeylon',
      );
      expect(harness.coordinator.mappings.single.accountId, 'acc_boc');
      expect(
        harness.coordinator.mappings.single.accountReferenceNormalized,
        'ACCT4102',
      );
      expect(find.text('Commercial Bank of Ceylon (COMB)'), findsOneWidget);
      expect(find.text('Ref: ACCT4102 · Savings Account'), findsOneWidget);

      // Tap existing row to edit and toggle Auto-Sync off.
      await tester.ensureVisible(find.text('Commercial Bank of Ceylon (COMB)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Commercial Bank of Ceylon (COMB)'));
      await tester.pumpAndSettle();
      expect(find.text('Edit Bank Account'), findsOneWidget);
      await tester.tap(find.text('Allow Auto-Sync'));
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(harness.coordinator.mappings.single.allowAutoSync, isFalse);

      // Delete the mapping.
      await tester.ensureVisible(find.byIcon(Icons.delete_outline_rounded));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.delete_outline_rounded));
      await tester.pumpAndSettle();

      expect(harness.coordinator.mappings, isEmpty);
      expect(find.text('No bank accounts linked'), findsOneWidget);
    },
  );

  testWidgets(
    'preserves existing saved bankOfCeylon and legacy bank mappings in Add Bank Accounts',
    (WidgetTester tester) async {
      final DateTime now = DateTime(2026, 12, 6, 16, 0);
      final _TestHarness harness = await _createHarness(
        initialMappings: [
          SmsAccountMapping(
            id: 'map_boc',
            bankFormat: 'bankOfCeylon',
            accountReferenceNormalized: 'XXXXXXXXXX906',
            accountId: 'acc_boc',
            allowAutoSync: true,
            createdAt: now,
          ),
          SmsAccountMapping(
            id: 'map_legacy',
            bankFormat: 'legacyCustomBank',
            accountReferenceNormalized: '****1111',
            accountId: 'acc_boc',
            allowAutoSync: false,
            createdAt: now.add(const Duration(seconds: 1)),
          ),
        ],
      );
      addTearDown(harness.dispose);

      await tester.pumpWidget(
        _wrapWithApp(
          SmsSyncSettingsView(
            coordinator: harness.coordinator,
            accountsViewModel: harness.accountsVm,
          ),
        ),
      );

      await tester.scrollUntilVisible(
        find.text('Add Bank Accounts'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      expect(find.text('Bank of Ceylon (BOC)'), findsWidgets);
      expect(find.text('legacyCustomBank'), findsOneWidget);

      // Editing BOC preserves its internal bankOfCeylon ID.
      await tester.ensureVisible(find.textContaining('XXXXXXXXXX906'));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('XXXXXXXXXX906'));
      await tester.pumpAndSettle();
      expect(find.text('Edit Bank Account'), findsOneWidget);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      final SmsAccountMapping bocMapping = harness.coordinator.mappings
          .firstWhere(
            (SmsAccountMapping m) =>
                m.accountReferenceNormalized == 'XXXXXXXXXX906',
          );
      expect(bocMapping.bankFormat, 'bankOfCeylon');
    },
  );

  testWidgets(
    'Target Account hides Cash on Hand, preserves misclassified bank accounts and custom names, and distinguishes Savings vs Current',
    (WidgetTester tester) async {
      final _TestHarness harness = await _createHarness(
        initialMappings: const [],
        accounts: const [
          Account(
            id: 'acc_cash',
            name: 'Cash on Hand',
            subtitle: 'Physical Wallet (Daily)',
            color: Color(0xFFB45309),
            balanceMinor: 186000,
            currency: Currency.lkr,
            type: AccountType.cash,
          ),
          Account(
            id: 'acc_petty',
            name: 'Petty Cash',
            subtitle: 'Cash Wallet',
            color: Color(0xFFB45309),
            balanceMinor: 25000,
            currency: Currency.lkr,
            type: AccountType.cash,
          ),
          Account(
            id: 'acc_ndb_cash_bug',
            name: 'NDB',
            subtitle: 'Savings •••• 7711',
            color: Color(0xFF0077C8),
            balanceMinor: 350000,
            currency: Currency.lkr,
            type: AccountType.cash,
          ),
          Account(
            id: 'acc_com_savings',
            name: 'Commercial Bank',
            subtitle: 'Savings •••• 4821',
            color: Color(0xFF0077C8),
            balanceMinor: 895000,
            currency: Currency.lkr,
            type: AccountType.cash,
          ),
          Account(
            id: 'acc_com_current',
            name: 'Commercial Bank',
            subtitle: 'Current •••• 9014',
            color: Color(0xFF0077C8),
            balanceMinor: 420000,
            currency: Currency.lkr,
          ),
          Account(
            id: 'acc_sampath',
            name: 'Sampath Bank',
            subtitle: 'Vishwa Everyday •••• 1122',
            color: Color(0xFFF59E0B),
            balanceMinor: 240000,
            currency: Currency.lkr,
          ),
          Account(
            id: 'acc_custom',
            name: 'Salary Hub',
            color: Color(0xFF10B981),
            balanceMinor: 150000,
            currency: Currency.lkr,
          ),
        ],
      );
      addTearDown(harness.dispose);

      await tester.pumpWidget(
        _wrapWithApp(
          SmsSyncSettingsView(
            coordinator: harness.coordinator,
            accountsViewModel: harness.accountsVm,
          ),
        ),
      );

      final Finder addBtn = find.widgetWithText(TextButton, 'Add');
      await tester.scrollUntilVisible(
        addBtn,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(addBtn);
      await tester.pumpAndSettle();
      await tester.tap(addBtn);
      await tester.pumpAndSettle();

      // Default Bank is Bank of Ceylon (BOC), which has no matching account.
      // Must NOT auto-select an unrelated account or Cash on Hand, and shows no selection hint.
      expect(
        find.text(
          'No matching bank account auto-selected. Pick an account above or create one first.',
        ),
        findsNothing,
      );
      expect(
        find.text(
          'Use distinct references when linking multiple Savings/Current accounts for the same bank.',
        ),
        findsNothing,
      );
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Save'))
            .onPressed,
        isNull,
      );

      // Open Target Account dropdown: both Savings Account and Current Account appear.
      await tester.tap(
        find.byType(DropdownButtonFormField<SyncTargetAccountType>),
      );
      await tester.pumpAndSettle();
      expect(find.text('Savings Account'), findsWidgets);
      expect(find.text('Current Account'), findsWidgets);

      // Pick Savings Account, then open Account dropdown and verify Cash on Hand & Petty Cash
      // are excluded while misclassified AccountType.cash bank Savings accounts appear.
      await tester.tap(find.text('Savings Account').last);
      await tester.pumpAndSettle();

      await tester.tap(find.byType(DropdownButtonFormField<String>).last);
      await tester.pumpAndSettle();

      expect(find.textContaining('Cash on Hand'), findsNothing);
      expect(find.textContaining('Petty Cash'), findsNothing);
      expect(find.text('NDB · Savings •••• 7711 (LKR)'), findsWidgets);
      expect(
        find.text('Commercial Bank · Savings •••• 4821 (LKR)'),
        findsWidgets,
      );

      await tester.tap(find.text('NDB · Savings •••• 7711 (LKR)').last);
      await tester.pumpAndSettle();

      // Switch Bank to Commercial Bank of Ceylon (COMB) -> 2 accounts match (Savings & Current).
      // Neither should be auto-selected; user must pick Savings vs Current explicitly,
      // and no helper text is shown beneath the Target Account dropdown.
      await tester.tap(find.byType(DropdownButtonFormField<String>).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Commercial Bank of Ceylon (COMB)').last);
      await tester.pumpAndSettle();

      expect(
        find.text(
          '2 matching accounts found. Select the Savings or Current account to link.',
        ),
        findsNothing,
      );
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Save'))
            .onPressed,
        isNull,
      );

      await tester.tap(
        find.byType(DropdownButtonFormField<SyncTargetAccountType>),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Current Account').last);
      await tester.pumpAndSettle();

      expect(
        find.text('Commercial Bank · Current •••• 9014 (LKR)'),
        findsOneWidget,
      );

      await tester.enterText(find.byType(TextFormField).last, '****9014');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(harness.coordinator.mappings, hasLength(1));
      expect(
        harness.coordinator.mappings.single.bankFormat,
        'commercialBankOfCeylon',
      );
      expect(harness.coordinator.mappings.single.accountId, 'acc_com_current');
      expect(find.text('Ref: ****9014 · Current Account'), findsOneWidget);
    },
  );

  testWidgets(
    'shows empty guidance instead of Cash on Hand when only Cash on Hand exists',
    (WidgetTester tester) async {
      final _TestHarness harness = await _createHarness(
        initialMappings: const [],
        accounts: const [
          Account(
            id: 'acc_cash',
            name: 'Cash on Hand',
            subtitle: 'Physical Wallet (Daily)',
            color: Color(0xFFB45309),
            balanceMinor: 186000,
            currency: Currency.lkr,
            type: AccountType.cash,
          ),
        ],
      );
      addTearDown(harness.dispose);

      await tester.pumpWidget(
        _wrapWithApp(
          SmsSyncSettingsView(
            coordinator: harness.coordinator,
            accountsViewModel: harness.accountsVm,
          ),
        ),
      );

      final Finder addBtn = find.widgetWithText(TextButton, 'Add');
      await tester.scrollUntilVisible(
        addBtn,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(addBtn);
      await tester.pumpAndSettle();
      await tester.tap(addBtn);
      await tester.pumpAndSettle();

      expect(
        find.textContaining('Cash on Hand cannot be used as a bank target'),
        findsOneWidget,
      );
      await tester.tap(
        find.byType(DropdownButtonFormField<SyncTargetAccountType>),
      );
      await tester.pumpAndSettle();
      expect(find.text('Savings Account'), findsWidgets);
      expect(find.text('Current Account'), findsWidgets);
    },
  );

  testWidgets(
    'navigates from Profile Bank SMS Auto-Sync to settings/review and handles pending navigation intents cleanly on 390x844',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final DateTime now = DateTime(2026, 12, 6, 16, 0);
      final PendingSmsTransaction item = _pendingItem(
        time: now,
        id: 'psms_nav_1',
        fingerprint: 'fp_nav_1',
        description: 'Notification Review Item',
      );
      final _TestHarness harness = await _createHarness(initialPending: [item]);
      addTearDown(harness.dispose);

      await tester.pumpWidget(
        _wrapWithApp(
          DashboardView(
            dashboardViewModel: harness.dashboardVm,
            accountsViewModel: harness.accountsVm,
            transactionsViewModel: harness.transactionsVm,
            profileViewModel: harness.profileVm,
            smsSyncCoordinator: harness.coordinator,
          ),
        ),
      );
      expect(tester.takeException(), isNull);

      // 1. Navigate via Profile -> Bank SMS Auto-Sync -> Pending SMS Review.
      await tester.tap(find.byIcon(Icons.person_rounded));
      await tester.pumpAndSettle();
      expect(find.text('Bank SMS Auto-Sync'), findsOneWidget);

      await tester.tap(find.text('Bank SMS Auto-Sync'));
      await tester.pumpAndSettle();
      expect(find.text('Synchronization Settings'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Review'));
      await tester.pumpAndSettle();
      expect(find.text('Pending SMS Review'), findsOneWidget);
      expect(find.text('Notification Review Item'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Return to Dashboard.
      Navigator.of(tester.element(find.text('Pending SMS Review')))
          .popUntil((Route<dynamic> route) => route.isFirst);
      await tester.pumpAndSettle();

      // 2. Notification Review navigation intent opens PendingSmsReviewView.
      harness.notificationSource.emitConfirmationAction(
        const SmsConfirmationNotificationAction(
          action: SmsConfirmationActionType.review,
          transactionId: 'psms_nav_1',
          notificationId: 91,
        ),
      );
      await tester.pump();
      await tester.pumpAndSettle();
      expect(find.text('Pending SMS Review'), findsOneWidget);
      expect(harness.coordinator.pendingNavigationIntent, isNull);

      // Return to Dashboard and test View Details intent -> opens TransactionsView.
      Navigator.of(tester.element(find.text('Pending SMS Review'))).pop();
      await tester.pumpAndSettle();

      harness.notificationSource.emitConfirmationAction(
        const SmsConfirmationNotificationAction(
          action: SmsConfirmationActionType.viewDetails,
          transactionId: 'txn_added_1',
          notificationId: 92,
        ),
      );
      await tester.pump();
      await tester.pumpAndSettle();
      expect(find.text('Transaction History'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  test('SupportedSyncBank.formatAccountTypeLabel classifies account types without bank names', () {
    Account makeAccount(String id, String name, [String? subtitle]) {
      return Account(
        id: id,
        name: name,
        subtitle: subtitle,
        color: const Color(0xFF0077C8),
        balanceMinor: 10000,
        currency: Currency.lkr,
      );
    }

    expect(
      SupportedSyncBank.formatAccountTypeLabel(
        makeAccount('a1', 'NDB Savings'),
      ),
      'Savings Account',
    );
    expect(
      SupportedSyncBank.formatAccountTypeLabel(
        makeAccount('a2', 'BOC', 'Saving •••• 1234'),
      ),
      'Savings Account',
    );
    expect(
      SupportedSyncBank.formatAccountTypeLabel(
        makeAccount('a3', 'Commercial Bank', 'Current •••• 9014'),
      ),
      'Current Account',
    );
    expect(
      SupportedSyncBank.formatAccountTypeLabel(
        makeAccount('a4', 'HNB Checking'),
      ),
      'Current Account',
    );
    expect(
      SupportedSyncBank.formatAccountTypeLabel(
        makeAccount('a5', 'Seylan', 'Cheque Account'),
      ),
      'Current Account',
    );
    expect(
      SupportedSyncBank.formatAccountTypeLabel(
        makeAccount('a6', 'Bank of Ceylon', 'Main Account'),
      ),
      'Bank Account',
    );
    expect(
      SupportedSyncBank.formatAccountTypeLabel(makeAccount('a7', 'Salary Hub')),
      'Bank Account',
    );
  });

  testWidgets(
    'SmsAccountMappingSheet preserves validation message, omits helper texts, and saves selected accountId',
    (WidgetTester tester) async {
      SmsAccountMappingFormResult? result;
      await tester.pumpWidget(
        _wrapWithApp(
          Scaffold(
            body: Builder(
              builder: (BuildContext context) => Center(
                child: FilledButton(
                  onPressed: () async {
                    result =
                        await showModalBottomSheet<SmsAccountMappingFormResult>(
                          context: context,
                          isScrollControlled: true,
                          builder: (BuildContext context) =>
                              const SmsAccountMappingSheet(
                                accounts: [
                                  Account(
                                    id: 'acc_hnb_checking',
                                    name: 'HNB',
                                    subtitle: 'Checking •••• 5522',
                                    color: Color(0xFF0077C8),
                                    balanceMinor: 50000,
                                    currency: Currency.lkr,
                                  ),
                                  Account(
                                    id: 'acc_ndb_saving',
                                    name: 'NDB Saving',
                                    color: Color(0xFF10B981),
                                    balanceMinor: 75000,
                                    currency: Currency.lkr,
                                  ),
                                ],
                              ),
                        );
                  },
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      // Default bank is BOC (no matching account -> Save disabled, no helper text).
      expect(
        find.text(
          'No matching bank account auto-selected. Pick an account above or create one first.',
        ),
        findsNothing,
      );
      expect(
        find.text(
          'Use distinct references when linking multiple Savings/Current accounts for the same bank.',
        ),
        findsNothing,
      );

      // Form validation on Target Account still produces its error message.
      final FormState formState = tester.state<FormState>(find.byType(Form));
      expect(formState.validate(), isFalse);
      await tester.pump();
      expect(find.text('Please select a target bank account.'), findsOneWidget);

      // Select Current Account in Target Account, then pick Checking account and verify saved accountId.
      await tester.tap(
        find.byType(DropdownButtonFormField<SyncTargetAccountType>),
      );
      await tester.pumpAndSettle();
      expect(find.text('Current Account'), findsWidgets);
      expect(find.text('Savings Account'), findsWidgets);

      await tester.tap(find.text('Current Account').last);
      await tester.pumpAndSettle();

      await tester.tap(find.byType(DropdownButtonFormField<String>).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('HNB · Checking •••• 5522 (LKR)').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(result, isNotNull);
      expect(result!.accountId, 'acc_hnb_checking');
    },
  );

  testWidgets(
    'Target Account shows Current Account when none exists, creates it via AddAccountSheet, and saves mapping',
    (WidgetTester tester) async {
      final _TestHarness harness = await _createHarness(
        initialMappings: const [],
        accounts: const [
          Account(
            id: 'acc_boc_savings',
            name: 'Bank of Ceylon',
            subtitle: 'Savings •••• 0906',
            color: Color(0xFFF59E0B),
            balanceMinor: 1000000,
            currency: Currency.lkr,
            isPrimary: true,
          ),
        ],
      );
      addTearDown(harness.dispose);

      await tester.pumpWidget(
        _wrapWithApp(
          SmsSyncSettingsView(
            coordinator: harness.coordinator,
            accountsViewModel: harness.accountsVm,
          ),
        ),
      );

      final Finder addBtn = find.widgetWithText(TextButton, 'Add');
      await tester.scrollUntilVisible(
        addBtn,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(addBtn);
      await tester.pumpAndSettle();
      await tester.tap(addBtn);
      await tester.pumpAndSettle();

      // Open Target Account dropdown: both Savings Account and Current Account are available.
      await tester.tap(
        find.byType(DropdownButtonFormField<SyncTargetAccountType>),
      );
      await tester.pumpAndSettle();
      expect(find.text('Savings Account'), findsWidgets);
      expect(find.text('Current Account'), findsWidgets);

      // Select Current Account when no Current Account exists yet.
      await tester.tap(find.text('Current Account').last);
      await tester.pumpAndSettle();

      expect(
        find.text(
          'No Current Account found. Create a Current Account before linking.',
        ),
        findsOneWidget,
      );
      expect(find.text('Create Current Account'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Save'))
            .onPressed,
        isNull,
      );
      expect(harness.accountsVm.accounts, hasLength(1));

      // Create a real Current Account via the reused AddAccountSheet flow.
      await tester.tap(find.text('Create Current Account'));
      await tester.pumpAndSettle();

      expect(find.text('Add Account'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Account name'),
        'Bank of Ceylon',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Balance'),
        '50000',
      );
      await tester.tap(find.text('Save Account'));
      await tester.pumpAndSettle();

      expect(harness.accountsVm.accounts, hasLength(2));
      final Account createdAccount = harness.accountsVm.accounts.firstWhere(
        (Account a) => a.id != 'acc_boc_savings',
      );
      expect(createdAccount.subtitle, 'Current');

      // Newly created BOC Current account is selectable and saves with its real ID.
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(harness.coordinator.mappings, hasLength(1));
      expect(harness.coordinator.mappings.single.bankFormat, 'bankOfCeylon');
      expect(harness.coordinator.mappings.single.accountId, createdAccount.id);
      expect(find.textContaining('Current Account'), findsOneWidget);
    },
  );

  testWidgets(
    'Target Account shows Savings Account when none exists and does not silently select an unrelated created account',
    (WidgetTester tester) async {
      final _TestHarness harness = await _createHarness(
        initialMappings: const [],
        accounts: const [
          Account(
            id: 'acc_comb_current',
            name: 'Commercial Bank',
            subtitle: 'Current •••• 9014',
            color: Color(0xFF0077C8),
            balanceMinor: 420000,
            currency: Currency.lkr,
          ),
        ],
      );
      addTearDown(harness.dispose);

      await tester.pumpWidget(
        _wrapWithApp(
          SmsSyncSettingsView(
            coordinator: harness.coordinator,
            accountsViewModel: harness.accountsVm,
          ),
        ),
      );

      final Finder addBtn = find.widgetWithText(TextButton, 'Add');
      await tester.scrollUntilVisible(
        addBtn,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(addBtn);
      await tester.pumpAndSettle();
      await tester.tap(addBtn);
      await tester.pumpAndSettle();

      await tester.tap(
        find.byType(DropdownButtonFormField<SyncTargetAccountType>),
      );
      await tester.pumpAndSettle();
      expect(find.text('Savings Account'), findsWidgets);
      expect(find.text('Current Account'), findsWidgets);

      await tester.tap(find.text('Savings Account').last);
      await tester.pumpAndSettle();

      expect(find.text('Create Savings Account'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Save'))
            .onPressed,
        isNull,
      );

      // Create an account whose name does not match BOC (default selected bank).
      await tester.tap(find.text('Create Savings Account'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Account name'),
        'Personal Reserve',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Balance'),
        '15000',
      );
      await tester.tap(find.text('Save Account'));
      await tester.pumpAndSettle();

      final Account createdSavings = harness.accountsVm.accounts.firstWhere(
        (Account a) => a.id != 'acc_comb_current',
      );
      // Unrelated account must not be silently selected for BOC.
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Save'))
            .onPressed,
        isNull,
      );

      await tester.tap(find.byType(DropdownButtonFormField<String>).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Personal Reserve · Savings (LKR)').last);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(harness.coordinator.mappings, hasLength(1));
      expect(harness.coordinator.mappings.single.accountId, createdSavings.id);
    },
  );

  testWidgets(
    'multiple matching accounts of the same account type still require explicit selection',
    (WidgetTester tester) async {
      final _TestHarness harness = await _createHarness(
        initialMappings: const [],
        accounts: const [
          Account(
            id: 'acc_comb_cur_1',
            name: 'Commercial Bank',
            subtitle: 'Current •••• 9014',
            color: Color(0xFF0077C8),
            balanceMinor: 420000,
            currency: Currency.lkr,
          ),
          Account(
            id: 'acc_comb_cur_2',
            name: 'Commercial Bank',
            subtitle: 'Current •••• 5511',
            color: Color(0xFF0077C8),
            balanceMinor: 180000,
            currency: Currency.lkr,
          ),
        ],
      );
      addTearDown(harness.dispose);

      await tester.pumpWidget(
        _wrapWithApp(
          SmsSyncSettingsView(
            coordinator: harness.coordinator,
            accountsViewModel: harness.accountsVm,
          ),
        ),
      );

      final Finder addBtn = find.widgetWithText(TextButton, 'Add');
      await tester.scrollUntilVisible(
        addBtn,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(addBtn);
      await tester.pumpAndSettle();
      await tester.tap(addBtn);
      await tester.pumpAndSettle();

      await tester.tap(find.byType(DropdownButtonFormField<String>).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Commercial Bank of Ceylon (COMB)').last);
      await tester.pumpAndSettle();

      await tester.tap(
        find.byType(DropdownButtonFormField<SyncTargetAccountType>),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Current Account').last);
      await tester.pumpAndSettle();

      // Both Current accounts match COMB -> Save must stay disabled until user selects one.
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Save'))
            .onPressed,
        isNull,
      );

      await tester.tap(find.byType(DropdownButtonFormField<String>).last);
      await tester.pumpAndSettle();
      await tester.tap(
        find.text('Commercial Bank · Current •••• 5511 (LKR)').last,
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(harness.coordinator.mappings, hasLength(1));
      expect(harness.coordinator.mappings.single.accountId, 'acc_comb_cur_2');
    },
  );

  testWidgets(
    'SmsSyncSettingsView requests app notification permission when enabling sync or switching to Review First while disabled',
    (WidgetTester tester) async {
      final DateTime now = DateTime(2026, 12, 6, 16, 0);
      final _TestHarness harness = await _createHarness(
        initialSettings: SmsSyncSettings(
          isEnabled: false,
          syncMode: SmsSyncMode.review,
          bocEnabled: true,
          showPostRecordAlerts: true,
          rawSmsRetentionDays: 30,
          updatedAt: now,
        ),
      );
      addTearDown(harness.dispose);
      harness.notificationSource.setAppNotificationsEnabled(false);
      await harness.coordinator.refresh();

      await tester.pumpWidget(
        _wrapWithApp(
          SmsSyncSettingsView(
            coordinator: harness.coordinator,
            accountsViewModel: harness.accountsVm,
          ),
        ),
      );

      expect(
        harness.notificationSource.requestAppNotificationsPermissionCallCount,
        0,
      );

      await tester.tap(find.text('Enable Bank SMS Sync'));
      await tester.pumpAndSettle();
      expect(
        harness.notificationSource.requestAppNotificationsPermissionCallCount,
        1,
      );
      expect(harness.coordinator.areAppNotificationsEnabled, isTrue);

      // If notifications become disabled again, switching to Review First prompts too.
      harness.notificationSource.setAppNotificationsEnabled(false);
      await harness.coordinator.refresh();

      await tester.tap(find.text('Auto-Sync'));
      await tester.pumpAndSettle();
      expect(
        harness.notificationSource.requestAppNotificationsPermissionCallCount,
        1,
      );

      await tester.tap(find.text('Review First'));
      await tester.pumpAndSettle();
      expect(
        harness.notificationSource.requestAppNotificationsPermissionCallCount,
        2,
      );
      expect(harness.coordinator.areAppNotificationsEnabled, isTrue);
    },
  );

  testWidgets(
    'PendingSmsEditSheet excludes Cash on Hand, never silently substitutes unavailable matched account, and shows empty state when only Cash on Hand exists',
    (WidgetTester tester) async {
      final DateTime now = DateTime(2026, 12, 10, 10, 0);
      const Account cashWallet = Account(
        id: 'acc_cash',
        name: 'Cash on Hand',
        subtitle: 'Physical Wallet (Daily)',
        color: Color(0xFFB45309),
        balanceMinor: 100000,
        currency: Currency.lkr,
        type: AccountType.cash,
      );
      const Account bocBank = Account(
        id: 'acc_boc_bank',
        name: 'Bank of Ceylon',
        subtitle: 'Savings •••• 0906',
        color: Color(0xFFF59E0B),
        balanceMinor: 500000,
        currency: Currency.lkr,
        type: AccountType.bank,
      );
      const Account usdBank = Account(
        id: 'acc_usd_bank',
        name: 'USD Foreign Account',
        subtitle: 'Savings •••• 7788',
        color: Color(0xFF2563EB),
        balanceMinor: 25000,
        currency: Currency.usd,
        type: AccountType.bank,
      );

      // 1. Only Cash on Hand exists -> shows No Eligible Bank Accounts & disables confirm.
      await tester.pumpWidget(
        _wrapWithApp(
          Scaffold(
            body: PendingSmsEditSheet(
              pending: _pendingItem(time: now, matchedAccountId: null),
              accounts: const [cashWallet],
            ),
          ),
        ),
      );
      expect(find.text('No Eligible Bank Accounts'), findsOneWidget);
      expect(find.text('Cash on Hand (LKR)'), findsNothing);
      final FilledButton disabledConfirmOnlyCash = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Confirm Transaction'),
      );
      expect(disabledConfirmOnlyCash.onPressed, isNull);

      // 2. Bank accounts exist alongside Cash on Hand, and matchedAccountId points
      // to an unavailable/cash account -> Cash on Hand excluded, no silent
      // substitution of bocBank/usdBank, confirm disabled until chosen.
      await tester.pumpWidget(
        _wrapWithApp(
          Scaffold(
            body: PendingSmsEditSheet(
              pending: _pendingItem(time: now, matchedAccountId: 'acc_cash'),
              accounts: const [cashWallet, bocBank, usdBank],
            ),
          ),
        ),
      );
      expect(
        find.text('Select a LKR bank account to confirm.'),
        findsOneWidget,
      );
      final FilledButton disabledMissingSelection = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Confirm Transaction'),
      );
      expect(disabledMissingSelection.onPressed, isNull);

      // Open account dropdown: Bank of Ceylon and USD appear; Cash on Hand does NOT.
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      expect(find.text('Cash on Hand (LKR)'), findsNothing);
      expect(find.text('Bank of Ceylon (LKR)'), findsWidgets);
      expect(find.text('USD Foreign Account (USD)'), findsWidgets);

      // Selecting USD currency account blocks confirm due to currency mismatch.
      await tester.tap(find.text('USD Foreign Account (USD)').last);
      await tester.pumpAndSettle();
      expect(
        find.text('Currency Mismatch — Confirmation Blocked'),
        findsOneWidget,
      );
      final FilledButton mismatchButton = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Confirm Transaction'),
      );
      expect(mismatchButton.onPressed, isNull);

      // Selecting LKR Bank of Ceylon enables Confirm Transaction cleanly.
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bank of Ceylon (LKR)').last);
      await tester.pumpAndSettle();
      final FilledButton enabledButton = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Confirm Transaction'),
      );
      expect(enabledButton.onPressed, isNotNull);
    },
  );
}
