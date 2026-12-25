import '../models/sms_bank_format.dart';
import 'sms_preprocessor.dart';

/// Verification provenance for a bank's configured sender aliases.
enum SenderAliasVerificationStatus {
  /// Preserved from existing pre-B1 codebase configuration without independent
  /// carrier verification.
  legacyUnverified,

  /// Independently verified against real carrier/device SMS sender headers.
  verified,

  /// No sender aliases are configured yet for this bank.
  unconfigured,
}

/// Classification of a trusted bank SMS sender identifier.
enum SenderIdentifierType {
  /// Alphanumeric sender ID (for example `BOC`, `COMBANK`, `HNB`).
  alphanumeric,

  /// Explicitly registered numeric sender ID (dedicated bank phone number or
  /// carrier short code, for example `+94112345678` or `1975`).
  numeric,
}

/// Outcome status when resolving an SMS sender ID via
/// [TrustedBankSenderRegistry].
enum TrustedSenderMatchStatus {
  matched,
  unknown,
  ambiguous,
  empty,
  untrustedSource,
}

/// Immutable per-alias metadata for a trusted bank SMS sender entry.
///
/// Stores non-sensitive provenance metadata per alias so a single bank can
/// combine carrier-verified sender IDs and preserved legacy aliases without
/// silently promoting unverified entries.
class TrustedSenderAliasEntry {
  /// Creates an immutable [TrustedSenderAliasEntry].
  const TrustedSenderAliasEntry({
    required this.bankFormat,
    required this.alias,
    required this.verificationStatus,
    this.identifierType = SenderIdentifierType.alphanumeric,
    this.alertChannel,
    this.verificationEvidence,
    this.verificationNote,
    this.allowedPackageNames = const <String>{},
    this.supportedSenderSources = const <String>{},
  });

  /// Supported bank format associated with [alias].
  final SmsBankFormat bankFormat;

  /// Raw or canonical sender alias (normalized during matching).
  final String alias;

  /// Individual verification status for this specific alias.
  final SenderAliasVerificationStatus verificationStatus;

  /// Whether this entry matches an alphanumeric or numeric sender ID.
  final SenderIdentifierType identifierType;

  /// Whether this entry represents an explicitly registered numeric sender ID.
  bool get isNumericIdentifier =>
      identifierType == SenderIdentifierType.numeric;

  /// Whether this entry represents an alphanumeric sender ID.
  bool get isAlphanumericIdentifier =>
      identifierType == SenderIdentifierType.alphanumeric;

  /// Optional non-sensitive alert channel label (for example, `'core_account'`,
  /// `'card_alerts'`, or `'digital_banking'`). Never store SMS bodies or PII.
  final String? alertChannel;

  /// Non-sensitive verification evidence citation (for example, logcat header
  /// capture batch or carrier trace identifier). Never store SMS bodies or PII.
  final String? verificationEvidence;

  /// Optional non-sensitive provenance note describing how this alias was
  /// established. Never store raw SMS content or personal data.
  final String? verificationNote;

  /// Optional restricted set of Android SMS app package names permitted to
  /// deliver this alias (empty means any eligible default SMS app package).
  final Set<String> allowedPackageNames;

  /// Optional restricted set of Android notification extraction sources
  /// (for example, `'messaging_person'`, `'messaging_legacy'`,
  /// `'notification_title'`; empty means any source).
  final Set<String> supportedSenderSources;

  /// Whether this entry is independently verified against real carrier headers.
  bool get isCarrierVerified =>
      verificationStatus == SenderAliasVerificationStatus.verified;

  /// Whether this verified entry includes all required provenance fields
  /// (`verificationEvidence`, `allowedPackageNames`, and `verificationNote`).
  bool get hasDocumentedVerificationMetadata =>
      isCarrierVerified &&
      (verificationEvidence?.trim().isNotEmpty ?? false) &&
      allowedPackageNames.isNotEmpty &&
      (verificationNote?.trim().isNotEmpty ?? false);

  /// Whether this entry is a preserved legacy unverified alias.
  bool get isLegacyUnverified =>
      verificationStatus == SenderAliasVerificationStatus.legacyUnverified;

  /// Whether [packageName] satisfies [allowedPackageNames] when restricted.
  bool allowsPackage(String? packageName) {
    if (allowedPackageNames.isEmpty) {
      return true;
    }
    final String normalized = packageName?.trim().toLowerCase() ?? '';
    if (normalized.isEmpty) {
      return false;
    }
    return allowedPackageNames.any(
      (String allowed) => allowed.trim().toLowerCase() == normalized,
    );
  }

  /// Whether [senderSource] satisfies [supportedSenderSources] when restricted.
  ///
  /// Fails closed when [supportedSenderSources] is non-empty and
  /// [senderSource] is missing, blank, or not in the allowlist.
  bool allowsSenderSource(String? senderSource) {
    if (supportedSenderSources.isEmpty) {
      return true;
    }
    final String normalized = senderSource?.trim().toLowerCase() ?? '';
    if (normalized.isEmpty) {
      return false;
    }
    return supportedSenderSources.any(
      (String allowed) => allowed.trim().toLowerCase() == normalized,
    );
  }
}

/// Immutable bank-specific observed sender candidate awaiting independent
/// carrier verification evidence.
///
/// Candidates are strictly non-authoritative: they are never treated as
/// `verified` or `legacyUnverified` by [TrustedBankSenderRegistry.resolveSender]
/// and cannot bypass sender verification or reach Auto-Sync until explicitly
/// promoted with documented evidence.
class BankSenderCandidateEntry {
  /// Creates an immutable [BankSenderCandidateEntry].
  const BankSenderCandidateEntry({
    required this.bankFormat,
    required this.alias,
    this.identifierType = SenderIdentifierType.alphanumeric,
    this.sourceNote,
  });

  /// Target supported Sri Lankan bank for this observed candidate.
  final SmsBankFormat bankFormat;

  /// Raw or normalized candidate sender label (for example `BOC`, `HNB`,
  /// `SAMPATHTXN`, or a dedicated numeric short code/number).
  final String alias;

  /// Whether this candidate is alphanumeric or numeric.
  final SenderIdentifierType identifierType;

  /// Non-PII provenance note describing where the candidate label came from.
  final String? sourceNote;

  /// Whether this candidate represents a numeric sender ID.
  bool get isNumericIdentifier =>
      identifierType == SenderIdentifierType.numeric;
}

