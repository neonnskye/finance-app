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
    this.preprocessor = const SmsPreprocessor(),
  }) : _entries =
           entries ?? (aliasesByBank == null ? defaultAliasEntries : null),
       _aliasesByBank = aliasesByBank;

  /// Creates a [TrustedBankSenderRegistry] strictly from per-alias [entries].
  const TrustedBankSenderRegistry.fromEntries({
    required List<TrustedSenderAliasEntry> this._entries,
    this.preprocessor = const SmsPreprocessor(),
  }) : _aliasesByBank = null,
       _verificationByBank = null;

  /// Preserved legacy sender aliases for Bank of Ceylon (BOC).
  ///
  /// Verification status: [SenderAliasVerificationStatus.legacyUnverified] —
  /// preserved from the pre-Phase-B1 `BankFormatDetector` configuration; not
  /// independently carrier-verified across all Sri Lankan telcos.
  static const Set<String> preservedLegacyBocAliases = <String>{
    'BOC',
    'BANKOFCEYLON',
    'BOCLANKA',
    'BOCSMS',
  };

  /// Conservative default per-alias entries for production builds.
  ///
  /// Preserves BOC's four legacy aliases individually as `legacyUnverified`
  /// while keeping the other six supported banks without production aliases
  /// until independent carrier verification evidence is supplied.
  static const List<TrustedSenderAliasEntry> defaultAliasEntries =
      <TrustedSenderAliasEntry>[
        TrustedSenderAliasEntry(
          bankFormat: SmsBankFormat.bankOfCeylon,
          alias: 'BOC',
          verificationStatus: SenderAliasVerificationStatus.legacyUnverified,
          alertChannel: 'core_account',
          verificationEvidence:
              'com.google.android.apps.messaging:messaging_person:BOC',
          verificationNote:
              'Preserved pre-B1 legacy alias; unverified (single-device '
              'header observed, multi-carrier/format confirmation pending).',
        ),
        TrustedSenderAliasEntry(
          bankFormat: SmsBankFormat.bankOfCeylon,
          alias: 'BANKOFCEYLON',
          verificationStatus: SenderAliasVerificationStatus.legacyUnverified,
          verificationNote: 'Preserved pre-B1 legacy alias; unverified.',
        ),
        TrustedSenderAliasEntry(
          bankFormat: SmsBankFormat.bankOfCeylon,
          alias: 'BOCLANKA',
          verificationStatus: SenderAliasVerificationStatus.legacyUnverified,
          verificationNote: 'Preserved pre-B1 legacy alias; unverified.',
        ),
        TrustedSenderAliasEntry(
          bankFormat: SmsBankFormat.bankOfCeylon,
          alias: 'BOCSMS',
          verificationStatus: SenderAliasVerificationStatus.legacyUnverified,
          verificationNote: 'Preserved pre-B1 legacy alias; unverified.',
        ),
      ];

  /// Default per-bank sender alias registry.
  ///
  /// Banks without verified sender IDs intentionally remain empty so strict
  /// production mode fails closed rather than trusting unverified senders or
  /// message bodies.
  static const Map<SmsBankFormat, Set<String>> defaultAliasesByBank =
      <SmsBankFormat, Set<String>>{
        SmsBankFormat.bankOfCeylon: preservedLegacyBocAliases,
        SmsBankFormat.commercialBankOfCeylon: <String>{},
        SmsBankFormat.hattonNationalBank: <String>{},
        SmsBankFormat.peoplesBank: <String>{},
        SmsBankFormat.sampathBank: <String>{},
        SmsBankFormat.panAsiaBank: <String>{},
        SmsBankFormat.seylanBank: <String>{},
      };

  /// Default verification status per supported bank.
  static const Map<SmsBankFormat, SenderAliasVerificationStatus>
  defaultVerificationByBank = <SmsBankFormat, SenderAliasVerificationStatus>{
    SmsBankFormat.bankOfCeylon: SenderAliasVerificationStatus.legacyUnverified,
    SmsBankFormat.commercialBankOfCeylon:
        SenderAliasVerificationStatus.unconfigured,
    SmsBankFormat.hattonNationalBank:
        SenderAliasVerificationStatus.unconfigured,
    SmsBankFormat.peoplesBank: SenderAliasVerificationStatus.unconfigured,
    SmsBankFormat.sampathBank: SenderAliasVerificationStatus.unconfigured,
    SmsBankFormat.panAsiaBank: SenderAliasVerificationStatus.unconfigured,
    SmsBankFormat.seylanBank: SenderAliasVerificationStatus.unconfigured,
  };

  /// Preprocessor used to normalize sender strings consistently.
  final SmsPreprocessor preprocessor;

  final List<TrustedSenderAliasEntry>? _entries;
  final Map<SmsBankFormat, Set<String>>? _aliasesByBank;
  final Map<SmsBankFormat, SenderAliasVerificationStatus>? _verificationByBank;

  /// All active normalized per-alias entries across known banks.
  ///
  /// Entries with unknown bank format, blank normalized alias, or
  /// [SenderAliasVerificationStatus.unconfigured] are excluded fail-closed.
  /// Duplicate normalized aliases within the same bank and delivery scope
  /// degrade fail-safe to `legacyUnverified` if verification statuses disagree.
  List<TrustedSenderAliasEntry> get allEntries {
    final List<TrustedSenderAliasEntry> rawEntries = _rawConfiguredEntries();
    final Map<(SmsBankFormat, String, String, String), TrustedSenderAliasEntry>
    deduped =
        <(SmsBankFormat, String, String, String), TrustedSenderAliasEntry>{};

    for (final TrustedSenderAliasEntry entry in rawEntries) {
      if (!entry.bankFormat.isKnown ||
          entry.verificationStatus ==
              SenderAliasVerificationStatus.unconfigured) {
        continue;
      }
      final String normalized = preprocessor.normalizeSender(entry.alias);
      if (normalized.isEmpty) {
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
      final (SmsBankFormat, String, String, String) key = (
        entry.bankFormat,
        normalized,
        sortedPackages.join(','),
        sortedSources.join(','),
      );
      final TrustedSenderAliasEntry normalizedEntry = TrustedSenderAliasEntry(
        bankFormat: entry.bankFormat,
        alias: normalized,
        verificationStatus: entry.verificationStatus,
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
      preprocessor: preprocessor,
    );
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

    final List<TrustedSenderAliasEntry> aliasMatches =
        <TrustedSenderAliasEntry>[];
    for (final TrustedSenderAliasEntry entry in allEntries) {
      if (entry.alias == normalized) {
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
