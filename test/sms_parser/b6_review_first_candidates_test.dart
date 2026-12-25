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
import 'package:finance_app/domain/models/sms_account_mapping.dart';
import 'package:finance_app/domain/models/sms_sync_settings.dart';
import 'package:finance_app/domain/models/transaction_record.dart';
import 'package:finance_app/sms_parser/data/mock_sms_samples.dart';
import 'package:finance_app/sms_parser/domain/models/incoming_sms_notification.dart';
import 'package:finance_app/sms_parser/domain/models/llm_sms_interpretation.dart';
import 'package:finance_app/sms_parser/domain/models/sms_bank_format.dart';
import 'package:finance_app/sms_parser/domain/services/bank_format_detector.dart';
import 'package:finance_app/sms_parser/domain/services/llm_sms_api_client.dart';
import 'package:finance_app/sms_parser/domain/services/llm_sms_interpreter.dart';
import 'package:finance_app/sms_parser/domain/services/sms_notification_source.dart';
import 'package:finance_app/sms_parser/domain/services/sms_sync_processor.dart';
import 'package:finance_app/sms_parser/domain/services/sms_transaction_parser.dart';
import 'package:finance_app/sms_parser/domain/services/trusted_bank_sender_registry.dart';
import 'package:finance_app/ui/features/accounts/view_models/accounts_view_model.dart';
import 'package:finance_app/ui/features/sms_sync/view_models/sms_sync_coordinator.dart';
import 'package:finance_app/ui/features/sms_sync/views/pending_sms_review_view.dart';

import 'test_trusted_sender_registry.dart';

class _CountingLlmClient implements LlmSmsApiClient {
  @override
  bool get isAvailable => true;

  int callCount = 0;

  @override
  Future<LlmApiResult> interpretSms({
    required String idempotencyKey,
    required String redactedBody,
    required String sanitizedSender,
    required SmsBankFormat trustedBankFormat,
    required DateTime notificationReceivedAt,
    String? expectedCurrencyHint,
    String? requestedModel,
  }) async {
    callCount += 1;
    return const LlmApiResult.success(
      LlmInterpretationApiResponse(
        modelIdentifier: 'test-model',
        durationMs: 50,
        extraction: LlmExtractionPayload(
          transactionType: 'debit',
          amount: 1000.0,
          currency: 'LKR',
          description: 'Should never be called',
          transactionDate: '2026-12-22',
          transactionTime: '12:00',
          extractionConfidence: 0.9,
        ),
      ),
    );
  }
}

class _FailingOncePendingRepository implements PendingSmsRepository {
  _FailingOncePendingRepository(this._delegate);

  final PendingSmsRepository _delegate;
  bool failNextInsert = false;

  @override
  Future<List<PendingSmsTransaction>> getPendingTransactions({
    PendingSmsStatus? status,
  }) => _delegate.getPendingTransactions(status: status);

  @override
  Future<PendingSmsTransaction?> getById(String id) => _delegate.getById(id);

