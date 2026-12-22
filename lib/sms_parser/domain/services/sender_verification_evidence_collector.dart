import 'package:flutter/foundation.dart' show kReleaseMode;

import '../models/incoming_sms_notification.dart';
import '../models/native_sms_queue_models.dart';
import '../models/sms_bank_format.dart';
import 'bank_format_detector.dart';
import 'sms_preprocessor.dart';
import 'trusted_bank_sender_registry.dart';

/// Immutable, non-PII diagnostic observation snapshot collected strictly in
/// debug builds to evaluate carrier sender verification readiness.
///
/// Never stores SMS bodies, transaction amounts, account numbers, or balances.
class SenderVerificationEvidenceRecord {
  /// Creates an immutable [SenderVerificationEvidenceRecord].
  const SenderVerificationEvidenceRecord({
    required this.rawSender,
    required this.normalizedSender,
    required this.packageName,
    required this.senderSource,
    required this.firstObservedAt,
    required this.lastObservedAt,
    required this.observationCount,
    required this.recentTimestamps,
    required this.currentRegistryStatus,
    this.bankCandidate = SmsBankFormat.unknown,
    this.notificationChannelId,
    this.notificationCategory,
    this.deviceModels = const <String>{},
    this.androidVersions = const <String>{},
    this.androidSdkInts = const <int>{},
  });

  /// Non-authoritative bank guess inferred only from debug content/rejected
  /// diagnostics. Never establishes sender trust or enables Auto-Sync.
  final SmsBankFormat bankCandidate;

  /// Sanitized raw sender header (7+ digit phone numbers redacted).
  final String rawSender;

  /// Normalized uppercase sender ID (or redacted `<PHONE:****XXXX>` token).
  final String normalizedSender;

  /// Android notification source package name.
  final String packageName;

  /// Android notification extraction source (for example `messaging_person`).
  final String senderSource;

  /// Android notification channel ID (API 26+), when available.
  final String? notificationChannelId;

  /// Android notification category, when available.
  final String? notificationCategory;

  /// Non-PII device model labels observed across captures.
  final Set<String> deviceModels;

  /// Android OS release versions observed across captures.
  final Set<String> androidVersions;

  /// Android API SDK levels observed across captures.
  final Set<int> androidSdkInts;

  /// Earliest captured timestamp across aggregated observations.
  final DateTime firstObservedAt;

  /// Latest captured timestamp across aggregated observations.
  final DateTime lastObservedAt;

  /// Total observed evidence count for this sender/package/source/channel.
  final int observationCount;

  /// Bounded recent observation timestamps (oldest to newest, max 10).
  final List<DateTime> recentTimestamps;

  /// Current registry verification status for this sender + package + source.
  final SenderAliasVerificationStatus currentRegistryStatus;

  /// Whether at least two distinct timestamps exist (guarding against relying
  /// on a single duplicated callback event).
  int get distinctTimestampCount => recentTimestamps
      .map((DateTime dt) => dt.millisecondsSinceEpoch)
      .toSet()
      .length;
}

/// Evaluation of whether observed debug evidence is sufficient to add a
/// documented verified [TrustedSenderAliasEntry].
class SenderAliasPromotionReadiness {
  /// Creates an immutable [SenderAliasPromotionReadiness].
  const SenderAliasPromotionReadiness({
    required this.targetBankFormat,
    required this.record,
    required this.isReady,
    required this.missingRequirements,
    required this.suggestedVerificationEvidence,
    required this.suggestedAllowedPackageNames,
    required this.suggestedSupportedSenderSources,
    this.identifierType = SenderIdentifierType.alphanumeric,
  });

  /// Target bank for which this sender alias is being evaluated.
  final SmsBankFormat targetBankFormat;

  /// Aggregated sanitized evidence record under evaluation.
  final SenderVerificationEvidenceRecord record;

  /// Whether minimum quality, anti-spoofing, and observation-diversity rules pass.
  final bool isReady;

  /// Human-readable blockers preventing verification promotion.
  final List<String> missingRequirements;

  /// Suggested non-PII `verificationEvidence` citation string.
  final String suggestedVerificationEvidence;

  /// Package restriction derived directly from observed metadata.
  final Set<String> suggestedAllowedPackageNames;

  /// Notification extraction source restriction derived from observed metadata.
  final Set<String> suggestedSupportedSenderSources;