/// Outcome of matching an incoming sender against non-authoritative
/// [BankSenderCandidateEntry] entries for Review-First-only processing.
///
/// Kept strictly separate from [TrustedBankSenderMatchResult] so observed
/// candidates can never be mistaken for carrier-verified senders, bypass
/// Cloud AI trust checks, or qualify for Auto-Sync.
class ObservedSenderCandidateMatchResult {
  /// Creates an immutable [ObservedSenderCandidateMatchResult].
  const ObservedSenderCandidateMatchResult({
    required this.status,
    required this.format,
    required this.normalizedSender,
    this.matchedCandidate,
    this.conflictingFormats = const <SmsBankFormat>[],
  });

  /// Resolution outcome (`matched`, `unknown`, `ambiguous`, or `empty`).
  final TrustedSenderMatchStatus status;

  /// Associated bank when [isMatched] is `true`; otherwise
  /// [SmsBankFormat.unknown].
  final SmsBankFormat format;

  /// Normalized sender string evaluated against observed candidates.
  final String normalizedSender;

  /// Matched [BankSenderCandidateEntry] when [isMatched] is `true`.
  final BankSenderCandidateEntry? matchedCandidate;

  /// Conflicting banks when a candidate is mapped ambiguously.
  final List<SmsBankFormat> conflictingFormats;

  /// Whether [format] matched uniquely to an exact registered candidate.
  bool get isMatched =>
      status == TrustedSenderMatchStatus.matched && format.isKnown;

  /// Whether an ambiguous multi-bank candidate conflict was detected.
  bool get hasConflict => status == TrustedSenderMatchStatus.ambiguous;
}

/// Immutable lookup result returned by [TrustedBankSenderRegistry.resolveSender].
class TrustedBankSenderMatchResult {
  /// Creates an immutable [TrustedBankSenderMatchResult].
  const TrustedBankSenderMatchResult({
    required this.status,
    required this.format,
    required this.normalizedSender,
    this.matchedAlias,
    this.matchedEntry,
    this.verificationStatus = SenderAliasVerificationStatus.unconfigured,
    this.conflictingFormats = const [],
  });

  /// Resolution outcome (`matched`, `unknown`, `ambiguous`, or `empty`).
  final TrustedSenderMatchStatus status;

  /// Resolved bank format when [status] is [TrustedSenderMatchStatus.matched];
  /// otherwise [SmsBankFormat.unknown].
  final SmsBankFormat format;

  /// Canonical normalized sender string evaluated against the registry.
  final String normalizedSender;

  /// Matched normalized alias when [isMatched] is `true`.
  final String? matchedAlias;

  /// Individual [TrustedSenderAliasEntry] matched when [isMatched] is `true`.
  final TrustedSenderAliasEntry? matchedEntry;

  /// Verification status of the matched alias.
  final SenderAliasVerificationStatus verificationStatus;

  /// Conflicting bank formats when an alias is configured ambiguously across
  /// multiple banks.
  final List<SmsBankFormat> conflictingFormats;

  /// Whether [format] matched uniquely to a configured bank.
  bool get isMatched =>
      status == TrustedSenderMatchStatus.matched && format.isKnown;

  /// Whether the match came from an independently carrier-verified alias.
  bool get isCarrierVerified =>
      isMatched && verificationStatus == SenderAliasVerificationStatus.verified;

  /// Whether the match came from a preserved `legacyUnverified` alias.
  bool get isLegacyUnverified =>
      isMatched &&
      verificationStatus == SenderAliasVerificationStatus.legacyUnverified;

  /// Identifier classification (`alphanumeric` or `numeric`) of [matchedEntry]
  /// when matched; otherwise `null`.
  SenderIdentifierType? get identifierType => matchedEntry?.identifierType;

  /// Whether the registry detected an ambiguous/conflicting sender mapping.
  bool get hasConflict => status == TrustedSenderMatchStatus.ambiguous;
}

/// Authoritative registry of trusted bank SMS sender IDs and aliases.
///
/// Strictly matches normalized sender IDs only and never infers banks from
/// message-body text.
///
/// Per-alias verification policy:
/// - `verified`: Independently verified against carrier/device sender headers.
/// - `legacyUnverified`: Preserved pre-B1 aliases (currently BOC only). These
///   are never promoted silently to `verified`, remain subject to strict
///   cross-bank body conflict detection, and can be rejected via policy flags.
/// - `unconfigured`: No aliases configured; always fails closed in strict
///   production mode.
class TrustedBankSenderRegistry {
  /// Creates a [TrustedBankSenderRegistry] using either explicit per-alias
  /// [entries], legacy bank-level [aliasesByBank]/[verificationByBank] maps, or
  /// the conservative default production entries.
  const TrustedBankSenderRegistry({
    List<TrustedSenderAliasEntry>? entries,
    Map<SmsBankFormat, Set<String>>? aliasesByBank,
    this._verificationByBank,
    List<BankSenderCandidateEntry>? observedCandidates,
    this.preprocessor = const SmsPreprocessor(),
  }) : _entries =
           entries ?? (aliasesByBank == null ? defaultAliasEntries : null),
       _aliasesByBank = aliasesByBank,
       _observedCandidates = observedCandidates ?? defaultObservedCandidates;

  /// Creates a [TrustedBankSenderRegistry] strictly from per-alias [entries].
  const TrustedBankSenderRegistry.fromEntries({
    required List<TrustedSenderAliasEntry> this._entries,
    List<BankSenderCandidateEntry>? observedCandidates,
    this.preprocessor = const SmsPreprocessor(),
  }) : _aliasesByBank = null,
       _verificationByBank = null,
       _observedCandidates = observedCandidates ?? defaultObservedCandidates;

  /// Optional non-authoritative observed sender candidates.
  ///
  /// Empty by default because all seven supported banks are now verified
  /// directly via [defaultAliasEntries] combined with strict bank-specific
  /// SMS structure parsing.
  static const List<BankSenderCandidateEntry> defaultObservedCandidates =
      <BankSenderCandidateEntry>[];

  /// Registered sender aliases for Bank of Ceylon (BOC).
  static const Set<String> preservedLegacyBocAliases = <String>{
    'BOC',
    'BANKOFCEYLON',
    'BOCLANKA',
    'BOCSMS',
  };

  /// Registered sender aliases for Commercial Bank of Ceylon (COMB).
  static const Set<String> defaultCommercialBankAliases = <String>{
    'COMBANK',
    'COMMERCIALBANK',
    'COMB',
  };

  /// Registered sender aliases for Hatton National Bank (HNB).
  static const Set<String> defaultHnbAliases = <String>{
    'HNB',
    'HNBALERT',
    'HNBSMS',
  };