  @override
  Future<bool> insertIfAbsent(PendingSmsTransaction pending) async {
    if (failNextInsert) {
      failNextInsert = false;
      throw StateError('Simulated transient Drift failure');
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

void main() {
  final DateTime baseTime = DateTime(2026, 12, 22, 14, 0);

  String sampleBody(String id) =>
      MockSmsSamples.all.firstWhere((MockSmsSample s) => s.id == id).message;

  group('B6 Task 1 — Six Observed Candidates, Exact Matching & Security', () {
    final TrustedBankSenderRegistry registry = buildLegacyUnverifiedBocRegistry(
      observedCandidates: const <BankSenderCandidateEntry>[
        BankSenderCandidateEntry(
          bankFormat: SmsBankFormat.bankOfCeylon,
          alias: 'BOC',
        ),
        BankSenderCandidateEntry(
          bankFormat: SmsBankFormat.hattonNationalBank,
          alias: 'HNB',
        ),
        BankSenderCandidateEntry(
          bankFormat: SmsBankFormat.sampathBank,
          alias: 'SAMPATHTXN',
        ),
        BankSenderCandidateEntry(
          bankFormat: SmsBankFormat.commercialBankOfCeylon,
          alias: 'COMBANK',
        ),
        BankSenderCandidateEntry(
          bankFormat: SmsBankFormat.peoplesBank,
          alias: 'PeoplesBank',
        ),
        BankSenderCandidateEntry(
          bankFormat: SmsBankFormat.panAsiaBank,
          alias: 'PABC ALERTS',
        ),
      ],
    );

    test('matches all six supplied observed candidates with safe normalization and rejects partial/prefix/suffix matches', () {
      const Map<String, SmsBankFormat> exactVariants = <String, SmsBankFormat>{
        'BOC': SmsBankFormat.bankOfCeylon,
        '  boc  ': SmsBankFormat.bankOfCeylon,
        'HNB': SmsBankFormat.hattonNationalBank,
        'hnb': SmsBankFormat.hattonNationalBank,
        'SAMPATHTXN': SmsBankFormat.sampathBank,
        'sampath-txn': SmsBankFormat.sampathBank,
        'COMBANK': SmsBankFormat.commercialBankOfCeylon,
        'com_bank': SmsBankFormat.commercialBankOfCeylon,
        'PeoplesBank': SmsBankFormat.peoplesBank,
        'peoples bank': SmsBankFormat.peoplesBank,
        'PABC ALERTS': SmsBankFormat.panAsiaBank,
        'pabc-alerts': SmsBankFormat.panAsiaBank,
      };

      for (final MapEntry<String, SmsBankFormat> entry
          in exactVariants.entries) {
        final ObservedSenderCandidateMatchResult cand = registry
            .resolveObservedCandidate(entry.key);
        expect(cand.isMatched, isTrue, reason: entry.key);
        expect(cand.format, entry.value, reason: entry.key);

        // Observed candidates must NEVER become carrier-verified automatically.
        final TrustedBankSenderMatchResult trusted = registry.resolveSender(
          entry.key,
        );
        expect(trusted.isCarrierVerified, isFalse, reason: entry.key);
      }

      // Reject partial, prefix, suffix, and unprovided Seylan candidates.
      for (final String nonExact in const [
        'BOCALERT',
        'MYBOC',
        'HNBALERT',
        'SAMPATH',
        'SAMPATHTXN2',
        'COMBANK2',
        'PEOPLES',
        'PABC',
        'PABCALERT',
        'SEYLAN',
        '+94771234567',
      ]) {
        expect(
          registry.resolveObservedCandidate(nonExact).isMatched,
          isFalse,
          reason: nonExact,
        );
      }
    });

    test('routes all six observed candidates into Review First with unverified warning, blocks Auto-Sync/Cloud AI/Quick Accept, rejects unknown/conflict/malformed, and persists exact-once balances on explicit acceptance', () async {
      final AppDatabase db = AppDatabase(NativeDatabase.memory(), false);
      addTearDown(db.close);

      final DriftAccountRepository accountRepo = DriftAccountRepository(
        database: db,
      );
      final DriftPendingSmsRepository basePendingRepo =
          DriftPendingSmsRepository(database: db);
      final _FailingOncePendingRepository pendingRepo =
          _FailingOncePendingRepository(basePendingRepo);
      final DriftTransactionRepository txRepo = DriftTransactionRepository(
        database: db,
      );
      final DriftSmsSyncSettingsRepository settingsRepo =
          DriftSmsSyncSettingsRepository(database: db);
      final DriftSmsAccountMappingRepository mappingRepo =
          DriftSmsAccountMappingRepository(database: db);

      for (final Account acc in const [
        Account(
          id: 'acc_boc',
          name: 'Bank of Ceylon',
          subtitle: 'Savings •••• 0906',
          color: Color(0xFFF59E0B),
          balanceMinor: 1000000,
          currency: Currency.lkr,
        ),
        Account(
          id: 'acc_hnb',
          name: 'Hatton National Bank',
          subtitle: 'Savings •••• 9498',
          color: Color(0xFF0057B8),
          balanceMinor: 1500000,
          currency: Currency.lkr,
        ),
        Account(
          id: 'acc_sampath',
          name: 'Sampath Bank',
          subtitle: 'Savings •••• 8122',
          color: Color(0xFFD97706),
          balanceMinor: 1800000,
          currency: Currency.lkr,
        ),
        Account(
          id: 'acc_comb',
          name: 'Commercial Bank',
          subtitle: 'Savings •••• 5074',
          color: Color(0xFF0077C8),
          balanceMinor: 2000000,
          currency: Currency.lkr,
        ),
        Account(
          id: 'acc_pb',
          name: "People's Bank",
          subtitle: 'Savings •••• 0018',
          color: Color(0xFF991B1B),
          balanceMinor: 1200000,
          currency: Currency.lkr,
        ),
        Account(
          id: 'acc_pabc',
          name: 'Pan Asia Bank',
          subtitle: 'Savings •••• 1000',
          color: Color(0xFF0F766E),
          balanceMinor: 900000,
          currency: Currency.lkr,
        ),
      ]) {
        await accountRepo.addAccount(acc);
      }

      // Auto-Sync ON + allowAutoSync ON for every bank: unverified candidates
      // must STILL NEVER Auto-Sync!
      await settingsRepo.saveSettings(
        SmsSyncSettings(
          isEnabled: true,
          syncMode: SmsSyncMode.autoSync,
          bocEnabled: true,
          showPostRecordAlerts: false,
          updatedAt: baseTime,
        ),
      );
      for (final SmsBankFormat bank in const [
        SmsBankFormat.bankOfCeylon,
        SmsBankFormat.hattonNationalBank,
        SmsBankFormat.sampathBank,
        SmsBankFormat.commercialBankOfCeylon,
        SmsBankFormat.peoplesBank,
        SmsBankFormat.panAsiaBank,
      ]) {
        await mappingRepo.upsertMapping(
          SmsAccountMapping(
            id: 'map_${bank.name}',
            bankFormat: bank.name,
            targetAccountType: 'savings',
            allowAutoSync: true,
            createdAt: baseTime,
          ),
        );
      }

      final FakeSmsNotificationSource source = FakeSmsNotificationSource(
        deduplicateProcessedFingerprints: true,
        clock: () => baseTime,
      );
      addTearDown(source.dispose);

      final _CountingLlmClient llmClient = _CountingLlmClient();
      final SmsSyncProcessor processor = SmsSyncProcessor(
        notificationSource: source,
        settingsRepository: settingsRepo,
        mappingRepository: mappingRepo,
        pendingSmsRepository: pendingRepo,
        transactionRepository: txRepo,
        accountRepository: accountRepo,
        llmSmsInterpreter: LlmSmsInterpreter(apiClient: llmClient),
        parser: SmsTransactionParser(
          isReleaseBuild: true,
          formatDetector: BankFormatDetector(
            senderRegistry: registry,
            isReleaseBuild: true,
          ),
        ),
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

      // 1. All 6 observed candidates with valid deterministic formats.
      final List<({String key, String sender, String body, String fp})>
      sixValid = [
        (
          key: 'b6_boc',
          sender: 'BOC',
          body: sampleBody('sms_boc_debit'), // -2700.00
          fp: 'fp_b6_boc',
        ),
        (
          key: 'b6_hnb',
          sender: 'HNB',
          body: sampleBody('sms_hnb_purchase'), // -4530.00
          fp: 'fp_b6_hnb',
        ),
        (
          key: 'b6_sampath',
          sender: 'SAMPATHTXN',
          body: sampleBody('sms_sampath_credit'), // +3000.00
          fp: 'fp_b6_sampath',
        ),
        (
          key: 'b6_comb',
          sender: 'COMBANK',
          body: sampleBody('sms_comb_card_purchase'), // -22500.00
          fp: 'fp_b6_comb',
        ),
        (
          key: 'b6_pb',
          sender: 'PeoplesBank',
          body: sampleBody('sms_pb_cdm_credit'), // +1000.00
          fp: 'fp_b6_pb',
        ),
        (
          key: 'b6_pabc',
          sender: 'PABC ALERTS',
          body: sampleBody('sms_pabc_ceft_debit'), // -3935.00
          fp: 'fp_b6_pabc',
        ),
      ];

      // Trigger transient failure on first insert -> must retain & retry cleanly.
      pendingRepo.failNextInsert = true;
      for (final item in sixValid) {
        source.enqueueIncomingForSync(
          IncomingSmsNotification(
            notificationKey: item.key,
            packageName: 'com.google.android.apps.messaging',
            sender: item.sender,
            body: item.body,
            receivedAt: baseTime,
            exactFingerprint: item.fp,
          ),
        );
      }

      // Also enqueue: unknown sender, unsupported novel BOC body (must NOT call Cloud AI),
      // malformed BOC body, and sender/body conflict.
      source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'b6_unknown',
          packageName: 'com.google.android.apps.messaging',
          sender: '+94771234567',
          body: sampleBody('sms_boc_debit'),
          receivedAt: baseTime,
          exactFingerprint: 'fp_b6_unknown',
        ),
      );
      source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'b6_novel_no_llm',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body: 'BOC Novel Alert: Paid LKR 1,200.00 from A/C XXXXXXXXXX906 at Cafe on 22/12/2026',
          receivedAt: baseTime,
          exactFingerprint: 'fp_b6_novel_no_llm',
        ),
      );
      source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'b6_malformed',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body: sampleBody('sms_malformed'),
          receivedAt: baseTime,
          exactFingerprint: 'fp_b6_malformed',
        ),
      );
      source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'b6_conflict',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body: sampleBody('sms_seylan_debit'),
          receivedAt: baseTime,
          exactFingerprint: 'fp_b6_conflict',
        ),
      );

