import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:finance_app/sms_parser/domain/models/sms_bank_format.dart';
import 'package:finance_app/sms_parser/domain/services/trusted_bank_sender_registry.dart';

import 'test_trusted_sender_registry.dart';

void main() {
  const TrustedBankSenderRegistry registry = TrustedBankSenderRegistry();

  group('TrustedBankSenderRegistry', () {
    test('resolves preserved BOC aliases with legacyUnverified status', () {
      for (final String alias in const [
        'BOC',
        'BANKOFCEYLON',
        'BOCLANKA',
        'BOCSMS',
      ]) {
        final TrustedBankSenderMatchResult result = registry.resolveSender(
          alias,
        );
        expect(result.isMatched, isTrue, reason: alias);
        expect(result.status, TrustedSenderMatchStatus.matched);
        expect(result.format, SmsBankFormat.bankOfCeylon);
        expect(
          result.verificationStatus,
          SenderAliasVerificationStatus.legacyUnverified,
        );
        expect(result.hasConflict, isFalse);
      }
    });

    test('normalizes sender casing, separators, and invisible characters', () {
      for (final String rawSender in const [
        '  boc  ',
        'boc-sms',
        'BOC_Lanka',
        'Bank of Ceylon',
        'B\u200BO\u200CC',
        '\uFF22\uFF2F\uFF23\u00A0SMS',
      ]) {
        final TrustedBankSenderMatchResult result = registry.resolveSender(
          rawSender,
        );
        expect(result.isMatched, isTrue, reason: rawSender);
        expect(result.format, SmsBankFormat.bankOfCeylon, reason: rawSender);
      }
    });

    test('rejects unknown, phone-number, and empty senders safely', () {
      for (final String? sender in const [
        null,
        '',
        '   ',
        '\u200B\uFEFF',
        'SMS Alert',
        '+94770000001',
        '0771234567',
        'RANDOMTXT',
        'HNB',
        'COMBANK',
        'SAMPATH',
      ]) {
        final TrustedBankSenderMatchResult result = registry.resolveSender(
          sender,
        );
        expect(result.isMatched, isFalse, reason: '$sender');
        expect(result.format, SmsBankFormat.unknown, reason: '$sender');
      }

      expect(
        registry.resolveSender('   ').status,
        TrustedSenderMatchStatus.empty,
      );
      expect(
        registry.resolveSender('+94770000001').status,
        TrustedSenderMatchStatus.unknown,
      );
    });

    test(
      'keeps unconfigured banks closed by default without inventing IDs',
      () {
        expect(registry.isBankConfigured(SmsBankFormat.bankOfCeylon), isTrue);
        for (final SmsBankFormat unconfigured in const [
          SmsBankFormat.commercialBankOfCeylon,
          SmsBankFormat.hattonNationalBank,
          SmsBankFormat.peoplesBank,
          SmsBankFormat.sampathBank,
          SmsBankFormat.panAsiaBank,
          SmsBankFormat.seylanBank,
        ]) {
          expect(
            registry.isBankConfigured(unconfigured),
            isFalse,
            reason: unconfigured.name,
          );
          expect(
            registry.aliasesFor(unconfigured),
            isEmpty,
            reason: unconfigured.name,
          );
          expect(
            registry.verificationStatusFor(unconfigured),
            SenderAliasVerificationStatus.unconfigured,
            reason: unconfigured.name,
          );
        }
        expect(registry.findDuplicateOrAmbiguousAliases(), isEmpty);
      },
    );

    test('supports adding verified aliases cleanly without code changes', () {
      final TrustedBankSenderRegistry customRegistry =
          TrustedBankSenderRegistry(
            aliasesByBank: {
              ...TrustedBankSenderRegistry.defaultAliasesByBank,
              SmsBankFormat.hattonNationalBank: {'HNB-TEST'},
            },
            verificationByBank: {
              ...TrustedBankSenderRegistry.defaultVerificationByBank,
              SmsBankFormat.hattonNationalBank:
                  SenderAliasVerificationStatus.verified,
            },
          );

      final TrustedBankSenderMatchResult result = customRegistry.resolveSender(
        'hnb_test',
      );
      expect(result.isMatched, isTrue);
      expect(result.format, SmsBankFormat.hattonNationalBank);
      expect(result.verificationStatus, SenderAliasVerificationStatus.verified);
    });

    test(
      'detects duplicate or ambiguous sender configuration and fails closed',
      () {
        const TrustedBankSenderRegistry ambiguousRegistry =
            TrustedBankSenderRegistry(
              aliasesByBank: <SmsBankFormat, Set<String>>{
                SmsBankFormat.bankOfCeylon: {'SHARED-ALERT', 'BOC'},
                SmsBankFormat.seylanBank: {'shared_alert'},
              },
            );

        final Map<String, List<SmsBankFormat>> duplicates = ambiguousRegistry
            .findDuplicateOrAmbiguousAliases();
        expect(duplicates.keys, contains('SHAREDALERT'));
        expect(
          duplicates['SHAREDALERT'],
          containsAll([SmsBankFormat.bankOfCeylon, SmsBankFormat.seylanBank]),
        );

        final TrustedBankSenderMatchResult conflictResult = ambiguousRegistry
            .resolveSender('SHARED ALERT');
        expect(conflictResult.isMatched, isFalse);
        expect(conflictResult.hasConflict, isTrue);
        expect(conflictResult.status, TrustedSenderMatchStatus.ambiguous);
        expect(conflictResult.format, SmsBankFormat.unknown);
        expect(
          conflictResult.conflictingFormats,
          containsAll([SmsBankFormat.bankOfCeylon, SmsBankFormat.seylanBank]),
        );
      },
    );

    test(
      'never silently marks unannotated custom aliases as carrier-verified',
      () {
        const TrustedBankSenderRegistry unannotatedRegistry =
            TrustedBankSenderRegistry(
              aliasesByBank: <SmsBankFormat, Set<String>>{
                SmsBankFormat.commercialBankOfCeylon: {'COMBANK'},
              },
              verificationByBank:
                  <SmsBankFormat, SenderAliasVerificationStatus>{},
            );

        final TrustedBankSenderMatchResult result = unannotatedRegistry
            .resolveSender('COMBANK');
        expect(result.isMatched, isTrue);
        expect(result.isCarrierVerified, isFalse);
        expect(result.isLegacyUnverified, isTrue);
        expect(
          result.verificationStatus,
          SenderAliasVerificationStatus.legacyUnverified,
        );
      },
    );

    test('supports per-alias verification statuses, multiple aliases, and metadata within one bank', () {
      const TrustedBankSenderRegistry mixedRegistry =
          TrustedBankSenderRegistry.fromEntries(
            entries: <TrustedSenderAliasEntry>[
              TrustedSenderAliasEntry(
                bankFormat: SmsBankFormat.bankOfCeylon,
                alias: SyntheticTestSenders.boc,
                verificationStatus: SenderAliasVerificationStatus.verified,
                alertChannel: 'core_account',
                verificationNote: 'Synthetic verified primary channel.',
              ),
              TrustedSenderAliasEntry(
                bankFormat: SmsBankFormat.bankOfCeylon,
                alias: SyntheticTestSenders.bocCards,
                verificationStatus: SenderAliasVerificationStatus.verified,
                alertChannel: 'card_alerts',
                verificationNote: 'Synthetic verified card channel.',
              ),
              TrustedSenderAliasEntry(
                bankFormat: SmsBankFormat.bankOfCeylon,
                alias: SyntheticTestSenders.bocLegacy,
                verificationStatus:
                    SenderAliasVerificationStatus.legacyUnverified,
                alertChannel: 'legacy_sms',
                verificationNote: 'Synthetic legacy alias.',
              ),
              // Unconfigured entries must fail closed and be excluded.
              TrustedSenderAliasEntry(
                bankFormat: SmsBankFormat.hattonNationalBank,
                alias: 'TEST-HNB-UNCONF',
                verificationStatus: SenderAliasVerificationStatus.unconfigured,
              ),
            ],
          );

      final TrustedBankSenderMatchResult verifiedPrimary = mixedRegistry
          .resolveSender('test_boc_sender');
      expect(verifiedPrimary.isMatched, isTrue);
      expect(verifiedPrimary.isCarrierVerified, isTrue);
      expect(verifiedPrimary.isLegacyUnverified, isFalse);
      expect(
        verifiedPrimary.verificationStatus,
        SenderAliasVerificationStatus.verified,
      );
      expect(verifiedPrimary.matchedEntry?.alertChannel, 'core_account');
      expect(
        verifiedPrimary.matchedEntry?.verificationNote,
        'Synthetic verified primary channel.',
      );

      final TrustedBankSenderMatchResult verifiedCard = mixedRegistry
          .resolveSender('TEST BOC CARDS');
      expect(verifiedCard.isMatched, isTrue);
      expect(verifiedCard.isCarrierVerified, isTrue);
      expect(verifiedCard.matchedEntry?.alertChannel, 'card_alerts');

      final TrustedBankSenderMatchResult legacyMatch = mixedRegistry
          .resolveSender(SyntheticTestSenders.bocLegacy);
      expect(legacyMatch.isMatched, isTrue);
      expect(legacyMatch.isCarrierVerified, isFalse);
      expect(legacyMatch.isLegacyUnverified, isTrue);
      expect(
        legacyMatch.verificationStatus,
        SenderAliasVerificationStatus.legacyUnverified,
      );
      expect(legacyMatch.matchedEntry?.alertChannel, 'legacy_sms');

      expect(
        mixedRegistry.verifiedAliasesFor(SmsBankFormat.bankOfCeylon),
        const <String>{'TESTBOCSENDER', 'TESTBOCCARDS'},
      );
      expect(
        mixedRegistry.legacyUnverifiedAliasesFor(SmsBankFormat.bankOfCeylon),
        const <String>{'TESTBOCLEGACY'},
      );
      expect(
        mixedRegistry.hasVerifiedAliasesFor(SmsBankFormat.bankOfCeylon),
        isTrue,
      );
      // Conservative bank-level aggregate stays legacyUnverified while any
      // legacy alias remains active for the bank.
      expect(
        mixedRegistry.verificationStatusFor(SmsBankFormat.bankOfCeylon),
        SenderAliasVerificationStatus.legacyUnverified,
      );
      expect(
        mixedRegistry.verificationStatusForAlias(
          SmsBankFormat.bankOfCeylon,
          SyntheticTestSenders.boc,
        ),
        SenderAliasVerificationStatus.verified,
      );
      expect(
        mixedRegistry.verificationStatusForAlias(
          SmsBankFormat.bankOfCeylon,
          SyntheticTestSenders.bocLegacy,
        ),
        SenderAliasVerificationStatus.legacyUnverified,
      );

      // Unconfigured entries are excluded fail-closed.
      expect(mixedRegistry.resolveSender('TEST-HNB-UNCONF').isMatched, isFalse);
      expect(
        mixedRegistry.isBankConfigured(SmsBankFormat.hattonNationalBank),
        isFalse,
      );

      // Conflicting statuses on the same bank/alias degrade fail-safe to legacyUnverified.
      const TrustedBankSenderRegistry conflictingSameBank =
          TrustedBankSenderRegistry.fromEntries(
            entries: <TrustedSenderAliasEntry>[
              TrustedSenderAliasEntry(
                bankFormat: SmsBankFormat.seylanBank,
                alias: SyntheticTestSenders.seylan,
                verificationStatus: SenderAliasVerificationStatus.verified,
              ),
              TrustedSenderAliasEntry(
                bankFormat: SmsBankFormat.seylanBank,
                alias: 'test_seylan_sender',
                verificationStatus:
                    SenderAliasVerificationStatus.legacyUnverified,
              ),
            ],
          );
      final TrustedBankSenderMatchResult degraded = conflictingSameBank
          .resolveSender(SyntheticTestSenders.seylan);
      expect(degraded.isMatched, isTrue);
      expect(degraded.isCarrierVerified, isFalse);
      expect(degraded.isLegacyUnverified, isTrue);
    });

    test('default production registry maintains strict integrity invariants and excludes synthetic test aliases', () {
      const Set<String> prohibitedGenericAliases = <String>{
        'SMSALERT',
        'ALERT',
        'ALERTS',
        'BANK',
        'BANKALERT',
        'SMS',
        'INFO',
        'NOTIFY',
        'NOTIFICATION',
        'PAYMENT',
        'OTP',
      };
      final RegExp phonePattern = RegExp(r'^(?:\+?\d{7,15}|0\d{8,10})$');

      // 1. Zero cross-bank collisions.
      expect(registry.findDuplicateOrAmbiguousAliases(), isEmpty);

      // 2. Inspect every default alias entry.
      final List<TrustedSenderAliasEntry> entries = registry.allEntries;
      expect(entries, hasLength(4));
      for (final TrustedSenderAliasEntry entry in entries) {
        expect(entry.bankFormat, SmsBankFormat.bankOfCeylon);
        expect(entry.alias.trim(), isNotEmpty);
        expect(
          entry.verificationStatus,
          SenderAliasVerificationStatus.legacyUnverified,
          reason: 'Legacy BOC alias ${entry.alias} must not be auto-verified',
        );
        expect(
          prohibitedGenericAliases.contains(entry.alias),
          isFalse,
          reason: 'Generic alias ${entry.alias} must never be trusted',
        );
        expect(
          phonePattern.hasMatch(entry.alias),
          isFalse,
          reason: 'Phone-number pattern ${entry.alias} must never be trusted',
        );
        expect(
          entry.alias.startsWith('TEST'),
          isFalse,
          reason: 'Synthetic test alias ${entry.alias} must not be in prod',
        );
      }

      // 3. Synthetic test aliases never match the default production registry.
      for (final String synthetic in SyntheticTestSenders.all) {
        final TrustedBankSenderMatchResult res = registry.resolveSender(
          synthetic,
        );
        expect(res.isMatched, isFalse, reason: synthetic);
        expect(res.format, SmsBankFormat.unknown, reason: synthetic);
      }

      // 4. Verify no production Dart file under lib/ references synthetic test aliases.
      final Directory libDir = Directory('lib');
      if (libDir.existsSync()) {
        for (final FileSystemEntity entity in libDir.listSync(
          recursive: true,
        )) {
          if (entity is! File || !entity.path.endsWith('.dart')) {
            continue;
          }
          final String content = entity.readAsStringSync();
          for (final String synthetic in SyntheticTestSenders.all) {
            expect(
              content.contains(synthetic),
              isFalse,
              reason:
                  'Synthetic alias $synthetic must never appear in ${entity.path}',
            );
          }
        }
      }
    });

    test('enforces allowedPackageNames, supportedSenderSources, evidence metadata, and extensible helper', () {
      final TrustedBankSenderRegistry extended = registry.withAdditionalEntries(
        [
          const TrustedSenderAliasEntry(
            bankFormat: SmsBankFormat.commercialBankOfCeylon,
            alias: SyntheticTestSenders.comb,
            verificationStatus: SenderAliasVerificationStatus.verified,
            alertChannel: 'core_account',
            verificationEvidence: 'synthetic_logcat_evidence_1',
            verificationNote: 'Test package & channel-scoped verified alias.',
            allowedPackageNames: {'com.google.android.apps.messaging'},
            supportedSenderSources: {'messaging_person'},
          ),
        ],
      );

      // Preserves legacy BOC aliases unverified while adding the verified alias.
      expect(
        extended.resolveSender('BOC').verificationStatus,
        SenderAliasVerificationStatus.legacyUnverified,
      );

      final TrustedBankSenderMatchResult validDelivery = extended.resolveSender(
        SyntheticTestSenders.comb,
        packageName: 'COM.GOOGLE.ANDROID.APPS.MESSAGING',
        senderSource: 'messaging_person',
      );
      expect(validDelivery.isMatched, isTrue);
      expect(validDelivery.isCarrierVerified, isTrue);
      expect(validDelivery.format, SmsBankFormat.commercialBankOfCeylon);
      expect(
        validDelivery.matchedEntry?.verificationEvidence,
        'synthetic_logcat_evidence_1',
      );

      // Mismatched app package or missing source fails closed as untrustedSource.
      final TrustedBankSenderMatchResult wrongPackage = extended.resolveSender(
        SyntheticTestSenders.comb,
        packageName: 'com.evil.spoofed.sms',
        senderSource: 'messaging_person',
      );
      expect(wrongPackage.isMatched, isFalse);
      expect(wrongPackage.status, TrustedSenderMatchStatus.untrustedSource);
      expect(wrongPackage.format, SmsBankFormat.unknown);

      final TrustedBankSenderMatchResult wrongSource = extended.resolveSender(
        SyntheticTestSenders.comb,
        packageName: 'com.google.android.apps.messaging',
        senderSource: 'notification_title',
      );
      expect(wrongSource.isMatched, isFalse);
      expect(wrongSource.status, TrustedSenderMatchStatus.untrustedSource);
      expect(wrongSource.format, SmsBankFormat.unknown);

      final TrustedBankSenderMatchResult omittedPkg = extended.resolveSender(
        SyntheticTestSenders.comb,
      );
      expect(omittedPkg.isMatched, isFalse);
      expect(omittedPkg.status, TrustedSenderMatchStatus.untrustedSource);

      // With valid package and missing/blank senderSource when restricted, fail closed.
      final TrustedBankSenderMatchResult missingSourceWithPkg = extended
          .resolveSender(
            SyntheticTestSenders.comb,
            packageName: 'com.google.android.apps.messaging',
          );
      expect(missingSourceWithPkg.isMatched, isFalse);
      expect(
        missingSourceWithPkg.status,
        TrustedSenderMatchStatus.untrustedSource,
      );
      expect(missingSourceWithPkg.format, SmsBankFormat.unknown);

      final TrustedBankSenderMatchResult blankSourceWithPkg = extended
          .resolveSender(
            SyntheticTestSenders.comb,
            packageName: 'com.google.android.apps.messaging',
            senderSource: '   ',
          );
      expect(blankSourceWithPkg.isMatched, isFalse);
      expect(
        blankSourceWithPkg.status,
        TrustedSenderMatchStatus.untrustedSource,
      );

      // Alias without source restrictions allows missing senderSource.
      final TrustedBankSenderRegistry unrestrictedSourceRegistry = registry
          .withAdditionalEntries([
            const TrustedSenderAliasEntry(
              bankFormat: SmsBankFormat.commercialBankOfCeylon,
              alias: SyntheticTestSenders.combCards,
              verificationStatus: SenderAliasVerificationStatus.verified,
              allowedPackageNames: {'com.google.android.apps.messaging'},
            ),
          ]);
      final TrustedBankSenderMatchResult unrestrictedMatch =
          unrestrictedSourceRegistry.resolveSender(
            SyntheticTestSenders.combCards,
            packageName: 'com.google.android.apps.messaging',
          );
      expect(unrestrictedMatch.isMatched, isTrue);
      expect(unrestrictedMatch.isCarrierVerified, isTrue);

      expect(
        TrustedBankSenderRegistry.isProhibitedGenericOrPhoneAlias('SMS Alert'),
        isTrue,
      );
      expect(
        TrustedBankSenderRegistry.isProhibitedGenericOrPhoneAlias(
          '+94771234567',
        ),
        isTrue,
      );
      expect(
        TrustedBankSenderRegistry.isProhibitedGenericOrPhoneAlias(
          'TESTCOMBANK',
        ),
        isFalse,
      );
    });
  });
}