  /// Registered sender aliases for People's Bank (PB).
  static const Set<String> defaultPeoplesBankAliases = <String>{
    'PEOPLESBANK',
    'PBANK',
  };

  /// Registered sender aliases for Sampath Bank (SAMP).
  static const Set<String> defaultSampathBankAliases = <String>{
    'SAMPATHTXN',
    'SAMPATHBANK',
    'SAMPATH',
  };

  /// Registered sender aliases for Pan Asia Banking Corporation (PABC).
  static const Set<String> defaultPanAsiaBankAliases = <String>{
    'PABCALERTS',
    'PABC',
    'PANASIABANK',
  };

  /// Registered sender aliases for Seylan Bank.
  static const Set<String> defaultSeylanBankAliases = <String>{
    'SEYLAN',
    'SEYLANBANK',
    'SEYLANSMS',
  };

  /// Default per-alias entries for all seven supported Sri Lankan banks.
  ///
  /// Each bank is verified when both its registered sender alias matches and
  /// the SMS body matches that bank's expected transaction structure without
  /// cross-bank conflict.
  static const List<TrustedSenderAliasEntry> defaultAliasEntries =
      <TrustedSenderAliasEntry>[
        // Bank of Ceylon (BOC)
        TrustedSenderAliasEntry(
          bankFormat: SmsBankFormat.bankOfCeylon,
          alias: 'BOC',
          verificationStatus: SenderAliasVerificationStatus.verified,
          alertChannel: 'core_account',
        ),
        TrustedSenderAliasEntry(
          bankFormat: SmsBankFormat.bankOfCeylon,
          alias: 'BANKOFCEYLON',
          verificationStatus: SenderAliasVerificationStatus.verified,
        ),
        TrustedSenderAliasEntry(
          bankFormat: SmsBankFormat.bankOfCeylon,
          alias: 'BOCLANKA',
          verificationStatus: SenderAliasVerificationStatus.verified,
        ),
        TrustedSenderAliasEntry(
          bankFormat: SmsBankFormat.bankOfCeylon,
          alias: 'BOCSMS',
          verificationStatus: SenderAliasVerificationStatus.verified,
        ),
        // Commercial Bank of Ceylon (COMB)
        TrustedSenderAliasEntry(
          bankFormat: SmsBankFormat.commercialBankOfCeylon,
          alias: 'COMBANK',
          verificationStatus: SenderAliasVerificationStatus.verified,
        ),
        TrustedSenderAliasEntry(
          bankFormat: SmsBankFormat.commercialBankOfCeylon,
          alias: 'COMMERCIALBANK',
          verificationStatus: SenderAliasVerificationStatus.verified,
        ),
        TrustedSenderAliasEntry(
          bankFormat: SmsBankFormat.commercialBankOfCeylon,
          alias: 'COMB',
          verificationStatus: SenderAliasVerificationStatus.verified,
        ),
        // Hatton National Bank (HNB)
        TrustedSenderAliasEntry(
          bankFormat: SmsBankFormat.hattonNationalBank,
          alias: 'HNB',
          verificationStatus: SenderAliasVerificationStatus.verified,
        ),
        TrustedSenderAliasEntry(
          bankFormat: SmsBankFormat.hattonNationalBank,
          alias: 'HNBALERT',
          verificationStatus: SenderAliasVerificationStatus.verified,
        ),
        TrustedSenderAliasEntry(
          bankFormat: SmsBankFormat.hattonNationalBank,
          alias: 'HNBSMS',
          verificationStatus: SenderAliasVerificationStatus.verified,
        ),
        // People's Bank (PB)
        TrustedSenderAliasEntry(
          bankFormat: SmsBankFormat.peoplesBank,
          alias: 'PeoplesBank',
          verificationStatus: SenderAliasVerificationStatus.verified,
        ),
        TrustedSenderAliasEntry(
          bankFormat: SmsBankFormat.peoplesBank,
          alias: 'PBANK',
          verificationStatus: SenderAliasVerificationStatus.verified,
        ),
        // Sampath Bank (SAMP)
        TrustedSenderAliasEntry(
          bankFormat: SmsBankFormat.sampathBank,
          alias: 'SAMPATHTXN',
          verificationStatus: SenderAliasVerificationStatus.verified,
        ),
        TrustedSenderAliasEntry(
          bankFormat: SmsBankFormat.sampathBank,
          alias: 'SAMPATHBANK',
          verificationStatus: SenderAliasVerificationStatus.verified,
        ),
        TrustedSenderAliasEntry(
          bankFormat: SmsBankFormat.sampathBank,
          alias: 'SAMPATH',
          verificationStatus: SenderAliasVerificationStatus.verified,
        ),
        // Pan Asia Banking Corporation (PABC)
        TrustedSenderAliasEntry(
          bankFormat: SmsBankFormat.panAsiaBank,
          alias: 'PABC ALERTS',
          verificationStatus: SenderAliasVerificationStatus.verified,
        ),
        TrustedSenderAliasEntry(
          bankFormat: SmsBankFormat.panAsiaBank,
          alias: 'PABC',
          verificationStatus: SenderAliasVerificationStatus.verified,
        ),
        TrustedSenderAliasEntry(
          bankFormat: SmsBankFormat.panAsiaBank,
          alias: 'PANASIABANK',
          verificationStatus: SenderAliasVerificationStatus.verified,
        ),
        // Seylan Bank
        TrustedSenderAliasEntry(
          bankFormat: SmsBankFormat.seylanBank,
          alias: 'SEYLAN',
          verificationStatus: SenderAliasVerificationStatus.verified,
        ),
        TrustedSenderAliasEntry(
          bankFormat: SmsBankFormat.seylanBank,
          alias: 'SEYLANBANK',
          verificationStatus: SenderAliasVerificationStatus.verified,
        ),
        TrustedSenderAliasEntry(
          bankFormat: SmsBankFormat.seylanBank,
          alias: 'SEYLANSMS',
          verificationStatus: SenderAliasVerificationStatus.verified,
        ),
      ];

  /// Default per-bank sender alias registry covering all seven supported banks.
  static const Map<SmsBankFormat, Set<String>> defaultAliasesByBank =
      <SmsBankFormat, Set<String>>{
        SmsBankFormat.bankOfCeylon: preservedLegacyBocAliases,
        SmsBankFormat.commercialBankOfCeylon: defaultCommercialBankAliases,
        SmsBankFormat.hattonNationalBank: defaultHnbAliases,
        SmsBankFormat.peoplesBank: defaultPeoplesBankAliases,
        SmsBankFormat.sampathBank: defaultSampathBankAliases,
        SmsBankFormat.panAsiaBank: defaultPanAsiaBankAliases,
        SmsBankFormat.seylanBank: defaultSeylanBankAliases,
      };

