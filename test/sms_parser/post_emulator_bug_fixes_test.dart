import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:finance_app/data/repositories/account_repository.dart';
import 'package:finance_app/data/repositories/learned_sms_template_repository.dart';
import 'package:finance_app/data/repositories/pending_sms_repository.dart';
import 'package:finance_app/data/repositories/sms_account_mapping_repository.dart';
import 'package:finance_app/data/repositories/sms_sync_settings_repository.dart';
import 'package:finance_app/data/repositories/transaction_repository.dart';
import 'package:finance_app/domain/models/account.dart';
import 'package:finance_app/domain/models/currency.dart';
import 'package:finance_app/domain/models/dashboard_transaction.dart';
import 'package:finance_app/domain/models/learned_sms_template.dart';
import 'package:finance_app/domain/models/pending_sms_transaction.dart';
import 'package:finance_app/domain/models/sms_account_mapping.dart';
import 'package:finance_app/domain/models/sms_parsing_provenance.dart';
import 'package:finance_app/domain/models/sms_sync_settings.dart';
import 'package:finance_app/domain/models/transaction_record.dart';
import 'package:finance_app/sms_parser/data/mock_sms_samples.dart';
import 'package:finance_app/sms_parser/domain/models/incoming_sms_notification.dart';
import 'package:finance_app/sms_parser/domain/models/parsed_sms_transaction.dart';
import 'package:finance_app/sms_parser/domain/models/sms_bank_format.dart';
import 'package:finance_app/sms_parser/domain/services/local_sms_template_matcher.dart';
import 'package:finance_app/sms_parser/domain/services/sms_notification_source.dart';
import 'package:finance_app/sms_parser/domain/services/sms_sync_processor.dart';
import 'package:finance_app/sms_parser/domain/services/sms_transaction_parser.dart';
import 'package:finance_app/sms_parser/domain/services/unsupported_sms_candidate_inspector.dart';
import 'package:finance_app/ui/core/theme/app_theme.dart';
import 'package:finance_app/ui/features/accounts/view_models/accounts_view_model.dart';
import 'package:finance_app/ui/features/dashboard/view_models/dashboard_view_model.dart';
import 'package:finance_app/ui/features/dashboard/views/dashboard_view.dart';
import 'package:finance_app/ui/features/sms_sync/view_models/sms_sync_coordinator.dart';
import 'package:finance_app/ui/features/sms_sync/views/pending_sms_review_view.dart';
import 'package:finance_app/ui/features/transactions/view_models/transactions_view_model.dart';

Widget _wrapWithApp(Widget home) {
  return MaterialApp(
    theme: buildAppTheme(
      colorScheme: fallbackColorScheme(brightness: Brightness.dark),
    ),
    home: home,
  );
}