  /// Whether this readiness assessment targets an alphanumeric or numeric
  /// sender ID.
  final SenderIdentifierType identifierType;

  /// Builds a validated `verified` [TrustedSenderAliasEntry] from this ready
  /// evidence snapshot, failing closed if `!isReady` or [verificationNote] is
  /// empty.
  ///
  /// Note: Android `NativeIncomingSmsQueueDb` v3 does not persist
  /// `sender_source` in `incoming_notification_queue`, so live notifications
  /// claimed from the native queue carry `senderSource == null`. Defaults
  /// [restrictSenderSources] to `false` so aliases registered for live v3
  /// queues remain package-restricted without failing closed on missing
  /// `senderSource`.
  TrustedSenderAliasEntry buildVerifiedAliasEntry({
    required String verificationNote,
    String? alertChannel,
    String? overrideVerificationEvidence,
    String? explicitNumericSenderId,
    bool restrictSenderSources = false,
  }) {
    if (!isReady) {
      throw StateError(
        'Cannot build verified alias entry; missing requirements: '
        '${missingRequirements.join("; ")}',
      );
    }
    final Set<String> effectiveSources = restrictSenderSources
        ? suggestedSupportedSenderSources
        : const <String>{};
    if (identifierType == SenderIdentifierType.numeric) {
      return TrustedBankSenderRegistry.createVerifiedNumericEntry(
        bankFormat: targetBankFormat,
        numericSenderId: explicitNumericSenderId ?? record.normalizedSender,
        verificationEvidence:
            overrideVerificationEvidence ?? suggestedVerificationEvidence,
        allowedPackageNames: suggestedAllowedPackageNames,
        supportedSenderSources: effectiveSources,
        verificationNote: verificationNote,
        alertChannel: alertChannel,
      );
    }
    return TrustedBankSenderRegistry.createVerifiedEntry(
      bankFormat: targetBankFormat,
      alias: record.normalizedSender,
      verificationEvidence:
          overrideVerificationEvidence ?? suggestedVerificationEvidence,
      allowedPackageNames: suggestedAllowedPackageNames,
      supportedSenderSources: effectiveSources,
      verificationNote: verificationNote,
      alertChannel: alertChannel,
    );
  }
}

/// Structured readiness row for one of Dhare's seven supported Sri Lankan banks.
class BankVerificationMatrixEntry {
  /// Creates an immutable [BankVerificationMatrixEntry].
  const BankVerificationMatrixEntry({
    required this.bankFormat,
    required this.knownAliases,
    required this.bankStatus,
    required this.requiredPackageRestrictions,
    required this.requiredSenderSourceEvidence,
    required this.missingEvidence,
    required this.genuineObservationCount,
    required this.distinctObservedSources,
    required this.isReadyForManualVerification,
    this.observedCandidates = const <BankSenderCandidateEntry>[],
  });

  /// Supported Sri Lankan bank.
  final SmsBankFormat bankFormat;

  /// Configured aliases currently present in the inspected registry.
  final List<TrustedSenderAliasEntry> knownAliases;

  /// Non-authoritative user-observed sender candidates awaiting verification.
  final List<BankSenderCandidateEntry> observedCandidates;

  /// Overall verification status across [knownAliases].
  final SenderAliasVerificationStatus bankStatus;

  /// Required Android package restrictions documented on entries or needed
  /// prior to verification promotion.
  final Set<String> requiredPackageRestrictions;

  /// Required/expected notification sender-source evidence.
  final Set<String> requiredSenderSourceEvidence;

  /// Evidence gaps preventing manual production verification.
  final List<String> missingEvidence;

  /// Number of documented genuine device observations (configured baseline +
  /// current debug session).
  final int genuineObservationCount;

  /// Count of distinct observed `(packageName, senderSource, deviceModel)`
  /// tuples supporting this bank.
  final int distinctObservedSources;

  /// Whether at least one alias currently satisfies strict manual promotion
  /// requirements (already verified or backed by diverse genuine evidence).
  final bool isReadyForManualVerification;
}

/// Collects and summarizes debug-only sender verification evidence without
/// persisting or logging SMS bodies, amounts, account numbers, or balances.
///
/// Fails closed (returns empty collections / `null`) when [isDebugMode] is
/// `false` (defaulting to `!kReleaseMode`).
class SenderVerificationEvidenceCollector {
  /// Creates a [SenderVerificationEvidenceCollector].
  const SenderVerificationEvidenceCollector({
    this.registry = const TrustedBankSenderRegistry(),
    this.formatDetector = const BankFormatDetector(),
    this.preprocessor = const SmsPreprocessor(),
    this.isDebugMode = !kReleaseMode,
  });