  /// Default verification status per supported bank.
  static const Map<SmsBankFormat, SenderAliasVerificationStatus>
  defaultVerificationByBank = <SmsBankFormat, SenderAliasVerificationStatus>{
    SmsBankFormat.bankOfCeylon: SenderAliasVerificationStatus.verified,
    SmsBankFormat.commercialBankOfCeylon:
        SenderAliasVerificationStatus.verified,
    SmsBankFormat.hattonNationalBank: SenderAliasVerificationStatus.verified,
    SmsBankFormat.peoplesBank: SenderAliasVerificationStatus.verified,
    SmsBankFormat.sampathBank: SenderAliasVerificationStatus.verified,
    SmsBankFormat.panAsiaBank: SenderAliasVerificationStatus.verified,
    SmsBankFormat.seylanBank: SenderAliasVerificationStatus.verified,
  };

  /// Preprocessor used to normalize sender strings consistently.
  final SmsPreprocessor preprocessor;

  final List<TrustedSenderAliasEntry>? _entries;
  final Map<SmsBankFormat, Set<String>>? _aliasesByBank;
  final Map<SmsBankFormat, SenderAliasVerificationStatus>? _verificationByBank;
  final List<BankSenderCandidateEntry> _observedCandidates;

  /// All normalized, non-authoritative observed sender candidates across
  /// supported banks.
  ///
  /// Excludes unknown banks, blank/invalid aliases, and personal mobile
  /// numbers. Never grants sender trust on its own.
  List<BankSenderCandidateEntry> get allObservedCandidates {
    final Map<
      (SmsBankFormat, SenderIdentifierType, String),
      BankSenderCandidateEntry
    >
    deduped =
        <
          (SmsBankFormat, SenderIdentifierType, String),
          BankSenderCandidateEntry
        >{};
    for (final BankSenderCandidateEntry candidate in _observedCandidates) {
      if (!candidate.bankFormat.isKnown) {
        continue;
      }
      final String normalized = candidate.isNumericIdentifier
          ? preprocessor.normalizeNumericSender(candidate.alias)
          : preprocessor.normalizeSender(candidate.alias);
      if (normalized.isEmpty) {
        continue;
      }
      if (candidate.isNumericIdentifier) {
        if (!isValidNumericSenderId(normalized) ||
            isLikelyPersonalMobileNumber(normalized)) {
          continue;
        }
      } else if (SmsPreprocessor.isNumericSenderCandidate(candidate.alias) ||
          isProhibitedGenericOrPhoneAlias(normalized)) {
        continue;
      }
      final (SmsBankFormat, SenderIdentifierType, String) key = (
        candidate.bankFormat,
        candidate.identifierType,
        normalized,
      );
      deduped.putIfAbsent(
        key,
        () => BankSenderCandidateEntry(
          bankFormat: candidate.bankFormat,
          alias: normalized,
          identifierType: candidate.identifierType,
          sourceNote: candidate.sourceNote,
        ),
      );
    }
    return List<BankSenderCandidateEntry>.unmodifiable(deduped.values);
  }

  /// Returns non-authoritative observed sender candidates configured for
  /// [format].
  List<BankSenderCandidateEntry> observedCandidatesFor(SmsBankFormat format) {
    if (!format.isKnown) {
      return const <BankSenderCandidateEntry>[];
    }
    return List<BankSenderCandidateEntry>.unmodifiable(
      allObservedCandidates.where(
        (BankSenderCandidateEntry c) => c.bankFormat == format,
      ),
    );
  }

  /// Returns a new [TrustedBankSenderRegistry] extending the non-authoritative
  /// observed candidate list without modifying active trusted entries.
  ///
  /// Makes it straightforward to add observed alphanumeric or numeric
  /// candidates for pending banks once supplied, while keeping verification
  /// strictly gated.
  TrustedBankSenderRegistry withObservedCandidates(
    Iterable<BankSenderCandidateEntry> additionalCandidates,
  ) {
    return TrustedBankSenderRegistry.fromEntries(
      entries: allEntries,
      observedCandidates: <BankSenderCandidateEntry>[
        ...allObservedCandidates,
        ...additionalCandidates,
      ],
      preprocessor: preprocessor,
    );
  }

  /// All active normalized per-alias entries across known banks.
  ///
  /// Entries with unknown bank format, blank normalized alias, or
  /// [SenderAliasVerificationStatus.unconfigured] are excluded fail-closed.
  /// Duplicate normalized aliases within the same bank and delivery scope
  /// degrade fail-safe to `legacyUnverified` if verification statuses disagree.
  List<TrustedSenderAliasEntry> get allEntries {
    final List<TrustedSenderAliasEntry> rawEntries = _rawConfiguredEntries();
    final Map<
      (SmsBankFormat, SenderIdentifierType, String, String, String),
      TrustedSenderAliasEntry
    >
    deduped =
        <
          (SmsBankFormat, SenderIdentifierType, String, String, String),
          TrustedSenderAliasEntry
        >{};

    for (final TrustedSenderAliasEntry entry in rawEntries) {
      if (!entry.bankFormat.isKnown ||
          entry.verificationStatus ==
              SenderAliasVerificationStatus.unconfigured) {
        continue;
      }
      final String normalized = entry.isNumericIdentifier
          ? preprocessor.normalizeNumericSender(entry.alias)
          : preprocessor.normalizeSender(entry.alias);
      if (normalized.isEmpty) {
        continue;
      }
      if (entry.isNumericIdentifier && !isValidNumericSenderId(normalized)) {
        continue;
      }

      final Set<String> normalizedPackages = Set<String>.unmodifiable(
        entry.allowedPackageNames
            .map((String p) => p.trim().toLowerCase())
            .where((String p) => p.isNotEmpty)
            .toSet(),
      );
      final Set<String> normalizedSources = Set<String>.unmodifiable(
        entry.supportedSenderSources
            .map((String s) => s.trim().toLowerCase())
            .where((String s) => s.isNotEmpty)
            .toSet(),
      );
      final List<String> sortedPackages = normalizedPackages.toList()..sort();
      final List<String> sortedSources = normalizedSources.toList()..sort();
      final (SmsBankFormat, SenderIdentifierType, String, String, String) key =
          (
            entry.bankFormat,
            entry.identifierType,
            normalized,
            sortedPackages.join(','),
            sortedSources.join(','),
          );
      final TrustedSenderAliasEntry normalizedEntry = TrustedSenderAliasEntry(
        bankFormat: entry.bankFormat,
        alias: normalized,
        verificationStatus: entry.verificationStatus,
        identifierType: entry.identifierType,
        alertChannel: entry.alertChannel,
        verificationEvidence: entry.verificationEvidence,
        verificationNote: entry.verificationNote,
        allowedPackageNames: normalizedPackages,
        supportedSenderSources: normalizedSources,
      );

      final TrustedSenderAliasEntry? existing = deduped[key];
      if (existing == null) {
        deduped[key] = normalizedEntry;
      } else if (existing.verificationStatus !=
          normalizedEntry.verificationStatus) {
        // Fail safe: conflicting statuses on the same bank/alias degrade to
        // legacyUnverified rather than silently promoting to verified.
        deduped[key] = TrustedSenderAliasEntry(
          bankFormat: entry.bankFormat,
          alias: normalized,
          verificationStatus: SenderAliasVerificationStatus.legacyUnverified,
          identifierType: entry.identifierType,
          alertChannel: existing.alertChannel ?? normalizedEntry.alertChannel,
          verificationEvidence:
              existing.verificationEvidence ??
              normalizedEntry.verificationEvidence,
          verificationNote:
              existing.verificationNote ?? normalizedEntry.verificationNote,
          allowedPackageNames: normalizedPackages,
          supportedSenderSources: normalizedSources,
        );
      }
    }

    return List<TrustedSenderAliasEntry>.unmodifiable(deduped.values);
  }

