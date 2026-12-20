import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:finance_app/data/repositories/account_repository.dart';
import 'package:finance_app/data/repositories/deferred_sms_repository.dart';
import 'package:finance_app/data/repositories/learned_sms_template_repository.dart';
import 'package:finance_app/data/repositories/pending_sms_repository.dart';
import 'package:finance_app/data/repositories/sms_account_mapping_repository.dart';
import 'package:finance_app/data/repositories/sms_sync_settings_repository.dart';
import 'package:finance_app/data/repositories/transaction_repository.dart';
import 'package:finance_app/domain/models/account.dart';
import 'package:finance_app/domain/models/currency.dart';
import 'package:finance_app/domain/models/deferred_sms_interpretation.dart';
import 'package:finance_app/domain/models/learned_sms_template.dart';
import 'package:finance_app/domain/models/pending_sms_transaction.dart';
import 'package:finance_app/domain/models/sms_account_mapping.dart';
import 'package:finance_app/domain/models/sms_parsing_provenance.dart';
import 'package:finance_app/domain/models/sms_sync_settings.dart';
import 'package:finance_app/domain/models/transaction_record.dart';
import 'package:finance_app/sms_parser/domain/models/incoming_sms_notification.dart';
import 'package:finance_app/sms_parser/domain/models/learned_template_spec.dart';
import 'package:finance_app/sms_parser/domain/models/parsed_sms_transaction.dart';
import 'package:finance_app/sms_parser/domain/models/sms_bank_format.dart';
import 'package:finance_app/sms_parser/domain/services/bank_format_detector.dart';
import 'package:finance_app/sms_parser/domain/services/local_sms_template_matcher.dart';
import 'package:finance_app/sms_parser/domain/services/sms_auto_sync_eligibility_evaluator.dart';
import 'package:finance_app/sms_parser/domain/services/sms_candidate_template_generator.dart';
import 'package:finance_app/sms_parser/domain/services/sms_notification_source.dart';
import 'package:finance_app/sms_parser/domain/services/sms_preprocessor.dart';
import 'package:finance_app/sms_parser/domain/services/sms_sync_processor.dart';
import 'package:finance_app/sms_parser/domain/services/sms_template_executor.dart';
import 'package:finance_app/sms_parser/domain/services/sms_template_fingerprint_generator.dart';
import 'package:finance_app/sms_parser/domain/services/sms_template_lifecycle_service.dart';
import 'package:finance_app/sms_parser/domain/services/sms_template_validator.dart';
import 'package:finance_app/sms_parser/domain/services/sms_transaction_parser.dart';
import 'package:finance_app/sms_parser/domain/services/sms_transaction_validator.dart';
import 'package:finance_app/sms_parser/domain/services/trusted_bank_sender_registry.dart';

