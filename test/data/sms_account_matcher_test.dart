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

  test('treats unlinked monitored bank rule (null accountId) safely without auto-syncing to unrelated accounts', () {
    final SmsAccountMapping unlinkedRule = SmsAccountMapping(
      id: 'map_unlinked_savings',
      bankFormat: SmsBankFormat.bankOfCeylon.name,
      targetAccountType: 'savings',
      allowAutoSync: true,
      createdAt: baseTime,
    );

    final SmsAccountMatchResult result = matcher.match(
      bankFormat: SmsBankFormat.bankOfCeylon,
      accountReference: '****9999',
      transactionCurrency: 'LKR',
      mappings: [unlinkedRule],
      accounts: const [commercialLkr, bocLkr],
    );

    expect(result.status, SmsAccountMatchStatus.unmatched);
    expect(result.isMatched, isFalse);
    expect(result.isAutoSyncPermitted, isFalse);
  });
}