void main() {
  final DateTime baseTime = DateTime(2026, 12, 25, 10, 15);

  String sampleBody(String id) =>
      MockSmsSamples.all.firstWhere((MockSmsSample s) => s.id == id).message;

  ({
    InMemoryAccountRepository accounts,
    InMemoryPendingSmsRepository pending,
    InMemoryTransactionRepository transactions,
    InMemorySmsSyncSettingsRepository settings,
    InMemorySmsAccountMappingRepository mappings,
    InMemoryLearnedSmsTemplateRepository templates,
    FakeSmsNotificationSource source,
    SmsSyncCoordinator coordinator,
  })
  createHarness({
    String ownerUserId = 'user_alice',
    SharedInMemoryTemplateStore? sharedStore,
    List<Account> initialAccounts = const [],
    List<SmsAccountMapping> initialMappings = const [],
    SmsSyncMode syncMode = SmsSyncMode.review,
    bool showPostRecordAlerts = true,
  }) {
    final SharedInMemoryTemplateStore store =
        sharedStore ?? SharedInMemoryTemplateStore();
    final InMemoryAccountRepository accounts = InMemoryAccountRepository(
      initialAccounts: initialAccounts,
    );
    final InMemoryPendingSmsRepository pending = InMemoryPendingSmsRepository();
    final InMemoryTransactionRepository transactions =
        InMemoryTransactionRepository(
          accountRepository: accounts,
          pendingSmsRepository: pending,
        );
    final InMemorySmsSyncSettingsRepository settings =
        InMemorySmsSyncSettingsRepository(
          initialSettings: SmsSyncSettings(
            isEnabled: true,
            syncMode: syncMode,
            bocEnabled: true,
            showPostRecordAlerts: showPostRecordAlerts,
            updatedAt: baseTime,
          ),
        );
    final InMemorySmsAccountMappingRepository mappings =
        InMemorySmsAccountMappingRepository(initial: initialMappings);
    final InMemoryLearnedSmsTemplateRepository templates =
        InMemoryLearnedSmsTemplateRepository.sharedStore(
          store: store,
          ownerUserId: ownerUserId,
        );
    final FakeSmsNotificationSource source = FakeSmsNotificationSource(
      deduplicateProcessedFingerprints: true,
      clock: () => baseTime,
    );
    final RepositoryLocalSmsTemplateMatcher matcher =
        RepositoryLocalSmsTemplateMatcher(
          templateRepository: templates,
          isReleaseBuild: true,
          clock: () => baseTime,
        );
    final SmsSyncProcessor processor = SmsSyncProcessor(
      notificationSource: source,
      settingsRepository: settings,
      mappingRepository: mappings,
      pendingSmsRepository: pending,
      transactionRepository: transactions,
      accountRepository: accounts,
      localTemplateMatcher: matcher,
      learnedTemplateRepository: templates,
      parser: const SmsTransactionParser(isReleaseBuild: true),
      clock: () => baseTime,
    );
    final SmsSyncCoordinator coordinator = SmsSyncCoordinator(
      notificationSource: source,
      settingsRepository: settings,
      mappingRepository: mappings,
      pendingSmsRepository: pending,
      transactionRepository: transactions,
      accountRepository: accounts,
      localTemplateMatcher: matcher,
      learnedTemplateRepository: templates,
      processor: processor,
      clock: () => baseTime,
    );
    return (
      accounts: accounts,
      pending: pending,
      transactions: transactions,
      settings: settings,
      mappings: mappings,
      templates: templates,
      source: source,
      coordinator: coordinator,
    );
  }

  group('Issue 1 & 6 — Duplicate Detection Notification & Auto-Sync/Alerts', () {
    const Account bocAccount = Account(
      id: 'acc_boc_906',
      name: 'Bank of Ceylon',
      subtitle: 'Savings •••• 0906',
      color: Color(0xFFD97706),
      balanceMinor: 1000000,
      currency: Currency.lkr,
    );

    test('Auto-Sync ON + Alerts ON: new transaction posts Transaction Added; duplicate posts Duplicate Transaction Detected and NEVER Transaction Added', () async {
      final h = createHarness(
        initialAccounts: const [bocAccount],
        initialMappings: [
          SmsAccountMapping(
            id: 'map_boc_auto',
            bankFormat: SmsBankFormat.bankOfCeylon.name,
            targetAccountType: 'savings',
            allowAutoSync: true,
            createdAt: baseTime,
          ),
        ],
        syncMode: SmsSyncMode.autoSync,
        showPostRecordAlerts: true,
      );
      addTearDown(() async {
        h.coordinator.dispose();
        await h.source.dispose();
      });
      await h.coordinator.initialize();

      // 1. Genuine new transaction -> auto-committed + Transaction Added alert.
      h.source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_dup_test_1',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body: sampleBody('sms_boc_debit'),
          receivedAt: baseTime,
          exactFingerprint: 'fp_dup_test_1',
        ),
        emitLiveEvent: false,
      );
      await h.coordinator.syncPendingQueue();

      expect(await h.transactions.getTransactions(), hasLength(1));
      expect(
        (await h.accounts.getAccountById(bocAccount.id))!.balanceMinor,
        1000000 - 270000,
      );
      expect(h.source.shownAddedNotifications, hasLength(1));
      expect(
        h.source.shownAddedNotifications.single.title,
        contains('Transaction Added'),
      );
      expect(h.source.shownDuplicateNotifications, isEmpty);

      // 2. Duplicate SMS with new fingerprint -> NO new transaction,
      //    NO Transaction Added alert, YES Duplicate Transaction Detected alert!
      h.source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_dup_test_2',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body: sampleBody('sms_boc_debit'),
          receivedAt: baseTime.add(const Duration(minutes: 2)),
          exactFingerprint: 'fp_dup_test_2',
        ),
        emitLiveEvent: false,
      );
      await h.coordinator.syncPendingQueue();

      expect(await h.transactions.getTransactions(), hasLength(1));
      expect(
        (await h.accounts.getAccountById(bocAccount.id))!.balanceMinor,
        1000000 - 270000,
      );
      // Transaction Added count must remain 1 (never dispatched for duplicate).
      expect(h.source.shownAddedNotifications, hasLength(1));
      expect(h.source.shownConfirmationNotifications, isEmpty);
      expect(h.source.shownDuplicateNotifications, hasLength(1));
      expect(
        h.source.shownDuplicateNotifications.single.title,
        'Dhare – Duplicate Transaction Detected',
      );
      expect(
        h.source.shownDuplicateNotifications.single.body,
        contains('already exists and was not added again'),
      );
    });

    test('Auto-Sync ON + Alerts OFF: processes normally and detects duplicates silently with zero Dhare alert notifications', () async {
      final h = createHarness(
        initialAccounts: const [bocAccount],
        initialMappings: [
          SmsAccountMapping(
            id: 'map_boc_auto_off',
            bankFormat: SmsBankFormat.bankOfCeylon.name,
            targetAccountType: 'savings',
            allowAutoSync: true,
            createdAt: baseTime,
          ),
        ],
        syncMode: SmsSyncMode.autoSync,
        showPostRecordAlerts: false,
      );
      addTearDown(() async {
        h.coordinator.dispose();
        await h.source.dispose();
      });
      await h.coordinator.initialize();

      h.source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_silent_1',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body: sampleBody('sms_boc_debit'),
          receivedAt: baseTime,
          exactFingerprint: 'fp_silent_1',
        ),
        emitLiveEvent: false,
      );
      await h.coordinator.syncPendingQueue();
      expect(await h.transactions.getTransactions(), hasLength(1));
      expect(h.source.shownAddedNotifications, isEmpty);

      // Duplicate while Alerts OFF -> duplicate detection still active,
      // zero Dhare alerts shown!
      h.source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_silent_2',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body: sampleBody('sms_boc_debit'),
          receivedAt: baseTime.add(const Duration(minutes: 1)),
          exactFingerprint: 'fp_silent_2',
        ),
        emitLiveEvent: false,
      );
      await h.coordinator.syncPendingQueue();

      expect(await h.transactions.getTransactions(), hasLength(1));
      expect(h.coordinator.pendingCount, 1);
      expect(
        h.coordinator.pendingTransactions.single.isPossibleDuplicate,
        isTrue,
      );
      expect(h.source.shownAddedNotifications, isEmpty);
      expect(h.source.shownDuplicateNotifications, isEmpty);
      expect(h.source.shownConfirmationNotifications, isEmpty);
    });
  });

  group('Issue 2 — Idempotent Unsupported Format Confirmation (No Duplicates)', () {
    const Account bocAccount = Account(
      id: 'acc_boc_906',
      name: 'Bank of Ceylon',
      subtitle: 'Savings •••• 0906',
      color: Color(0xFFD97706),
      balanceMinor: 1000000,
      currency: Currency.lkr,
    );

    test('one SMS produces one held item, confirming moves to Pending SMS Review exactly once without redundant notification, repeated confirmation is idempotent, and exactly one transaction is created', () async {
      final h = createHarness(
        initialAccounts: const [bocAccount],
        initialMappings: [
          SmsAccountMapping(
            id: 'map_boc_rev',
            bankFormat: SmsBankFormat.bankOfCeylon.name,
            targetAccountType: 'savings',
            allowAutoSync: false,
            createdAt: baseTime,
          ),
        ],
        syncMode: SmsSyncMode.review,
      );
      addTearDown(() async {
        h.coordinator.dispose();
        await h.source.dispose();
      });
      await h.coordinator.initialize();

      const String unsupportedBody =
          'BOC Alert: A/C No XXXXXXXXXX906 debited LKR 1,500.00 at Keells '
          'Super on 25-Dec-2026 10:15. Txn ID: TXN982341. Avail Bal: LKR 8,500.00.';

      h.source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_idemp_1',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body: unsupportedBody,
          receivedAt: baseTime,
          exactFingerprint: 'fp_idemp_1',
        ),
        emitLiveEvent: false,
      );
      // Re-enqueueing exact same SMS must not duplicate queue entries.
      h.source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_idemp_1',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body: unsupportedBody,
          receivedAt: baseTime,
          exactFingerprint: 'fp_idemp_1',
        ),
        emitLiveEvent: false,
      );
      await h.coordinator.syncPendingQueue();

      expect(h.coordinator.queueDiagnostics.rejectedIncomingCount, 1);
      expect(h.coordinator.pendingCount, 0);
      final RejectedIncomingQueueItem held =
          h.coordinator.queueDiagnostics.rejectedIncomingItems.single;

      // Confirm format once -> exactly 1 pending review item, 0 held items,
      // and NO redundant "Transaction Detected" system alert.
      expect(await h.coordinator.confirmHeldFormatMismatchItem(held), isTrue);
      expect(h.coordinator.queueDiagnostics.rejectedIncomingCount, 0);
      expect(h.coordinator.pendingCount, 1);
      expect(h.source.shownConfirmationNotifications, isEmpty);
      expect(await h.transactions.getTransactions(), isEmpty);

      // Repeated confirmation of the same held item is a safe no-op.
      expect(await h.coordinator.confirmHeldFormatMismatchItem(held), isFalse);
      expect(h.coordinator.pendingCount, 1);

      // Confirm transaction once -> exactly 1 transaction created.
      final PendingSmsTransaction pendingItem =
          h.coordinator.pendingTransactions.single;
      expect(
        await h.coordinator.confirmPendingTransaction(
          pending: pendingItem,
          account: bocAccount,
          transactionType: TransactionDirection.debit,
          amountMinor: pendingItem.amountMinor,
          description: pendingItem.description,
          category: TransactionCategory.bills,
          occurredAt: pendingItem.occurredAt,
        ),
        isTrue,
      );
      expect(h.coordinator.pendingCount, 0);
      expect(await h.transactions.getTransactions(), hasLength(1));

      // Repeated confirmation of the same pending item cannot create a 2nd transaction.
      expect(
        await h.coordinator.confirmPendingTransaction(
          pending: pendingItem,
          account: bocAccount,
          transactionType: TransactionDirection.debit,
          amountMinor: pendingItem.amountMinor,
          description: pendingItem.description,
          category: TransactionCategory.bills,
          occurredAt: pendingItem.occurredAt,
        ),
        isFalse,
      );
      expect(await h.transactions.getTransactions(), hasLength(1));
    });
  });

  group('Issue 3 — Realistic Emulator Format Learning (Changed Time, Balance, Ref & Account 906)', () {
    const Account aliceBoc = Account(
      id: 'acc_alice_boc_906',
      name: 'Bank of Ceylon',
      subtitle: 'Savings •••• 0906',
      color: Color(0xFFD97706),
      balanceMinor: 1000000,
      currency: Currency.lkr,
    );
    const Account bobBoc = Account(
      id: 'acc_bob_boc_906',
      name: 'Bank of Ceylon',
      subtitle: 'Savings •••• 0906',
      color: Color(0xFFD97706),
      balanceMinor: 900000,
      currency: Currency.lkr,
    );

    test('learns realistic bank format with masked account 906, dd-MMM-yyyy date, different time, Txn ID, and Avail Bal; automatically matches subsequent SMS while preserving security & cross-user isolation', () async {
      final SharedInMemoryTemplateStore sharedStore =
          SharedInMemoryTemplateStore();
      final alice = createHarness(
        ownerUserId: 'user_alice',
        sharedStore: sharedStore,
        initialAccounts: const [aliceBoc],
        initialMappings: [
          SmsAccountMapping(
            id: 'map_alice_boc',
            bankFormat: SmsBankFormat.bankOfCeylon.name,
            targetAccountType: 'savings',
            allowAutoSync: false,
            createdAt: baseTime,
          ),
        ],
        syncMode: SmsSyncMode.review,
      );
      final bob = createHarness(
        ownerUserId: 'user_bob',
        sharedStore: sharedStore,
        initialAccounts: const [bobBoc],
        initialMappings: [
          SmsAccountMapping(
            id: 'map_bob_boc',
            bankFormat: SmsBankFormat.bankOfCeylon.name,
            targetAccountType: 'savings',
            allowAutoSync: false,
            createdAt: baseTime,
          ),
        ],
        syncMode: SmsSyncMode.review,
      );
      addTearDown(() async {
        alice.coordinator.dispose();
        bob.coordinator.dispose();
        await alice.source.dispose();
        await bob.source.dispose();
      });

      await alice.coordinator.initialize();
      await bob.coordinator.initialize();

      // SMS #1: realistic format with dd-MMM-yyyy, time, Txn ID, Avail Bal, XXXXXXXXXX906.
      alice.source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_emu_1',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body:
              'BOC Alert: A/C No XXXXXXXXXX906 debited LKR 1,500.00 at '
              'Keells Super on 25-Dec-2026 10:15. Txn ID: TXN982341. '
              'Avail Bal: LKR 8,500.00.',
          receivedAt: baseTime,
          exactFingerprint: 'fp_emu_1',
        ),
        emitLiveEvent: false,
      );
      await alice.coordinator.syncPendingQueue();
      expect(alice.coordinator.queueDiagnostics.rejectedIncomingCount, 1);

      // User confirms format + confirms transaction -> learns active template.
      expect(
        await alice.coordinator.confirmHeldFormatMismatchItem(
          alice.coordinator.queueDiagnostics.rejectedIncomingItems.single,
        ),
        isTrue,
      );
      final PendingSmsTransaction firstPending =
          alice.coordinator.pendingTransactions.single;
      expect(
        await alice.coordinator.confirmPendingTransaction(
          pending: firstPending,
          account: aliceBoc,
          transactionType: TransactionDirection.debit,
          amountMinor: firstPending.amountMinor,
          description: firstPending.description,
          category: TransactionCategory.bills,
          occurredAt: firstPending.occurredAt,
        ),
        isTrue,
      );

      final List<LearnedSmsTemplate> activeTemplates = await alice.templates
          .getActiveTemplatesForBank(SmsBankFormat.bankOfCeylon.name);
      expect(activeTemplates, hasLength(1));
      expect(activeTemplates.single.ownerUserId, 'user_alice');
      expect(activeTemplates.single.associatedAccountId, aliceBoc.id);

      // SMS #2: SAME structure, CHANGED amount, CHANGED balance, CHANGED date/time,
      // CHANGED Txn ID, CHANGED merchant -> automatically recognized!
      alice.source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_emu_2',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body:
              'BOC Alert: A/C No XXXXXXXXXX906 debited LKR 2,250.00 at '
              'Cargills Food City on 26-Dec-2026 14:42. Txn ID: TXN774512. '
              'Avail Bal: LKR 6,250.00.',
          receivedAt: baseTime.add(const Duration(days: 1, hours: 4)),
          exactFingerprint: 'fp_emu_2',
        ),
        emitLiveEvent: false,
      );
      await alice.coordinator.syncPendingQueue();

      expect(alice.coordinator.queueDiagnostics.rejectedIncomingCount, 0);
      expect(alice.coordinator.pendingCount, 1);
      final PendingSmsTransaction secondPending =
          alice.coordinator.pendingTransactions.single;
      expect(secondPending.amountMinor, 225000);
      expect(secondPending.availableBalanceMinor, 625000);
      expect(secondPending.parsingSource, SmsParsingSource.learnedTemplate);
      expect(secondPending.templateId, activeTemplates.single.id);
      expect(secondPending.isPossibleDuplicate, isFalse);

      // Wrong bank (HNB) with identical structure -> NOT matched by BOC template!
      alice.source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_emu_wrong_bank',
          packageName: 'com.google.android.apps.messaging',
          sender: 'HNB',
          body:
              'HNB Notice: A/C No XXXXXXXXXX906 debited LKR 2,250.00 at '
              'Cargills Food City on 26-Dec-2026 14:42. Txn ID: TXN774512. '
              'Avail Bal: LKR 6,250.00.',
          receivedAt: baseTime.add(const Duration(days: 1, hours: 5)),
          exactFingerprint: 'fp_emu_wrong_bank',
        ),
        emitLiveEvent: false,
      );
      await alice.coordinator.syncPendingQueue();
      expect(alice.coordinator.queueDiagnostics.rejectedIncomingCount, 1);
      expect(
        alice
            .coordinator
            .queueDiagnostics
            .rejectedIncomingItems
            .single
            .detectedBankFormat,
        SmsBankFormat.hattonNationalBank.name,
      );

      // Cross-user isolation: Bob does NOT match Alice's template.
      bob.source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_emu_bob',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body:
              'BOC Alert: A/C No XXXXXXXXXX906 debited LKR 2,250.00 at '
              'Cargills Food City on 26-Dec-2026 14:42. Txn ID: TXN774512. '
              'Avail Bal: LKR 6,250.00.',
          receivedAt: baseTime.add(const Duration(days: 1, hours: 6)),
          exactFingerprint: 'fp_emu_bob',
        ),
        emitLiveEvent: false,
      );
      await bob.coordinator.syncPendingQueue();
      expect(bob.coordinator.pendingCount, 0);
      expect(bob.coordinator.queueDiagnostics.rejectedIncomingCount, 1);
    });
  });

  group('Issues 4 & 5 — Unsupported Format Extracted Details & Account Matching', () {
    const UnsupportedSmsCandidateInspector inspector =
        UnsupportedSmsCandidateInspector();

    test('extracts bank, amount, direction, masked account 906, balance, reference, original SMS, and account match/mismatch explanation without silently assigning another account', () {
      const String sms =
          'BOC Alert: A/C No XXXXXXXXXX906 debited LKR 1,500.00 at Keells '
          'Super on 25-Dec-2026 10:15. Txn ID: TXN982341. Avail Bal: LKR 8,500.00.';
      final RejectedIncomingQueueItem held = RejectedIncomingQueueItem(
        queueId: 42,
        sender: 'BOC',
        rejectionReason: NativeIncomingRejectionReason.unsupportedBankFormat,
        rawRejectionReason:
            NativeIncomingRejectionReason.unsupportedBankFormat.dbValue,
        detectedBankFormat: SmsBankFormat.bankOfCeylon.name,
        rawBody: sms,
        createdAt: baseTime,
      );

      // 1. With matching BOC account ending 906 -> match found.
      const Account boc906 = Account(
        id: 'acc_boc_906',
        name: 'Bank of Ceylon',
        subtitle: 'Savings •••• 0906',
        color: Color(0xFFD97706),
        balanceMinor: 1000000,
        currency: Currency.lkr,
      );
      final UnsupportedSmsCandidatePreview? matchedPreview = inspector.inspect(
        item: held,
        accounts: const [boc906],
        mappings: const [],
      );
      expect(matchedPreview, isNotNull);
      expect(matchedPreview!.bankName, SmsBankFormat.bankOfCeylon.bankName);
      expect(matchedPreview.formattedAmount, 'LKR 1,500.00');
      expect(matchedPreview.transactionType, SmsTransactionType.debit);
      expect(matchedPreview.maskedAccountReference, '•••• 906');
      expect(matchedPreview.formattedAvailableBalance, 'LKR 8,500.00');
      expect(matchedPreview.transactionReference, 'TXN982341');
      expect(matchedPreview.originalSms, sms);
      expect(matchedPreview.accountMatchFound, isTrue);
      expect(matchedPreview.matchedAccountLabel, contains('Bank of Ceylon'));

      // 2. With only Cash on Hand + HNB account -> NO match, clear explanation,
      //    never silently assigned to Cash or HNB!
      const Account cash = Account(
        id: 'acc_cash',
        name: 'Cash on Hand',
        subtitle: 'Wallet',
        color: Color(0xFF16A34A),
        balanceMinor: 50000,
        currency: Currency.lkr,
        type: AccountType.cash,
      );
      const Account hnb = Account(
        id: 'acc_hnb',
        name: 'Hatton National Bank',
        subtitle: 'Savings •••• 9498',
        color: Color(0xFF0057B8),
        balanceMinor: 500000,
        currency: Currency.lkr,
      );
      final UnsupportedSmsCandidatePreview? unmatchedPreview = inspector
          .inspect(item: held, accounts: const [cash, hnb], mappings: const []);
      expect(unmatchedPreview, isNotNull);
      expect(unmatchedPreview!.accountMatchFound, isFalse);
      expect(unmatchedPreview.matchedAccountLabel, isNull);
      expect(unmatchedPreview.accountMatchExplanation, isNotEmpty);

      // 3. Security rejection (unverifiedSender) -> returns null (never exposes body).
      final RejectedIncomingQueueItem securityHeld = RejectedIncomingQueueItem(
        queueId: 43,
        sender: 'BOC',
        rejectionReason: NativeIncomingRejectionReason.unverifiedSender,
        rawRejectionReason:
            NativeIncomingRejectionReason.unverifiedSender.dbValue,
        detectedBankFormat: SmsBankFormat.bankOfCeylon.name,
        rawBody: sms,
        createdAt: baseTime,
      );
      expect(
        inspector.inspect(
          item: securityHeld,
          accounts: const [boc906],
          mappings: const [],
        ),
        isNull,
      );
    });

    testWidgets(
      'PendingSmsReviewView displays unverified extracted details, masked account 906, original SMS, account match explanation, and Confirm button without Sync Now or Refresh',
      (WidgetTester tester) async {
        const Account cashOnly = Account(
          id: 'acc_cash',
          name: 'Cash on Hand',
          subtitle: 'Wallet',
          color: Color(0xFF16A34A),
          balanceMinor: 50000,
          currency: Currency.lkr,
          type: AccountType.cash,
        );
        final h = createHarness(
          initialAccounts: const [cashOnly],
          syncMode: SmsSyncMode.review,
        );
        final AccountsViewModel accountsVm = AccountsViewModel(
          accountRepository: h.accounts,
        );
        addTearDown(() async {
          h.coordinator.dispose();
          accountsVm.dispose();
          await h.source.dispose();
        });
        await accountsVm.loadAccounts();

        const String sms =
            'BOC Alert: A/C No XXXXXXXXXX906 debited LKR 1,500.00 at Keells '
            'Super on 25-Dec-2026 10:15. Txn ID: TXN982341. Avail Bal: LKR 8,500.00.';
        h.source.enqueueIncomingForSync(
          IncomingSmsNotification(
            notificationKey: 'nk_ui_preview_906',
            packageName: 'com.google.android.apps.messaging',
            sender: 'BOC',
            body: sms,
            receivedAt: baseTime,
            exactFingerprint: 'fp_ui_preview_906',
          ),
          emitLiveEvent: false,
        );
        await h.coordinator.initialize();

        await tester.pumpWidget(
          _wrapWithApp(
            PendingSmsReviewView(
              coordinator: h.coordinator,
              accountsViewModel: accountsVm,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Extracted (Unverified)'), findsOneWidget);
        expect(find.text('LKR 1,500.00'), findsOneWidget);
        expect(find.text('Debit'), findsOneWidget);
        expect(find.text('•••• 906'), findsOneWidget);
        expect(find.text('LKR 8,500.00'), findsOneWidget);
        expect(find.text('TXN982341'), findsOneWidget);
        expect(find.text('Original SMS'), findsOneWidget);
        expect(find.text(sms), findsOneWidget);
        expect(find.widgetWithText(FilledButton, 'Confirm'), findsOneWidget);
        // Simplified UI preserved: no Sync Now, no top-right Refresh.
        expect(find.text('Sync Now'), findsNothing);
        expect(find.byIcon(Icons.refresh_rounded), findsNothing);
      },
    );
  });

  group('Emulator Persistence & Dashboard/All Transactions Visibility (Rs 125 & Rs 750)', () {
    const String rs125Sms =
        'Online Transfer Debit Rs 125.00 From A/C No XXXX906. '
        'Balance available Rs 12153.40 - Thank you for banking with BOC';
    const String rs750Sms =
        'Online Transfer Debit Rs 750.00 From A/C No XXXX906. '
        'Balance available Rs 12278.40 - Thank you for banking with BOC';

    test('Rs 125.00 Auto-Sync persists to ledger, updates balance, and refreshes Dashboard & All Transactions even when committed by a background worker before foreground drain', () async {
      const Account bocSavings = Account(
        id: 'acc_sms_bankOfCeylon_savings_lkr',
        name: 'Bank of Ceylon (BOC)',
        subtitle: 'Savings',
        color: Color(0xFFD97706),
        balanceMinor: 0,
        currency: Currency.lkr,
      );
      final InMemoryAccountRepository accounts = InMemoryAccountRepository(
        initialAccounts: const [bocSavings],
      );
      final InMemoryPendingSmsRepository pending =
          InMemoryPendingSmsRepository();
      final InMemoryTransactionRepository transactions =
          InMemoryTransactionRepository(
            accountRepository: accounts,
            pendingSmsRepository: pending,
          );
      final InMemorySmsSyncSettingsRepository settings =
          InMemorySmsSyncSettingsRepository(
            initialSettings: SmsSyncSettings(
              isEnabled: true,
              syncMode: SmsSyncMode.autoSync,
              bocEnabled: true,
              showPostRecordAlerts: true,
              updatedAt: baseTime,
            ),
          );
      final InMemorySmsAccountMappingRepository mappings =
          InMemorySmsAccountMappingRepository(
            initial: [
              SmsAccountMapping(
                id: 'map_boc_sav',
                bankFormat: SmsBankFormat.bankOfCeylon.name,
                targetAccountType: 'savings',
                allowAutoSync: true,
                createdAt: baseTime,
              ),
            ],
          );
      final FakeSmsNotificationSource source = FakeSmsNotificationSource(
        deduplicateProcessedFingerprints: true,
        clock: () => baseTime,
      );

      final DashboardViewModel dashboardVm = DashboardViewModel(
        transactionRepository: transactions,
        accountRepository: accounts,
      );
      final TransactionsViewModel txVm = TransactionsViewModel(
        transactionRepository: transactions,
      );
      final AccountsViewModel accountsVm = AccountsViewModel(
        accountRepository: accounts,
      );

      final SmsSyncProcessor processor = SmsSyncProcessor(
        notificationSource: source,
        settingsRepository: settings,
        mappingRepository: mappings,
        pendingSmsRepository: pending,
        transactionRepository: transactions,
        accountRepository: accounts,
        parser: const SmsTransactionParser(isReleaseBuild: true),
        clock: () => baseTime,
      );
      final SmsSyncCoordinator coordinator = SmsSyncCoordinator(
        notificationSource: source,
        settingsRepository: settings,
        mappingRepository: mappings,
        pendingSmsRepository: pending,
        transactionRepository: transactions,
        accountRepository: accounts,
        processor: processor,
        onLedgerChanged: () async {
          await Future.wait([
            dashboardVm.loadTransactions(),
            accountsVm.loadAccounts(),
            txVm.loadTransactions(),
          ]);
        },
        clock: () => baseTime,
      );
      addTearDown(() async {
        coordinator.dispose();
        dashboardVm.dispose();
        txVm.dispose();
        accountsVm.dispose();
        await source.dispose();
      });

      await Future.wait([
        dashboardVm.loadTransactions(),
        accountsVm.loadAccounts(),
        txVm.loadTransactions(),
        coordinator.initialize(),
      ]);

      // 1. Background headless worker commits Rs 125.00 BEFORE foreground
      //    drain runs (simulating WorkManager beating main isolate).
      source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_bg_125',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body: rs125Sms,
          receivedAt: baseTime,
          exactFingerprint: 'fp_bg_125',
        ),
        emitLiveEvent: false,
      );
      final SmsSyncCycleResult bgRes = await processor.processPendingQueue(
        engineKind: SmsEngineKind.headless,
        ownerToken: 'bg_worker_125',
      );
      expect(bgRes.autoRecorded, 1);
      expect(source.shownAddedNotifications, hasLength(1));

      // Before foreground drain nudge, foreground ViewModels are stale.
      expect(dashboardVm.transactions, isEmpty);
      expect(txVm.transactions, isEmpty);

      // Native drain nudge arrives in foreground -> even though queue is now
      // empty (hasLedgerMutations == false), coordinator refreshes ledger!
      source.emitDrainRequest();
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(dashboardVm.transactions, hasLength(1));
      expect(dashboardVm.transactions.single.amountMinor, 12500);
      expect(txVm.transactions, hasLength(1));
      expect(txVm.transactions.single.amountMinor, 12500);
      expect(
        accountsVm.accounts
            .firstWhere((Account a) => a.id == bocSavings.id)
            .balanceMinor,
        -12500,
      );

      // 2. Duplicate Rs 750.00 against an already-committed Rs 750.00 debit
      //    with identical resulting balance (1227840) posts Duplicate alert
      //    and leaves balance unchanged.
      source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_750_first',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body: rs750Sms,
          receivedAt: baseTime.add(const Duration(minutes: 5)),
          exactFingerprint: 'fp_750_first',
        ),
        emitLiveEvent: false,
      );
      await coordinator.syncPendingQueue();
      expect(txVm.transactions, hasLength(2));

      source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_750_dup',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body: rs750Sms,
          receivedAt: baseTime.add(const Duration(minutes: 7)),
          exactFingerprint: 'fp_750_dup',
        ),
        emitLiveEvent: false,
      );
      await coordinator.syncPendingQueue();
      expect(txVm.transactions, hasLength(2));
      expect(source.shownDuplicateNotifications, hasLength(1));
      expect(
        source.shownDuplicateNotifications.single.title,
        'Dhare – Duplicate Transaction Detected',
      );
    });

    testWidgets(
      'opening All Transactions from Dashboard refreshes persisted background transactions immediately',
      (WidgetTester tester) async {
        const Account bocSavings = Account(
          id: 'acc_sms_bankOfCeylon_savings_lkr',
          name: 'Bank of Ceylon (BOC)',
          subtitle: 'Savings',
          color: Color(0xFFD97706),
          balanceMinor: -12500,
          currency: Currency.lkr,
        );
        final InMemoryAccountRepository accounts = InMemoryAccountRepository(
          initialAccounts: const [bocSavings],
        );
        final InMemoryTransactionRepository transactions =
            InMemoryTransactionRepository(
              accountRepository: accounts,
              pendingSmsRepository: InMemoryPendingSmsRepository(),
            );
        final DashboardViewModel dashboardVm = DashboardViewModel(
          transactionRepository: transactions,
          accountRepository: accounts,
        );
        final TransactionsViewModel txVm = TransactionsViewModel(
          transactionRepository: transactions,
        );
        final AccountsViewModel accountsVm = AccountsViewModel(
          accountRepository: accounts,
        );
        addTearDown(() {
          dashboardVm.dispose();
          txVm.dispose();
          accountsVm.dispose();
        });

        await Future.wait([
          dashboardVm.loadTransactions(),
          accountsVm.loadAccounts(),
          txVm.loadTransactions(),
        ]);
        expect(txVm.transactions, isEmpty);

        // Simulate a transaction committed directly to SQLite by background isolate.
        await transactions.recordTransaction(
          TransactionRecord(
            id: 'txn_bg_125',
            accountId: bocSavings.id,
            transactionType: TransactionDirection.debit,
            amountMinor: 12500,
            currency: 'LKR',
            bankName: 'Bank of Ceylon (BOC)',
            accountReference: 'XXXX906',
            availableBalanceMinor: 1215340,
            description: 'Online Transfer',
            category: TransactionCategory.bills,
            occurredAt: baseTime,
            source: TransactionSource.smsAuto,
            createdAt: baseTime,
            updatedAt: baseTime,
          ),
        );

        await tester.pumpWidget(
          _wrapWithApp(
            DashboardView(
              dashboardViewModel: dashboardVm,
              accountsViewModel: accountsVm,
              transactionsViewModel: txVm,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Tap "View All" -> All Transactions reloads and displays Rs 125.00!
        await tester.scrollUntilVisible(
          find.text('View All'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.text('View All'));
        await tester.pumpAndSettle();

        expect(find.text('Online Transfer'), findsOneWidget);
        expect(txVm.transactions, hasLength(1));
      },
    );
  });
}