  static const int _maxRecentTimestamps = 10;

  final TrustedBankSenderRegistry registry;
  final BankFormatDetector formatDetector;
  final SmsPreprocessor preprocessor;

  /// Explicit debug gate (`!kReleaseMode` by default). Release builds collect
  /// zero sender evidence.
  final bool isDebugMode;

  /// Sanitizes a raw sender header, masking 7+ digit phone numbers and stripping
  /// zero-width control characters while preserving ordinary bank headers.
  static String sanitizeSenderLabel(String? rawSender) {
    final String trimmed = rawSender?.trim() ?? '';
    if (trimmed.isEmpty) {
      return '';
    }
    final bool phoneCandidate = RegExp(r'^[+()0-9\s.-]+$').hasMatch(trimmed);
    final String digitsOnly = trimmed.replaceAll(RegExp(r'[^0-9]'), '');
    if (phoneCandidate && digitsOnly.length >= 7) {
      return '<PHONE:****${digitsOnly.substring(digitsOnly.length - 4)}>';
    }
    final String cleaned = trimmed.replaceAll(
      RegExp(r'[\u200B-\u200F\uFEFF]'),
      '',
    );
    return cleaned.length <= 64 ? cleaned : cleaned.substring(0, 64);
  }

  /// Derives a sanitized debug observation from a raw incoming notification
  /// payload, discarding [notification.body] immediately after recording only
  /// the non-authoritative [SmsBankFormat] content candidate.
  ///
  /// Returns `null` when [isDebugMode] is `false`.
  ObservedNotificationSenderHeader? captureHeaderFromDebugNotification(
    IncomingSmsNotification notification, {
    String? notificationChannelId,
    String? notificationCategory,
    String? deviceModel,
    String? androidVersion,
    int? androidSdkInt,
    int observationCount = 1,
  }) {
    if (!isDebugMode) {
      return null;
    }
    final String safeRaw = sanitizeSenderLabel(notification.sender);
    final String safeNormalized = safeRaw.startsWith('<PHONE:')
        ? safeRaw
        : preprocessor.normalizeSender(safeRaw);
    final SmsBankFormat candidate = formatDetector
        .detectPossibleBankFormatByContent(notification.body);
    return ObservedNotificationSenderHeader(
      rawSender: safeRaw,
      normalizedSender: safeNormalized,
      packageName: notification.packageName.trim(),
      senderSource: (notification.senderSource?.trim().isNotEmpty ?? false)
          ? notification.senderSource!.trim()
          : 'unknown',
      capturedAt: notification.effectiveTimestamp,
      notificationChannelId: _trimOrNull(notificationChannelId),
      notificationCategory: _trimOrNull(notificationCategory),
      deviceModel: _trimOrNull(deviceModel),
      androidVersion: _trimOrNull(androidVersion),
      androidSdkInt: androidSdkInt != null && androidSdkInt > 0
          ? androidSdkInt
          : null,
      observationCount: observationCount < 1 ? 1 : observationCount,
      contentCandidateFormat: candidate.isKnown ? candidate : null,
    );
  }