  /// Returns a new [TrustedBankSenderRegistry] extending this registry with
  /// [additionalEntries] without mutating the base entries.
  TrustedBankSenderRegistry withAdditionalEntries(
    Iterable<TrustedSenderAliasEntry> additionalEntries,
  ) {
    return TrustedBankSenderRegistry.fromEntries(
      entries: <TrustedSenderAliasEntry>[...allEntries, ...additionalEntries],
      observedCandidates: allObservedCandidates,
      preprocessor: preprocessor,
    );
  }

  /// Validates and creates a documented `verified` [TrustedSenderAliasEntry],
  /// rejecting generic headers, unknown banks, or missing provenance metadata
  /// (`verificationEvidence`, `allowedPackageNames`, `verificationNote`).
  ///
  /// Defaults to [SenderIdentifierType.alphanumeric], which rejects phone-number
  /// strings. To register a dedicated bank numeric sender ID or short code,
  /// use [createVerifiedNumericEntry] or pass
  /// `identifierType: SenderIdentifierType.numeric`.
  static TrustedSenderAliasEntry createVerifiedEntry({
    required SmsBankFormat bankFormat,
    required String alias,
    required String verificationEvidence,
    required Set<String> allowedPackageNames,
    required String verificationNote,
    SenderIdentifierType identifierType = SenderIdentifierType.alphanumeric,
    Set<String> supportedSenderSources = const <String>{},
    String? alertChannel,
    SmsPreprocessor preprocessor = const SmsPreprocessor(),
  }) {
    if (!bankFormat.isKnown) {
      throw ArgumentError.value(
        bankFormat,
        'bankFormat',
        'A known bank format is required for verified sender entries.',
      );
    }
    final String normalizedAlias;
    if (identifierType == SenderIdentifierType.numeric) {
      if (alias.trim().startsWith('<PHONE:')) {
        throw ArgumentError.value(
          alias,
          'alias',
          'Redacted phone placeholders cannot be registered as numeric sender IDs.',
        );
      }
      normalizedAlias = preprocessor.normalizeNumericSender(alias);
      if (!isValidNumericSenderId(normalizedAlias)) {
        throw ArgumentError.value(
          alias,
          'alias',
          'Verified numeric sender alias must be a valid short code (3-6 digits) '
              'or dedicated bank phone number (7-15 digits, optional leading +).',
        );
      }
      if (isLikelyPersonalMobileNumber(normalizedAlias)) {
        throw ArgumentError.value(
          alias,
          'alias',
          'Ordinary personal mobile phone numbers cannot be registered as '
              'dedicated bank numeric sender IDs.',
        );
      }
    } else {
      normalizedAlias = preprocessor.normalizeSender(alias);
      if (normalizedAlias.isEmpty ||
          normalizedAlias.startsWith('<PHONE:') ||
          SmsPreprocessor.isNumericSenderCandidate(alias) ||
          isProhibitedGenericOrPhoneAlias(normalizedAlias)) {
        throw ArgumentError.value(
          alias,
          'alias',
          'Verified alphanumeric sender alias must be a non-generic bank '
              'header, not blank or a numeric/phone identifier.',
        );
      }
    }
    final String trimmedEvidence = verificationEvidence.trim();
    if (trimmedEvidence.isEmpty) {
      throw ArgumentError.value(
        verificationEvidence,
        'verificationEvidence',
        'verificationEvidence is required when adding a verified sender alias.',
      );
    }
    final Set<String> normalizedPackages = Set<String>.unmodifiable(
      allowedPackageNames
          .map((String p) => p.trim().toLowerCase())
          .where((String p) => p.isNotEmpty)
          .toSet(),
    );
    if (normalizedPackages.isEmpty) {
      throw ArgumentError.value(
        allowedPackageNames,
        'allowedPackageNames',
        'At least one allowedPackageNames restriction is required for verified sender entries.',
      );
    }
    final String trimmedNote = verificationNote.trim();
    if (trimmedNote.isEmpty) {
      throw ArgumentError.value(
        verificationNote,
        'verificationNote',
        'verificationNote is required when adding a verified sender alias.',
      );
    }
    final Set<String> normalizedSources = Set<String>.unmodifiable(
      supportedSenderSources
          .map((String s) => s.trim().toLowerCase())
          .where((String s) => s.isNotEmpty)
          .toSet(),
    );
    return TrustedSenderAliasEntry(
      bankFormat: bankFormat,
      alias: normalizedAlias,
      verificationStatus: SenderAliasVerificationStatus.verified,
      identifierType: identifierType,
      alertChannel: alertChannel?.trim().isNotEmpty == true
          ? alertChannel!.trim()
          : null,
      verificationEvidence: trimmedEvidence,
      verificationNote: trimmedNote,
      allowedPackageNames: normalizedPackages,
      supportedSenderSources: normalizedSources,
    );
  }

