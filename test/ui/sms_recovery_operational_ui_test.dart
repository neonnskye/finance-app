import 'dart:convert';
import 'dart:io';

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
import 'package:finance_app/domain/models/sms_parsing_provenance.dart';
import 'package:finance_app/domain/models/transaction_record.dart';
import 'package:finance_app/sms_parser/domain/models/llm_sms_interpretation.dart';
import 'package:finance_app/sms_parser/domain/services/llm_sms_api_client.dart';
import 'package:finance_app/sms_parser/domain/services/sms_notification_source.dart';
import 'package:finance_app/ui/core/theme/app_theme.dart';
import 'package:finance_app/ui/features/accounts/view_models/accounts_view_model.dart';
import 'package:finance_app/ui/features/sms_sync/view_models/sms_sync_coordinator.dart';
import 'package:finance_app/ui/features/sms_sync/views/pending_sms_review_view.dart';
import 'package:finance_app/ui/features/sms_sync/views/sms_sync_settings_view.dart';
import 'package:finance_app/ui/features/sms_sync/views/widgets/pending_sms_edit_sheet.dart';
import 'package:finance_app/ui/features/sms_sync/views/widgets/sms_parsing_provenance_badge.dart';
import 'package:finance_app/ui/features/transactions/views/widgets/transaction_form_sheet.dart';

import '../sms_parser/test_trusted_sender_registry.dart';

class _PassthroughHttpOverrides extends HttpOverrides {}

Widget _wrapWithApp(Widget home) {
  return MaterialApp(
    theme: buildAppTheme(
      colorScheme: fallbackColorScheme(brightness: Brightness.dark),
    ),
    home: home,
  );
}

