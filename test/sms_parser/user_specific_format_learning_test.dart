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
import 'package:finance_app/sms_parser/domain/models/incoming_sms_notification.dart';
import 'package:finance_app/sms_parser/domain/models/sms_bank_format.dart';
import 'package:finance_app/sms_parser/domain/services/local_sms_template_matcher.dart';
import 'package:finance_app/sms_parser/domain/services/sms_notification_source.dart';
import 'package:finance_app/sms_parser/domain/services/sms_sync_processor.dart';
import 'package:finance_app/sms_parser/domain/services/sms_transaction_parser.dart';
import 'package:finance_app/ui/features/sms_sync/view_models/sms_sync_coordinator.dart';

void main() {
  final DateTime baseTime = DateTime(2026, 12, 25, 10, 0);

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
  createUserHarness({
    required String ownerUserId,
    required SharedInMemoryTemplateStore sharedTemplateStore,
    required Account initialAccount,
    SmsSyncMode syncMode = SmsSyncMode.review,
  }) {
    final InMemoryAccountRepository accounts = InMemoryAccountRepository(
      initialAccounts: <Account>[initialAccount],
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
            showPostRecordAlerts: true,
            updatedAt: baseTime,
          ),
        );
    final InMemorySmsAccountMappingRepository mappings =
        InMemorySmsAccountMappingRepository(
          initial: <SmsAccountMapping>[
            SmsAccountMapping(
              id: 'map_${ownerUserId}_boc',
              bankFormat: SmsBankFormat.bankOfCeylon.name,
              targetAccountType: 'savings',
              allowAutoSync: syncMode == SmsSyncMode.autoSync,
              createdAt: baseTime,
            ),
          ],
        );
    final InMemoryLearnedSmsTemplateRepository templates =
        InMemoryLearnedSmsTemplateRepository.sharedStore(
          store: sharedTemplateStore,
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

  group('User-Specific SMS Format Confirmation, Learning & Isolation', () {
    test('confirming a held unsupported bank format learns a user-owned structural template, recognises future matching messages automatically, preserves duplicate detection and balance integrity, and never acts as a blanket sender rule', () async {
      final SharedInMemoryTemplateStore sharedStore =
          SharedInMemoryTemplateStore();
      const Account aliceBoc = Account(
        id: 'acc_alice_boc',
        name: 'Bank of Ceylon',
        subtitle: 'Savings',
        color: Color(0xFFD97706),
        balanceMinor: 1000000,
        currency: Currency.lkr,
      );
      final alice = createUserHarness(
        ownerUserId: 'user_alice',
        sharedTemplateStore: sharedStore,
        initialAccount: aliceBoc,
        syncMode: SmsSyncMode.review,
      );
      addTearDown(() async {
        alice.coordinator.dispose();
        await alice.source.dispose();
      });

      await alice.coordinator.initialize();

      // 1. New unsupported BOC format arrives -> held safely, NO transaction created.
      alice.source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_alice_new_fmt_1',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body:
              'BOC Alert: Your account was debited LKR 1,500.00 at Keells '
              'Super on 25/12/2026. Avl Bal LKR 8,500.00.',
          receivedAt: baseTime,
          exactFingerprint: 'fp_alice_new_fmt_1',
        ),
        emitLiveEvent: false,
      );
      await alice.coordinator.syncPendingQueue();

      expect(alice.coordinator.pendingCount, 0);
      expect(await alice.transactions.getTransactions(), isEmpty);
      expect(alice.coordinator.queueDiagnostics.rejectedIncomingCount, 1);
      final RejectedIncomingQueueItem held =
          alice.coordinator.queueDiagnostics.rejectedIncomingItems.single;
      expect(
        held.rejectionReason,
        NativeIncomingRejectionReason.unsupportedBankFormat,
      );
      expect(held.canConfirmFormatMismatch, isTrue);

      // 2. User taps Confirm on held notification -> moves to Pending SMS Review,
      //    still NO transaction committed and NO active template yet.
      expect(
        await alice.coordinator.confirmHeldFormatMismatchItem(held),
        isTrue,
      );
      expect(alice.coordinator.queueDiagnostics.rejectedIncomingCount, 0);
      expect(alice.coordinator.pendingCount, 1);
      expect(await alice.transactions.getTransactions(), isEmpty);
      expect(await alice.templates.getTemplates(), isEmpty);

      // 3. User explicitly confirms the Pending SMS Review transaction ->
      //    commits once, updates balance, and saves active user-owned template.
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
      expect(alice.coordinator.pendingCount, 0);
      expect(
        (await alice.accounts.getAccountById(aliceBoc.id))!.balanceMinor,
        1000000 - 150000,
      );

      final List<LearnedSmsTemplate> aliceTemplates = await alice.templates
          .getActiveTemplatesForBank(SmsBankFormat.bankOfCeylon.name);
      expect(aliceTemplates, hasLength(1));
      expect(aliceTemplates.single.ownerUserId, 'user_alice');
      expect(aliceTemplates.single.associatedAccountId, aliceBoc.id);
      expect(aliceTemplates.single.bankFormat, SmsBankFormat.bankOfCeylon.name);
      expect(
        aliceTemplates.single.lifecycleStatus,
        LearnedTemplateLifecycleStatus.active,
      );
      expect(aliceTemplates.single.approvedAt, isNotNull);

      // 4. Genuine new transaction in the SAME approved BOC structure arrives ->
      //    recognised automatically (NOT held as unsupported format!).
      alice.source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_alice_new_fmt_2',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body:
              'BOC Alert: Your account was debited LKR 2,250.00 at Cargills '
              'Food City on 25/12/2026. Avl Bal LKR 6,250.00.',
          receivedAt: baseTime.add(const Duration(minutes: 15)),
          exactFingerprint: 'fp_alice_new_fmt_2',
        ),
        emitLiveEvent: false,
      );
      await alice.coordinator.syncPendingQueue();

      expect(alice.coordinator.queueDiagnostics.rejectedIncomingCount, 0);
      expect(alice.coordinator.pendingCount, 1);
      final PendingSmsTransaction secondPending =
          alice.coordinator.pendingTransactions.single;
      expect(secondPending.amountMinor, 225000);
      expect(secondPending.parsingSource, SmsParsingSource.learnedTemplate);
      expect(secondPending.templateId, aliceTemplates.single.id);
      expect(secondPending.isPossibleDuplicate, isFalse);

      // Confirm second transaction -> balance updates cleanly.
      expect(
        await alice.coordinator.confirmPendingTransaction(
          pending: secondPending,
          account: (await alice.accounts.getAccountById(aliceBoc.id))!,
          transactionType: TransactionDirection.debit,
          amountMinor: secondPending.amountMinor,
          description: secondPending.description,
          category: TransactionCategory.bills,
          occurredAt: secondPending.occurredAt,
        ),
        isTrue,
      );
      expect(
        (await alice.accounts.getAccountById(aliceBoc.id))!.balanceMinor,
        1000000 - 150000 - 225000,
      );

      // 5. Duplicate transaction in the SAME approved format (identical amount
      //    and unchanged resulting balance) -> still flagged as Possible Duplicate!
      alice.source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_alice_new_fmt_2_dup',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body:
              'BOC Alert: Your account was debited LKR 2,250.00 at Cargills '
              'Food City on 25/12/2026. Avl Bal LKR 6,250.00.',
          receivedAt: baseTime.add(const Duration(minutes: 17)),
          exactFingerprint: 'fp_alice_new_fmt_2_dup',
        ),
        emitLiveEvent: false,
      );
      await alice.coordinator.syncPendingQueue();
      expect(alice.coordinator.queueDiagnostics.rejectedIncomingCount, 0);
      expect(alice.coordinator.pendingCount, 1);
      expect(
        alice.coordinator.pendingTransactions.single.isPossibleDuplicate,
        isTrue,
      );
      // Dismiss duplicate so balance stays exact.
      await alice.coordinator.dismissPendingTransaction(
        alice.coordinator.pendingTransactions.single.id,
      );
      expect(
        (await alice.accounts.getAccountById(aliceBoc.id))!.balanceMinor,
        1000000 - 150000 - 225000,
      );

      // 6. Structure-specific check (NOT a blanket sender rule):
      //    A completely different unsupported BOC structure is still held!
      alice.source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_alice_other_struct',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body:
              'BOC Notice: Card purchase LKR 900.00 paid via Tap2Pay. '
              'Ref #TP991.',
          receivedAt: baseTime.add(const Duration(minutes: 30)),
          exactFingerprint: 'fp_alice_other_struct',
        ),
        emitLiveEvent: false,
      );
      await alice.coordinator.syncPendingQueue();
      expect(alice.coordinator.pendingCount, 0);
      expect(alice.coordinator.queueDiagnostics.rejectedIncomingCount, 1);
      expect(
        alice
            .coordinator
            .queueDiagnostics
            .rejectedIncomingItems
            .single
            .rejectionReason,
        NativeIncomingRejectionReason.unsupportedBankFormat,
      );
    });

    test('dismissing a confirmed format-mismatch pending item does NOT create a transaction or save a template', () async {
      final SharedInMemoryTemplateStore sharedStore =
          SharedInMemoryTemplateStore();
      const Account aliceBoc = Account(
        id: 'acc_alice_boc_dismiss',
        name: 'Bank of Ceylon',
        subtitle: 'Savings',
        color: Color(0xFFD97706),
        balanceMinor: 500000,
        currency: Currency.lkr,
      );
      final alice = createUserHarness(
        ownerUserId: 'user_alice',
        sharedTemplateStore: sharedStore,
        initialAccount: aliceBoc,
      );
      addTearDown(() async {
        alice.coordinator.dispose();
        await alice.source.dispose();
      });

      await alice.coordinator.initialize();
      alice.source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_dismiss_fmt',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body:
              'BOC Alert: Your account was debited LKR 1,200.00 at Arpico '
              'on 25/12/2026. Avl Bal LKR 3,800.00.',
          receivedAt: baseTime,
          exactFingerprint: 'fp_dismiss_fmt',
        ),
        emitLiveEvent: false,
      );
      await alice.coordinator.syncPendingQueue();
      final RejectedIncomingQueueItem held =
          alice.coordinator.queueDiagnostics.rejectedIncomingItems.single;
      expect(
        await alice.coordinator.confirmHeldFormatMismatchItem(held),
        isTrue,
      );
      expect(alice.coordinator.pendingCount, 1);

      // User dismisses instead of confirming -> no transaction, no template!
      await alice.coordinator.dismissPendingTransaction(
        alice.coordinator.pendingTransactions.single.id,
      );
      expect(await alice.transactions.getTransactions(), isEmpty);
      expect(await alice.templates.getTemplates(), isEmpty);
      expect(sharedStore.allItems, isEmpty);
    });

    test('enforces backend/repository user ownership isolation: User B cannot read, match, or mutate User A templates on a shared backing store', () async {
      final SharedInMemoryTemplateStore sharedStore =
          SharedInMemoryTemplateStore();
      const Account aliceBoc = Account(
        id: 'acc_alice_boc',
        name: 'Bank of Ceylon',
        subtitle: 'Savings',
        color: Color(0xFFD97706),
        balanceMinor: 1000000,
        currency: Currency.lkr,
      );
      const Account bobBoc = Account(
        id: 'acc_bob_boc',
        name: 'Bank of Ceylon',
        subtitle: 'Savings',
        color: Color(0xFFD97706),
        balanceMinor: 800000,
        currency: Currency.lkr,
      );

      final alice = createUserHarness(
        ownerUserId: 'user_alice',
        sharedTemplateStore: sharedStore,
        initialAccount: aliceBoc,
      );
      final bob = createUserHarness(
        ownerUserId: 'user_bob',
        sharedTemplateStore: sharedStore,
        initialAccount: bobBoc,
      );
      addTearDown(() async {
        alice.coordinator.dispose();
        bob.coordinator.dispose();
        await alice.source.dispose();
        await bob.source.dispose();
      });

      await alice.coordinator.initialize();
      await bob.coordinator.initialize();

      const String newBocFormat1 =
          'BOC Alert: Your account was debited LKR 1,500.00 at Keells '
          'Super on 25/12/2026. Avl Bal LKR 8,500.00.';
      const String newBocFormat2 =
          'BOC Alert: Your account was debited LKR 3,000.00 at Glomark '
          'on 25/12/2026. Avl Bal LKR 5,000.00.';

      // Alice confirms the new BOC format.
      alice.source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_iso_alice_1',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body: newBocFormat1,
          receivedAt: baseTime,
          exactFingerprint: 'fp_iso_alice_1',
        ),
        emitLiveEvent: false,
      );
      await alice.coordinator.syncPendingQueue();
      expect(
        await alice.coordinator.confirmHeldFormatMismatchItem(
          alice.coordinator.queueDiagnostics.rejectedIncomingItems.single,
        ),
        isTrue,
      );
      final PendingSmsTransaction alicePending =
          alice.coordinator.pendingTransactions.single;
      expect(
        await alice.coordinator.confirmPendingTransaction(
          pending: alicePending,
          account: aliceBoc,
          transactionType: TransactionDirection.debit,
          amountMinor: alicePending.amountMinor,
          description: alicePending.description,
          category: TransactionCategory.bills,
          occurredAt: alicePending.occurredAt,
        ),
        isTrue,
      );

      final LearnedSmsTemplate aliceTemplate =
          (await alice.templates.getActiveTemplatesForBank(
            SmsBankFormat.bankOfCeylon.name,
          )).single;
      expect(aliceTemplate.ownerUserId, 'user_alice');

      // 1. Repository-level isolation: Bob cannot read Alice's template by list,
      //    active bank lookup, ID, or fingerprint.
      expect(await bob.templates.getTemplates(), isEmpty);
      expect(
        await bob.templates.getActiveTemplatesForBank(
          SmsBankFormat.bankOfCeylon.name,
        ),
        isEmpty,
      );
      expect(await bob.templates.getById(aliceTemplate.id), isNull);
      expect(
        await bob.templates.getByFingerprint(aliceTemplate.templateFingerprint),
        isNull,
      );

      // 2. Repository-level write protection: Bob cannot mutate Alice's template
      //    or insert a template stamped with Alice's ownerUserId.
      expect(
        await bob.templates.transitionLifecycle(
          id: aliceTemplate.id,
          nextStatus: LearnedTemplateLifecycleStatus.retired,
          timestamp: baseTime.add(const Duration(minutes: 5)),
        ),
        isFalse,
      );
      expect(
        await bob.templates.updateSpecJson(
          id: aliceTemplate.id,
          extractionSpecJson: '{}',
          timestamp: baseTime.add(const Duration(minutes: 5)),
        ),
        isFalse,
      );
      await expectLater(
        () => bob.templates.insertIfAbsent(
          aliceTemplate.copyWith(id: 'forged_cross_user_id'),
        ),
        throwsArgumentError,
      );
      // Verify Alice's template is completely untouched.
      final LearnedSmsTemplate? aliceAfterAttack = await alice.templates
          .getById(aliceTemplate.id);
      expect(aliceAfterAttack, isNotNull);
      expect(
        aliceAfterAttack!.lifecycleStatus,
        LearnedTemplateLifecycleStatus.active,
      );

      // 3. Pipeline-level isolation: When the exact same BOC format arrives for
      //    Bob, Bob MUST NOT recognise it via Alice's template — it is held!
      bob.source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_iso_bob_1',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body: newBocFormat2,
          receivedAt: baseTime.add(const Duration(minutes: 10)),
          exactFingerprint: 'fp_iso_bob_1',
        ),
        emitLiveEvent: false,
      );
      await bob.coordinator.syncPendingQueue();
      expect(bob.coordinator.pendingCount, 0);
      expect(bob.coordinator.queueDiagnostics.rejectedIncomingCount, 1);
      expect(
        bob
            .coordinator
            .queueDiagnostics
            .rejectedIncomingItems
            .single
            .rejectionReason,
        NativeIncomingRejectionReason.unsupportedBankFormat,
      );

      // 4. Bob can independently confirm and learn his own isolated copy of the
      //    same format without colliding with Alice's template.
      expect(
        await bob.coordinator.confirmHeldFormatMismatchItem(
          bob.coordinator.queueDiagnostics.rejectedIncomingItems.single,
        ),
        isTrue,
      );
      final PendingSmsTransaction bobPending =
          bob.coordinator.pendingTransactions.single;
      expect(
        await bob.coordinator.confirmPendingTransaction(
          pending: bobPending,
          account: bobBoc,
          transactionType: TransactionDirection.debit,
          amountMinor: bobPending.amountMinor,
          description: bobPending.description,
          category: TransactionCategory.bills,
          occurredAt: bobPending.occurredAt,
        ),
        isTrue,
      );

      final LearnedSmsTemplate bobTemplate =
          (await bob.templates.getActiveTemplatesForBank(
            SmsBankFormat.bankOfCeylon.name,
          )).single;
      expect(bobTemplate.ownerUserId, 'user_bob');
      expect(bobTemplate.associatedAccountId, bobBoc.id);
      expect(bobTemplate.id, isNot(aliceTemplate.id));
      expect(sharedStore.allItems, hasLength(2));
    });
  });
}