  /// Validates and creates a documented `verified` numeric
  /// [TrustedSenderAliasEntry] (dedicated bank phone number or short code),
  /// rejecting ordinary personal mobile numbers, redacted `<PHONE:...>`
  /// masks, malformed values, or missing provenance metadata.
  static TrustedSenderAliasEntry createVerifiedNumericEntry({
    required SmsBankFormat bankFormat,
    required String numericSenderId,
    required String verificationEvidence,
    required Set<String> allowedPackageNames,
    required String verificationNote,
    Set<String> supportedSenderSources = const <String>{},
    String? alertChannel,
    SmsPreprocessor preprocessor = const SmsPreprocessor(),
  }) {
    return createVerifiedEntry(
      bankFormat: bankFormat,
      alias: numericSenderId,
      verificationEvidence: verificationEvidence,
      allowedPackageNames: allowedPackageNames,
      verificationNote: verificationNote,
      identifierType: SenderIdentifierType.numeric,
      supportedSenderSources: supportedSenderSources,
      alertChannel: alertChannel,
      preprocessor: preprocessor,
    );
  }

  /// Returns a new [TrustedBankSenderRegistry] adding a validated, documented
  /// carrier-verified sender alias without mutating the base entries.
  ///
  /// When promoting an alias that was previously preserved as `legacyUnverified`
  /// for the same [bankFormat] and normalized alias, supersedes that legacy
  /// entry so the new package-scoped `verified` entry takes effect cleanly
  /// without silently promoting any other legacy aliases.
  TrustedBankSenderRegistry withVerifiedAlias({
    required SmsBankFormat bankFormat,
    required String alias,
    required String verificationEvidence,
    required Set<String> allowedPackageNames,
    required String verificationNote,
    SenderIdentifierType identifierType = SenderIdentifierType.alphanumeric,
    Set<String> supportedSenderSources = const <String>{},
    String? alertChannel,
  }) {
    final TrustedSenderAliasEntry entry = createVerifiedEntry(
      bankFormat: bankFormat,
      alias: alias,
      verificationEvidence: verificationEvidence,
      allowedPackageNames: allowedPackageNames,
      verificationNote: verificationNote,
      identifierType: identifierType,
      supportedSenderSources: supportedSenderSources,
      alertChannel: alertChannel,
      preprocessor: preprocessor,
    );
    final List<TrustedSenderAliasEntry> retained = allEntries
        .where(
          (TrustedSenderAliasEntry existing) =>
              !(existing.bankFormat == entry.bankFormat &&
                  existing.alias == entry.alias &&
                  existing.identifierType == entry.identifierType &&
                  existing.isLegacyUnverified),
        )
        .toList(growable: false);
    return TrustedBankSenderRegistry.fromEntries(
      entries: <TrustedSenderAliasEntry>[...retained, entry],
      observedCandidates: allObservedCandidates,
      preprocessor: preprocessor,
    );
  }

  /// Returns a new [TrustedBankSenderRegistry] adding a validated, documented
  /// carrier-verified numeric sender ID (dedicated bank phone number or short
  /// code) without mutating the base entries.
  TrustedBankSenderRegistry withVerifiedNumericAlias({
    required SmsBankFormat bankFormat,
    required String numericSenderId,
    required String verificationEvidence,
    required Set<String> allowedPackageNames,
    required String verificationNote,
    Set<String> supportedSenderSources = const <String>{},
    String? alertChannel,
  }) {
    return withVerifiedAlias(
      bankFormat: bankFormat,
      alias: numericSenderId,
      verificationEvidence: verificationEvidence,
      allowedPackageNames: allowedPackageNames,
      verificationNote: verificationNote,
      identifierType: SenderIdentifierType.numeric,
      supportedSenderSources: supportedSenderSources,
      alertChannel: alertChannel,
    );
  }

  /// Validates whether [rawOrNormalized] is a well-formed numeric bank sender
  /// ID: either a carrier short code (3–6 digits without `+`) or a dedicated
  /// numeric sender number (7–15 digits, optional leading `+`).
  static bool isValidNumericSenderId(String rawOrNormalized) {
    final String normalized = const SmsPreprocessor().normalizeNumericSender(
      rawOrNormalized,
    );
    if (normalized.isEmpty) {
      return false;
    }
    final bool hasLeadingPlus = normalized.startsWith('+');
    final String digits = hasLeadingPlus ? normalized.substring(1) : normalized;
    if (digits.length < 3 || digits.length > 15) {
      return false;
    }
    // Carrier short codes (< 7 digits) must not carry an international `+`.
    if (hasLeadingPlus && digits.length < 7) {
      return false;
    }
    return true;
  }

  /// Returns `true` when [rawOrNormalized] matches an ordinary Sri Lankan
  /// personal mobile phone number (`07XXXXXXXX` or `+947XXXXXXXX` /
  /// `947XXXXXXXX`), preventing accidental confusion with dedicated bank
  /// sender IDs.
  static bool isLikelyPersonalMobileNumber(String rawOrNormalized) {
    final String normalized = const SmsPreprocessor().normalizeNumericSender(
      rawOrNormalized,
    );
    if (normalized.isEmpty) {
      return false;
    }
    final RegExp slPersonalMobile = RegExp(r'^(?:07\d{8}|\+?947\d{8})$');
    return slPersonalMobile.hasMatch(normalized);
  }