  /// Aggregates [headers] into deduplicated, non-PII
  /// [SenderVerificationEvidenceRecord]s, optionally enriching non-authoritative
  /// `bankCandidate` metadata from retained [rejectedItems] diagnostics.
  ///
  /// Returns an empty list when [isDebugMode] is `false`.
  List<SenderVerificationEvidenceRecord> aggregateHeaders(
    Iterable<ObservedNotificationSenderHeader> headers, {
    Iterable<RejectedIncomingQueueItem> rejectedItems =
        const <RejectedIncomingQueueItem>[],
  }) {
    if (!isDebugMode) {
      return const <SenderVerificationEvidenceRecord>[];
    }

    final Map<String, SmsBankFormat> candidateByNormalizedSender =
        <String, SmsBankFormat>{};
    for (final RejectedIncomingQueueItem item in rejectedItems) {
      final SmsBankFormat? candidate = _parseBankFormatName(
        item.detectedBankFormat,
      );
      if (candidate == null || !candidate.isKnown) {
        continue;
      }
      final String sanitized = sanitizeSenderLabel(item.sender);
      final String normalized = sanitized.startsWith('<PHONE:')
          ? sanitized
          : preprocessor.normalizeSender(sanitized);
      if (normalized.isNotEmpty) {
        candidateByNormalizedSender.putIfAbsent(normalized, () => candidate);
      }
    }

    final Map<String, _EvidenceAccumulator> grouped =
        <String, _EvidenceAccumulator>{};
    for (final ObservedNotificationSenderHeader header in headers) {
      final String safeRaw = sanitizeSenderLabel(header.rawSender);
      final String safeNormalized = safeRaw.startsWith('<PHONE:')
          ? safeRaw
          : preprocessor.normalizeSender(
              header.normalizedSender.isNotEmpty
                  ? header.normalizedSender
                  : safeRaw,
            );
      final String pkg = header.packageName.trim();
      final String src = header.senderSource.trim().isEmpty
          ? 'unknown'
          : header.senderSource.trim();
      final String channel = _trimOrNull(header.notificationChannelId) ?? '';
      final String key =
          '${pkg.toLowerCase()}|${src.toLowerCase()}|$safeNormalized|${channel.toLowerCase()}';

      final SmsBankFormat resolvedCandidate =
          (header.contentCandidateFormat != null &&
              header.contentCandidateFormat!.isKnown)
          ? header.contentCandidateFormat!
          : (candidateByNormalizedSender[safeNormalized] ??
                SmsBankFormat.unknown);

      final _EvidenceAccumulator acc = grouped.putIfAbsent(
        key,
        () => _EvidenceAccumulator(
          rawSender: safeRaw,
          normalizedSender: safeNormalized,
          packageName: pkg,
          senderSource: src,
          notificationChannelId: channel.isEmpty ? null : channel,
          notificationCategory: _trimOrNull(header.notificationCategory),
          capturedAt: header.capturedAt,
        ),
      );
      acc.merge(
        header: header,
        safeRaw: safeRaw,
        bankCandidate: resolvedCandidate,
      );
    }

    final List<SenderVerificationEvidenceRecord> records =
        <SenderVerificationEvidenceRecord>[];
    for (final _EvidenceAccumulator acc in grouped.values) {
      final TrustedBankSenderMatchResult registryResult = registry
          .resolveSender(
            acc.normalizedSender,
            packageName: acc.packageName,
            senderSource: acc.senderSource,
          );
      final SenderAliasVerificationStatus currentStatus =
          registryResult.isMatched
          ? registryResult.verificationStatus
          : SenderAliasVerificationStatus.unconfigured;
      records.add(acc.build(currentRegistryStatus: currentStatus));
    }

    records.sort(
      (
        SenderVerificationEvidenceRecord a,
        SenderVerificationEvidenceRecord b,
      ) => b.lastObservedAt.compareTo(a.lastObservedAt),
    );
    return List<SenderVerificationEvidenceRecord>.unmodifiable(records);
  }

