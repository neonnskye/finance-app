import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:finance_app/data/repositories/learned_sms_template_repository.dart';
import 'package:finance_app/domain/models/learned_sms_template.dart';
import 'package:finance_app/domain/models/sms_parsing_provenance.dart';
import 'package:finance_app/sms_parser/domain/models/learned_template_spec.dart';
import 'package:finance_app/sms_parser/domain/models/parsed_sms_transaction.dart';
import 'package:finance_app/sms_parser/domain/models/sms_bank_format.dart';
import 'package:finance_app/sms_parser/domain/services/bank_format_detector.dart';
import 'package:finance_app/sms_parser/domain/services/sms_candidate_template_generator.dart';
import 'package:finance_app/sms_parser/domain/services/sms_template_lifecycle_service.dart';
import 'package:finance_app/sms_parser/domain/services/sms_template_validator.dart';
import 'package:finance_app/sms_parser/domain/services/trusted_bank_sender_registry.dart';
import 'package:finance_app/ui/core/theme/app_theme.dart';
import 'package:finance_app/ui/features/sms_sync/view_models/sms_templates_view_model.dart';
import 'package:finance_app/ui/features/sms_sync/views/sms_templates_view.dart';

import '../sms_parser/test_trusted_sender_registry.dart';

void main() {
  final DateTime baseTime = DateTime(2026, 12, 10, 15, 0);

  CandidateSmsExample buildBocExample({
    required String body,
    required int amountMinor,
    required String description,
  }) {
    return CandidateSmsExample(
      sender: 'BOC',
      body: body,
      receivedAt: baseTime,
      reviewedTransaction: ParsedSmsTransaction(
        id: 'rev_${body.hashCode}',
        transactionType: SmsTransactionType.debit,
        amount: amountMinor / 100.0,
        amountMinor: amountMinor,
        currency: 'LKR',
        bankName: SmsBankFormat.bankOfCeylon.bankName,
        bankFormat: SmsBankFormat.bankOfCeylon,
        accountReference: 'XX9906',
        description: description,
        availableBalanceMinor: 5000000,
        occurredAt: DateTime(2026, 12, 10, 14, 5),
        rawSms: body,
        confidence: 0.92,
      ),
    );
  }

  Widget wrapScreen(Widget child) {
    return MaterialApp(
      theme: buildAppTheme(
        colorScheme: fallbackColorScheme(brightness: Brightness.dark),
      ),
      home: child,
    );
  }

  group('SmsTemplatesView UI', () {
    testWidgets(
      'displays redacted structural preview, sender trust status, incomplete validation warning, and blocks unvalidated approval',
      (WidgetTester tester) async {
        final InMemoryLearnedSmsTemplateRepository repo =
            InMemoryLearnedSmsTemplateRepository();
        final SmsCandidateTemplateGenerator generator =
            SmsCandidateTemplateGenerator(
              templateRepository: repo,
              formatDetector: const BankFormatDetector(
                allowLegacyUnverifiedSenders: true,
              ),
              clock: () => baseTime,
            );

        const String ex1 =
            'BOC Alert: Wallet Debit of LKR 1,250.00 on A/C XX9906 at Kandy Baker on 10/12/2026 14:05 Avl Bal LKR 50,000.00';

        final LearnedSmsTemplate candidate = (await generator.generateAndSave(
          examples: [
            buildBocExample(
              body: ex1,
              amountMinor: 125000,
              description: 'Kandy Baker',
            ),
          ],
        )).template!;

        // Also add an unconfigured bank template to confirm untrusted sender/bank blocks approval.
        await repo.insertIfAbsent(
          LearnedSmsTemplate(
            id: 'tpl_unconfigured_comm',
            templateFingerprint: 'fp_unconfigured_comm',
            bankFormat: SmsBankFormat.commercialBankOfCeylon.name,
            extractionSpecJson: LearnedTemplateSpec(
              bodyPattern: r'Comm Debit LKR ([0-9.,]+)',
              structuralPreview: 'Comm Debit <CUR> <AMT>',
              direction: SmsTransactionType.debit.name,
              defaultCurrency: 'LKR',
              amountGroup: 1,
              senderTrustStatusAtCreation: 'unconfigured',
              validationSummary: TemplateValidationSummary(
                isValid: false,
                passedCount: 1,
                failedCount: 2,
                positivePassedCount: 0,
                totalExamples: 3,
                validatedAt: DateTime(2026, 12, 10),
                errors: const ['Sender aliases not configured'],
              ),
            ).toJsonString(),
            structuralPreview: 'Comm Debit <CUR> <AMT>',
            templateVersion: 1,
            templateGroupId: 'grp_comm',
            lifecycleStatus: LearnedTemplateLifecycleStatus.pendingApproval,
            source: SmsParsingSource.learnedTemplate,
            createdAt: baseTime,
            updatedAt: baseTime,
          ),
        );

        final SmsTemplatesViewModel vm = SmsTemplatesViewModel(
          templateRepository: repo,
          clock: () => baseTime,
        );

        tester.view.physicalSize = const Size(480, 1400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(wrapScreen(SmsTemplatesView(viewModel: vm)));
        await tester.pumpAndSettle();

        expect(find.textContaining('Bank of Ceylon (BOC)'), findsOneWidget);
        expect(find.textContaining('Verified'), findsWidgets);
        expect(find.textContaining('Validation incomplete'), findsOneWidget);
        expect(find.textContaining('Approval blocked'), findsNWidgets(2));
        expect(find.text(candidate.structuralPreview), findsOneWidget);
        // Must not show raw account number in preview.
        expect(find.textContaining('XX9906'), findsNothing);

        // Both Approve buttons must be disabled while validation is missing or failed.
        final List<FilledButton> approveButtons = tester
            .widgetList<FilledButton>(find.byType(FilledButton))
            .toList();
        expect(approveButtons, hasLength(2));
        for (final FilledButton btn in approveButtons) {
          expect(btn.onPressed, isNull);
        }
      },
    );

    testWidgets(
      'approves validated candidate, suspends active template, and rolls back to earlier version',
      (WidgetTester tester) async {
        final InMemoryLearnedSmsTemplateRepository repo =
            InMemoryLearnedSmsTemplateRepository();
        final SmsCandidateTemplateGenerator generator =
            SmsCandidateTemplateGenerator(
              templateRepository: repo,
              formatDetector: const BankFormatDetector(
                allowLegacyUnverifiedSenders: true,
              ),
              clock: () => baseTime,
            );
        final SmsTemplateLifecycleService lifecycle =
            SmsTemplateLifecycleService(
              templateRepository: repo,
              clock: () => baseTime,
            );

        const String v1Ex1 =
            'BOC Alert: Wallet Debit of LKR 1,250.00 on A/C XX9906 at Kandy Baker on 10/12/2026 14:05';
        const String v1Ex2 =
            'BOC Alert: Wallet Debit of LKR 2,250.00 on A/C XX9906 at Colombo Mart on 11/12/2026 14:05';

        final LearnedSmsTemplate v1 = (await generator.generateAndSave(
          examples: [
            buildBocExample(
              body: v1Ex1,
              amountMinor: 125000,
              description: 'Kandy Baker',
            ),
          ],
        )).template!;

        final TemplateLifecycleMutationResult valRes = await lifecycle
            .validateTemplate(
              templateId: v1.id,
              examples: [
                TemplateValidationExample.positive(
                  sender: 'BOC',
                  body: v1Ex1,
                  expectedDirection: SmsTransactionType.debit,
                  expectedAmountMinor: 125000,
                  expectedCurrency: 'LKR',
                  expectedAccountReference: 'XX9906',
                  expectedDescription: 'Kandy Baker',
                  expectedOccurredAt: DateTime(2026, 12, 10, 14, 5),
                ),
                TemplateValidationExample.positive(
                  sender: 'BOC',
                  body: v1Ex2,
                  expectedDirection: SmsTransactionType.debit,
                  expectedAmountMinor: 225000,
                  expectedCurrency: 'LKR',
                  expectedAccountReference: 'XX9906',
                  expectedDescription: 'Colombo Mart',
                  expectedOccurredAt: DateTime(2026, 12, 11, 14, 5),
                ),
              ],
            );
        expect(valRes.succeeded, isTrue);

        final SmsTemplatesViewModel vm = SmsTemplatesViewModel(
          templateRepository: repo,
          clock: () => baseTime,
        );

        tester.view.physicalSize = const Size(480, 1400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(wrapScreen(SmsTemplatesView(viewModel: vm)));
        await tester.pumpAndSettle();

        // Approve validated v1.
        await tester.ensureVisible(find.text('Approve'));
        await tester.tap(find.text('Approve'));
        await tester.pumpAndSettle();
        expect(find.text('Template approved and activated.'), findsOneWidget);
        expect(
          (await repo.getById(v1.id))!.lifecycleStatus,
          LearnedTemplateLifecycleStatus.active,
        );

        // Suspend v1 via confirmation dialog.
        await tester.ensureVisible(find.text('Suspend'));
        await tester.tap(find.text('Suspend'));
        await tester.pumpAndSettle();
        expect(find.text('Suspend Template'), findsOneWidget);
        await tester.tap(find.widgetWithText(FilledButton, 'Suspend'));
        await tester.pumpAndSettle();

        expect(
          (await repo.getById(v1.id))!.lifecycleStatus,
          LearnedTemplateLifecycleStatus.suspended,
        );

        // Add validated active v2 in the same group so v1 shows as rollback target in Versions sheet.
        const String v2Ex1 =
            'BOC Alert: Card Debit of LKR 3,100.00 on A/C XX9906 at Bookshop on 10/12/2026 14:05';
        const String v2Ex2 =
            'BOC Alert: Card Debit of LKR 4,100.00 on A/C XX9906 at Pharmacy on 11/12/2026 14:05';
        final LearnedSmsTemplate v2 = (await generator.generateAndSave(
          supersedesTemplateId: v1.id,
          explicitGroupId: v1.templateGroupId,
          examples: [
            buildBocExample(
              body: v2Ex1,
              amountMinor: 310000,
              description: 'Bookshop',
            ),
          ],
        )).template!;
        final TemplateLifecycleMutationResult v2Approve = await lifecycle
            .approveAndActivate(
              templateId: v2.id,
              validationExamples: [
                TemplateValidationExample.positive(
                  sender: 'BOC',
                  body: v2Ex1,
                  expectedDirection: SmsTransactionType.debit,
                  expectedAmountMinor: 310000,
                  expectedCurrency: 'LKR',
                  expectedAccountReference: 'XX9906',
                  expectedDescription: 'Bookshop',
                  expectedOccurredAt: DateTime(2026, 12, 10, 14, 5),
                ),
                TemplateValidationExample.positive(
                  sender: 'BOC',
                  body: v2Ex2,
                  expectedDirection: SmsTransactionType.debit,
                  expectedAmountMinor: 410000,
                  expectedCurrency: 'LKR',
                  expectedAccountReference: 'XX9906',
                  expectedDescription: 'Pharmacy',
                  expectedOccurredAt: DateTime(2026, 12, 11, 14, 5),
                ),
              ],
            );
        expect(v2Approve.succeeded, isTrue);

        await vm.loadTemplates();
        await tester.pumpAndSettle();

        await tester.tap(find.text('Versions').first);
        await tester.pumpAndSettle();
        expect(find.text('Restore'), findsOneWidget);

        await tester.tap(find.text('Restore'));
        await tester.pumpAndSettle();
        expect(
          (await repo.getById(v1.id))!.lifecycleStatus,
          LearnedTemplateLifecycleStatus.active,
        );
        expect(
          (await repo.getById(v2.id))!.lifecycleStatus,
          LearnedTemplateLifecycleStatus.retired,
        );
      },
    );

    testWidgets(
      'displays multi-example progress (1/2 -> 2/2), validation status, and unlocks Approve only after two independently reviewed SMS examples',
      (WidgetTester tester) async {
        final TrustedBankSenderRegistry verifiedRegistry =
            buildSyntheticSevenBankRegistry();
        final BankFormatDetector strictDetector = BankFormatDetector(
          senderRegistry: verifiedRegistry,
          isReleaseBuild: true,
        );
        final InMemoryLearnedSmsTemplateRepository repo =
            InMemoryLearnedSmsTemplateRepository();
        final SmsTemplateLifecycleService lifecycle =
            SmsTemplateLifecycleService(
              templateRepository: repo,
              senderRegistry: verifiedRegistry,
              validator: SmsTemplateValidator(
                senderRegistry: verifiedRegistry,
                formatDetector: strictDetector,
                clock: () => baseTime,
              ),
              clock: () => baseTime,
            );
        final SmsCandidateTemplateGenerator generator =
            SmsCandidateTemplateGenerator(
              templateRepository: repo,
              senderRegistry: verifiedRegistry,
              formatDetector: strictDetector,
              clock: () => baseTime,
            );

        const String ex1 =
            'BOC Alert: Wallet Debit of LKR 1,250.00 on A/C XX9906 at Kandy Baker on 10/12/2026 14:05';
        const String ex2 =
            'BOC Alert: Wallet Debit of LKR 2,750.00 on A/C XX9906 at Colombo Mart on 11/12/2026 09:30';

        // 1st reviewed SMS example -> candidate generated & validated (1 / 2 required, Approve disabled).
        final CandidateGenerationResult gen = await generator.generateAndSave(
          examples: <CandidateSmsExample>[
            CandidateSmsExample(
              sender: SyntheticTestSenders.boc,
              body: ex1,
              receivedAt: baseTime,
              reviewedTransaction: ParsedSmsTransaction(
                id: 'p_ui_1',
                transactionType: SmsTransactionType.debit,
                amount: 1250.00,
                amountMinor: 125000,
                currency: 'LKR',
                bankName: SmsBankFormat.bankOfCeylon.bankName,
                bankFormat: SmsBankFormat.bankOfCeylon,
                accountReference: 'XX9906',
                description: 'Kandy Baker',
                occurredAt: DateTime(2026, 12, 10, 14, 5),
                rawSms: ex1,
                confidence: 0.85,
              ),
            ),
          ],
        );
        expect(gen.status, CandidateGenerationStatus.created);
        final LearnedSmsTemplate candidate = gen.template!;

        final TemplateLifecycleMutationResult v1 = await lifecycle
            .validateTemplate(
              templateId: candidate.id,
              examples: <TemplateValidationExample>[
                TemplateValidationExample.positive(
                  sender: SyntheticTestSenders.boc,
                  body: ex1,
                  expectedDirection: SmsTransactionType.debit,
                  expectedAmountMinor: 125000,
                  expectedCurrency: 'LKR',
                  expectedAccountReference: 'XX9906',
                  expectedDescription: 'Kandy Baker',
                  expectedOccurredAt: DateTime(2026, 12, 10, 14, 5),
                  receivedAt: baseTime,
                ),
              ],
            );
        expect(v1.succeeded, isFalse);
        expect(v1.validationReport?.positivePassedCount, 1);
        expect(v1.validationReport?.failedCount, 0);

        final SmsTemplatesViewModel vm = SmsTemplatesViewModel(
          templateRepository: repo,
          senderRegistry: verifiedRegistry,
          lifecycleService: lifecycle,
          clock: () => baseTime,
        );

        tester.view.physicalSize = const Size(480, 1400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(wrapScreen(SmsTemplatesView(viewModel: vm)));
        await tester.pumpAndSettle();

        expect(
          find.text('Positive examples: 1 / 2 required · Needs more examples'),
          findsOneWidget,
        );
        expect(find.textContaining('Approval blocked'), findsOneWidget);
        expect(find.text('Ready for approval'), findsNothing);
        expect(
          tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
          isNull,
        );

        // 2nd independently reviewed SMS example -> 2 / 2 required, Ready for approval, Approve enabled.
        final TemplateLifecycleMutationResult v2 = await lifecycle
            .validateTemplate(
              templateId: candidate.id,
              mergeWithPriorVerifiedExamples: true,
              examples: <TemplateValidationExample>[
                TemplateValidationExample.positive(
                  sender: SyntheticTestSenders.boc,
                  body: ex2,
                  expectedDirection: SmsTransactionType.debit,
                  expectedAmountMinor: 275000,
                  expectedCurrency: 'LKR',
                  expectedAccountReference: 'XX9906',
                  expectedDescription: 'Colombo Mart',
                  expectedOccurredAt: DateTime(2026, 12, 11, 9, 30),
                  receivedAt: baseTime,
                ),
              ],
            );
        expect(v2.succeeded, isTrue);

        await vm.loadTemplates();
        await tester.pumpAndSettle();

        expect(
          find.text('Positive examples: 2 / 2 required · Passed'),
          findsOneWidget,
        );
        expect(find.text('Ready for approval'), findsOneWidget);
        expect(find.textContaining('Approval blocked'), findsNothing);
        expect(
          tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
          isNotNull,
        );

        // Explicit tap activates the validated candidate.
        await tester.tap(find.text('Approve'));
        await tester.pumpAndSettle();
        expect(find.text('Template approved and activated.'), findsOneWidget);
        expect(
          (await repo.getById(candidate.id))!.lifecycleStatus,
          LearnedTemplateLifecycleStatus.active,
        );
      },
    );
  });
}
