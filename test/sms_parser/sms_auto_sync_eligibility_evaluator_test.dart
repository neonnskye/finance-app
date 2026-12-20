import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:finance_app/domain/models/account.dart';
import 'package:finance_app/domain/models/currency.dart';
import 'package:finance_app/domain/models/pending_sms_transaction.dart';
import 'package:finance_app/domain/models/sms_account_mapping.dart';
import 'package:finance_app/domain/models/sms_sync_settings.dart';
import 'package:finance_app/sms_parser/domain/models/parsed_sms_transaction.dart';
import 'package:finance_app/sms_parser/domain/models/sms_bank_format.dart';
import 'package:finance_app/sms_parser/domain/services/sms_account_matcher.dart';
import 'package:finance_app/sms_parser/domain/services/sms_auto_sync_eligibility_evaluator.dart';
import 'package:finance_app/sms_parser/domain/services/sms_parsing_confidence_evaluator.dart';
import 'package:finance_app/sms_parser/domain/services/sms_transaction_validator.dart';

class _SpoofedAutoSyncMatchResult extends SmsAccountMatchResult {
  const _SpoofedAutoSyncMatchResult({
    required super.status,
    required super.confidence,
    super.matchedAccount,
    super.mapping,
    super.allowAutoSync = true,
  });

  @override
  bool get isAutoSyncPermitted => true;
}