  /// Validates whether [normalizedAlias] avoids generic non-bank headers and
  /// raw phone-number strings before promotion to verified production lists.
  static bool isProhibitedGenericOrPhoneAlias(String normalizedAlias) {
    const Set<String> genericHeaders = <String>{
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
    final String normalized = const SmsPreprocessor().normalizeSender(
      normalizedAlias,
    );
    return normalized.isEmpty ||
        genericHeaders.contains(normalized) ||
        phonePattern.hasMatch(normalized);
  }

  /// Returns configured normalized per-alias entries for [format].
  List<TrustedSenderAliasEntry> entriesFor(SmsBankFormat format) {
    if (!format.isKnown) {
      return const <TrustedSenderAliasEntry>[];
    }
    return List<TrustedSenderAliasEntry>.unmodifiable(
      allEntries.where(
        (TrustedSenderAliasEntry entry) => entry.bankFormat == format,
      ),
    );
  }

  /// Returns normalized configured sender aliases for [format].
  Set<String> aliasesFor(SmsBankFormat format) {
    if (!format.isKnown) {
      return const <String>{};
    }
    return entriesFor(format)
        .map((TrustedSenderAliasEntry entry) => entry.alias)
        .toSet();
  }

  /// Returns normalized carrier-verified aliases configured for [format].
  Set<String> verifiedAliasesFor(SmsBankFormat format) {
    if (!format.isKnown) {
      return const <String>{};
    }
    return entriesFor(format)
        .where((TrustedSenderAliasEntry entry) => entry.isCarrierVerified)
        .map((TrustedSenderAliasEntry entry) => entry.alias)
        .toSet();
  }

  /// Returns normalized legacy unverified aliases configured for [format].
  Set<String> legacyUnverifiedAliasesFor(SmsBankFormat format) {
    if (!format.isKnown) {
      return const <String>{};
    }
    return entriesFor(format)
        .where((TrustedSenderAliasEntry entry) => entry.isLegacyUnverified)
        .map((TrustedSenderAliasEntry entry) => entry.alias)
        .toSet();
  }

  /// Whether [format] has at least one configured sender alias.
  bool isBankConfigured(SmsBankFormat format) => entriesFor(format).isNotEmpty;

  /// Whether [format] has at least one independently carrier-verified alias.
  bool hasVerifiedAliasesFor(SmsBankFormat format) =>
      verifiedAliasesFor(format).isNotEmpty;

  /// Returns the verification status for a specific [alias] under [format].
  ///
  /// Returns [SenderAliasVerificationStatus.unconfigured] if [alias] is not
  /// configured for [format] or is ambiguously assigned across multiple banks.
  SenderAliasVerificationStatus verificationStatusForAlias(
    SmsBankFormat format,
    String alias,
  ) {
    if (!format.isKnown) {
      return SenderAliasVerificationStatus.unconfigured;
    }
    final String normalized = preprocessor.normalizeSender(alias);
    if (normalized.isEmpty) {
      return SenderAliasVerificationStatus.unconfigured;
    }
    if (findDuplicateOrAmbiguousAliases().containsKey(normalized)) {
      return SenderAliasVerificationStatus.unconfigured;
    }
    for (final TrustedSenderAliasEntry entry in entriesFor(format)) {
      if (entry.alias == normalized) {
        return entry.verificationStatus;
      }
    }
    return SenderAliasVerificationStatus.unconfigured;
  }

  /// Returns the conservative bank-level verification status for [format].
  ///
  /// Returns `verified` only when [format] has at least one configured alias
  /// and all configured aliases for [format] are `verified`; returns
  /// `legacyUnverified` when any configured alias remains `legacyUnverified`;
  /// returns `unconfigured` when no aliases are configured.
  SenderAliasVerificationStatus verificationStatusFor(SmsBankFormat format) {
    if (!format.isKnown) {
      return SenderAliasVerificationStatus.unconfigured;
    }
    final List<TrustedSenderAliasEntry> bankEntries = entriesFor(format);
    if (bankEntries.isEmpty) {
      return SenderAliasVerificationStatus.unconfigured;
    }
    final bool allVerified = bankEntries.every(
      (TrustedSenderAliasEntry entry) => entry.isCarrierVerified,
    );
    return allVerified
        ? SenderAliasVerificationStatus.verified
        : SenderAliasVerificationStatus.legacyUnverified;
  }

  /// Detects any normalized sender aliases assigned to multiple distinct banks.
  Map<String, List<SmsBankFormat>> findDuplicateOrAmbiguousAliases() {
    final Map<String, List<SmsBankFormat>> byAlias =
        <String, List<SmsBankFormat>>{};
    for (final TrustedSenderAliasEntry entry in allEntries) {
      final List<SmsBankFormat> list = byAlias.putIfAbsent(
        entry.alias,
        () => <SmsBankFormat>[],
      );
      if (!list.contains(entry.bankFormat)) {
        list.add(entry.bankFormat);
      }
    }

    final Map<String, List<SmsBankFormat>> conflicts =
        <String, List<SmsBankFormat>>{};
    for (final MapEntry<String, List<SmsBankFormat>> entry in byAlias.entries) {
      if (entry.value.length > 1) {
        conflicts[entry.key] = List<SmsBankFormat>.unmodifiable(entry.value);
      }
    }
    return Map<String, List<SmsBankFormat>>.unmodifiable(conflicts);
  }

  /// Resolves [sender] against exact normalized non-authoritative
  /// [allObservedCandidates] for Review-First-only deterministic parsing.
  ///
  /// Enforces exact equality and identifier-type consistency without partial,
  /// prefix, or suffix matching. Never returns a trusted sender status.
  ObservedSenderCandidateMatchResult resolveObservedCandidate(String? sender) {
    final String normalized = preprocessor.normalizeSender(sender);
    if (normalized.isEmpty) {
      return const ObservedSenderCandidateMatchResult(
        status: TrustedSenderMatchStatus.empty,
        format: SmsBankFormat.unknown,
        normalizedSender: '',
      );
    }

    final SenderIdentifierType incomingType =
        SmsPreprocessor.isNumericSenderCandidate(sender)
        ? SenderIdentifierType.numeric
        : SenderIdentifierType.alphanumeric;

    final List<BankSenderCandidateEntry> matches = allObservedCandidates
        .where(
          (BankSenderCandidateEntry c) =>
              c.identifierType == incomingType && c.alias == normalized,
        )
        .toList(growable: false);

    if (matches.isEmpty) {
      return ObservedSenderCandidateMatchResult(
        status: TrustedSenderMatchStatus.unknown,
        format: SmsBankFormat.unknown,
        normalizedSender: normalized,
      );
    }

    final Set<SmsBankFormat> distinctBanks = matches
        .map((BankSenderCandidateEntry c) => c.bankFormat)
        .toSet();
    if (distinctBanks.length > 1) {
      return ObservedSenderCandidateMatchResult(
        status: TrustedSenderMatchStatus.ambiguous,
        format: SmsBankFormat.unknown,
        normalizedSender: normalized,
        conflictingFormats: List<SmsBankFormat>.unmodifiable(distinctBanks),
      );
    }

    return ObservedSenderCandidateMatchResult(
      status: TrustedSenderMatchStatus.matched,
      format: matches.first.bankFormat,
      normalizedSender: normalized,
      matchedCandidate: matches.first,
    );
  }

  /// Resolves [sender] (and optional delivery [packageName] / [senderSource])
  /// against configured trusted bank aliases.
  ///
  /// Fails closed (`unknown`, `ambiguous`, or `untrustedSource`) if [sender]
  /// is empty, unrecognized, mapped to multiple banks, or delivered by an
  /// unauthorized package/channel. Never inspects message body content.
  TrustedBankSenderMatchResult resolveSender(
    String? sender, {
    String? packageName,
    String? senderSource,
  }) {
    final String normalized = preprocessor.normalizeSender(sender);
    if (normalized.isEmpty) {
      return const TrustedBankSenderMatchResult(
        status: TrustedSenderMatchStatus.empty,
        format: SmsBankFormat.unknown,
        normalizedSender: '',
      );
    }

    final SenderIdentifierType incomingType =
        SmsPreprocessor.isNumericSenderCandidate(sender)
        ? SenderIdentifierType.numeric
        : SenderIdentifierType.alphanumeric;

    final List<TrustedSenderAliasEntry> aliasMatches =
        <TrustedSenderAliasEntry>[];
    for (final TrustedSenderAliasEntry entry in allEntries) {
      if (entry.identifierType == incomingType && entry.alias == normalized) {
        aliasMatches.add(entry);
      }
    }

    if (aliasMatches.isEmpty) {
      return TrustedBankSenderMatchResult(
        status: TrustedSenderMatchStatus.unknown,
        format: SmsBankFormat.unknown,
        normalizedSender: normalized,
      );
    }

    final Set<SmsBankFormat> distinctBanks = aliasMatches
        .map((TrustedSenderAliasEntry e) => e.bankFormat)
        .toSet();
    if (distinctBanks.length > 1) {
      return TrustedBankSenderMatchResult(
        status: TrustedSenderMatchStatus.ambiguous,
        format: SmsBankFormat.unknown,
        normalizedSender: normalized,
        matchedAlias: normalized,
        conflictingFormats: List<SmsBankFormat>.unmodifiable(distinctBanks),
      );
    }

    final List<TrustedSenderAliasEntry> eligibleMatches = aliasMatches
        .where(
          (TrustedSenderAliasEntry entry) =>
              entry.allowsPackage(packageName) &&
              entry.allowsSenderSource(senderSource),
        )
        .toList(growable: false);

    if (eligibleMatches.isEmpty) {
      return TrustedBankSenderMatchResult(
        status: TrustedSenderMatchStatus.untrustedSource,
        format: SmsBankFormat.unknown,
        normalizedSender: normalized,
        matchedAlias: normalized,
      );
    }

    final bool allVerified = eligibleMatches.every(
      (TrustedSenderAliasEntry entry) => entry.isCarrierVerified,
    );
    final TrustedSenderAliasEntry selectedEntry = allVerified
        ? eligibleMatches.first
        : eligibleMatches.firstWhere(
            (TrustedSenderAliasEntry entry) => entry.isLegacyUnverified,
            orElse: () => eligibleMatches.first,
          );
    return TrustedBankSenderMatchResult(
      status: TrustedSenderMatchStatus.matched,
      format: selectedEntry.bankFormat,
      normalizedSender: normalized,
      matchedAlias: normalized,
      matchedEntry: selectedEntry,
      verificationStatus: allVerified
          ? SenderAliasVerificationStatus.verified
          : SenderAliasVerificationStatus.legacyUnverified,
    );
  }

  /// Resolves a sender string already persisted in `pending_sms_transactions`
  /// (where Drift schema v6 does not store delivery `packageName` /
  /// `senderSource`, because delivery restrictions were already enforced at
  /// ingest time).
  ///
  /// Still enforces exact normalized matching, identifier type consistency,
  /// cross-bank ambiguity detection, and `verified` vs `legacyUnverified`
  /// status checks. Never use this for raw incoming notifications.
  TrustedBankSenderMatchResult resolvePersistedSender(String? sender) {
    final String normalized = preprocessor.normalizeSender(sender);
    if (normalized.isEmpty) {
      return const TrustedBankSenderMatchResult(
        status: TrustedSenderMatchStatus.empty,
        format: SmsBankFormat.unknown,
        normalizedSender: '',
      );
    }

    final SenderIdentifierType incomingType =
        SmsPreprocessor.isNumericSenderCandidate(sender)
        ? SenderIdentifierType.numeric
        : SenderIdentifierType.alphanumeric;

    final List<TrustedSenderAliasEntry> aliasMatches = allEntries
        .where(
          (TrustedSenderAliasEntry entry) =>
              entry.identifierType == incomingType && entry.alias == normalized,
        )
        .toList(growable: false);

    if (aliasMatches.isEmpty) {
      return TrustedBankSenderMatchResult(
        status: TrustedSenderMatchStatus.unknown,
        format: SmsBankFormat.unknown,
        normalizedSender: normalized,
      );
    }

    final Set<SmsBankFormat> distinctBanks = aliasMatches
        .map((TrustedSenderAliasEntry e) => e.bankFormat)
        .toSet();
    if (distinctBanks.length > 1) {
      return TrustedBankSenderMatchResult(
        status: TrustedSenderMatchStatus.ambiguous,
        format: SmsBankFormat.unknown,
        normalizedSender: normalized,
        matchedAlias: normalized,
        conflictingFormats: List<SmsBankFormat>.unmodifiable(distinctBanks),
      );
    }

    final bool allVerified = aliasMatches.every(
      (TrustedSenderAliasEntry entry) => entry.isCarrierVerified,
    );
    final TrustedSenderAliasEntry selectedEntry = allVerified
        ? aliasMatches.first
        : aliasMatches.firstWhere(
            (TrustedSenderAliasEntry entry) => entry.isLegacyUnverified,
            orElse: () => aliasMatches.first,
          );
    return TrustedBankSenderMatchResult(
      status: TrustedSenderMatchStatus.matched,
      format: selectedEntry.bankFormat,
      normalizedSender: normalized,
      matchedAlias: normalized,
      matchedEntry: selectedEntry,
      verificationStatus: allVerified
          ? SenderAliasVerificationStatus.verified
          : SenderAliasVerificationStatus.legacyUnverified,
    );
  }

  List<TrustedSenderAliasEntry> _rawConfiguredEntries() {
    if (_entries != null) {
      return _entries;
    }
    final Map<SmsBankFormat, Set<String>>? aliasesMap = _aliasesByBank;
    if (aliasesMap == null || aliasesMap.isEmpty) {
      return const <TrustedSenderAliasEntry>[];
    }
    final List<TrustedSenderAliasEntry> built = <TrustedSenderAliasEntry>[];
    for (final MapEntry<SmsBankFormat, Set<String>> bankEntry
        in aliasesMap.entries) {
      if (!bankEntry.key.isKnown || bankEntry.value.isEmpty) {
        continue;
      }
      // Fail safe: never silently treat unannotated aliases as carrier-verified.
      final SenderAliasVerificationStatus bankStatus =
          _verificationByBank?[bankEntry.key] ??
          SenderAliasVerificationStatus.legacyUnverified;
      for (final String alias in bankEntry.value) {
        built.add(
          TrustedSenderAliasEntry(
            bankFormat: bankEntry.key,
            alias: alias,
            verificationStatus: bankStatus,
          ),
        );
      }
    }
    return built;
  }
}