  /// Evaluates whether [record] contains sufficient, non-generic,
  /// package-scoped evidence to justify promoting it for [targetBankFormat].
  ///
  /// Set [allowNumericIdentifier] to `true` only when evaluating an explicitly
  /// dedicated numeric bank sender ID (short code or dedicated bank number,
  /// never a personal mobile phone number or redacted `<PHONE:****XXXX>`
  /// placeholder).
  SenderAliasPromotionReadiness assessPromotionReadiness({
    required SenderVerificationEvidenceRecord record,
    required SmsBankFormat targetBankFormat,
    int minimumObservations = 3,
    int minimumDistinctTimestamps = 2,
    bool allowNumericIdentifier = false,
  }) {
    final List<String> missing = <String>[];
    if (!targetBankFormat.isKnown) {
      missing.add('Target bank format must be known.');
    }
    final String normalized = record.normalizedSender.trim();
    final bool isNumeric =
        allowNumericIdentifier &&
        SmsPreprocessor.isNumericSenderCandidate(normalized);
    final SenderIdentifierType resolvedType = isNumeric
        ? SenderIdentifierType.numeric
        : SenderIdentifierType.alphanumeric;

    if (normalized.isEmpty || normalized.startsWith('<PHONE:')) {
      missing.add(
        allowNumericIdentifier
            ? 'Redacted phone masks and empty headers cannot become trusted '
                  'numeric aliases; supply verified unredacted carrier evidence.'
            : 'Phone numbers and empty headers cannot become trusted aliases.',
      );
    } else if (allowNumericIdentifier) {
      if (!TrustedBankSenderRegistry.isValidNumericSenderId(normalized)) {
        missing.add(
          'Numeric sender "$normalized" must be a valid short code (3-6 digits) '
          'or dedicated bank phone number (7-15 digits).',
        );
      } else if (TrustedBankSenderRegistry.isLikelyPersonalMobileNumber(
        normalized,
      )) {
        missing.add(
          'Personal mobile phone numbers cannot be registered as dedicated '
          'bank numeric sender IDs.',
        );
      }
      if (targetBankFormat.isKnown &&
          record.bankCandidate != targetBankFormat) {
        missing.add(
          'Numeric sender registration requires independent bank message-format '
          'candidate confirmation for ${targetBankFormat.bankName}.',
        );
      }
    } else if (SmsPreprocessor.isNumericSenderCandidate(normalized) ||
        TrustedBankSenderRegistry.isProhibitedGenericOrPhoneAlias(normalized)) {
      missing.add(
        'Generic or numeric sender label "$normalized" is prohibited as an '
        'alphanumeric bank alias.',
      );
    }
    if (record.packageName.trim().isEmpty) {
      missing.add('Android packageName restriction must be captured.');
    }
    final String source = record.senderSource.trim().toLowerCase();
    if (source.isEmpty || source == 'unknown') {
      missing.add('Valid Android senderSource metadata is required.');
    }
    if (record.observationCount < minimumObservations) {
      missing.add(
        'At least $minimumObservations genuine observations required '
        '(currently ${record.observationCount}).',
      );
    }
    if (record.distinctTimestampCount < minimumDistinctTimestamps) {
      missing.add(
        'At least $minimumDistinctTimestamps distinct notification timestamps '
        'required (currently ${record.distinctTimestampCount}).',
      );
    }
    if (record.bankCandidate.isKnown &&
        targetBankFormat.isKnown &&
        record.bankCandidate != targetBankFormat) {
      missing.add(
        'Non-authoritative bank candidate (${record.bankCandidate.bankName}) '
        'conflicts with ${targetBankFormat.bankName}.',
      );
    }

    final Set<String> pkgSet = record.packageName.trim().isEmpty
        ? const <String>{}
        : Set<String>.unmodifiable(<String>{
            record.packageName.trim().toLowerCase(),
          });
    final Set<String> srcSet = (source.isEmpty || source == 'unknown')
        ? const <String>{}
        : Set<String>.unmodifiable(<String>{source});

    final String channelPart = record.notificationChannelId != null
        ? ';channel=${record.notificationChannelId}'
        : '';
    final String evidence =
        '${record.packageName.trim()}:${record.senderSource.trim()}:$normalized'
        '$channelPart;count=${record.observationCount}';

    return SenderAliasPromotionReadiness(
      targetBankFormat: targetBankFormat,
      record: record,
      isReady: missing.isEmpty,
      missingRequirements: List<String>.unmodifiable(missing),
      suggestedVerificationEvidence: evidence,
      suggestedAllowedPackageNames: pkgSet,
      suggestedSupportedSenderSources: srcSet,
      identifierType: resolvedType,
    );
  }