void main() {
  final DateTime fixedNow = DateTime(2026, 12, 10, 15, 0);

  CandidateSmsExample buildBocNovelDebitExample({
    required String body,
    required int amountMinor,
    required String accountRef,
    required String description,
    required int balanceMinor,
    required DateTime occurredAt,
    String sender = 'BOC',
  }) {
    return CandidateSmsExample(
      sender: sender,
      body: body,
      receivedAt: occurredAt.add(const Duration(minutes: 2)),
      reviewedTransaction: ParsedSmsTransaction(
        id: 'reviewed_${occurredAt.millisecondsSinceEpoch}',
        transactionType: SmsTransactionType.debit,
        amount: amountMinor / 100.0,
        amountMinor: amountMinor,
        currency: 'LKR',
        bankName: SmsBankFormat.bankOfCeylon.bankName,
        bankFormat: SmsBankFormat.bankOfCeylon,
        accountReference: accountRef,
        description: description,
        availableBalanceMinor: balanceMinor,
        occurredAt: occurredAt,
        rawSms: body,
        confidence: 0.92,
      ),
    );
  }

  group('Phase B3 — Fingerprinting & Candidate Generation', () {
    test('generates identical structural fingerprints without leaking account or reference PII', () {
      const SmsTemplateFingerprintGenerator fpGen =
          SmsTemplateFingerprintGenerator();

      final TemplateFingerprintResult fp1 = fpGen.generate(
        bankFormat: SmsBankFormat.bankOfCeylon,
        rawBody: 'BOC Notice: Card ending 4455 charged LKR 2,450.75 at Ceylon Roasters on 10/12/2026 14:15 Ref: TX998811 Avl Bal LKR 124,000.00',
        merchantOrDescriptionHint: 'Ceylon Roasters',
      );
      final TemplateFingerprintResult fp2 = fpGen.generate(
        bankFormat: SmsBankFormat.bankOfCeylon,
        rawBody: 'BOC Notice: Card ending 8821 charged LKR 18,900.00 at Kandy Mart on 11/12/2026 09:30 Ref: TX112233 Avl Bal LKR 85,200.50',
        merchantOrDescriptionHint: 'Kandy Mart',
      );

      expect(fp1.templateFingerprint, fp2.templateFingerprint);
      expect(fp1.templateGroupId, fp2.templateGroupId);
      expect(fp1.structuralPreview, isNot(contains('4455')));
      expect(fp1.structuralPreview, isNot(contains('TX998811')));
      expect(fp1.structuralPreview, isNot(contains('2,450.75')));
      expect(fp1.structuralPreview, isNot(contains('124,000.00')));

      // Different bank format produces a distinct fingerprint & group even on identical phrasing.
      final TemplateFingerprintResult fpOtherBank = fpGen.generate(
        bankFormat: SmsBankFormat.hattonNationalBank,
        rawBody: 'BOC Notice: Card ending 4455 charged LKR 2,450.75 at Ceylon Roasters on 10/12/2026 14:15 Ref: TX998811 Avl Bal LKR 124,000.00',
        merchantOrDescriptionHint: 'Ceylon Roasters',
      );
      expect(fpOtherBank.templateFingerprint, isNot(fp1.templateFingerprint));
      expect(fpOtherBank.templateGroupId, isNot(fp1.templateGroupId));
    });

    test('creates candidate from trusted examples and blocks duplicates, OTPs, unknown senders, and conflicting senders', () async {
      final InMemoryLearnedSmsTemplateRepository repo =
          InMemoryLearnedSmsTemplateRepository();
      final SmsCandidateTemplateGenerator generator =
          SmsCandidateTemplateGenerator(
            templateRepository: repo,
            formatDetector: const BankFormatDetector(
              allowLegacyUnverifiedSenders: true,
            ),
            clock: () => fixedNow,
          );

      const String sms1 =
          'BOC Alert: Wallet Debit of LKR 1,250.50 on A/C XX9906 at Kandy Baker on 10/12/2026 14:05 Avl Bal LKR 50,000.00';
      const String sms2 =
          'BOC Alert: Wallet Debit of LKR 3,400.00 on A/C XX9906 at Colombo Mart on 10/12/2026 16:20 Avl Bal LKR 46,600.00';

      final CandidateGenerationResult created = await generator.generateAndSave(
        examples: [
          buildBocNovelDebitExample(
            body: sms1,
            amountMinor: 125050,
            accountRef: 'XX9906',
            description: 'Kandy Baker',
            balanceMinor: 5000000,
            occurredAt: DateTime(2026, 12, 10, 14, 5),
          ),
          buildBocNovelDebitExample(
            body: sms2,
            amountMinor: 340000,
            accountRef: 'XX9906',
            description: 'Colombo Mart',
            balanceMinor: 4660000,
            occurredAt: DateTime(2026, 12, 10, 16, 20),
          ),
        ],
      );

      expect(created.status, CandidateGenerationStatus.created);
      expect(created.template, isNotNull);
      expect(
        created.template!.lifecycleStatus,
        LearnedTemplateLifecycleStatus.candidate,
      );
      expect(created.template!.approvedAt, isNull);
      expect(created.template!.bankFormat, SmsBankFormat.bankOfCeylon.name);
      expect(created.template!.structuralPreview, isNot(contains('1,250.50')));

      // Duplicate candidate with same structure is blocked.
      final CandidateGenerationResult dup = await generator.generateAndSave(
        examples: [
          buildBocNovelDebitExample(
            body: sms2,
            amountMinor: 340000,
            accountRef: 'XX9906',
            description: 'Colombo Mart',
            balanceMinor: 4660000,
            occurredAt: DateTime(2026, 12, 10, 16, 20),
          ),
        ],
      );
      expect(dup.status, CandidateGenerationStatus.duplicateExists);

      // OTP / non-transaction notifications rejected.
      final CandidateGenerationResult otpRejected = await generator
          .generateAndSave(
            examples: [
              buildBocNovelDebitExample(
                body: 'BOC: Your OTP is 448811. Valid for 5 minutes.',
                amountMinor: 448811,
                accountRef: 'XX9906',
                description: 'OTP',
                balanceMinor: 0,
                occurredAt: DateTime(2026, 12, 10, 14, 5),
              ),
            ],
          );
      expect(otpRejected.status, CandidateGenerationStatus.rejected);

      // Unknown / unconfigured sender rejected.
      final CandidateGenerationResult unknownSender = await generator
          .generateAndSave(
            examples: [
              buildBocNovelDebitExample(
                sender: '+94771234567',
                body: sms1,
                amountMinor: 125050,
                accountRef: 'XX9906',
                description: 'Kandy Baker',
                balanceMinor: 5000000,
                occurredAt: DateTime(2026, 12, 10, 14, 5),
              ),
            ],
          );
      expect(unknownSender.status, CandidateGenerationStatus.rejected);

      // Conflicting sender/body bank identity rejected.
      final CandidateGenerationResult conflicting = await generator
          .generateAndSave(
            examples: [
              buildBocNovelDebitExample(
                sender: 'BOC',
                body: 'Commercial Bank Alert: Debit LKR 1,250.50 on A/C XX9906 on 10/12/2026 14:05',
                amountMinor: 125050,
                accountRef: 'XX9906',
                description: 'Commercial Bank Alert',
                balanceMinor: 5000000,
                occurredAt: DateTime(2026, 12, 10, 14, 5),
              ),
            ],
          );
      expect(conflicting.status, CandidateGenerationStatus.rejected);
    });

    test('avoids mistaking transaction reference numbers or account numbers for amounts', () async {
      final InMemoryLearnedSmsTemplateRepository repo =
          InMemoryLearnedSmsTemplateRepository();
      final SmsCandidateTemplateGenerator generator =
          SmsCandidateTemplateGenerator(
            templateRepository: repo,
            formatDetector: const BankFormatDetector(
              allowLegacyUnverifiedSenders: true,
            ),
            clock: () => fixedNow,
          );

      const String refFirstBody =
          'BOC Alert: Ref: 987654 A/C 0011223344 Debited LKR 2,500.00 at Lanka Fuel on 10/12/2026 14:10 Avl Bal LKR 15,000.00';

      final CandidateGenerationResult gen = await generator.generateAndSave(
        examples: [
          buildBocNovelDebitExample(
            body: refFirstBody,
            amountMinor: 250000,
            accountRef: '0011223344',
            description: 'Lanka Fuel',
            balanceMinor: 1500000,
            occurredAt: DateTime(2026, 12, 10, 14, 10),
          ),
        ],
      );

      expect(gen.status, CandidateGenerationStatus.created);
      const SmsTemplateExecutor executor = SmsTemplateExecutor();
      final TemplateExecutionResult executed = executor.execute(
        template: gen.template!,
        notification: IncomingSmsNotification(
          notificationKey: 'nk_ref_first',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body: refFirstBody,
          receivedAt: fixedNow,
        ),
        trustedBankFormat: SmsBankFormat.bankOfCeylon,
      );
      expect(executed.isSuccess, isTrue);
      expect(executed.transaction!.amountMinor, 250000);
      expect(executed.transaction!.amountMinor, isNot(98765400));
      expect(executed.transaction!.availableBalanceMinor, 1500000);
      expect(executed.transaction!.accountReference, '0011223344');
    });
  });

  group('Phase B3 — Validation & Lifecycle Management', () {
    test('requires multiple positive examples, rejects malformed dates/amounts and OTPs, and enforces approval prerequisites', () async {
      final InMemoryLearnedSmsTemplateRepository repo =
          InMemoryLearnedSmsTemplateRepository();
      final SmsCandidateTemplateGenerator generator =
          SmsCandidateTemplateGenerator(
            templateRepository: repo,
            formatDetector: const BankFormatDetector(
              allowLegacyUnverifiedSenders: true,
            ),
            clock: () => fixedNow,
          );
      final SmsTemplateLifecycleService lifecycle = SmsTemplateLifecycleService(
        templateRepository: repo,
        clock: () => fixedNow,
      );

      const String ex1 =
          'BOC Alert: Wallet Debit of LKR 1,234.50 on A/C XX9906 at Kandy Baker on 10/12/2026 14:05 Avl Bal LKR 50,000.00';
      const String ex2 =
          'BOC Alert: Wallet Debit of LKR 2,500.00 on A/C XX9906 at Colombo Mart on 11/12/2026 09:30 Avl Bal LKR 47,500.00';

      final CandidateGenerationResult gen = await generator.generateAndSave(
        examples: [
          buildBocNovelDebitExample(
            body: ex1,
            amountMinor: 123450,
            accountRef: 'XX9906',
            description: 'Kandy Baker',
            balanceMinor: 5000000,
            occurredAt: DateTime(2026, 12, 10, 14, 5),
          ),
        ],
      );
      expect(gen.status, CandidateGenerationStatus.created);
      final LearnedSmsTemplate candidate = gen.template!;

      // Single positive example must fail multi-example validation and block approval.
      final TemplateLifecycleMutationResult singleExampleRes = await lifecycle
          .approveAndActivate(
            templateId: candidate.id,
            validationExamples: [
              TemplateValidationExample.positive(
                sender: 'BOC',
                body: ex1,
                expectedDirection: SmsTransactionType.debit,
                expectedAmountMinor: 123450,
                expectedCurrency: 'LKR',
                expectedAccountReference: 'XX9906',
                expectedDescription: 'Kandy Baker',
                expectedAvailableBalanceMinor: 5000000,
                expectedOccurredAt: DateTime(2026, 12, 10, 14, 5),
              ),
            ],
          );
      expect(singleExampleRes.succeeded, isFalse);

      // Multi-example validation including invalid date/amount/OTP negative examples succeeds cleanly.
      final TemplateLifecycleMutationResult validatedRes = await lifecycle
          .validateTemplate(
            templateId: candidate.id,
            examples: [
              TemplateValidationExample.positive(
                sender: 'BOC',
                body: ex1,
                expectedDirection: SmsTransactionType.debit,
                expectedAmountMinor: 123450,
                expectedCurrency: 'LKR',
                expectedAccountReference: 'XX9906',
                expectedDescription: 'Kandy Baker',
                expectedAvailableBalanceMinor: 5000000,
                expectedOccurredAt: DateTime(2026, 12, 10, 14, 5),
              ),
              TemplateValidationExample.positive(
                sender: 'BOC',
                body: ex2,
                expectedDirection: SmsTransactionType.debit,
                expectedAmountMinor: 250000,
                expectedCurrency: 'LKR',
                expectedAccountReference: 'XX9906',
                expectedDescription: 'Colombo Mart',
                expectedAvailableBalanceMinor: 4750000,
                expectedOccurredAt: DateTime(2026, 12, 11, 9, 30),
              ),
              const TemplateValidationExample.negative(
                sender: 'BOC',
                body: 'BOC: Your OTP code is 123456 for login verification.',
              ),
              const TemplateValidationExample.negative(
                sender: 'BOC',
                body: 'BOC Alert: Wallet Debit of LKR 0.00 on A/C XX9906 at Kandy Baker on 31/02/2026 14:05 Avl Bal LKR 50,000.00',
              ),
            ],
          );
      expect(validatedRes.succeeded, isTrue);
      expect(validatedRes.validationReport!.positivePassedCount, 2);

      // Candidate & pendingApproval cannot match live SMS before approval.
      final RepositoryLocalSmsTemplateMatcher matcher =
          RepositoryLocalSmsTemplateMatcher(
            templateRepository: repo,
            allowLegacyUnverifiedSenders: true,
          );
      const SmsPreprocessor preprocessor = SmsPreprocessor();
      const BankFormatDetector detector = BankFormatDetector(
        allowLegacyUnverifiedSenders: true,
      );

      Future<SmsParseResult?> runMatcher(String body) {
        final PreprocessedSms pre = preprocessor.preprocess(
          sender: 'BOC',
          body: body,
        );
        final TrustedBankSenderMatchResult senderMatch = detector.senderRegistry
            .resolveSender('BOC');
        final BankFormatDetectionResult det = detector.detect(
          sender: 'BOC',
          message: pre.normalizedBody,
        );
        return matcher.tryParse(
          notification: IncomingSmsNotification(
            notificationKey: 'nk_${body.hashCode}',
            packageName: 'com.google.android.apps.messaging',
            sender: 'BOC',
            body: body,
            receivedAt: fixedNow,
          ),
          preprocessed: pre,
          senderMatch: senderMatch,
          detection: det,
        );
      }

      expect(await runMatcher(ex1), isNull);
      await lifecycle.submitForApproval(candidate.id);
      expect(await runMatcher(ex1), isNull);

      // Approve explicitly -> now active template parses live SMS!
      final TemplateLifecycleMutationResult approved = await lifecycle
          .approveAndActivate(templateId: candidate.id);
      expect(approved.succeeded, isTrue);
      expect(
        approved.template!.lifecycleStatus,
        LearnedTemplateLifecycleStatus.active,
      );
      expect(approved.template!.approvedAt, isNotNull);

      final SmsParseResult? liveParsed = await runMatcher(ex1);
      expect(liveParsed, isNotNull);
      expect(liveParsed!.isSuccess, isTrue);
      expect(
        liveParsed.transaction!.parsingSource,
        SmsParsingSource.learnedTemplate,
      );
      expect(liveParsed.transaction!.templateId, candidate.id);
      expect(liveParsed.transaction!.amountMinor, 123450);

      // Suspend and retire stop live parsing immediately.
      await lifecycle.suspendTemplate(
        templateId: candidate.id,
        reason: 'Manual test suspend',
      );
      expect(await runMatcher(ex1), isNull);
    });

    test('preserves version history and safely rolls back from v2 to earlier validated v1', () async {
      final InMemoryLearnedSmsTemplateRepository repo =
          InMemoryLearnedSmsTemplateRepository();
      final SmsCandidateTemplateGenerator generator =
          SmsCandidateTemplateGenerator(
            templateRepository: repo,
            formatDetector: const BankFormatDetector(
              allowLegacyUnverifiedSenders: true,
            ),
            clock: () => fixedNow,
          );
      final SmsTemplateLifecycleService lifecycle = SmsTemplateLifecycleService(
        templateRepository: repo,
        clock: () => fixedNow,
      );

      const String v1Ex1 =
          'BOC Alert: Wallet Debit of LKR 1,100.00 on A/C XX9906 at Shop A on 10/12/2026 10:00';
      const String v1Ex2 =
          'BOC Alert: Wallet Debit of LKR 2,200.00 on A/C XX9906 at Shop B on 10/12/2026 11:00';

      final LearnedSmsTemplate v1 = (await generator.generateAndSave(
        examples: [
          buildBocNovelDebitExample(
            body: v1Ex1,
            amountMinor: 110000,
            accountRef: 'XX9906',
            description: 'Shop A',
            balanceMinor: 0,
            occurredAt: DateTime(2026, 12, 10, 10, 0),
          ),
        ],
      )).template!;

      final TemplateLifecycleMutationResult v1Approve = await lifecycle
          .approveAndActivate(
            templateId: v1.id,
            validationExamples: [
              TemplateValidationExample.positive(
                sender: 'BOC',
                body: v1Ex1,
                expectedDirection: SmsTransactionType.debit,
                expectedAmountMinor: 110000,
                expectedCurrency: 'LKR',
                expectedAccountReference: 'XX9906',
                expectedDescription: 'Shop A',
                expectedOccurredAt: DateTime(2026, 12, 10, 10, 0),
              ),
              TemplateValidationExample.positive(
                sender: 'BOC',
                body: v1Ex2,
                expectedDirection: SmsTransactionType.debit,
                expectedAmountMinor: 220000,
                expectedCurrency: 'LKR',
                expectedAccountReference: 'XX9906',
                expectedDescription: 'Shop B',
                expectedOccurredAt: DateTime(2026, 12, 10, 11, 0),
              ),
            ],
          );
      expect(v1Approve.succeeded, isTrue);

      const String v2Ex1 =
          'BOC Alert: Wallet Debit V2 of LKR 1,500.00 on A/C XX9906 at Shop C on 10/12/2026 12:00';
      const String v2Ex2 =
          'BOC Alert: Wallet Debit V2 of LKR 3,500.00 on A/C XX9906 at Shop D on 10/12/2026 13:00';

      final LearnedSmsTemplate v2 = (await generator.generateAndSave(
        supersedesTemplateId: v1.id,
        explicitGroupId: v1.templateGroupId,
        examples: [
          buildBocNovelDebitExample(
            body: v2Ex1,
            amountMinor: 150000,
            accountRef: 'XX9906',
            description: 'Shop C',
            balanceMinor: 0,
            occurredAt: DateTime(2026, 12, 10, 12, 0),
          ),
        ],
      )).template!;

      expect(v2.templateVersion, 2);
      expect(v2.supersededTemplateId, v1.id);

      final TemplateLifecycleMutationResult v2Approve = await lifecycle
          .approveAndActivate(
            templateId: v2.id,
            validationExamples: [
              TemplateValidationExample.positive(
                sender: 'BOC',
                body: v2Ex1,
                expectedDirection: SmsTransactionType.debit,
                expectedAmountMinor: 150000,
                expectedCurrency: 'LKR',
                expectedAccountReference: 'XX9906',
                expectedDescription: 'Shop C',
                expectedOccurredAt: DateTime(2026, 12, 10, 12, 0),
              ),
              TemplateValidationExample.positive(
                sender: 'BOC',
                body: v2Ex2,
                expectedDirection: SmsTransactionType.debit,
                expectedAmountMinor: 350000,
                expectedCurrency: 'LKR',
                expectedAccountReference: 'XX9906',
                expectedDescription: 'Shop D',
                expectedOccurredAt: DateTime(2026, 12, 10, 13, 0),
              ),
            ],
          );
      expect(v2Approve.succeeded, isTrue);

      // v1 preserved as retired when v2 becomes active.
      expect(
        (await repo.getById(v1.id))!.lifecycleStatus,
        LearnedTemplateLifecycleStatus.retired,
      );
      expect(
        (await repo.getById(v2.id))!.lifecycleStatus,
        LearnedTemplateLifecycleStatus.active,
      );

      // Rollback restores v1 active and retires v2.
      final TemplateLifecycleMutationResult rollback = await lifecycle
          .rollbackToVersion(targetTemplateId: v1.id);
      expect(rollback.succeeded, isTrue);
      expect(
        (await repo.getById(v1.id))!.lifecycleStatus,
        LearnedTemplateLifecycleStatus.active,
      );
      expect(
        (await repo.getById(v2.id))!.lifecycleStatus,
        LearnedTemplateLifecycleStatus.retired,
      );
    });
  });

  group('Phase B3 — Performance Monitoring & Auto-Suspension', () {
    test('tracks successes/failures, resets consecutive failures on success, auto-suspends on threshold, and never auto-reactivates', () async {
      final InMemoryLearnedSmsTemplateRepository repo =
          InMemoryLearnedSmsTemplateRepository();
      final SmsCandidateTemplateGenerator generator =
          SmsCandidateTemplateGenerator(
            templateRepository: repo,
            formatDetector: const BankFormatDetector(
              allowLegacyUnverifiedSenders: true,
            ),
            clock: () => fixedNow,
          );
      final SmsTemplateLifecycleService lifecycle = SmsTemplateLifecycleService(
        templateRepository: repo,
        consecutiveFailureSuspensionThreshold: 3,
        clock: () => fixedNow,
      );

      const String sms1 =
          'BOC Alert: Wallet Debit of LKR 1,250.00 on A/C XX9906 at Kandy Baker on 10/12/2026 14:05 Avl Bal LKR 50,000.00';
      const String sms2 =
          'BOC Alert: Wallet Debit of LKR 2,250.00 on A/C XX9906 at Colombo Mart on 11/12/2026 14:05 Avl Bal LKR 47,750.00';

      final LearnedSmsTemplate tpl = (await generator.generateAndSave(
        examples: [
          buildBocNovelDebitExample(
            body: sms1,
            amountMinor: 125000,
            accountRef: 'XX9906',
            description: 'Kandy Baker',
            balanceMinor: 5000000,
            occurredAt: DateTime(2026, 12, 10, 14, 5),
          ),
        ],
      )).template!;

      final TemplateLifecycleMutationResult perfApprove = await lifecycle
          .approveAndActivate(
            templateId: tpl.id,
            validationExamples: [
              TemplateValidationExample.positive(
                sender: 'BOC',
                body: sms1,
                expectedDirection: SmsTransactionType.debit,
                expectedAmountMinor: 125000,
                expectedCurrency: 'LKR',
                expectedAccountReference: 'XX9906',
                expectedDescription: 'Kandy Baker',
                expectedAvailableBalanceMinor: 5000000,
                expectedOccurredAt: DateTime(2026, 12, 10, 14, 5),
              ),
              TemplateValidationExample.positive(
                sender: 'BOC',
                body: sms2,
                expectedDirection: SmsTransactionType.debit,
                expectedAmountMinor: 225000,
                expectedCurrency: 'LKR',
                expectedAccountReference: 'XX9906',
                expectedDescription: 'Colombo Mart',
                expectedAvailableBalanceMinor: 4775000,
                expectedOccurredAt: DateTime(2026, 12, 11, 14, 5),
              ),
            ],
          );
      expect(perfApprove.succeeded, isTrue);

      final RepositoryLocalSmsTemplateMatcher matcher =
          RepositoryLocalSmsTemplateMatcher(
            templateRepository: repo,
            lifecycleService: lifecycle,
            allowLegacyUnverifiedSenders: true,
            consecutiveFailureSuspensionThreshold: 3,
            clock: () => fixedNow,
          );
      const SmsPreprocessor preprocessor = SmsPreprocessor();
      const BankFormatDetector detector = BankFormatDetector(
        allowLegacyUnverifiedSenders: true,
      );

      Future<SmsParseResult?> runBody(String body) {
        final PreprocessedSms pre = preprocessor.preprocess(
          sender: 'BOC',
          body: body,
        );
        return matcher.tryParse(
          notification: IncomingSmsNotification(
            notificationKey: 'nk_${body.hashCode}',
            packageName: 'com.google.android.apps.messaging',
            sender: 'BOC',
            body: body,
            receivedAt: fixedNow,
          ),
          preprocessed: pre,
          senderMatch: detector.senderRegistry.resolveSender('BOC'),
          detection: detector.detect(
            sender: 'BOC',
            message: pre.normalizedBody,
          ),
        );
      }

      // 1. Unrelated SMS format does NOT increment failure count.
      expect(
        await runBody('BOC Completely Different Unmatched Message'),
        isNull,
      );
      expect((await repo.getById(tpl.id))!.failureCount, 0);

      // 2. Pattern-matched invalid amount/date failure (e.g. LKR 0.00 -> invalid).
      expect(
        await runBody(
          'BOC Alert: Wallet Debit of LKR 0.00 on A/C XX9906 at Kandy Baker on 10/12/2026 14:05 Avl Bal LKR 50,000.00',
        ),
        isNull,
      );
      LearnedSmsTemplate state = (await repo.getById(tpl.id))!;
      expect(state.failureCount, 1);
      expect(state.consecutiveFailureCount, 1);
      expect(state.lifecycleStatus, LearnedTemplateLifecycleStatus.active);

      // 3. Valid match resets consecutiveFailureCount to 0 and increments successCount.
      expect(await runBody(sms1), isNotNull);
      state = (await repo.getById(tpl.id))!;
      expect(state.successCount, 1);
      expect(state.consecutiveFailureCount, 0);

      // 4. Three consecutive pattern-matched failures trigger auto-suspension!
      const String badDateSms =
          'BOC Alert: Wallet Debit of LKR 500.00 on A/C XX9906 at Kandy Baker on 31/02/2026 14:05 Avl Bal LKR 50,000.00';
      await runBody(badDateSms);
      await runBody(badDateSms);
      await runBody(badDateSms);

      state = (await repo.getById(tpl.id))!;
      expect(state.lifecycleStatus, LearnedTemplateLifecycleStatus.suspended);
      expect(state.consecutiveFailureCount, 3);
      expect(
        LearnedTemplateSpec.tryFromJsonString(state.extractionSpecJson)!
            .suspensionReason,
        contains('Auto-suspended'),
      );

      // Suspended template immediately refuses valid SMS and recordMatchSuccess cannot reactivate it.
      expect(await runBody(sms2), isNull);
      await lifecycle.recordMatchSuccess(tpl.id);
      expect(
        (await repo.getById(tpl.id))!.lifecycleStatus,
        LearnedTemplateLifecycleStatus.suspended,
      );
    });
  });

  group('Phase B3 — Pipeline Priority & Auto-Sync Safety', () {
    test('preserves deterministic parser priority, learned provenance, Review First gate (<3 matches), and Auto-Sync gate (>=3 matches), while blocking Cash on Hand', () async {
      final InMemoryLearnedSmsTemplateRepository templateRepo =
          InMemoryLearnedSmsTemplateRepository();
      final InMemoryAccountRepository accountRepo = InMemoryAccountRepository(
        initialAccounts: [
          const Account(
            id: 'acc_boc',
            name: 'BOC Savings',
            subtitle: 'Savings •••• 9906',
            color: Color(0xFFF59E0B),
            balanceMinor: 10000000,
            currency: Currency.lkr,
          ),
          const Account(
            id: 'acc_cash',
            name: 'Cash on Hand',
            subtitle: 'Physical Cash',
            color: Color(0xFF10B981),
            balanceMinor: 500000,
            currency: Currency.lkr,
            type: AccountType.cash,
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
      final InMemoryDeferredSmsRepository deferredRepo =
          InMemoryDeferredSmsRepository();
      final InMemorySmsSyncSettingsRepository settingsRepo =
          InMemorySmsSyncSettingsRepository(
            initialSettings: SmsSyncSettings(
              isEnabled: true,
              syncMode: SmsSyncMode.autoSync,
              minAutoSyncConfidence: 0.75,
              bocEnabled: true,
              showPostRecordAlerts: false,
              rawSmsRetentionDays: 30,
              updatedAt: fixedNow,
            ),
          );
      final InMemorySmsAccountMappingRepository mappingRepo =
          InMemorySmsAccountMappingRepository(
            initial: [
              SmsAccountMapping(
                id: 'map_boc_9906',
                bankFormat: SmsBankFormat.bankOfCeylon.name,
                accountReferenceNormalized: 'XX9906',
                accountId: 'acc_boc',
                allowAutoSync: true,
                createdAt: fixedNow,
              ),
              SmsAccountMapping(
                id: 'map_boc_det_906',
                bankFormat: SmsBankFormat.bankOfCeylon.name,
                accountReferenceNormalized: 'XXXXXXXXXX906',
                accountId: 'acc_boc',
                allowAutoSync: true,
                createdAt: fixedNow,
              ),
            ],
          );
      final FakeSmsNotificationSource notificationSource =
          FakeSmsNotificationSource();

      final SmsCandidateTemplateGenerator generator =
          SmsCandidateTemplateGenerator(
            templateRepository: templateRepo,
            formatDetector: const BankFormatDetector(
              allowLegacyUnverifiedSenders: true,
            ),
            clock: () => fixedNow,
          );
      final SmsTemplateLifecycleService lifecycle = SmsTemplateLifecycleService(
        templateRepository: templateRepo,
        clock: () => fixedNow,
      );

      const String novelFormat1 =
          'BOC Alert: Wallet Debit of LKR 1,000.00 on A/C XX9906 at Cafe A on 10/12/2026 12:00 Avl Bal LKR 99,000.00';
      const String novelFormat2 =
          'BOC Alert: Wallet Debit of LKR 2,000.00 on A/C XX9906 at Cafe B on 10/12/2026 13:00 Avl Bal LKR 97,000.00';

      final LearnedSmsTemplate tpl = (await generator.generateAndSave(
        examples: [
          buildBocNovelDebitExample(
            body: novelFormat1,
            amountMinor: 100000,
            accountRef: 'XX9906',
            description: 'Cafe A',
            balanceMinor: 9900000,
            occurredAt: DateTime(2026, 12, 10, 12, 0),
          ),
        ],
      )).template!;

      final TemplateLifecycleMutationResult pipeApprove = await lifecycle
          .approveAndActivate(
            templateId: tpl.id,
            validationExamples: [
              TemplateValidationExample.positive(
                sender: 'BOC',
                body: novelFormat1,
                expectedDirection: SmsTransactionType.debit,
                expectedAmountMinor: 100000,
                expectedCurrency: 'LKR',
                expectedAccountReference: 'XX9906',
                expectedDescription: 'Cafe A',
                expectedAvailableBalanceMinor: 9900000,
                expectedOccurredAt: DateTime(2026, 12, 10, 12, 0),
              ),
              TemplateValidationExample.positive(
                sender: 'BOC',
                body: novelFormat2,
                expectedDirection: SmsTransactionType.debit,
                expectedAmountMinor: 200000,
                expectedCurrency: 'LKR',
                expectedAccountReference: 'XX9906',
                expectedDescription: 'Cafe B',
                expectedAvailableBalanceMinor: 9700000,
                expectedOccurredAt: DateTime(2026, 12, 10, 13, 0),
              ),
            ],
          );
      expect(pipeApprove.succeeded, isTrue);

      final SmsSyncProcessor processor = SmsSyncProcessor(
        notificationSource: notificationSource,
        settingsRepository: settingsRepo,
        mappingRepository: mappingRepo,
        pendingSmsRepository: pendingRepo,
        transactionRepository: txRepo,
        accountRepository: accountRepo,
        deferredSmsRepository: deferredRepo,
        parser: const SmsTransactionParser(
          formatDetector: BankFormatDetector(
            allowLegacyUnverifiedSenders: true,
          ),
        ),
        localTemplateMatcher: RepositoryLocalSmsTemplateMatcher(
          templateRepository: templateRepo,
          allowLegacyUnverifiedSenders: true,
          clock: () => fixedNow,
        ),
        learnedTemplateRepository: templateRepo,
        clock: () => fixedNow,
      );

      // 1. Standard deterministic BOC SMS keeps deterministic priority.
      notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_det_1',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body: 'Online Transfer Debit Rs 500.00 From A/C No XXXXXXXXXX906. Balance available Rs 100000.00 - Thank you for banking with BOC',
          receivedAt: fixedNow,
        ),
      );
      await processor.processPendingQueue(
        engineKind: SmsEngineKind.main,
        ownerToken: 'fg_1',
      );
      final List<TransactionRecord> detTxns = await txRepo.getTransactions();
      expect(detTxns, hasLength(1));
      expect(detTxns.single.parsingSource, SmsParsingSource.deterministic);
      expect(detTxns.single.templateId, isNull);

      // 2. First 2 learned-template matches (< 3 threshold) stay in Review First!
      for (int i = 1; i <= 2; i++) {
        notificationSource.enqueueIncomingForSync(
          IncomingSmsNotification(
            notificationKey: 'nk_lt_$i',
            packageName: 'com.google.android.apps.messaging',
            sender: 'BOC',
            body:
                'BOC Alert: Wallet Debit of LKR $i,000.00 on A/C XX9906 at Shop $i on 10/12/2026 12:0$i Avl Bal LKR 95,000.00',
            receivedAt: fixedNow.add(Duration(minutes: 10 + i)),
          ),
        );
      }
      final SmsSyncCycleResult reviewCycle = await processor
          .processPendingQueue(
            engineKind: SmsEngineKind.main,
            ownerToken: 'fg_2',
          );
      expect(reviewCycle.pendingSaved, 2);
      expect(reviewCycle.autoRecorded, 0);

      final List<PendingSmsTransaction> pendingRows = await pendingRepo
          .getPendingTransactions(status: PendingSmsStatus.pending);
      expect(pendingRows, hasLength(2));
      expect(
        pendingRows.every(
          (PendingSmsTransaction p) =>
              p.parsingSource == SmsParsingSource.learnedTemplate &&
              p.templateId == tpl.id &&
              p.templateVersion == 1,
        ),
        isTrue,
      );

      // 3. Third validated live match reaches successCount == 3 -> qualifies for Auto-Sync!
      notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_lt_3',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body: 'BOC Alert: Wallet Debit of LKR 3,000.00 on A/C XX9906 at Shop 3 on 10/12/2026 12:03 Avl Bal LKR 92,000.00',
          receivedAt: fixedNow.add(const Duration(minutes: 20)),
        ),
      );
      final SmsSyncCycleResult autoCycle = await processor.processPendingQueue(
        engineKind: SmsEngineKind.main,
        ownerToken: 'fg_3',
      );
      expect(autoCycle.autoRecorded, 1);

      final List<TransactionRecord> allTxns = await txRepo.getTransactions();
      final TransactionRecord learnedLedgerTx = allTxns.firstWhere(
        (TransactionRecord t) =>
            t.parsingSource == SmsParsingSource.learnedTemplate,
      );
      expect(learnedLedgerTx.templateId, tpl.id);
      expect(learnedLedgerTx.templateVersion, 1);
      expect(learnedLedgerTx.amountMinor, 300000);
      expect(
        learnedLedgerTx.notificationReceivedAt,
        fixedNow.add(const Duration(minutes: 20)),
      );
      expect(
        learnedLedgerTx.occurredAt,
        isNot(equals(learnedLedgerTx.notificationReceivedAt)),
      );

      // 4. Unknown sender with identical body NEVER uses learned template & NEVER creates transaction.
      notificationSource.enqueueIncomingForSync(
        IncomingSmsNotification(
          notificationKey: 'nk_untrusted_lt',
          packageName: 'com.google.android.apps.messaging',
          sender: '+94771234567',
          body: 'BOC Alert: Wallet Debit of LKR 4,500.00 on A/C XX9906 at Shop 4 on 10/12/2026 12:04 Avl Bal LKR 87,500.00',
          receivedAt: fixedNow.add(const Duration(minutes: 25)),
        ),
      );
      final SmsSyncCycleResult untrustedCycle = await processor
          .processPendingQueue(
            engineKind: SmsEngineKind.main,
            ownerToken: 'fg_4',
          );
      expect(untrustedCycle.deferredCount, 1);
      expect(untrustedCycle.autoRecorded, 0);
      expect(untrustedCycle.pendingSaved, 0);
      final List<DeferredSmsInterpretation> deferredList =
          (await deferredRepo.getRecords())
              .where(
                (DeferredSmsInterpretation r) =>
                    r.processingStatus == DeferredSmsProcessingStatus.deferred,
              )
              .toList();
      expect(deferredList, hasLength(1));
      expect(deferredList.single.bankFormat, isNull);

      // 5. Direct evaluator check: Cash on Hand and missing validation cannot Auto-Sync.
      const SmsAutoSyncEligibilityEvaluator eval =
          SmsAutoSyncEligibilityEvaluator();
      final Account cashAccount =
          await accountRepo.getAccountById('acc_cash') ??
          const Account(
            id: 'acc_cash',
            name: 'Cash',
            color: Color(0xFF10B981),
            balanceMinor: 0,
            currency: Currency.lkr,
            type: AccountType.cash,
          );
      final SmsAutoSyncEligibilityResult blockedCash = eval.evaluate(
        settings: await settingsRepo.getSettings(),
        parseSuccess: true,
        bankFormat: SmsBankFormat.bankOfCeylon,
        amountMinor: 100000,
        transactionType: SmsTransactionType.debit,
        confidence: 0.95,
        validation: const SmsTransactionValidator().validate(
          ParsedSmsTransaction(
            id: 'v_1',
            transactionType: SmsTransactionType.debit,
            amount: 1000,
            amountMinor: 100000,
            currency: 'LKR',
            bankName: SmsBankFormat.bankOfCeylon.bankName,
            bankFormat: SmsBankFormat.bankOfCeylon,
            description: 'Shop',
            occurredAt: DateTime(2026, 12, 10, 12, 0),
            rawSms: 'raw',
            confidence: 0.95,
            parsingSource: SmsParsingSource.learnedTemplate,
          ),
        ),
        isPossibleDuplicate: false,
        accountMatch: processor.accountMatcher.match(
          bankFormat: SmsBankFormat.bankOfCeylon,
          accountReference: 'XX9906',
          transactionCurrency: 'LKR',
          accounts: [cashAccount],
          mappings: [
            SmsAccountMapping(
              id: 'map_cash_bad',
              bankFormat: SmsBankFormat.bankOfCeylon.name,
              accountReferenceNormalized: 'XX9906',
              accountId: 'acc_cash',
              allowAutoSync: true,
              createdAt: fixedNow,
            ),
          ],
        ),
        parsingSource: SmsParsingSource.learnedTemplate,
        learnedTemplateValidated: true,
        learnedTemplateSuccessCount: 5,
      );
      expect(blockedCash.isEligible, isFalse);

      await notificationSource.dispose();
    });
  });
}
