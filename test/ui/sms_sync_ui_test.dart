import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:finance_app/data/repositories/account_repository.dart';
import 'package:finance_app/data/repositories/pending_sms_repository.dart';
import 'package:finance_app/data/repositories/sms_account_mapping_repository.dart';
import 'package:finance_app/data/repositories/sms_sync_settings_repository.dart';
import 'package:finance_app/data/repositories/transaction_repository.dart';
import 'package:finance_app/domain/models/account.dart';
import 'package:finance_app/domain/models/currency.dart';
import 'package:finance_app/domain/models/pending_sms_transaction.dart';
import 'package:finance_app/domain/models/sms_account_mapping.dart';
import 'package:finance_app/domain/models/sms_parsing_provenance.dart';
import 'package:finance_app/domain/models/sms_sync_settings.dart';
import 'package:finance_app/sms_parser/domain/models/incoming_sms_notification.dart';
import 'package:finance_app/sms_parser/domain/models/sms_bank_format.dart';
import 'package:finance_app/sms_parser/domain/services/bank_format_detector.dart';
import 'package:finance_app/sms_parser/domain/services/sms_notification_source.dart';
import 'package:finance_app/sms_parser/domain/services/sms_sync_processor.dart';
import 'package:finance_app/sms_parser/domain/services/sms_transaction_parser.dart';
import 'package:finance_app/sms_parser/domain/services/trusted_bank_sender_registry.dart';
import 'package:finance_app/ui/core/theme/app_theme.dart';
import 'package:finance_app/ui/core/widgets/sheet_drag_handle.dart';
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
import 'package:finance_app/ui/features/sms_sync/views/widgets/sms_parsing_provenance_badge.dart';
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

      // Edit transaction amount and description (category & raw SMS are removed).
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();

      expect(find.text('Review Pending SMS'), findsOneWidget);
      expect(find.textContaining('Original SMS Message'), findsNothing);
      expect(find.byType(ChoiceChip), findsNothing);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Description'),
        'Keells Weekly Groceries',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Amount'),
        '2500.50',
      );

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
        harness.transactionsVm.transactions.single.bankName,
        'Bank of Ceylon (BOC)',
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
        find.text('No Matching Bank of Ceylon (BOC) Account'),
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

      // Sync symbol & progress animation are not shown on Settings screen.
      expect(find.byIcon(Icons.sync_rounded), findsNothing);
      expect(find.byType(LinearProgressIndicator), findsNothing);

      // Zero-state pending banner shows neutral status with subtle chevron & no Review button.
      expect(find.text('0 Pending SMS Transactions'), findsOneWidget);
      expect(find.text('All caught up'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Review'), findsNothing);
      expect(
        find.descendant(
          of: find.ancestor(
            of: find.text('0 Pending SMS Transactions'),
            matching: find.byType(InkWell),
          ),
          matching: find.byIcon(Icons.chevron_right_rounded),
        ),
        findsOneWidget,
      );

      // Simplified UI removes technical sections & duplicate permission rows.
      expect(find.text('Advanced Settings'), findsNothing);
      expect(find.text('Minimum Auto-Sync Confidence'), findsNothing);
      expect(find.text('Raw SMS Retention'), findsNothing);
      expect(find.text('LEARNED SMS TEMPLATES'), findsNothing);
      expect(find.text('Manage Learned Templates'), findsNothing);
      expect(find.text('CLOUD AI BACKEND'), findsNothing);
      expect(find.text('Check Health'), findsNothing);
      expect(find.text('Confirmation Notifications'), findsNothing);
      expect(find.widgetWithText(TextButton, 'Open'), findsNothing);
      expect(find.widgetWithText(TextButton, 'Allow'), findsNothing);

      // Deferred SMS & Recovery and technical/helper descriptions are absent.
      expect(find.text('DEFERRED SMS & RECOVERY'), findsNothing);
      expect(find.text('Deferred SMS Recovery'), findsNothing);
      expect(find.text('Monitoring incoming bank SMS alerts'), findsNothing);
      expect(
        find.text('Turn on to configure sync mode & monitored banks'),
        findsNothing,
      );
      expect(find.text('Approve before recording'), findsNothing);
      expect(find.text('Auto-record trusted matches'), findsNothing);
      expect(
        find.text('Notify when Auto-Sync records a transaction.'),
        findsNothing,
      );

      // Device Permissions shows Notification Listener Access with real status
      // and refreshes on app resume.
      await tester.scrollUntilVisible(
        find.text('Notification Listener Access'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('Notification Listener Access'), findsOneWidget);
      expect(
        find.descendant(
          of: find.widgetWithText(ListTile, 'Notification Listener Access'),
          matching: find.byIcon(Icons.chevron_right_rounded),
        ),
        findsOneWidget,
      );
      expect(find.text('Enabled'), findsOneWidget);
      harness.notificationSource.setAccessEnabled(false);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('Disabled'), findsOneWidget);
      harness.notificationSource.setAccessEnabled(true);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('Enabled'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Auto-Sync'),
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      // Toggle mode to Auto-Sync.
      await tester.ensureVisible(find.text('Auto-Sync'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Auto-Sync'));
      await tester.pumpAndSettle();
      expect(
        (await harness.settingsRepo.getSettings()).syncMode,
        SmsSyncMode.autoSync,
      );

      // MONITORED BANKS starts empty with no automatic Bank of Ceylon row.
      await tester.scrollUntilVisible(
        find.text('MONITORED BANKS'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('MONITORED BANKS'), findsOneWidget);
      expect(find.text('Bank of Ceylon (BOC)'), findsNothing);
      expect(find.text('No banks added'), findsOneWidget);

      // Tapping the empty Monitored Banks card opens Add Bank Account sheet.
      await tester.ensureVisible(find.text('No banks added'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('No banks added'));
      await tester.pumpAndSettle();
      expect(find.text('Add Bank Account'), findsOneWidget);
      Navigator.of(tester.element(find.text('Add Bank Account'))).pop();
      await tester.pumpAndSettle();

      // Retention remains fixed at 7 days even if initialized with legacy 30.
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

      // Account dropdown & Create Savings/Current buttons are absent.
      expect(find.text('Bank Name'), findsOneWidget);
      expect(find.text('Target Account Type'), findsOneWidget);
      expect(find.text('Account'), findsNothing);
      expect(find.text('Create Savings Account'), findsNothing);
      expect(find.text('Create Current Account'), findsNothing);

      // Select Commercial Bank of Ceylon (COMB) -> Save still disabled until
      // Target Account Type is selected.
      await tester.tap(find.text('Commercial Bank of Ceylon (COMB)').last);
      await tester.pumpAndSettle();

      final FilledButton disabledSave = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Save'),
      );
      expect(disabledSave.onPressed, isNull);

      expect(find.text('Account / Card Reference (optional)'), findsOneWidget);
      expect(find.text('e.g. XXXXXXXXXX906 or ****4102'), findsOneWidget);

      // Pick ONLY Target Account Type ('Savings') — no financial account needed.
      expect(find.text('Savings'), findsOneWidget);
      expect(find.text('Current'), findsOneWidget);
      await tester.tap(find.text('Savings'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField).last, 'acct 4102');
      // Per-bank Auto-Sync toggle must NOT appear in Add Bank Account sheet.
      expect(find.text('Allow Auto-Sync'), findsNothing);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(harness.coordinator.mappings, hasLength(1));
      expect(
        harness.coordinator.mappings.single.bankFormat,
        'commercialBankOfCeylon',
      );
      expect(harness.coordinator.mappings.single.accountId, isNull);
      expect(harness.coordinator.mappings.single.targetAccountType, 'savings');
      expect(
        harness.coordinator.mappings.single.accountReferenceNormalized,
        'ACCT4102',
      );
      expect(harness.coordinator.mappings.single.allowAutoSync, isTrue);
      expect(find.text('Commercial Bank of Ceylon (COMB)'), findsOneWidget);
      expect(find.text('Ref: ACCT4102 · Savings Account'), findsNothing);

      // Only the 2 global SwitchListTiles (Enable Bank SMS Sync + Transaction Added Alerts)
      // exist — no per-bank Switch next to the monitored bank row.
      expect(find.byType(Switch), findsNWidgets(2));
      expect(
        find.descendant(
          of: find.ancestor(
            of: find.text('Commercial Bank of Ceylon (COMB)'),
            matching: find.byType(Row),
          ),
          matching: find.byType(Switch),
        ),
        findsNothing,
      );

      // Tap existing row to edit target account type (no per-bank Auto-Sync toggle).
      await tester.ensureVisible(find.text('Commercial Bank of Ceylon (COMB)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Commercial Bank of Ceylon (COMB)'));
      await tester.pumpAndSettle();
      expect(find.text('Edit Bank Account'), findsOneWidget);
      expect(find.text('Allow Auto-Sync'), findsNothing);
      await tester.tap(find.text('Current'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(harness.coordinator.mappings.single.targetAccountType, 'current');
      expect(harness.coordinator.mappings.single.allowAutoSync, isTrue);

      // Delete button preserves >= 48dp minimum tap target and removes mapping.
      await tester.ensureVisible(find.byIcon(Icons.delete_outline_rounded));
      await tester.pumpAndSettle();
      final Size deleteButtonSize = tester.getSize(
        find.ancestor(
          of: find.byIcon(Icons.delete_outline_rounded),
          matching: find.byType(IconButton),
        ),
      );
      expect(deleteButtonSize.width, greaterThanOrEqualTo(48));
      expect(deleteButtonSize.height, greaterThanOrEqualTo(48));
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
        find.text('MONITORED BANKS'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      expect(find.text('Bank of Ceylon (BOC)'), findsWidgets);
      expect(find.text('legacyCustomBank'), findsOneWidget);

      // Editing BOC preserves its internal bankOfCeylon ID.
      await tester.ensureVisible(find.text('Bank of Ceylon (BOC)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bank of Ceylon (BOC)'));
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
      expect(bocMapping.accountId, 'acc_boc');
    },
  );

  testWidgets(
    'Monitored Banks saves Savings and Current rules independently without creating or modifying financial accounts',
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

      // Sheet has no financial account picker or Create Saving/Current button.
      expect(find.text('Bank Name'), findsOneWidget);
      expect(find.text('Target Account Type'), findsOneWidget);
      expect(find.text('Account'), findsNothing);
      expect(find.text('Create Savings Account'), findsNothing);
      expect(find.text('Create Current Account'), findsNothing);

      // Save Bank of Ceylon (BOC) + Current using ONLY those two selections.
      await tester.tap(find.text('Current'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(harness.coordinator.mappings, hasLength(1));
      expect(harness.coordinator.mappings.first.bankFormat, 'bankOfCeylon');
      expect(harness.coordinator.mappings.first.targetAccountType, 'current');
      expect(harness.coordinator.mappings.first.accountId, isNull);
      expect(harness.accountsVm.accounts, hasLength(1));
      expect(harness.accountsVm.accounts.single.id, 'acc_cash');
      expect(find.text('Bank of Ceylon (BOC)'), findsOneWidget);
      expect(find.text('Bank-wide default · Current Account'), findsNothing);

      // Add Sampath Bank (SAMP) + Savings without touching accountsVm.
      await tester.ensureVisible(addBtn);
      await tester.pumpAndSettle();
      await tester.tap(addBtn);
      await tester.pumpAndSettle();

      await tester.tap(find.byType(DropdownButtonFormField<String>).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sampath Bank (SAMP)').last);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Savings'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(harness.coordinator.mappings, hasLength(2));
      expect(harness.coordinator.mappings.last.bankFormat, 'sampathBank');
      expect(harness.coordinator.mappings.last.targetAccountType, 'savings');
      expect(harness.coordinator.mappings.last.accountId, isNull);
      expect(harness.accountsVm.accounts, hasLength(1));
      expect(find.text('Sampath Bank (SAMP)'), findsOneWidget);
      expect(find.text('Bank-wide default · Savings Account'), findsNothing);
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
    'SmsAccountMappingSheet removes Account dropdown and Create button, validates Target Account Type, and saves Savings and Current',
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
                              const SmsAccountMappingSheet(),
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

      // Drag handle, selector tiles, and squircle CTA button use NewUI styling.
      expect(find.byType(SheetDragHandle), findsOneWidget);
      expect(find.text('Bank Name'), findsOneWidget);
      expect(find.text('Target Account Type'), findsOneWidget);
      expect(find.text('Savings'), findsOneWidget);
      expect(find.text('Current'), findsOneWidget);
      expect(find.text('Account'), findsNothing);
      expect(find.text('Create Savings Account'), findsNothing);
      expect(find.text('Create Current Account'), findsNothing);

      final Finder saveButtonFinder = find.widgetWithText(FilledButton, 'Save');
      final Size saveSize = tester.getSize(saveButtonFinder);
      expect(saveSize.height, greaterThanOrEqualTo(AppSizes.tapTarget));
      final OutlinedBorder? saveShape = tester
          .widget<FilledButton>(saveButtonFinder)
          .style
          ?.shape
          ?.resolve(<WidgetState>{});
      expect(saveShape, equals(AppShapes.squircle(14)));

      // Equal-width Savings / Current tiles.
      final Size savingsSize = tester.getSize(
        find
            .ancestor(of: find.text('Savings'), matching: find.byType(Material))
            .first,
      );
      final Size currentSize = tester.getSize(
        find
            .ancestor(of: find.text('Current'), matching: find.byType(Material))
            .first,
      );
      expect(savingsSize.width, closeTo(currentSize.width, 0.1));

      // Save disabled until Target Account Type is chosen; form validation requires only type.
      expect(tester.widget<FilledButton>(saveButtonFinder).onPressed, isNull);
      final FormState formState = tester.state<FormState>(find.byType(Form));
      expect(formState.validate(), isFalse);
      await tester.pump();
      expect(find.text('Please select a target account type.'), findsOneWidget);

      // 1. Save Current using only Bank Name (default BOC) + Target Account Type (Current).
      await tester.tap(find.text('Current'));
      await tester.pumpAndSettle();

      final Material activeCurrentMaterial = tester.widget<Material>(
        find
            .ancestor(of: find.text('Current'), matching: find.byType(Material))
            .first,
      );
      expect(activeCurrentMaterial.color, AppColors.lime);

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(result, isNotNull);
      expect(result!.bankFormat, 'bankOfCeylon');
      expect(result!.targetAccountType, SyncTargetAccountType.current);
      expect(result!.accountId, isNull);

      // 2. Reopen and save Savings for another bank using only Bank Name + Savings.
      result = null;
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(DropdownButtonFormField<String>).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Commercial Bank of Ceylon (COMB)').last);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Savings'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(result, isNotNull);
      expect(result!.bankFormat, 'commercialBankOfCeylon');
      expect(result!.targetAccountType, SyncTargetAccountType.savings);
      expect(result!.accountId, isNull);
    },
  );

  testWidgets(
    'SmsParsingProvenanceBadge uses StadiumBorder pills and NewUI semantic colors',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        _wrapWithApp(
          const Scaffold(
            body: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SmsParsingProvenanceBadge(
                  parsingSource: SmsParsingSource.deterministic,
                ),
                SmsParsingProvenanceBadge(
                  parsingSource: SmsParsingSource.learnedTemplate,
                  templateId: 'tpl_boc_1',
                  templateVersion: 3,
                ),
                SmsParsingProvenanceBadge(
                  parsingSource: SmsParsingSource.cloudLlm,
                  isPendingReview: true,
                ),
              ],
            ),
          ),
        ),
      );

      final Iterable<DecoratedBox> pills = tester.widgetList<DecoratedBox>(
        find.descendant(
          of: find.byType(SmsParsingProvenanceBadge),
          matching: find.byType(DecoratedBox),
        ),
      );
      expect(pills, hasLength(3));
      for (final DecoratedBox box in pills) {
        final ShapeDecoration decoration = box.decoration as ShapeDecoration;
        expect(decoration.shape, isA<StadiumBorder>());
      }

      final Icon deterministicIcon = tester.widget<Icon>(
        find.byIcon(Icons.verified_outlined),
      );
      final Icon learnedIcon = tester.widget<Icon>(
        find.byIcon(Icons.auto_fix_high_outlined),
      );
      final Icon cloudIcon = tester.widget<Icon>(
        find.byIcon(Icons.auto_awesome_outlined),
      );
      expect(deterministicIcon.color, AppColors.lime);
      expect(learnedIcon.color, AppColors.skyBlue);
      expect(cloudIcon.color, const Color(0xFFFBBF24));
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

      // 1. Only Cash on Hand exists -> shows No Matching Bank Account & disables confirm.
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
      expect(
        find.text('No Matching Bank of Ceylon (BOC) Account'),
        findsOneWidget,
      );
      expect(find.text('Cash on Hand (LKR)'), findsNothing);
      final FilledButton disabledConfirmOnlyCash = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Confirm Transaction'),
      );
      expect(disabledConfirmOnlyCash.onPressed, isNull);

      // 2. Bank accounts exist alongside Cash on Hand, and matchedAccountId points
      // to an unavailable/cash account -> Cash on Hand and unrelated USD account
      // are excluded, no silent substitution, confirm disabled until BOC chosen.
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
      final FilledButton disabledMissingSelection = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Confirm Transaction'),
      );
      expect(disabledMissingSelection.onPressed, isNull);

      // Account dropdown is removed; Cash on Hand and USD Foreign Account are never shown.
      expect(find.byType(DropdownButtonFormField<String>), findsNothing);
      expect(find.text('Cash on Hand (LKR)'), findsNothing);
      expect(find.text('USD Foreign Account (USD)'), findsNothing);

      // When matched to the eligible LKR Bank of Ceylon account, it displays read-only
      // and Confirm Transaction is enabled.
      await tester.pumpWidget(
        _wrapWithApp(
          Scaffold(
            body: PendingSmsEditSheet(
              pending: _pendingItem(
                time: now,
                matchedAccountId: 'acc_boc_bank',
              ),
              accounts: const [cashWallet, bocBank, usdBank],
            ),
          ),
        ),
      );
      expect(find.byType(DropdownButtonFormField<String>), findsNothing);
      expect(find.text('Bank of Ceylon (LKR)'), findsOneWidget);
      final FilledButton enabledButton = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Confirm Transaction'),
      );
      expect(enabledButton.onPressed, isNotNull);
    },
  );

  testWidgets(
    'PendingSmsReviewView and SmsSyncSettingsView show restrained held-notification indicator with Retry/Dismiss without exposing SMS body or financial PII',
    (WidgetTester tester) async {
      final DateTime now = DateTime(2026, 12, 6, 16, 0);
      final InMemoryAccountRepository accountRepo = InMemoryAccountRepository(
        initialAccounts: const [
          Account(
            id: 'acc_boc',
            name: 'Bank of Ceylon',
            subtitle: 'Savings •••• 0906',
            color: Color(0xFFF59E0B),
            balanceMinor: 1000000,
            currency: Currency.lkr,
            isPrimary: true,
          ),
        ],
      );
      final InMemoryPendingSmsRepository pendingRepo =
          InMemoryPendingSmsRepository();
      final InMemoryTransactionRepository txRepo =
          InMemoryTransactionRepository(
            accountRepository: accountRepo,
            pendingSmsRepository: pendingRepo,
          );
      final InMemorySmsSyncSettingsRepository settingsRepo =
          InMemorySmsSyncSettingsRepository(
            initialSettings: SmsSyncSettings(
              isEnabled: true,
              syncMode: SmsSyncMode.review,
              bocEnabled: true,
              updatedAt: now,
            ),
          );
      final InMemorySmsAccountMappingRepository mappingRepo =
          InMemorySmsAccountMappingRepository();
      final FakeSmsNotificationSource notificationSource =
          FakeSmsNotificationSource(clock: () => now)
            ..setAccessEnabled(true)
            ..setAppNotificationsEnabled(true);
      final AccountsViewModel accountsVm = AccountsViewModel(
        accountRepository: accountRepo,
      );
      await accountsVm.loadAccounts();

      // Explicit unverified registry holds unverified BOCSMS in 'rejected'.
      final SmsSyncCoordinator coordinator = SmsSyncCoordinator(
        notificationSource: notificationSource,
        settingsRepository: settingsRepo,
        mappingRepository: mappingRepo,
        pendingSmsRepository: pendingRepo,
        transactionRepository: txRepo,
        accountRepository: accountRepo,
        processor: SmsSyncProcessor(
          notificationSource: notificationSource,
          settingsRepository: settingsRepo,
          mappingRepository: mappingRepo,
          pendingSmsRepository: pendingRepo,
          transactionRepository: txRepo,
          accountRepository: accountRepo,
          parser: const SmsTransactionParser(
            isReleaseBuild: true,
            formatDetector: BankFormatDetector(
              senderRegistry: TrustedBankSenderRegistry.fromEntries(
                entries: <TrustedSenderAliasEntry>[
                  TrustedSenderAliasEntry(
                    bankFormat: SmsBankFormat.bankOfCeylon,
                    alias: 'BOCSMS',
                    verificationStatus:
                        SenderAliasVerificationStatus.legacyUnverified,
                  ),
                ],
              ),
            ),
          ),
          clock: () => now,
        ),
        clock: () => now,
      );
      addTearDown(() async {
        coordinator.dispose();
        accountsVm.dispose();
        await notificationSource.dispose();
      });

      notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_ui_boc_held',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOCSMS',
          body:
              'SECRET_SMS_BODY Online Transfer Credit Rs 88,888.00 '
              'To A/C No 9988776655. Balance available Rs 123,456.78',
          receivedAt: now,
          exactFingerprint: 'fp_ui_boc_held',
        ),
        emitLiveEvent: false,
      );

      await coordinator.initialize();
      expect(coordinator.queueDiagnostics.rejectedIncomingCount, 1);

      // 1. Settings view surfaces count calmly without raw body or financial PII.
      await tester.pumpWidget(
        _wrapWithApp(
          SmsSyncSettingsView(
            coordinator: coordinator,
            accountsViewModel: accountsVm,
          ),
        ),
      );
      expect(
        find.text('1 held notification awaiting verification or review'),
        findsOneWidget,
      );
      expect(find.textContaining('SECRET_SMS_BODY'), findsNothing);
      expect(find.textContaining('88,888'), findsNothing);
      expect(find.textContaining('9988776655'), findsNothing);

      // 2. Review view shows held notification card with Retry & Dismiss and no PII.
      await tester.pumpWidget(
        _wrapWithApp(
          PendingSmsReviewView(
            coordinator: coordinator,
            accountsViewModel: accountsVm,
          ),
        ),
      );
      expect(find.text('1 Held Notification'), findsOneWidget);
      expect(find.text('BOCSMS'), findsOneWidget);
      expect(
        find.textContaining('Sender requires verification'),
        findsOneWidget,
      );
      expect(find.textContaining('SECRET_SMS_BODY'), findsNothing);
      expect(find.textContaining('88,888'), findsNothing);
      expect(find.textContaining('9988776655'), findsNothing);

      // Explicit Retry rechecks and keeps it held while still unverified.
      await tester.tap(find.widgetWithText(FilledButton, 'Retry'));
      await tester.pumpAndSettle();
      expect(coordinator.queueDiagnostics.rejectedIncomingCount, 1);
      expect(find.text('1 Held Notification'), findsOneWidget);

      // Explicit Dismiss removes it cleanly.
      await tester.tap(find.widgetWithText(TextButton, 'Dismiss'));
      await tester.pumpAndSettle();
      expect(coordinator.queueDiagnostics.rejectedIncomingCount, 0);
      expect(find.text('1 Held Notification'), findsNothing);
    },
  );
}
