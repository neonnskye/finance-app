import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:finance_app/domain/models/account.dart';
import 'package:finance_app/domain/models/currency.dart';
import 'package:finance_app/domain/models/pending_sms_transaction.dart';
import 'package:finance_app/domain/models/sms_account_mapping.dart';
import 'package:finance_app/sms_parser/domain/models/sms_bank_format.dart';
import 'package:finance_app/sms_parser/domain/services/sms_account_matcher.dart';

void main() {
  const SmsAccountMatcher matcher = SmsAccountMatcher();
  final DateTime baseTime = DateTime(2026, 12, 6, 10, 0);

  const Account bocLkr = Account(
    id: 'acc_boc_lkr',
    name: 'Bank of Ceylon',
    subtitle: 'Savings •••• 0906',
    color: Color(0xFFF59E0B),
    balanceMinor: 500000,
    currency: Currency.lkr,
  );
  const Account bocUsd = Account(
    id: 'acc_boc_usd',
    name: 'BOC Foreign Currency',
    subtitle: 'USD Account •••• 7788',
    color: Color(0xFF2563EB),
    balanceMinor: 100000,
    currency: Currency.usd,
  );
  const Account commercialLkr = Account(
    id: 'acc_com_lkr',
    name: 'Commercial Bank',
    subtitle: 'Savings •••• 4821',
    color: Color(0xFF0077C8),
    balanceMinor: 895000,
    currency: Currency.lkr,
  );

  test('matches normalized specific mapping over bank-wide default', () {
    final List<SmsAccountMapping> mappings = [
      SmsAccountMapping(
        id: 'map_default',
        bankFormat: SmsBankFormat.bankOfCeylon.name,
        accountReferenceNormalized: '',
        accountId: bocUsd.id,
        allowAutoSync: false,
        createdAt: baseTime,
      ),
      SmsAccountMapping(
        id: 'map_exact',
        bankFormat: SmsBankFormat.bankOfCeylon.name,
        accountReferenceNormalized: 'xxxxxxxxxx906',
        accountId: bocLkr.id,
        allowAutoSync: true,
        createdAt: baseTime.add(const Duration(minutes: 1)),
      ),
    ];

    final SmsAccountMatchResult result = matcher.match(
      bankFormat: SmsBankFormat.bankOfCeylon,
      accountReference: 'XXXXXXXXXX906',
      transactionCurrency: 'LKR',
      mappings: mappings,
      accounts: const [bocLkr, bocUsd, commercialLkr],
    );

    expect(result.isMatched, isTrue);
    expect(result.matchedAccountId, 'acc_boc_lkr');
    expect(result.confidence, AccountMatchConfidence.exactMapping);
    expect(result.isAutoSyncPermitted, isTrue);
    expect(result.canQuickAccept, isTrue);
  });

  test('distinguishes trusted and untrusted bank-wide defaults', () {
    final SmsAccountMapping untrustedDefault = SmsAccountMapping(
      id: 'map_untrusted',
      bankFormat: SmsBankFormat.bankOfCeylon.name,
      accountReferenceNormalized: '',
      accountId: bocLkr.id,
      allowAutoSync: false,
      createdAt: baseTime,
    );

    final SmsAccountMatchResult untrusted = matcher.match(
      bankFormat: SmsBankFormat.bankOfCeylon,
      accountReference: null,
      transactionCurrency: 'LKR',
      mappings: [untrustedDefault],
      accounts: const [bocLkr],
    );
    expect(untrusted.isMatched, isTrue);
    expect(untrusted.confidence, AccountMatchConfidence.bankDefaultUntrusted);
    expect(untrusted.isAutoSyncPermitted, isFalse);
    expect(untrusted.canQuickAccept, isTrue);

    final SmsAccountMatchResult trusted = matcher.match(
      bankFormat: SmsBankFormat.bankOfCeylon,
      accountReference: null,
      transactionCurrency: 'LKR',
      mappings: [untrustedDefault.copyWith(allowAutoSync: true)],
      accounts: const [bocLkr],
    );
    expect(trusted.isMatched, isTrue);
    expect(trusted.confidence, AccountMatchConfidence.bankDefaultTrusted);
    expect(trusted.isAutoSyncPermitted, isTrue);
  });

  test('detects currency mismatch and blocks matching and Auto-Sync', () {
    final SmsAccountMapping mismatchedMapping = SmsAccountMapping(
      id: 'map_usd_sms_to_lkr_acc',
      bankFormat: SmsBankFormat.bankOfCeylon.name,
      accountReferenceNormalized: '****7788',
      accountId: bocLkr.id,
      allowAutoSync: true,
      createdAt: baseTime,
    );

    final SmsAccountMatchResult result = matcher.match(
      bankFormat: SmsBankFormat.bankOfCeylon,
      accountReference: '****7788',
      transactionCurrency: 'USD',
      mappings: [mismatchedMapping],
      accounts: const [bocLkr, bocUsd],
    );

    expect(result.status, SmsAccountMatchStatus.currencyMismatch);
    expect(result.isMatched, isFalse);
    expect(result.matchedAccountId, isNull);
    expect(result.confidence, AccountMatchConfidence.none);
    expect(result.isAutoSyncPermitted, isFalse);
    expect(result.canQuickAccept, isFalse);
    expect(result.warningMessage, contains('LKR'));
    expect(result.warningMessage, contains('USD'));
  });

  test(
    'uses heuristic only as non-auto-sync fallback when unique and compatible',
    () {
      final SmsAccountMatchResult heuristic = matcher.match(
        bankFormat: SmsBankFormat.sampathBank,
        accountReference: '****8122',
        transactionCurrency: 'LKR',
        mappings: const [],
        accounts: const [
          Account(
            id: 'acc_sampath',
            name: 'Sampath Bank',
            subtitle: 'Savings **** 8122',
            color: Color(0xFF0077C8),
            balanceMinor: 400000,
            currency: Currency.lkr,
          ),
        ],
      );

      expect(heuristic.isMatched, isTrue);
      expect(heuristic.confidence, AccountMatchConfidence.heuristic);
      expect(heuristic.isAutoSyncPermitted, isFalse);
      expect(heuristic.canQuickAccept, isFalse);

      // Inactive mapping is ignored.
      final SmsAccountMatchResult inactiveResult = matcher.match(
        bankFormat: SmsBankFormat.bankOfCeylon,
        accountReference: '****0906',
        transactionCurrency: 'LKR',
        mappings: [
          SmsAccountMapping(
            id: 'map_inactive',
            bankFormat: SmsBankFormat.bankOfCeylon.name,
            accountReferenceNormalized: '****0906',
            accountId: bocLkr.id,
            allowAutoSync: true,
            isActive: false,
            createdAt: baseTime,
          ),
        ],
        accounts: const [commercialLkr],
      );
      expect(inactiveResult.status, SmsAccountMatchStatus.unmatched);
      expect(inactiveResult.confidence, AccountMatchConfidence.none);

      // Heuristic matching must never silently assign an SMS to Cash on Hand.
      final SmsAccountMatchResult cashIgnored = matcher.match(
        bankFormat: SmsBankFormat.bankOfCeylon,
        accountReference: '****0906',
        transactionCurrency: 'LKR',
        mappings: const [],
        accounts: const [
          Account(
            id: 'acc_cash',
            name: 'Cash on Hand',
            subtitle: 'Physical Wallet 0906',
            color: Color(0xFFB45309),
            balanceMinor: 186000,
            currency: Currency.lkr,
            type: AccountType.cash,
          ),
        ],
      );
      expect(cashIgnored.status, SmsAccountMatchStatus.unmatched);
      expect(cashIgnored.matchedAccountId, isNull);
    },
  );

  test('resolves NewUI targetAccountType-only rule cleanly for unique bank/type/currency and ignores unrelated banks', () {
    final SmsAccountMapping unlinkedSavingsRule = SmsAccountMapping(
      id: 'map_unlinked_savings',
      bankFormat: SmsBankFormat.bankOfCeylon.name,
      targetAccountType: 'savings',
      allowAutoSync: true,
      createdAt: baseTime,
    );

    // Unrelated bank (Commercial Bank only) -> must remain unmatched.
    final SmsAccountMatchResult unrelatedOnly = matcher.match(
      bankFormat: SmsBankFormat.bankOfCeylon,
      accountReference: '****9999',
      transactionCurrency: 'LKR',
      mappings: [unlinkedSavingsRule],
      accounts: const [commercialLkr],
    );
    expect(unrelatedOnly.status, SmsAccountMatchStatus.unmatched);
    expect(unrelatedOnly.isMatched, isFalse);
    expect(unrelatedOnly.isAutoSyncPermitted, isFalse);

    // Unique matching Bank of Ceylon LKR Savings account -> resolves cleanly.
    final SmsAccountMatchResult uniqueResolved = matcher.match(
      bankFormat: SmsBankFormat.bankOfCeylon,
      accountReference: '****9999',
      transactionCurrency: 'LKR',
      mappings: [unlinkedSavingsRule],
      accounts: const [commercialLkr, bocLkr],
    );
    expect(uniqueResolved.status, SmsAccountMatchStatus.matched);
    expect(uniqueResolved.matchedAccountId, bocLkr.id);
    expect(
      uniqueResolved.confidence,
      AccountMatchConfidence.bankDefaultTrusted,
    );
    expect(uniqueResolved.isAutoSyncPermitted, isTrue);
    expect(uniqueResolved.canQuickAccept, isTrue);
  });

  test('supports targetAccountType-only savings and current rules with exactMapping and allowAutoSync=false', () {
    const Account combCurrentLkr = Account(
      id: 'acc_com_cur_lkr',
      name: 'Commercial Bank',
      subtitle: 'Current •••• 7701',
      color: Color(0xFF0077C8),
      balanceMinor: 420000,
      currency: Currency.lkr,
    );

    final SmsAccountMapping exactCurrentAllowed = SmsAccountMapping(
      id: 'map_com_exact_cur',
      bankFormat: SmsBankFormat.commercialBankOfCeylon.name,
      accountReferenceNormalized: '7701',
      targetAccountType: 'current',
      allowAutoSync: true,
      createdAt: baseTime,
    );
    final SmsAccountMatchResult exactCurrentRes = matcher.match(
      bankFormat: SmsBankFormat.commercialBankOfCeylon,
      accountReference: '7701',
      transactionCurrency: 'LKR',
      mappings: [exactCurrentAllowed],
      accounts: const [commercialLkr, combCurrentLkr],
    );
    expect(exactCurrentRes.isMatched, isTrue);
    expect(exactCurrentRes.matchedAccountId, combCurrentLkr.id);
    expect(exactCurrentRes.confidence, AccountMatchConfidence.exactMapping);
    expect(exactCurrentRes.isAutoSyncPermitted, isTrue);

    final SmsAccountMapping bankDefaultCurrentDisallowed = SmsAccountMapping(
      id: 'map_com_default_cur_no_auto',
      bankFormat: SmsBankFormat.commercialBankOfCeylon.name,
      targetAccountType: 'current',
      allowAutoSync: false,
      createdAt: baseTime,
    );
    final SmsAccountMatchResult untrustedDefaultRes = matcher.match(
      bankFormat: SmsBankFormat.commercialBankOfCeylon,
      accountReference: null,
      transactionCurrency: 'LKR',
      mappings: [bankDefaultCurrentDisallowed],
      accounts: const [commercialLkr, combCurrentLkr],
    );
    expect(untrustedDefaultRes.isMatched, isTrue);
    expect(untrustedDefaultRes.matchedAccountId, combCurrentLkr.id);
    expect(
      untrustedDefaultRes.confidence,
      AccountMatchConfidence.bankDefaultUntrusted,
    );
    expect(untrustedDefaultRes.isAutoSyncPermitted, isFalse);
  });

  test('enforces currency matching, ambiguity guard, and cash wallet exclusion for targetAccountType-only rules', () {
    const Account bocSavingsUsd = Account(
      id: 'acc_boc_sav_usd',
      name: 'BOC Foreign Currency',
      subtitle: 'Savings •••• 5500',
      color: Color(0xFF2563EB),
      balanceMinor: 50000,
      currency: Currency.usd,
    );
    const Account bocSavingsLkr2 = Account(
      id: 'acc_boc_lkr_2',
      name: 'BOC Personal',
      subtitle: 'Savings •••• 8812',
      color: Color(0xFFF59E0B),
      balanceMinor: 250000,
      currency: Currency.lkr,
    );
    const Account cashWalletSpoofed = Account(
      id: 'acc_cash',
      name: 'BOC Savings',
      subtitle: 'Savings •••• 0906',
      color: Color(0xFFB45309),
      balanceMinor: 10000,
      currency: Currency.lkr,
      type: AccountType.cash,
    );

    final SmsAccountMapping bocSavingsRule = SmsAccountMapping(
      id: 'map_boc_sav',
      bankFormat: SmsBankFormat.bankOfCeylon.name,
      targetAccountType: 'savings',
      allowAutoSync: true,
      createdAt: baseTime,
    );

    // 1. Both LKR & USD savings exist: USD SMS resolves uniquely to USD account.
    final SmsAccountMatchResult usdMatch = matcher.match(
      bankFormat: SmsBankFormat.bankOfCeylon,
      accountReference: null,
      transactionCurrency: 'USD',
      mappings: [bocSavingsRule],
      accounts: const [bocLkr, bocSavingsUsd],
    );
    expect(usdMatch.isMatched, isTrue);
    expect(usdMatch.matchedAccountId, bocSavingsUsd.id);
    expect(usdMatch.isAutoSyncPermitted, isTrue);

    // 2. Only USD exists, SMS is LKR -> currencyMismatch, never matches or Auto-Syncs.
    final SmsAccountMatchResult mismatchRes = matcher.match(
      bankFormat: SmsBankFormat.bankOfCeylon,
      accountReference: null,
      transactionCurrency: 'LKR',
      mappings: [bocSavingsRule],
      accounts: const [bocSavingsUsd],
    );
    expect(mismatchRes.status, SmsAccountMatchStatus.currencyMismatch);
    expect(mismatchRes.isMatched, isFalse);
    expect(mismatchRes.isAutoSyncPermitted, isFalse);
    expect(mismatchRes.warningMessage, contains('USD'));
    expect(mismatchRes.warningMessage, contains('LKR'));

    // 3. Multiple matching BOC LKR savings accounts -> must not guess or Auto-Sync.
    final SmsAccountMatchResult ambiguousRes = matcher.match(
      bankFormat: SmsBankFormat.bankOfCeylon,
      accountReference: '****0906',
      transactionCurrency: 'LKR',
      mappings: [bocSavingsRule],
      accounts: const [bocLkr, bocSavingsLkr2],
    );
    expect(ambiguousRes.status, SmsAccountMatchStatus.unmatched);
    expect(ambiguousRes.isMatched, isFalse);
    expect(ambiguousRes.isAutoSyncPermitted, isFalse);
    expect(ambiguousRes.warningMessage, contains('Multiple'));

    // 4. Cash wallet excluded even if named BOC Savings.
    final SmsAccountMatchResult cashOnlyRes = matcher.match(
      bankFormat: SmsBankFormat.bankOfCeylon,
      accountReference: '****0906',
      transactionCurrency: 'LKR',
      mappings: [bocSavingsRule],
      accounts: const [cashWalletSpoofed],
    );
    expect(cashOnlyRes.status, SmsAccountMatchStatus.unmatched);
    expect(cashOnlyRes.isMatched, isFalse);
    expect(cashOnlyRes.isAutoSyncPermitted, isFalse);
  });
}