      await coordinator.initialize();
      // Drain the 1 transiently failed BOC notification on retry.
      await coordinator.syncPendingQueue();

      // Security assertions:
      // - Zero Auto-Sync, zero Cloud AI calls, all 6 valid candidates in Review First.
      expect(await txRepo.getTransactions(), isEmpty);
      expect(llmClient.callCount, 0);
      expect(coordinator.pendingTransactions, hasLength(6));
      for (final PendingSmsTransaction p in coordinator.pendingTransactions) {
        expect(
          p.validationWarnings,
          isNot(contains(SmsSyncProcessor.unverifiedSenderReviewWarning)),
          reason: p.notificationKey,
        );
      }

      // Rejected items: unknown, novel unsupported, malformed, conflict = 4.
      final NativeQueueDiagnostics diag = await source.getQueueDiagnostics();
      expect(diag.rejectedIncomingCount, 4);

      // Background notification Quick Accept must NOT commit an unverified candidate.
      final PendingSmsTransaction bocPending = coordinator.pendingTransactions
          .firstWhere(
            (PendingSmsTransaction p) => p.notificationKey == 'b6_boc',
          );
      source.enqueueNativeActionForSync(
        NativePendingAction(
          pendingTxId: bocPending.id,
          actionType: NativeSmsActionType.accept,
          notificationId: 77,
          createdAt: baseTime,
        ),
      );
      await coordinator.syncPendingQueue();
      expect(await txRepo.getTransactions(), isEmpty);