void main() {
  final DateTime baseTime = DateTime(2026, 12, 20, 12, 0);

  group('Phase B4.4 — SMS Parsing Provenance Visibility', () {
    test('7,8. resolves deterministic, learned template with version/id, cloud LLM, and missing/malformed provenance safely', () {
      final SmsParsingProvenanceDisplay det =
          SmsParsingProvenanceDisplay.resolve(
            parsingSource: SmsParsingSource.deterministic,
          );
      expect(det.label, 'Built-in bank parser');
      expect(det.requiresManualReview, isFalse);

      final SmsParsingProvenanceDisplay learned =
          SmsParsingProvenanceDisplay.resolve(
            parsingSource: SmsParsingSource.learnedTemplate,
            templateId: 'tpl_boc_qr_01',
            templateVersion: 3,
          );
      expect(learned.label, 'Approved local template');
      expect(learned.detail, 'Template tpl_boc_qr_01 · v3');
      expect(learned.requiresManualReview, isFalse);

      final SmsParsingProvenanceDisplay llm =
          SmsParsingProvenanceDisplay.resolve(
            parsingSource: SmsParsingSource.cloudLlm,
            templateId: 'llm:deepseek-v4.1-flash',
            isPendingReview: true,
          );
      expect(llm.label, 'Cloud AI assisted');
      expect(llm.detail, 'Manual review required');
      expect(llm.requiresManualReview, isTrue);
      expect(llm.detail, isNot(contains('llm:')));

      // Missing provenance fails safely.
      final SmsParsingProvenanceDisplay missing =
          SmsParsingProvenanceDisplay.resolve(
            parsingSource: null,
            isPendingReview: true,
          );
      expect(missing.label, 'SMS source unavailable');
      expect(missing.requiresManualReview, isTrue);

      // Malformed/tampered provenance: llm: marker with deterministic source fails safe to Cloud AI!
      final SmsParsingProvenanceDisplay tampered =
          SmsParsingProvenanceDisplay.resolve(
            parsingSource: SmsParsingSource.deterministic,
            templateId: 'llm:deepseek-v4.1-flash',
            isPendingReview: true,
          );
      expect(tampered.label, 'Cloud AI assisted');
      expect(tampered.requiresManualReview, isTrue);

      // Malformed templateId with injection/whitespace is sanitized safely.
      final SmsParsingProvenanceDisplay malformedTemplate =
          SmsParsingProvenanceDisplay.resolve(
            parsingSource: SmsParsingSource.learnedTemplate,
            templateId: 'bad id \n <script>',
            templateVersion: -5,
          );
      expect(malformedTemplate.label, 'Approved local template');
      expect(malformedTemplate.detail, 'Approved local pattern');
    });

    testWidgets(
      '7,8. renders provenance badges in PendingSmsReviewView, PendingSmsEditSheet, and TransactionFormSheet',
      (WidgetTester tester) async {
        final Account bocAccount = const Account(
          id: 'acc_boc',
          name: 'BOC Savings',
          color: Color(0xFFF59E0B),
          balanceMinor: 5000000,
          currency: Currency.lkr,
        );
        final InMemoryAccountRepository accountRepo = InMemoryAccountRepository(
          initialAccounts: <Account>[bocAccount],
        );
        final AccountsViewModel accountsVm = AccountsViewModel(
          accountRepository: accountRepo,
        );
        addTearDown(accountsVm.dispose);
        await accountsVm.loadAccounts();

        final InMemoryPendingSmsRepository pendingRepo =
            InMemoryPendingSmsRepository();
        await pendingRepo.insertIfAbsent(
          PendingSmsTransaction(
            id: 'p_det',
            exactFingerprint: 'fp_p_det',
            notificationKey: 'nk_1',
            sender: SyntheticTestSenders.boc,
            bankFormat: 'bankOfCeylon',
            bankName: 'Bank of Ceylon',
            transactionType: 'debit',
            amountMinor: 150000,
            currency: 'LKR',
            description: 'Merchant Deterministic',
            occurredAt: baseTime,
            confidence: 0.98,
            matchedAccountId: 'acc_boc',
            parsingSource: SmsParsingSource.deterministic,
            createdAt: baseTime,
          ),
        );
        await pendingRepo.insertIfAbsent(
          PendingSmsTransaction(
            id: 'p_tpl',
            exactFingerprint: 'fp_p_tpl',
            notificationKey: 'nk_2',
            sender: SyntheticTestSenders.boc,
            bankFormat: 'bankOfCeylon',
            bankName: 'Bank of Ceylon',
            transactionType: 'debit',
            amountMinor: 250000,
            currency: 'LKR',
            description: 'Merchant Template',
            occurredAt: baseTime,
            confidence: 0.94,
            matchedAccountId: 'acc_boc',
            parsingSource: SmsParsingSource.learnedTemplate,
            templateId: 'tpl_boc_pos',
            templateVersion: 2,
            createdAt: baseTime,
          ),
        );
        await pendingRepo.insertIfAbsent(
          PendingSmsTransaction(
            id: 'p_llm',
            exactFingerprint: 'fp_p_llm',
            notificationKey: 'nk_3',
            sender: SyntheticTestSenders.boc,
            bankFormat: 'bankOfCeylon',
            bankName: 'Bank of Ceylon',
            transactionType: 'debit',
            amountMinor: 350000,
            currency: 'LKR',
            description: 'Merchant Cloud',
            occurredAt: baseTime,
            confidence: 0.91,
            matchedAccountId: 'acc_boc',
            parsingSource: SmsParsingSource.cloudLlm,
            templateId: 'llm:deepseek-v4.1-flash',
            createdAt: baseTime,
          ),
        );

        final FakeSmsNotificationSource source = FakeSmsNotificationSource(
          clock: () => baseTime,
        );
        addTearDown(source.dispose);
        final SmsSyncCoordinator coordinator = SmsSyncCoordinator(
          notificationSource: source,
          settingsRepository: InMemorySmsSyncSettingsRepository(),
          mappingRepository: InMemorySmsAccountMappingRepository(),
          pendingSmsRepository: pendingRepo,
          transactionRepository: InMemoryTransactionRepository(
            accountRepository: accountRepo,
            pendingSmsRepository: pendingRepo,
          ),
          accountRepository: accountRepo,
          clock: () => baseTime,
        );
        addTearDown(coordinator.dispose);
        await coordinator.initialize();

        await tester.pumpWidget(
          _wrapWithApp(
            PendingSmsReviewView(
              coordinator: coordinator,
              accountsViewModel: accountsVm,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.textContaining('Built-in bank parser · Standard bank SMS rules'),
          findsOneWidget,
        );
        expect(
          find.textContaining(
            'Approved local template · Template tpl_boc_pos · v2',
          ),
          findsOneWidget,
        );
        await tester.scrollUntilVisible(
          find.textContaining('Cloud AI assisted · Manual review required'),
          200,
        );
        expect(
          find.textContaining('Cloud AI assisted · Manual review required'),
          findsOneWidget,
        );

        // Verify provenance in PendingSmsEditSheet.
        final PendingSmsTransaction cloudPending = (await pendingRepo.getById(
          'p_llm',
        ))!;
        await tester.pumpWidget(
          _wrapWithApp(
            Scaffold(
              body: PendingSmsEditSheet(
                pending: cloudPending,
                accounts: <Account>[bocAccount],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Cloud AI assisted · Manual review required'),
          findsOneWidget,
        );

        // Verify provenance in TransactionFormSheet for a recorded learned-template transaction.
        final TransactionRecord recorded = TransactionRecord(
          id: 'txn_tpl_1',
          accountId: 'acc_boc',
          transactionType: TransactionDirection.debit,
          amountMinor: 250000,
          currency: 'LKR',
          bankName: 'Bank of Ceylon',
          description: 'Merchant Template',
          occurredAt: baseTime,
          source: TransactionSource.smsReview,
          parsingSource: SmsParsingSource.learnedTemplate,
          templateId: 'tpl_boc_pos',
          templateVersion: 2,
          createdAt: baseTime,
          updatedAt: baseTime,
        );
        await tester.pumpWidget(
          _wrapWithApp(
            Scaffold(
              body: TransactionFormSheet(
                accounts: <Account>[bocAccount],
                initialTransaction: recorded,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.textContaining(
            'Approved local template · Template tpl_boc_pos · v2',
          ),
          findsOneWidget,
        );
      },
    );
  });

  group('Phase B4.4 — Cloud Backend Health Visibility', () {
    test('9,11. HttpLlmSmsApiClient.checkHealthReport classifies all 5 states safely without exposing secrets or raw errors', () async {
      await HttpOverrides.runWithHttpOverrides(() async {
        // 1. Unconfigured / NoOp returns notConfigured without errors.
        final BackendHealthCheckResult noOpResult =
            await const NoOpLlmSmsApiClient().checkHealthReport(
              clock: () => baseTime,
            );
        expect(noOpResult.state, BackendHealthCheckState.notConfigured);

        final HttpLlmSmsApiClient unconfiguredHttp = HttpLlmSmsApiClient(
          config: const LlmBackendConfig(backendBaseUrl: ''),
        );
        final BackendHealthCheckResult unconfiguredResult =
            await unconfiguredHttp.checkHealthReport(clock: () => baseTime);
        expect(unconfiguredResult.state, BackendHealthCheckState.notConfigured);

        // Spin up local test server to exercise reachable, auth/config, unavailable, and timeout.
        final HttpServer server = await HttpServer.bind(
          InternetAddress.loopbackIPv4,
          0,
        );
        addTearDown(() => server.close(force: true));

        String mode = 'reachable';
        server.listen((HttpRequest req) async {
          if (mode == 'timeout') {
            await Future<void>.delayed(const Duration(milliseconds: 400));
          }
          if (mode == 'reachable') {
            req.response.statusCode = 200;
            req.response.headers.contentType = ContentType.json;
            req.response.write(
              jsonEncode(<String, Object?>{
                'status': 'ok',
                'environment': 'development',
                'auth_required': true,
                'credentials_configured': true,
                'storage_ready': true,
                'model': 'deepseek-v4.1-flash',
              }),
            );
          } else if (mode == 'missing_creds') {
            req.response.statusCode = 503;
            req.response.headers.contentType = ContentType.json;
            req.response.write(
              jsonEncode(<String, Object?>{
                'status': 'degraded',
                'environment': 'development',
                'auth_required': true,
                'credentials_configured': false,
                'storage_ready': true,
              }),
            );
          } else if (mode == 'http_401') {
            req.response.statusCode = 401;
            req.response.write('RAW_SECRET_ERROR_DUMP');
          } else if (mode == 'unavailable') {
            req.response.statusCode = 503;
            req.response.headers.contentType = ContentType.json;
            req.response.write(
              jsonEncode(<String, Object?>{
                'status': 'degraded',
                'environment': 'development',
                'auth_required': true,
                'credentials_configured': true,
                'storage_ready': false,
              }),
            );
          }
          await req.response.close();
        });

        final HttpLlmSmsApiClient client = HttpLlmSmsApiClient(
          config: LlmBackendConfig(
            backendBaseUrl: 'http://127.0.0.1:${server.port}',
            clientBearerToken: 'super-secret-client-token-xyz',
            requestTimeout: const Duration(milliseconds: 150),
            connectionTimeout: const Duration(milliseconds: 150),
            isProduction: false,
          ),
        );

        // 2. Reachable.
        mode = 'reachable';
        final BackendHealthCheckResult reachable = await client
            .checkHealthReport(clock: () => baseTime);
        expect(reachable.state, BackendHealthCheckState.reachable);
        expect(reachable.status?.isHealthy, isTrue);

        // 3. Auth/config problem when backend reports credentials_configured=false.
        mode = 'missing_creds';
        final BackendHealthCheckResult missingCreds = await client
            .checkHealthReport(clock: () => baseTime);
        expect(missingCreds.state, BackendHealthCheckState.authOrConfigProblem);

        // 4. Auth/config problem on HTTP 401 (never leaks raw backend error body).
        mode = 'http_401';
        final BackendHealthCheckResult auth401 = await client.checkHealthReport(
          clock: () => baseTime,
        );
        expect(auth401.state, BackendHealthCheckState.authOrConfigProblem);
        expect(auth401.description, isNot(contains('RAW_SECRET_ERROR_DUMP')));
        expect(
          auth401.description,
          isNot(contains('super-secret-client-token-xyz')),
        );

        // 5. Auth/config problem when backend requires auth but client token is empty.
        mode = 'reachable';
        final HttpLlmSmsApiClient missingTokenClient = HttpLlmSmsApiClient(
          config: LlmBackendConfig(
            backendBaseUrl: 'http://127.0.0.1:${server.port}',
            clientBearerToken: '',
            isProduction: false,
          ),
        );
        final BackendHealthCheckResult missingToken = await missingTokenClient
            .checkHealthReport(clock: () => baseTime);
        expect(missingToken.state, BackendHealthCheckState.authOrConfigProblem);

        // 6. Unavailable when storageReady == false.
        mode = 'unavailable';
        final BackendHealthCheckResult unavailable = await client
            .checkHealthReport(clock: () => baseTime);
        expect(unavailable.state, BackendHealthCheckState.unavailable);

        // 7. Timed out.
        mode = 'timeout';
        final BackendHealthCheckResult timedOut = await client
            .checkHealthReport(clock: () => baseTime);
        expect(timedOut.state, BackendHealthCheckState.timedOut);
      }, _PassthroughHttpOverrides());
    });

    testWidgets(
      '9,10,11. SmsSyncSettingsView hides Cloud AI Backend from UI while preserving underlying backend health checks and NoOp safety',
      (WidgetTester tester) async {
        final InMemoryAccountRepository accountRepo =
            InMemoryAccountRepository();
        final AccountsViewModel accountsVm = AccountsViewModel(
          accountRepository: accountRepo,
        );
        addTearDown(accountsVm.dispose);
        await accountsVm.loadAccounts();

        int healthCalls = 0;
        BackendHealthCheckState nextState = BackendHealthCheckState.reachable;

        final FakeSmsNotificationSource source = FakeSmsNotificationSource(
          clock: () => baseTime,
        );
        addTearDown(source.dispose);

        final SmsSyncCoordinator coordinator = SmsSyncCoordinator(
          notificationSource: source,
          settingsRepository: InMemorySmsSyncSettingsRepository(),
          mappingRepository: InMemorySmsAccountMappingRepository(),
          pendingSmsRepository: InMemoryPendingSmsRepository(),
          transactionRepository: InMemoryTransactionRepository(
            accountRepository: accountRepo,
            pendingSmsRepository: InMemoryPendingSmsRepository(),
          ),
          accountRepository: accountRepo,
          llmApiClient: HttpLlmSmsApiClient(
            config: const LlmBackendConfig(
              backendBaseUrl: LlmBackendConfig.defaultAndroidEmulatorBaseUrl,
              clientBearerToken: 'dev-secret-never-shown',
              isProduction: false,
            ),
          ),
          backendHealthChecker: () async {
            healthCalls += 1;
            return BackendHealthCheckResult(
              state: nextState,
              checkedAt: baseTime,
            );
          },
          clock: () => baseTime,
        );
        addTearDown(coordinator.dispose);
        await coordinator.initialize();

        await tester.pumpWidget(
          _wrapWithApp(
            SmsSyncSettingsView(
              coordinator: coordinator,
              accountsViewModel: accountsVm,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Cloud AI Backend UI controls are hidden; no auto-polling or secret exposure.
        expect(find.text('CLOUD AI BACKEND'), findsNothing);
        expect(find.text('Cloud AI Backend'), findsNothing);
        expect(find.text('Check Health'), findsNothing);
        expect(healthCalls, 0);
        expect(find.textContaining('dev-secret-never-shown'), findsNothing);

        // Underlying backend health checks still work safely when invoked.
        final BackendHealthCheckResult reachable = await coordinator
            .checkBackendHealth();
        expect(healthCalls, 1);
        expect(reachable.state, BackendHealthCheckState.reachable);

        nextState = BackendHealthCheckState.authOrConfigProblem;
        final BackendHealthCheckResult authProblem = await coordinator
            .checkBackendHealth();
        expect(healthCalls, 2);
        expect(authProblem.state, BackendHealthCheckState.authOrConfigProblem);

        nextState = BackendHealthCheckState.timedOut;
        final BackendHealthCheckResult timedOut = await coordinator
            .checkBackendHealth();
        expect(healthCalls, 3);
        expect(timedOut.state, BackendHealthCheckState.timedOut);

        // Unconfigured coordinator reports notConfigured safely without errors.
        final FakeSmsNotificationSource noOpSource = FakeSmsNotificationSource(
          clock: () => baseTime,
        );
        addTearDown(noOpSource.dispose);
        final SmsSyncCoordinator unconfiguredCoordinator = SmsSyncCoordinator(
          notificationSource: noOpSource,
          settingsRepository: InMemorySmsSyncSettingsRepository(),
          mappingRepository: InMemorySmsAccountMappingRepository(),
          pendingSmsRepository: InMemoryPendingSmsRepository(),
          transactionRepository: InMemoryTransactionRepository(
            accountRepository: accountRepo,
            pendingSmsRepository: InMemoryPendingSmsRepository(),
          ),
          accountRepository: accountRepo,
          llmApiClient: const NoOpLlmSmsApiClient(),
          clock: () => baseTime,
        );
        addTearDown(unconfiguredCoordinator.dispose);
        await unconfiguredCoordinator.initialize();

        await tester.pumpWidget(
          _wrapWithApp(
            SmsSyncSettingsView(
              coordinator: unconfiguredCoordinator,
              accountsViewModel: accountsVm,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('CLOUD AI BACKEND'), findsNothing);
        final BackendHealthCheckResult unconfigured =
            await unconfiguredCoordinator.checkBackendHealth();
        expect(unconfiguredCoordinator.errorMessage, isNull);
        expect(unconfigured.state, BackendHealthCheckState.notConfigured);
      },
    );
  });

  group(
    'Phase B4.4 — Android Emulator & Release Network Security Boundaries',
    () {
      test('12. allows 10.0.2.2 in debug config only while keeping release HTTPS-only and blocking general cleartext HTTP', () {
        const LlmBackendConfig debugEmulator = LlmBackendConfig(
          backendBaseUrl: LlmBackendConfig.defaultAndroidEmulatorBaseUrl,
          isProduction: false,
        );
        expect(debugEmulator.isConfigured, isTrue);

        const LlmBackendConfig releaseEmulator = LlmBackendConfig(
          backendBaseUrl: LlmBackendConfig.defaultAndroidEmulatorBaseUrl,
          isProduction: true,
        );
        expect(releaseEmulator.isConfigured, isFalse);

        const LlmBackendConfig debugLanDefault = LlmBackendConfig(
          backendBaseUrl: 'http://192.168.1.50:8080',
          isProduction: false,
          allowInsecureLanHttp: false,
        );
        expect(debugLanDefault.isConfigured, isFalse);

        final String debugXml = File(
          'android/app/src/debug/res/xml/network_security_config.xml',
        ).readAsStringSync();
        expect(
          debugXml,
          contains('<base-config cleartextTrafficPermitted="false" />'),
        );
        expect(
          debugXml,
          contains('<domain includeSubdomains="false">127.0.0.1</domain>'),
        );
        expect(
          debugXml,
          contains('<domain includeSubdomains="false">localhost</domain>'),
        );
        expect(
          debugXml,
          contains('<domain includeSubdomains="false">10.0.2.2</domain>'),
        );

        final String releaseXml = File(
          'android/app/src/main/res/xml/network_security_config.xml',
        ).readAsStringSync();
        expect(
          releaseXml,
          contains('<base-config cleartextTrafficPermitted="false" />'),
        );
        expect(releaseXml, isNot(contains('cleartextTrafficPermitted="true"')));
        expect(releaseXml, isNot(contains('10.0.2.2')));
        expect(releaseXml, isNot(contains('127.0.0.1')));
      });
    },
  );
}