  /// Produces a verification-readiness matrix across all seven Sri Lankan banks
  /// combining current [registry] state with optional debug [observedRecords].
  List<BankVerificationMatrixEntry> buildSevenBankMatrix({
    Iterable<SenderVerificationEvidenceRecord> observedRecords =
        const <SenderVerificationEvidenceRecord>[],
  }) {
    const List<SmsBankFormat> sevenBanks = <SmsBankFormat>[
      SmsBankFormat.bankOfCeylon,
      SmsBankFormat.commercialBankOfCeylon,
      SmsBankFormat.hattonNationalBank,
      SmsBankFormat.peoplesBank,
      SmsBankFormat.sampathBank,
      SmsBankFormat.panAsiaBank,
      SmsBankFormat.seylanBank,
    ];

    final List<TrustedSenderAliasEntry> allEntries = registry.allEntries;
    final List<SenderVerificationEvidenceRecord> sessionRecords = isDebugMode
        ? observedRecords.toList(growable: false)
        : const [];

    final List<BankVerificationMatrixEntry> matrix =
        <BankVerificationMatrixEntry>[];

    for (final SmsBankFormat bank in sevenBanks) {
      final List<TrustedSenderAliasEntry> bankEntries = allEntries
          .where((TrustedSenderAliasEntry e) => e.bankFormat == bank)
          .toList(growable: false);

      final bool hasVerified = bankEntries.any(
        (TrustedSenderAliasEntry e) => e.isCarrierVerified,
      );
      final bool hasLegacy = bankEntries.any(
        (TrustedSenderAliasEntry e) => e.isLegacyUnverified,
      );
      final SenderAliasVerificationStatus bankStatus = hasVerified
          ? SenderAliasVerificationStatus.verified
          : hasLegacy
          ? SenderAliasVerificationStatus.legacyUnverified
          : SenderAliasVerificationStatus.unconfigured;

      final List<BankSenderCandidateEntry> bankCandidates = registry
          .observedCandidatesFor(bank);
      final Set<String> aliasNames = <String>{
        for (final TrustedSenderAliasEntry e in bankEntries) e.alias,
        for (final BankSenderCandidateEntry c in bankCandidates) c.alias,
      };
      final List<SenderVerificationEvidenceRecord> matchingObservations =
          sessionRecords
              .where(
                (SenderVerificationEvidenceRecord r) =>
                    r.bankCandidate == bank ||
                    aliasNames.contains(r.normalizedSender),
              )
              .toList(growable: false);

      int baselineCount = 0;
      for (final TrustedSenderAliasEntry entry in bankEntries) {
        if ((entry.verificationEvidence?.trim().isNotEmpty ?? false)) {
          baselineCount += 1;
        }
      }
      final int sessionCount = matchingObservations.fold<int>(
        0,
        (int sum, SenderVerificationEvidenceRecord r) =>
            sum + r.observationCount,
      );
      final int totalObservations = baselineCount + sessionCount;

      final Set<String> requiredPackages = <String>{
        for (final TrustedSenderAliasEntry e in bankEntries)
          ...e.allowedPackageNames,
        for (final SenderVerificationEvidenceRecord r in matchingObservations)
          if (r.packageName.trim().isNotEmpty) r.packageName.trim(),
      };
      final Set<String> requiredSources = <String>{
        for (final TrustedSenderAliasEntry e in bankEntries)
          ...e.supportedSenderSources,
        for (final SenderVerificationEvidenceRecord r in matchingObservations)
          if (r.senderSource.trim().isNotEmpty && r.senderSource != 'unknown')
            r.senderSource.trim(),
      };
      final Set<String> distinctTuples = <String>{
        for (final TrustedSenderAliasEntry e in bankEntries)
          if (e.verificationEvidence?.trim().isNotEmpty ?? false)
            'baseline:${e.verificationEvidence!.trim()}',
        for (final SenderVerificationEvidenceRecord r in matchingObservations)
          '${r.packageName}|${r.senderSource}|'
              '${r.deviceModels.isEmpty ? "unknown_device" : r.deviceModels.join(",")}',
      };

      final List<String> missing = <String>[];
      if (bankEntries.isEmpty && bankCandidates.isEmpty) {
        missing.add('No sender aliases or observed candidates supplied yet.');
      } else if (bankEntries.isEmpty) {
        missing.add(
          'Observed candidate(s) (${bankCandidates.map((BankSenderCandidateEntry c) => c.alias).join(", ")}) '
          'await verification before activation in production registry.',
        );
      }
      if (!hasVerified) {
        missing.add(
          'No independently carrier-verified alias across Sri Lankan telcos '
          '(Dialog, Mobitel, Hutch, Airtel).',
        );
      }
      if (requiredPackages.isEmpty) {
        missing.add('Package restrictions (allowedPackageNames) not captured.');
      }
      if (requiredSources.isEmpty) {
        missing.add('Sender source evidence (supportedSenderSources) pending.');
      }
      if (totalObservations < 3) {
        missing.add(
          'Need multi-message/multi-carrier genuine captures '
          '(recorded baseline + session = $totalObservations).',
        );
      }

      matrix.add(
        BankVerificationMatrixEntry(
          bankFormat: bank,
          knownAliases: List<TrustedSenderAliasEntry>.unmodifiable(bankEntries),
          observedCandidates: List<BankSenderCandidateEntry>.unmodifiable(
            bankCandidates,
          ),
          bankStatus: bankStatus,
          requiredPackageRestrictions: Set<String>.unmodifiable(
            requiredPackages,
          ),
          requiredSenderSourceEvidence: Set<String>.unmodifiable(
            requiredSources,
          ),
          missingEvidence: List<String>.unmodifiable(missing),
          genuineObservationCount: totalObservations,
          distinctObservedSources: distinctTuples.length,
          isReadyForManualVerification: hasVerified || missing.isEmpty,
        ),
      );
    }

    return List<BankVerificationMatrixEntry>.unmodifiable(matrix);
  }

