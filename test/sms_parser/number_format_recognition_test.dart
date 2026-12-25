import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:finance_app/data/repositories/learned_sms_template_repository.dart';
import 'package:finance_app/domain/models/account.dart';
import 'package:finance_app/domain/models/currency.dart';
import 'package:finance_app/domain/models/learned_sms_template.dart';
import 'package:finance_app/sms_parser/domain/models/incoming_sms_notification.dart';
import 'package:finance_app/sms_parser/domain/models/learned_template_spec.dart';
import 'package:finance_app/sms_parser/domain/models/native_sms_queue_models.dart';
import 'package:finance_app/sms_parser/domain/models/parsed_sms_transaction.dart';
import 'package:finance_app/sms_parser/domain/models/sms_bank_format.dart';
import 'package:finance_app/sms_parser/domain/services/sms_candidate_template_generator.dart';
import 'package:finance_app/sms_parser/domain/services/sms_template_executor.dart';
import 'package:finance_app/sms_parser/domain/services/sms_template_fingerprint_generator.dart';
import 'package:finance_app/sms_parser/domain/services/unsupported_sms_candidate_inspector.dart';

void main() {
  final DateTime baseTime = DateTime(2026, 12, 25, 23, 20);

  group('Monetary Number Format Recognition (Grouped & Ungrouped)', () {
    const SmsTemplateExecutor executor = SmsTemplateExecutor();
    const SmsTemplateFingerprintGenerator fingerprintGenerator =
        SmsTemplateFingerprintGenerator();
    const UnsupportedSmsCandidateInspector inspector =
        UnsupportedSmsCandidateInspector();

    test('generates a variable-balance template for the Rs 350.00 / 11603.40 BOC SMS without hardcoding balance or reference, and executes cleanly across all valid grouped and ungrouped number formats', () async {
      final InMemoryLearnedSmsTemplateRepository repo =
          InMemoryLearnedSmsTemplateRepository();
      final SmsCandidateTemplateGenerator generator =
          SmsCandidateTemplateGenerator(
            templateRepository: repo,
            clock: () => baseTime,
          );

      const String trainingBody =
          'BOC Alert: Your account XXXX906 was debited LKR 350.00. '
          'Available balance: LKR 11603.40. Transaction ID: BOC987654. Thank you.';

      final CandidateGenerationResult gen = await generator.generateAndSave(
        examples: <CandidateSmsExample>[
          CandidateSmsExample(
            sender: 'BOC',
            body: trainingBody,
            reviewedTransaction: ParsedSmsTransaction(
              id: 'rev_350',
              transactionType: SmsTransactionType.debit,
              amount: 350.00,
              amountMinor: 35000,
              currency: 'LKR',
              bankName: SmsBankFormat.bankOfCeylon.bankName,
              bankFormat: SmsBankFormat.bankOfCeylon,
              accountReference: 'XXXX906',
              availableBalance: 11603.40,
              availableBalanceMinor: 1160340,
              description: 'Bank of Ceylon (BOC) Debit',
              occurredAt: baseTime,
              rawSms: trainingBody,
              confidence: 0.70,
            ),
            receivedAt: baseTime,
          ),
        ],
      );

      expect(gen.status, CandidateGenerationStatus.created);
      final LearnedSmsTemplate template = gen.template!;
      final LearnedTemplateSpec spec = LearnedTemplateSpec.tryFromJsonString(
        template.extractionSpecJson,
      )!;

      // Balance and transaction ID must NOT be hardcoded into the regex.
      expect(spec.balanceGroup, isNotNull);
      expect(spec.bodyPattern, isNot(contains('11603')));
      expect(spec.bodyPattern, isNot(contains('BOC987654')));
      expect(template.structuralPreview, contains('<BALANCE>'));
      expect(template.structuralPreview, isNot(contains('11603')));
      expect(template.structuralPreview, isNot(contains('<NUM>')));

      // Verify valid grouped and ungrouped monetary values for both amount & balance.
      final List<
        ({String amountText, int amountMinor, String balText, int balMinor})
      >
      validCases = [
        (
          amountText: '350.00',
          amountMinor: 35000,
          balText: '11603.40',
          balMinor: 1160340,
        ),
        (
          amountText: '9258.40',
          amountMinor: 925840,
          balText: '9258.40',
          balMinor: 925840,
        ),
        (
          amountText: '11603.40',
          amountMinor: 1160340,
          balText: '11,603.40',
          balMinor: 1160340,
        ),
        (
          amountText: '11,603.40',
          amountMinor: 1160340,
          balText: '1,234,567.89',
          balMinor: 123456789,
        ),
        (
          amountText: '1,234,567.89',
          amountMinor: 123456789,
          balText: '350.00',
          balMinor: 35000,
        ),
      ];

      for (final c in validCases) {
        final String sms =
            'BOC Alert: Your account XXXX906 was debited LKR ${c.amountText}. '
            'Available balance: LKR ${c.balText}. Transaction ID: BOC555111. Thank you.';
        final TemplateExecutionResult res = executor.execute(
          template: template,
          notification: IncomingSmsNotification(
            notificationKey: 'nk_${c.amountText}_${c.balText}',
            packageName: 'com.google.android.apps.messaging',
            sender: 'BOC',
            body: sms,
            receivedAt: baseTime,
          ),
          trustedBankFormat: SmsBankFormat.bankOfCeylon,
        );
        expect(res.isSuccess, isTrue, reason: 'Expected match for $sms');
        expect(res.transaction!.resolvedAmountMinor, c.amountMinor);
        expect(res.transaction!.resolvedAvailableBalanceMinor, c.balMinor);
        expect(res.transaction!.currency, 'LKR');
      }

      // Verify malformed comma groupings and invalid decimals are rejected
      // with NO partial match.
      const List<String> malformedValues = <String>[
        '1,23.45',
        '12,3456.78',
        '1,234,56.78',
        '12,,345.00',
        '123.456',
        '12.34.56',
      ];
      for (final String bad in malformedValues) {
        final String badAmountSms =
            'BOC Alert: Your account XXXX906 was debited LKR $bad. '
            'Available balance: LKR 11603.40. Transaction ID: BOC555111. Thank you.';
        final TemplateExecutionResult resAmt = executor.execute(
          template: template,
          notification: IncomingSmsNotification(
            notificationKey: 'nk_bad_amt_$bad',
            packageName: 'com.google.android.apps.messaging',
            sender: 'BOC',
            body: badAmountSms,
            receivedAt: baseTime,
          ),
          trustedBankFormat: SmsBankFormat.bankOfCeylon,
        );
        expect(
          resAmt.isSuccess,
          isFalse,
          reason: 'Malformed amount "$bad" must not match',
        );

        final String badBalSms =
            'BOC Alert: Your account XXXX906 was debited LKR 350.00. '
            'Available balance: LKR $bad. Transaction ID: BOC555111. Thank you.';
        final TemplateExecutionResult resBal = executor.execute(
          template: template,
          notification: IncomingSmsNotification(
            notificationKey: 'nk_bad_bal_$bad',
            packageName: 'com.google.android.apps.messaging',
            sender: 'BOC',
            body: badBalSms,
            receivedAt: baseTime,
          ),
          trustedBankFormat: SmsBankFormat.bankOfCeylon,
        );
        expect(
          resBal.isSuccess,
          isFalse,
          reason: 'Malformed balance "$bad" must not match',
        );
      }

      // Preserves bank-specific structural matching (wrong bank rejected).
      final TemplateExecutionResult wrongBank = executor.execute(
        template: template,
        notification: IncomingSmsNotification(
          notificationKey: 'nk_wrong_bank',
          packageName: 'com.google.android.apps.messaging',
          sender: 'HNB',
          body: trainingBody,
          receivedAt: baseTime,
        ),
        trustedBankFormat: SmsBankFormat.hattonNationalBank,
      );
      expect(wrongBank.isSuccess, isFalse);
      expect(wrongBank.patternMatched, isFalse);
    });

    test('SmsTemplateExecutor upgrades legacy persisted grouped-only regex patterns to match ungrouped 4+ digit amounts/balances while still rejecting malformed numbers', () {
      const LearnedTemplateSpec legacySpec = LearnedTemplateSpec(
        bodyPattern: r'^BOC\s+Alert:\s+debited\s+(LKR|Rs\.?)\s+([0-9]{1,3}(?:,[0-9]{2,3})*(?:\.[0-9]{1,2})?)\.\s+Bal\s+(LKR|Rs\.?)\s+([0-9]{1,3}(?:,[0-9]{2,3})*(?:\.[0-9]{1,2})?)\.$',
        structuralPreview:
            'BOC Alert: debited <CUR> <AMOUNT>. Bal <BAL_CUR> <BALANCE>.',
        direction: 'debit',
        defaultCurrency: 'LKR',
        currencyGroup: 1,
        amountGroup: 2,
        balanceCurrencyGroup: 3,
        balanceGroup: 4,
        staticDescription: 'BOC Debit',
      );
      final LearnedSmsTemplate legacyTemplate = LearnedSmsTemplate(
        id: 'tpl_legacy_boc',
        templateFingerprint: 'fp_legacy_boc',
        bankFormat: SmsBankFormat.bankOfCeylon.name,
        extractionSpecJson: legacySpec.toJsonString(),
        structuralPreview: legacySpec.structuralPreview,
        templateGroupId: 'grp_legacy_boc',
        lifecycleStatus: LearnedTemplateLifecycleStatus.active,
        createdAt: baseTime,
        updatedAt: baseTime,
        approvedAt: baseTime,
      );

      final TemplateExecutionResult ungroupedRes = executor.execute(
        template: legacyTemplate,
        notification: IncomingSmsNotification(
          notificationKey: 'nk_legacy_ok',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body: 'BOC Alert: debited LKR 9258.40. Bal LKR 11603.40.',
          receivedAt: baseTime,
        ),
        trustedBankFormat: SmsBankFormat.bankOfCeylon,
      );
      expect(ungroupedRes.isSuccess, isTrue);
      expect(ungroupedRes.transaction!.resolvedAmountMinor, 925840);
      expect(ungroupedRes.transaction!.resolvedAvailableBalanceMinor, 1160340);

      final TemplateExecutionResult malformedRes = executor.execute(
        template: legacyTemplate,
        notification: IncomingSmsNotification(
          notificationKey: 'nk_legacy_bad',
          packageName: 'com.google.android.apps.messaging',
          sender: 'BOC',
          body: 'BOC Alert: debited LKR 1,23.45. Bal LKR 11603.40.',
          receivedAt: baseTime,
        ),
        trustedBankFormat: SmsBankFormat.bankOfCeylon,
      );
      expect(malformedRes.isSuccess, isFalse);
    });

    test('SmsTemplateFingerprintGenerator produces identical fingerprints for ungrouped 9258.40 / 11603.40 and grouped 11,603.40 / 1,234,567.89', () {
      final TemplateFingerprintResult fpUngrouped = fingerprintGenerator
          .generate(
            bankFormat: SmsBankFormat.bankOfCeylon,
            rawBody:
                'BOC Alert: Your account XXXX906 was debited LKR 9258.40. '
                'Available balance: LKR 11603.40. Transaction ID: BOC987654. Thank you.',
          );
      final TemplateFingerprintResult fpGrouped = fingerprintGenerator.generate(
        bankFormat: SmsBankFormat.bankOfCeylon,
        rawBody:
            'BOC Alert: Your account XXXX906 was debited LKR 1,234,567.89. '
            'Available balance: LKR 11,603.40. Transaction ID: BOC111222. Thank you.',
      );

      expect(fpUngrouped.structuralPreview, fpGrouped.structuralPreview);
      expect(fpUngrouped.templateFingerprint, fpGrouped.templateFingerprint);
    });

    test('UnsupportedSmsCandidateInspector extracts grouped and ungrouped amounts/balances accurately and rejects malformed numbers without partial extraction', () {
      const Account boc906 = Account(
        id: 'acc_boc_906',
        name: 'Bank of Ceylon (BOC)',
        subtitle: 'Savings •••• 0906',
        color: Color(0xFFD97706),
        balanceMinor: 1000000,
        currency: Currency.lkr,
      );

      // 1. Exact Rs 350.00 / 11603.40 / BOC987654 SMS.
      final UnsupportedSmsCandidatePreview? preview350 = inspector.inspect(
        item: RejectedIncomingQueueItem(
          queueId: 101,
          sender: 'BOC',
          rejectionReason: NativeIncomingRejectionReason.unsupportedBankFormat,
          rawRejectionReason:
              NativeIncomingRejectionReason.unsupportedBankFormat.dbValue,
          detectedBankFormat: SmsBankFormat.bankOfCeylon.name,
          rawBody:
              'BOC Alert: Your account XXXX906 was debited LKR 350.00. '
              'Available balance: LKR 11603.40. Transaction ID: BOC987654. Thank you.',
          createdAt: baseTime,
        ),
        accounts: const [boc906],
        mappings: const [],
      );
      expect(preview350, isNotNull);
      expect(preview350!.amountMinor, 35000);
      expect(preview350.availableBalanceMinor, 1160340);
      expect(preview350.formattedAvailableBalance, 'LKR 11,603.40');
      expect(preview350.maskedAccountReference, '•••• 906');
      expect(preview350.transactionReference, 'BOC987654');

      // 2. Partial-extraction path (unknown direction) with ungrouped 9258.40
      //    and grouped 1,234,567.89.
      final UnsupportedSmsCandidatePreview? partialValid = inspector.inspect(
        item: RejectedIncomingQueueItem(
          queueId: 102,
          sender: 'BOC',
          rejectionReason: NativeIncomingRejectionReason.unsupportedBankFormat,
          rawRejectionReason:
              NativeIncomingRejectionReason.unsupportedBankFormat.dbValue,
          detectedBankFormat: SmsBankFormat.bankOfCeylon.name,
          rawBody:
              'BOC Notice: Account XXXX906 activity LKR 9258.40. '
              'Available balance: LKR 1,234,567.89.',
          createdAt: baseTime,
        ),
        accounts: const [boc906],
        mappings: const [],
      );
      expect(partialValid, isNotNull);
      expect(partialValid!.amountMinor, 925840);
      expect(partialValid.availableBalanceMinor, 123456789);
      expect(partialValid.transactionType, SmsTransactionType.unknown);

      // 3. Partial-extraction path with malformed comma grouping (1,23.45 and
      //    12,3456.78) must NOT partially extract a bogus number.
      final UnsupportedSmsCandidatePreview? partialMalformed = inspector
          .inspect(
            item: RejectedIncomingQueueItem(
              queueId: 103,
              sender: 'BOC',
              rejectionReason:
                  NativeIncomingRejectionReason.unsupportedBankFormat,
              rawRejectionReason:
                  NativeIncomingRejectionReason.unsupportedBankFormat.dbValue,
              detectedBankFormat: SmsBankFormat.bankOfCeylon.name,
              rawBody:
                  'BOC Notice: Account XXXX906 activity LKR 1,23.45. '
                  'Available balance: LKR 12,3456.78.',
              createdAt: baseTime,
            ),
            accounts: const [boc906],
            mappings: const [],
          );
      expect(partialMalformed, isNotNull);
      expect(partialMalformed!.amountMinor, isNull);
      expect(partialMalformed.availableBalanceMinor, isNull);
    });
  });
}
