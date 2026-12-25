import 'package:finance_app/sms_parser/domain/models/sms_bank_format.dart';
import 'package:finance_app/sms_parser/domain/services/trusted_bank_sender_registry.dart';

/// Test-only synthetic sender IDs covering all seven supported Sri Lankan banks.
///
/// MUST remain strictly under `test/` and MUST NEVER be imported or added into
/// production code under `lib/`.
abstract final class SyntheticTestSenders {
  static const String boc = 'TEST-BOC-SENDER';
  static const String bocCards = 'TEST-BOC-CARDS';
  static const String bocLegacy = 'TEST-BOC-LEGACY';
  static const String comb = 'TEST-COMB-SENDER';
  static const String combCards = 'TEST-COMB-CARDS';
  static const String hnb = 'TEST-HNB-SENDER';
  static const String pb = 'TEST-PB-SENDER';
  static const String pabc = 'TEST-PABC-SENDER';
  static const String seylan = 'TEST-SEYLAN-SENDER';
  static const String sampath = 'TEST-SAMPATH-SENDER';

  /// All synthetic test sender identifiers across the seven banks.
  static const Set<String> all = <String>{
    boc,
    bocCards,
    bocLegacy,
    comb,
    combCards,
    hnb,
    pb,
    pabc,
    seylan,
    sampath,
  };

  /// Primary synthetic verified sender per supported bank.
  static const Map<SmsBankFormat, String> primaryByBank =
      <SmsBankFormat, String>{
        SmsBankFormat.bankOfCeylon: boc,
        SmsBankFormat.commercialBankOfCeylon: comb,
        SmsBankFormat.hattonNationalBank: hnb,
        SmsBankFormat.peoplesBank: pb,
        SmsBankFormat.panAsiaBank: pabc,
        SmsBankFormat.seylanBank: seylan,
        SmsBankFormat.sampathBank: sampath,
      };
}

/// Builds a test-only [TrustedBankSenderRegistry] covering all seven supported
/// banks with clearly synthetic verified aliases (plus optional secondary or
/// legacy aliases for multi-alias and mixed-status testing).
TrustedBankSenderRegistry buildSyntheticSevenBankRegistry({
  bool includeLegacyBocAlias = false,
  bool includeMultiAliasEntries = true,
}) {
  final List<TrustedSenderAliasEntry> entries = <TrustedSenderAliasEntry>[
    const TrustedSenderAliasEntry(
      bankFormat: SmsBankFormat.bankOfCeylon,
      alias: SyntheticTestSenders.boc,
      verificationStatus: SenderAliasVerificationStatus.verified,
      alertChannel: 'core_account',
      verificationNote: 'Synthetic test-only alias for strict-mode testing.',
    ),
    if (includeMultiAliasEntries)
      const TrustedSenderAliasEntry(
        bankFormat: SmsBankFormat.bankOfCeylon,
        alias: SyntheticTestSenders.bocCards,
        verificationStatus: SenderAliasVerificationStatus.verified,
        alertChannel: 'card_alerts',
        verificationNote: 'Synthetic secondary test-only alias.',
      ),
    if (includeLegacyBocAlias)
      const TrustedSenderAliasEntry(
        bankFormat: SmsBankFormat.bankOfCeylon,
        alias: SyntheticTestSenders.bocLegacy,
        verificationStatus: SenderAliasVerificationStatus.legacyUnverified,
        alertChannel: 'legacy_sms',
        verificationNote: 'Synthetic legacy unverified alias for policy tests.',
      ),
    const TrustedSenderAliasEntry(
      bankFormat: SmsBankFormat.commercialBankOfCeylon,
      alias: SyntheticTestSenders.comb,
      verificationStatus: SenderAliasVerificationStatus.verified,
      alertChannel: 'core_account',
      verificationNote: 'Synthetic test-only alias for strict-mode testing.',
    ),
    if (includeMultiAliasEntries)
      const TrustedSenderAliasEntry(
        bankFormat: SmsBankFormat.commercialBankOfCeylon,
        alias: SyntheticTestSenders.combCards,
        verificationStatus: SenderAliasVerificationStatus.verified,
        alertChannel: 'card_alerts',
        verificationNote: 'Synthetic secondary test-only alias.',
      ),
    const TrustedSenderAliasEntry(
      bankFormat: SmsBankFormat.hattonNationalBank,
      alias: SyntheticTestSenders.hnb,
      verificationStatus: SenderAliasVerificationStatus.verified,
      alertChannel: 'card_alerts',
      verificationNote: 'Synthetic test-only alias for strict-mode testing.',
    ),
    const TrustedSenderAliasEntry(
      bankFormat: SmsBankFormat.peoplesBank,
      alias: SyntheticTestSenders.pb,
      verificationStatus: SenderAliasVerificationStatus.verified,
      alertChannel: 'core_account',
      verificationNote: 'Synthetic test-only alias for strict-mode testing.',
    ),
    const TrustedSenderAliasEntry(
      bankFormat: SmsBankFormat.panAsiaBank,
      alias: SyntheticTestSenders.pabc,
      verificationStatus: SenderAliasVerificationStatus.verified,
      alertChannel: 'core_account',
      verificationNote: 'Synthetic test-only alias for strict-mode testing.',
    ),
    const TrustedSenderAliasEntry(
      bankFormat: SmsBankFormat.seylanBank,
      alias: SyntheticTestSenders.seylan,
      verificationStatus: SenderAliasVerificationStatus.verified,
      alertChannel: 'core_account',
      verificationNote: 'Synthetic test-only alias for strict-mode testing.',
    ),
    const TrustedSenderAliasEntry(
      bankFormat: SmsBankFormat.sampathBank,
      alias: SyntheticTestSenders.sampath,
      verificationStatus: SenderAliasVerificationStatus.verified,
      alertChannel: 'core_account',
      verificationNote: 'Synthetic test-only alias for strict-mode testing.',
    ),
  ];

  return TrustedBankSenderRegistry.fromEntries(entries: entries);
}

/// Builds a legacy-unverified-BOC-only registry (with optional observed
/// candidates) for tests that explicitly verify legacy-unverified or
/// unconfigured-bank fail-closed mechanisms.
TrustedBankSenderRegistry buildLegacyUnverifiedBocRegistry({
  List<BankSenderCandidateEntry> observedCandidates =
      const <BankSenderCandidateEntry>[],
}) {
  return TrustedBankSenderRegistry.fromEntries(
    entries: const <TrustedSenderAliasEntry>[
      TrustedSenderAliasEntry(
        bankFormat: SmsBankFormat.bankOfCeylon,
        alias: 'BOC',
        verificationStatus: SenderAliasVerificationStatus.legacyUnverified,
      ),
      TrustedSenderAliasEntry(
        bankFormat: SmsBankFormat.bankOfCeylon,
        alias: 'BANKOFCEYLON',
        verificationStatus: SenderAliasVerificationStatus.legacyUnverified,
      ),
      TrustedSenderAliasEntry(
        bankFormat: SmsBankFormat.bankOfCeylon,
        alias: 'BOCLANKA',
        verificationStatus: SenderAliasVerificationStatus.legacyUnverified,
      ),
      TrustedSenderAliasEntry(
        bankFormat: SmsBankFormat.bankOfCeylon,
        alias: 'BOCSMS',
        verificationStatus: SenderAliasVerificationStatus.legacyUnverified,
      ),
    ],
    observedCandidates: observedCandidates,
  );
}