  static String? _trimOrNull(String? value) {
    final String trimmed = value?.trim() ?? '';
    return trimmed.isEmpty ? null : trimmed;
  }

  static SmsBankFormat? _parseBankFormatName(String? value) {
    final String trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return null;
    }
    for (final SmsBankFormat bank in SmsBankFormat.values) {
      if (bank.name == trimmed) {
        return bank;
      }
    }
    return null;
  }
}

class _EvidenceAccumulator {
  _EvidenceAccumulator({
    required this.rawSender,
    required this.normalizedSender,
    required this.packageName,
    required this.senderSource,
    required this.notificationChannelId,
    required this.notificationCategory,
    required DateTime capturedAt,
  }) : firstObservedAt = capturedAt,
       lastObservedAt = capturedAt;

  final String rawSender;
  final String normalizedSender;
  final String packageName;
  final String senderSource;
  final String? notificationChannelId;
  String? notificationCategory;
  SmsBankFormat bankCandidate = SmsBankFormat.unknown;
  final Set<String> deviceModels = <String>{};
  final Set<String> androidVersions = <String>{};
  final Set<int> androidSdkInts = <int>{};
  final List<DateTime> recentTimestamps = <DateTime>[];
  DateTime firstObservedAt;
  DateTime lastObservedAt;
  int _maxReportedObservationCount = 0;
  int _mergedEntryCount = 0;

  void merge({
    required ObservedNotificationSenderHeader header,
    required String safeRaw,
    required SmsBankFormat bankCandidate,
  }) {
    _mergedEntryCount += 1;
    if (header.observationCount > _maxReportedObservationCount) {
      _maxReportedObservationCount = header.observationCount;
    }
    if (header.capturedAt.isBefore(firstObservedAt)) {
      firstObservedAt = header.capturedAt;
    }
    if (header.capturedAt.isAfter(lastObservedAt)) {
      lastObservedAt = header.capturedAt;
    }
    recentTimestamps.add(header.capturedAt);
    recentTimestamps.sort();
    while (recentTimestamps.length >
        SenderVerificationEvidenceCollector._maxRecentTimestamps) {
      recentTimestamps.removeAt(0);
    }
    if (bankCandidate.isKnown && !this.bankCandidate.isKnown) {
      this.bankCandidate = bankCandidate;
    }
    notificationCategory ??=
        header.notificationCategory?.trim().isNotEmpty == true
        ? header.notificationCategory!.trim()
        : null;
    if (header.deviceModel != null && header.deviceModel!.trim().isNotEmpty) {
      deviceModels.add(header.deviceModel!.trim());
    }
    if (header.androidVersion != null &&
        header.androidVersion!.trim().isNotEmpty) {
      androidVersions.add(header.androidVersion!.trim());
    }
    if (header.androidSdkInt != null && header.androidSdkInt! > 0) {
      androidSdkInts.add(header.androidSdkInt!);
    }
  }

  SenderVerificationEvidenceRecord build({
    required SenderAliasVerificationStatus currentRegistryStatus,
  }) {
    final int effectiveCount = _maxReportedObservationCount > _mergedEntryCount
        ? _maxReportedObservationCount
        : _mergedEntryCount;
    return SenderVerificationEvidenceRecord(
      bankCandidate: bankCandidate,
      rawSender: rawSender,
      normalizedSender: normalizedSender,
      packageName: packageName,
      senderSource: senderSource,
      notificationChannelId: notificationChannelId,
      notificationCategory: notificationCategory,
      deviceModels: Set<String>.unmodifiable(deviceModels),
      androidVersions: Set<String>.unmodifiable(androidVersions),
      androidSdkInts: Set<int>.unmodifiable(androidSdkInts),
      firstObservedAt: firstObservedAt,
      lastObservedAt: lastObservedAt,
      observationCount: effectiveCount,
      recentTimestamps: List<DateTime>.unmodifiable(recentTimestamps),
      currentRegistryStatus: currentRegistryStatus,
    );
  }
}
