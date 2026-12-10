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
import 'package:finance_app/sms_parser/domain/services/sms_notification_source.dart';
import 'package:finance_app/ui/core/theme/app_theme.dart';
import 'package:finance_app/ui/features/accounts/view_models/accounts_view_model.dart';
import 'package:finance_app/ui/features/dashboard/view_models/dashboard_view_model.dart';
import 'package:finance_app/ui/features/dashboard/views/dashboard_view.dart';
import 'package:finance_app/ui/features/profile/view_models/profile_view_model.dart';
import 'package:finance_app/ui/features/sms_sync/view_models/sms_sync_coordinator.dart';
import 'package:finance_app/ui/features/sms_sync/views/pending_sms_review_view.dart';
import 'package:finance_app/ui/features/sms_sync/views/sms_sync_settings_view.dart';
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

      // Zero-state pending banner shows neutral status with no loud Review CTA.
      expect(find.text('0 Pending SMS Transactions'), findsOneWidget);
      expect(find.text('All caught up'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Review'), findsNothing);

      // Toggle mode to Auto-Sync.
      await tester.ensureVisible(find.text('Auto-Sync'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Auto-Sync'));
      await tester.pumpAndSettle();
      expect(
        (await harness.settingsRepo.getSettings()).syncMode,
        SmsSyncMode.autoSync,
      );

      // Toggle BOC off inside unified MONITORED BANKS.
      await tester.scrollUntilVisible(
        find.text('MONITORED BANKS'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('MONITORED BANKS'), findsOneWidget);
      await tester.ensureVisible(find.text('Bank of Ceylon (BOC)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bank of Ceylon (BOC)'));
      await tester.pumpAndSettle();
      expect((await harness.settingsRepo.getSettings()).bocEnabled, isFalse);

      // Expand collapsible Advanced Settings and change retention to 7 days.
      await tester.scrollUntilVisible(
        find.text('Advanced Settings'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Advanced Settings'));
      await tester.pumpAndSettle();

      final Finder sevenDaysFinder = find.text('7 days');
      await tester.ensureVisible(sevenDaysFinder);
      await tester.pumpAndSettle();
      await tester.tap(sevenDaysFinder);
      await tester.pumpAndSettle();
      expect((await harness.settingsRepo.getSettings()).rawSmsRetentionDays, 7);

      // Add a bank account link via the "Add" button in MONITORED BANKS.
      await tester.scrollUntilVisible(
        find.widgetWithText(TextButton, 'Add'),
        -200,
        scrollable: find.byType(Scrollable).first,
      );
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

      // Explicitly pick an account manually for custom mapping support.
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
      expect(
        harness.coordinator.mappings.single.accountReferenceNormalized,
        'ACCT4102',
      );
      expect(find.text('Commercial Bank of Ceylon (COMB)'), findsOneWidget);
      expect(find.textContaining('Ref: ACCT4102'), findsOneWidget);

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
      expect(find.text('Commercial Bank of Ceylon (COMB)'), findsNothing);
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
            bankFormat: 'lankaCrestBank',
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
        find.text('MONITORED BANKS'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      expect(find.text('Bank of Ceylon (BOC)'), findsWidgets);
      expect(find.text('Lanka Crest Bank'), findsOneWidget);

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
      // Must NOT auto-select an unrelated account or Cash on Hand.
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Save'))
            .onPressed,
        isNull,
      );

      // Open Target Account dropdown and verify Cash on Hand & Petty Cash are excluded,
      // while misclassified AccountType.cash bank accounts, subtitles, and custom names appear.
      await tester.tap(find.byType(DropdownButtonFormField<String>).last);
      await tester.pumpAndSettle();

      expect(find.textContaining('Cash on Hand'), findsNothing);
      expect(find.textContaining('Petty Cash'), findsNothing);
      expect(find.text('NDB · Savings •••• 7711 (LKR)'), findsWidgets);
      expect(
        find.text('Commercial Bank · Savings •••• 4821 (LKR)'),
        findsWidgets,
      );
      expect(
        find.text('Commercial Bank · Current •••• 9014 (LKR)'),
        findsWidgets,
      );
      expect(find.text('Salary Hub (LKR)'), findsWidgets);

      // Close dropdown overlay cleanly by tapping outside/first item or picking custom account,
      // then switch Bank to Sampath Bank (unique match -> auto-selected).
      await tester.tap(find.text('Salary Hub (LKR)').last);
      await tester.pumpAndSettle();

      await tester.tap(find.byType(DropdownButtonFormField<String>).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sampath Bank (SAMP)').last);
      await tester.pumpAndSettle();

      expect(
        find.text('Sampath Bank · Vishwa Everyday •••• 1122 (LKR)'),
        findsOneWidget,
      );
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Save'))
            .onPressed,
        isNotNull,
      );

      // Switch Bank to Commercial Bank of Ceylon (COMB) -> 2 accounts match (Savings & Current).
      // Neither should be auto-selected; user must pick Savings vs Current explicitly.
      await tester.tap(find.byType(DropdownButtonFormField<String>).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Commercial Bank of Ceylon (COMB)').last);
      await tester.pumpAndSettle();

      expect(
        find.text(
          '2 matching accounts found. Select the Savings or Current account to link.',
        ),
        findsOneWidget,
      );
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Save'))
            .onPressed,
        isNull,
      );

      await tester.tap(find.byType(DropdownButtonFormField<String>).last);
      await tester.pumpAndSettle();
      await tester.tap(
        find.text('Commercial Bank · Current •••• 9014 (LKR)').last,
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField).last, '****9014');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(harness.coordinator.mappings, hasLength(1));
      expect(
        harness.coordinator.mappings.single.bankFormat,
        'commercialBankOfCeylon',
      );
      expect(harness.coordinator.mappings.single.accountId, 'acc_com_current');
      expect(
        find.textContaining('Commercial Bank · Current •••• 9014 (LKR)'),
        findsOneWidget,
      );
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
      await tester.tap(find.text('Profile'));
      await tester.pumpAndSettle();
      expect(find.text('Bank SMS Auto-Sync'), findsOneWidget);

      await tester.tap(find.text('Bank SMS Auto-Sync'));
      await tester.pumpAndSettle();
      expect(find.text('Enable Bank SMS Sync'), findsOneWidget);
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
}