void main() {
  const SmsAutoSyncEligibilityEvaluator evaluator =
      SmsAutoSyncEligibilityEvaluator();
  final DateTime now = DateTime(2026, 12, 10, 12, 0);

  const Account bocAccount = Account(
    id: 'acc_boc',
    name: 'Bank of Ceylon',
    subtitle: 'Savings •••• 0906',
    color: Color(0xFFF59E0B),
    balanceMinor: 500000,
    currency: Currency.lkr,
  );

  const Account cashWallet = Account(
    id: 'acc_cash',
    name: 'Cash on Hand',
    subtitle: 'Physical Wallet (Daily)',
    color: Color(0xFFB45309),
    balanceMinor: 100000,
    currency: Currency.lkr,
    type: AccountType.cash,
  );

  final SmsAccountMatchResult exactTrustedMatch = SmsAccountMatchResult(
    status: SmsAccountMatchStatus.matched,
    confidence: AccountMatchConfidence.exactMapping,
    matchedAccount: bocAccount,
    mapping: SmsAccountMapping(
      id: 'map_1',
      bankFormat: SmsBankFormat.bankOfCeylon.name,
      accountReferenceNormalized: 'XXXXXXXXXX906',
      accountId: 'acc_boc',
      allowAutoSync: true,
      createdAt: now,
    ),
    allowAutoSync: true,
  );

  final SmsSyncSettings autoSyncSettings = SmsSyncSettings(
    isEnabled: true,
    syncMode: SmsSyncMode.autoSync,
    minAutoSyncConfidence: 0.85,
    bocEnabled: true,
    updatedAt: now,
  );

  final SmsValidationResult validResult = SmsValidationResult();

  group('SmsAutoSyncEligibilityEvaluator', () {
    test('permits Auto-Sync when all safety gates pass', () {
      final SmsAutoSyncEligibilityResult result = evaluator.evaluate(
        settings: autoSyncSettings,
        parseSuccess: true,
        bankFormat: SmsBankFormat.bankOfCeylon,
        amountMinor: 270000,
        transactionType: SmsTransactionType.debit,
        confidence: 0.95,
        validation: validResult,
        isPossibleDuplicate: false,
        accountMatch: exactTrustedMatch,
      );

      expect(result.isEligible, isTrue);
      expect(result.rejectionReasons, isEmpty);
    });

    test('blocks Auto-Sync on validation failure', () {
      final SmsAutoSyncEligibilityResult result = evaluator.evaluate(
        settings: autoSyncSettings,
        parseSuccess: true,
        bankFormat: SmsBankFormat.bankOfCeylon,
        amountMinor: 270000,
        transactionType: SmsTransactionType.debit,
        confidence: 0.95,
        validation: SmsValidationResult(errors: ['Invalid description']),
        isPossibleDuplicate: false,
        accountMatch: exactTrustedMatch,
      );

      expect(result.isEligible, isFalse);
      expect(
        result.rejectionReasons,
        contains(SmsAutoSyncRejectionReason.validationFailed),
      );
    });

    test('blocks Auto-Sync on possible duplicate', () {
      final SmsAutoSyncEligibilityResult result = evaluator.evaluate(
        settings: autoSyncSettings,
        parseSuccess: true,
        bankFormat: SmsBankFormat.bankOfCeylon,
        amountMinor: 270000,
        transactionType: SmsTransactionType.debit,
        confidence: 0.95,
        validation: validResult,
        isPossibleDuplicate: true,
        accountMatch: exactTrustedMatch,
      );

      expect(result.isEligible, isFalse);
      expect(
        result.rejectionReasons,
        contains(SmsAutoSyncRejectionReason.possibleDuplicate),
      );
    });

    test('blocks heuristic and untrusted bank-default account matches', () {
      final SmsAccountMatchResult heuristicMatch = SmsAccountMatchResult(
        status: SmsAccountMatchStatus.matched,
        confidence: AccountMatchConfidence.heuristic,
        matchedAccount: bocAccount,
        allowAutoSync: false,
      );

      final SmsAutoSyncEligibilityResult heuristicResult = evaluator.evaluate(
        settings: autoSyncSettings,
        parseSuccess: true,
        bankFormat: SmsBankFormat.bankOfCeylon,
        amountMinor: 270000,
        transactionType: SmsTransactionType.debit,
        confidence: 0.95,
        validation: validResult,
        isPossibleDuplicate: false,
        accountMatch: heuristicMatch,
      );

      expect(heuristicResult.isEligible, isFalse);
      expect(
        heuristicResult.rejectionReasons,
        contains(SmsAutoSyncRejectionReason.accountMatchNotPermitted),
      );
    });

    test('blocks invalid or nonpositive amounts', () {
      for (final int? badAmount in const [null, 0, -500]) {
        final SmsAutoSyncEligibilityResult result = evaluator.evaluate(
          settings: autoSyncSettings,
          parseSuccess: true,
          bankFormat: SmsBankFormat.bankOfCeylon,
          amountMinor: badAmount,
          transactionType: SmsTransactionType.debit,
          confidence: 0.95,
          validation: validResult,
          isPossibleDuplicate: false,
          accountMatch: exactTrustedMatch,
        );

        expect(result.isEligible, isFalse);
        expect(
          result.rejectionReasons,
          contains(SmsAutoSyncRejectionReason.invalidAmount),
        );
      }
    });

    test('blocks unknown bank format and openSenderDemo source', () {
      final SmsAutoSyncEligibilityResult result = evaluator.evaluate(
        settings: autoSyncSettings,
        parseSuccess: true,
        bankFormat: SmsBankFormat.unknown,
        amountMinor: 270000,
        transactionType: SmsTransactionType.debit,
        confidence: 0.95,
        validation: validResult,
        isPossibleDuplicate: false,
        accountMatch: exactTrustedMatch,
        parsingSource: SmsParsingSource.openSenderDemo,
      );

      expect(result.isEligible, isFalse);
      expect(
        result.rejectionReasons,
        containsAll([
          SmsAutoSyncRejectionReason.unrecognizedBank,
          SmsAutoSyncRejectionReason.unsupportedParsingSource,
        ]),
      );
    });

    test('blocks Cash on Hand from becoming an Auto-Sync destination', () {
      final SmsAccountMatchResult cashMatch = SmsAccountMatchResult(
        status: SmsAccountMatchStatus.matched,
        confidence: AccountMatchConfidence.exactMapping,
        matchedAccount: cashWallet,
        mapping: SmsAccountMapping(
          id: 'map_cash',
          bankFormat: SmsBankFormat.bankOfCeylon.name,
          accountReferenceNormalized: 'XXXXXXXXXX906',
          accountId: cashWallet.id,
          allowAutoSync: true,
          createdAt: now,
        ),
        allowAutoSync: true,
      );

      final SmsAutoSyncEligibilityResult result = evaluator.evaluate(
        settings: autoSyncSettings,
        parseSuccess: true,
        bankFormat: SmsBankFormat.bankOfCeylon,
        amountMinor: 270000,
        transactionType: SmsTransactionType.debit,
        confidence: 0.95,
        validation: validResult,
        isPossibleDuplicate: false,
        accountMatch: cashMatch,
      );

      expect(result.isEligible, isFalse);
      expect(
        result.rejectionReasons,
        contains(SmsAutoSyncRejectionReason.cashWalletBlocked),
      );
    });

    test('blocks null matchedAccount, unmatched status, currency mismatch, and forged allow flags', () {
      final SmsAutoSyncEligibilityResult unmatched = evaluator.evaluate(
        settings: autoSyncSettings,
        parseSuccess: true,
        bankFormat: SmsBankFormat.bankOfCeylon,
        amountMinor: 270000,
        transactionType: SmsTransactionType.debit,
        confidence: 0.95,
        validation: validResult,
        isPossibleDuplicate: false,
        accountMatch: const SmsAccountMatchResult.unmatched(),
      );
      expect(unmatched.isEligible, isFalse);
      expect(
        unmatched.rejectionReasons,
        containsAll([
          SmsAutoSyncRejectionReason.unmatchedAccount,
          SmsAutoSyncRejectionReason.accountMatchNotPermitted,
        ]),
      );

      final SmsAutoSyncEligibilityResult currencyMismatch = evaluator.evaluate(
        settings: autoSyncSettings,
        parseSuccess: true,
        bankFormat: SmsBankFormat.bankOfCeylon,
        amountMinor: 270000,
        transactionType: SmsTransactionType.debit,
        confidence: 0.95,
        validation: validResult,
        isPossibleDuplicate: false,
        accountMatch: const SmsAccountMatchResult(
          status: SmsAccountMatchStatus.currencyMismatch,
          confidence: AccountMatchConfidence.none,
          matchedAccount: null,
          allowAutoSync: false,
        ),
      );
      expect(currencyMismatch.isEligible, isFalse);
      expect(
        currencyMismatch.rejectionReasons,
        containsAll([
          SmsAutoSyncRejectionReason.unmatchedAccount,
          SmsAutoSyncRejectionReason.accountMatchNotPermitted,
        ]),
      );

      final SmsAutoSyncEligibilityResult nullAccountForged = evaluator.evaluate(
        settings: autoSyncSettings,
        parseSuccess: true,
        bankFormat: SmsBankFormat.bankOfCeylon,
        amountMinor: 270000,
        transactionType: SmsTransactionType.debit,
        confidence: 0.95,
        validation: validResult,
        isPossibleDuplicate: false,
        accountMatch: const _SpoofedAutoSyncMatchResult(
          status: SmsAccountMatchStatus.matched,
          confidence: AccountMatchConfidence.exactMapping,
          matchedAccount: null,
        ),
      );
      expect(nullAccountForged.isEligible, isFalse);
      expect(
        nullAccountForged.rejectionReasons,
        containsAll([
          SmsAutoSyncRejectionReason.unmatchedAccount,
          SmsAutoSyncRejectionReason.accountMatchNotPermitted,
        ]),
      );
    });

    test('blocks untrusted bank-wide default, heuristic, and disabled-mapping Auto-Sync flags', () {
      final SmsAccountMatchResult untrustedDefault = SmsAccountMatchResult(
        status: SmsAccountMatchStatus.matched,
        confidence: AccountMatchConfidence.bankDefaultUntrusted,
        matchedAccount: bocAccount,
        mapping: SmsAccountMapping(
          id: 'map_default_untrusted',
          bankFormat: SmsBankFormat.bankOfCeylon.name,
          accountReferenceNormalized: '',
          accountId: bocAccount.id,
          allowAutoSync: false,
          createdAt: now,
        ),
        allowAutoSync: false,
      );
      final SmsAutoSyncEligibilityResult untrustedResult = evaluator.evaluate(
        settings: autoSyncSettings,
        parseSuccess: true,
        bankFormat: SmsBankFormat.bankOfCeylon,
        amountMinor: 270000,
        transactionType: SmsTransactionType.debit,
        confidence: 0.95,
        validation: validResult,
        isPossibleDuplicate: false,
        accountMatch: untrustedDefault,
      );
      expect(untrustedResult.isEligible, isFalse);
      expect(
        untrustedResult.rejectionReasons,
        contains(SmsAutoSyncRejectionReason.accountMatchNotPermitted),
      );

      final SmsAutoSyncEligibilityResult spoofedHeuristic = evaluator.evaluate(
        settings: autoSyncSettings,
        parseSuccess: true,
        bankFormat: SmsBankFormat.bankOfCeylon,
        amountMinor: 270000,
        transactionType: SmsTransactionType.debit,
        confidence: 0.95,
        validation: validResult,
        isPossibleDuplicate: false,
        accountMatch: const _SpoofedAutoSyncMatchResult(
          status: SmsAccountMatchStatus.matched,
          confidence: AccountMatchConfidence.heuristic,
          matchedAccount: bocAccount,
        ),
      );
      expect(spoofedHeuristic.isEligible, isFalse);
      expect(
        spoofedHeuristic.rejectionReasons,
        contains(SmsAutoSyncRejectionReason.accountMatchNotPermitted),
      );

      final SmsAutoSyncEligibilityResult disabledMapping = evaluator.evaluate(
        settings: autoSyncSettings,
        parseSuccess: true,
        bankFormat: SmsBankFormat.bankOfCeylon,
        amountMinor: 270000,
        transactionType: SmsTransactionType.debit,
        confidence: 0.95,
        validation: validResult,
        isPossibleDuplicate: false,
        accountMatch: _SpoofedAutoSyncMatchResult(
          status: SmsAccountMatchStatus.matched,
          confidence: AccountMatchConfidence.bankDefaultTrusted,
          matchedAccount: bocAccount,
          mapping: SmsAccountMapping(
            id: 'map_disabled',
            bankFormat: SmsBankFormat.bankOfCeylon.name,
            accountReferenceNormalized: '',
            accountId: bocAccount.id,
            allowAutoSync: false,
            createdAt: now,
          ),
          allowAutoSync: true,
        ),
      );
      expect(disabledMapping.isEligible, isFalse);
      expect(
        disabledMapping.rejectionReasons,
        contains(SmsAutoSyncRejectionReason.accountMatchNotPermitted),
      );
    });
  });
}