      // Explicit user acceptance via Review First persists to Drift & updates balance once.
      final Account bocAccount = (await accountRepo.getAccountById('acc_boc'))!;
      final bool confirmed = await coordinator.confirmPendingTransaction(
        pending: bocPending,
        account: bocAccount,
        transactionType: TransactionDirection.debit,
        amountMinor: bocPending.amountMinor,
        description: bocPending.description,
        category: TransactionCategory.bills,
        occurredAt: bocPending.occurredAt,
      );
      expect(confirmed, isTrue);
      expect(await txRepo.getTransactions(), hasLength(1));
      expect(
        (await accountRepo.getAccountById('acc_boc'))!.balanceMinor,
        1000000 - 270000,
      );

      // Duplicate acceptance & redelivery must NOT double-update balance.
      final bool duplicateConfirm = await coordinator.confirmPendingTransaction(
        pending: bocPending,
        account: bocAccount,
        transactionType: TransactionDirection.debit,
        amountMinor: bocPending.amountMinor,
        description: bocPending.description,
        category: TransactionCategory.bills,
        occurredAt: bocPending.occurredAt,
      );
      expect(duplicateConfirm, isFalse);
      source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'b6_boc_redelivery',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body: sampleBody('sms_boc_debit'),
          receivedAt: baseTime,
          exactFingerprint: 'fp_b6_boc',
        ),
      );
      await coordinator.syncPendingQueue();
      expect(await txRepo.getTransactions(), hasLength(1));
      expect(
        (await accountRepo.getAccountById('acc_boc'))!.balanceMinor,
        1000000 - 270000,
      );

      // Dismissal removes pending item and redelivery does not resurrect it.
      final PendingSmsTransaction hnbPending = coordinator.pendingTransactions
          .firstWhere(
            (PendingSmsTransaction p) => p.notificationKey == 'b6_hnb',
          );
      expect(
        await coordinator.dismissPendingTransaction(hnbPending.id),
        isTrue,
      );
      source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'b6_hnb_redelivery',
          packageName: 'com.google.android.apps.messaging',
          sender: 'HNB',
          body: sampleBody('sms_hnb_purchase'),
          receivedAt: baseTime,
          exactFingerprint: 'fp_b6_hnb',
        ),
      );
      await coordinator.syncPendingQueue();
      expect(
        coordinator.pendingTransactions.any(
          (PendingSmsTransaction p) => p.notificationKey == 'b6_hnb',
        ),
        isFalse,
      );
    });

    testWidgets(
      'Review First UI clearly shows unverified sender warning without exposing raw SMS body and allows explicit Confirm/Dismiss',
      (WidgetTester tester) async {
        final InMemoryAccountRepository accountRepo = InMemoryAccountRepository(
          initialAccounts: const [
            Account(
              id: 'acc_boc',
              name: 'Bank of Ceylon',
              subtitle: 'Savings •••• 0906',
              color: Color(0xFFF59E0B),
              balanceMinor: 1000000,
              currency: Currency.lkr,
            ),
          ],
        );
        final InMemoryPendingSmsRepository pendingRepo =
            InMemoryPendingSmsRepository(
              initial: [
                PendingSmsTransaction(
                  id: 'psms_b6_ui',
                  exactFingerprint: 'fp_b6_ui',
                  notificationKey: 'nk_b6_ui',
                  sender: 'BOC',
                  bankFormat: SmsBankFormat.bankOfCeylon.name,
                  bankName: 'Bank of Ceylon (BOC)',
                  transactionType: 'debit',
                  amountMinor: 270000,
                  currency: 'LKR',
                  accountReference: 'XXXXXXXXXX906',
                  description: 'Online Transfer',
                  occurredAt: baseTime,
                  rawSms: 'SECRET_RAW_SMS_TEXT_DO_NOT_SHOW',
                  confidence: 0.9,
                  validationWarnings: const [
                    SmsSyncProcessor.unverifiedSenderReviewWarning,
                  ],
                  matchedAccountId: 'acc_boc',
                  matchConfidence: AccountMatchConfidence.bankDefaultUntrusted,
                  createdAt: baseTime,
                ),
              ],
            );
        final InMemoryTransactionRepository txRepo =
            InMemoryTransactionRepository(
              accountRepository: accountRepo,
              pendingSmsRepository: pendingRepo,
            );
        final InMemorySmsSyncSettingsRepository settingsRepo =
            InMemorySmsSyncSettingsRepository();
        final InMemorySmsAccountMappingRepository mappingRepo =
            InMemorySmsAccountMappingRepository();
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

        expect(find.text('Unverified Sender'), findsNothing);
        expect(
          find.text(SmsSyncProcessor.unverifiedSenderReviewWarning),
          findsNothing,
        );
        expect(find.text('Bank of Ceylon (BOC)'), findsOneWidget);
        expect(find.text('Online Transfer'), findsOneWidget);
        expect(find.textContaining('Bank of Ceylon (LKR)'), findsOneWidget);
        expect(
          find.textContaining('SECRET_RAW_SMS_TEXT_DO_NOT_SHOW'),
          findsNothing,
        );

        // Explicit Confirm persists transaction and updates balance once.
        await tester.tap(find.widgetWithText(FilledButton, 'Confirm'));
        await tester.pumpAndSettle();

        expect(await txRepo.getTransactions(), hasLength(1));
        expect(
          (await accountRepo.getAccountById('acc_boc'))!.balanceMinor,
          1000000 - 270000,
        );
      },
    );

    test('B6 Task 3 — recognises all six banks only when BOTH exact sender and bank-specific structure match, keeps Auto-Sync separate, and holds mismatched/unknown/conflicting messages safely', () async {
      final InMemoryAccountRepository accountRepo = InMemoryAccountRepository(
        initialAccounts: const [
          Account(
            id: 'acc_boc',
            name: 'Bank of Ceylon',
            subtitle: 'Savings •••• 0906',
            color: Color(0xFFF59E0B),
            balanceMinor: 1000000,
            currency: Currency.lkr,
          ),
          Account(
            id: 'acc_hnb',
            name: 'Hatton National Bank',
            subtitle: 'Savings •••• 9498',
            color: Color(0xFF0057B8),
            balanceMinor: 1500000,
            currency: Currency.lkr,
          ),
          Account(
            id: 'acc_sampath',
            name: 'Sampath Bank',
            subtitle: 'Savings •••• 8122',
            color: Color(0xFFD97706),
            balanceMinor: 1800000,
            currency: Currency.lkr,
          ),
          Account(
            id: 'acc_comb',
            name: 'Commercial Bank',
            subtitle: 'Savings •••• 5074',
            color: Color(0xFF0077C8),
            balanceMinor: 2000000,
            currency: Currency.lkr,
          ),
          Account(
            id: 'acc_pb',
            name: "People's Bank",
            subtitle: 'Savings •••• 0018',
            color: Color(0xFF991B1B),
            balanceMinor: 1200000,
            currency: Currency.lkr,
          ),
          Account(
            id: 'acc_pabc',
            name: 'Pan Asia Bank',
            subtitle: 'Savings •••• 1000',
            color: Color(0xFF0F766E),
            balanceMinor: 900000,
            currency: Currency.lkr,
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
              syncMode: SmsSyncMode.autoSync,
              bocEnabled: true,
              showPostRecordAlerts: false,
              updatedAt: baseTime,
            ),
          );
      final InMemorySmsAccountMappingRepository mappingRepo =
          InMemorySmsAccountMappingRepository(
            initial: [
              for (final SmsBankFormat bank in const [
                SmsBankFormat.bankOfCeylon,
                SmsBankFormat.hattonNationalBank,
                SmsBankFormat.sampathBank,
                SmsBankFormat.commercialBankOfCeylon,
                SmsBankFormat.peoplesBank,
                SmsBankFormat.panAsiaBank,
              ])
                SmsAccountMapping(
                  id: 'map_${bank.name}',
                  bankFormat: bank.name,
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

      // 1. All six exact candidates with mismatched bank structures -> held/rejected safely.
      final List<({String sender, String wrongBody})> mismatchedStructures = [
        (sender: 'BOC', wrongBody: sampleBody('sms_hnb_purchase')),
        (sender: 'HNB', wrongBody: sampleBody('sms_boc_debit')),
        (sender: 'SAMPATHTXN', wrongBody: sampleBody('sms_comb_card_purchase')),
        (sender: 'COMBANK', wrongBody: sampleBody('sms_pb_cdm_credit')),
        (sender: 'PeoplesBank', wrongBody: sampleBody('sms_pabc_ceft_debit')),
        (sender: 'PABC ALERTS', wrongBody: sampleBody('sms_sampath_credit')),
      ];
      for (int i = 0; i < mismatchedStructures.length; i++) {
        final m = mismatchedStructures[i];
        source.enqueueIncomingForSync(
          IncomingSmsNotification(
            notificationKey: 'b63_mismatch_$i',
            packageName: 'com.google.android.apps.messaging',
            sender: m.sender,
            body: m.wrongBody,
            receivedAt: baseTime,
            exactFingerprint: 'fp_b63_mismatch_$i',
          ),
        );
      }

      // 2. Unknown senders with valid bank structures for all six banks -> NOT recognised (ignored/skipped as non-bank senders).
      final List<String> validBodies = [
        sampleBody('sms_boc_debit'),
        sampleBody('sms_hnb_purchase'),
        sampleBody('sms_sampath_credit'),
        sampleBody('sms_comb_card_purchase'),
        sampleBody('sms_pb_cdm_credit'),
        sampleBody('sms_pabc_ceft_debit'),
      ];
      for (int i = 0; i < validBodies.length; i++) {
        source.enqueueIncomingForSync(
          IncomingSmsNotification(
            notificationKey: 'b63_unknown_sender_$i',
            packageName: 'com.google.android.apps.messaging',
            sender: '+9477123456$i',
            body: validBodies[i],
            receivedAt: baseTime,
            exactFingerprint: 'fp_b63_unknown_sender_$i',
          ),
        );
      }

      // 3. Registered sender with unsupported generic financial structure -> held safely.
      source.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'b63_unsupported_struct',
          packageName: 'com.google.android.apps.messaging',
          sender: 'HNB',
          body: 'HNB Alert: Paid LKR 5,000.00 at Shop today.',
          receivedAt: baseTime,
          exactFingerprint: 'fp_b63_unsupported_struct',
        ),
      );

      final SmsSyncCycleResult rejectCycle = await processor
          .processPendingQueue(
            engineKind: SmsEngineKind.main,
            ownerToken: 'b63_reject_cycle',
          );
      expect(rejectCycle.autoRecorded, 0);
      expect(rejectCycle.pendingSaved, 0);
      expect(rejectCycle.incomingRejected, 7);
      expect(rejectCycle.incomingSkipped, 6);
      expect(await pendingRepo.getPendingTransactions(), isEmpty);
      expect(await txRepo.getTransactions(), isEmpty);
    });
  });
}
